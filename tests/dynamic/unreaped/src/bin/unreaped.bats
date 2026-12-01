#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use file as F
#use list as L
#use process as P
#use result as R

(* unreaped-child (process#121): the unreaped spawns, their waits, the
   signal and the pid on real processes; detail in CLAUDE.md. Each case is
   one number, compared with what it must be at the end. *)
fn arg {sn:nat | sn <= 1024} (s: string sn): $P.arg_entry = let
  var b = $B.create()
  val () = $B.bput(b, s)
  val @(arr, len) = $B.to_arr(b)
in @(arr, len) end

fn sh_c (script: $P.arg_entry): $L.listv($P.arg_entry) =
  $L.list_vt_cons(arg("sh"), $L.list_vt_cons(arg("-c"),
    $L.list_vt_cons(script, $L.list_vt_nil())))

(* an exit status n as n, a signal n as 1000 + n, a failed wait 2000 + e *)
fn ended (o: $P.child_outcome): int =
  case+ o of
  | ~$P.child_exited(n) => n
  | ~$P.child_signaled(n) => 1000 + n
  | ~$P.child_wait_failed(e) => 2000 + e
  | ~$P.child_wait_unexpected(s) => 3000 + s

(* sent 0, no such process 1, not permitted 2, an unexpected errno e 100 + e *)
fn sent (o: $P.signal_outcome): int =
  case+ o of
  | ~$P.signal_sent() => 0
  | ~$P.signal_no_process() => 1
  | ~$P.signal_not_permitted() => 2
  | ~$P.signal_unexpected(e) => 100 + e

fn close_all {a,b,c:bool} (i: $P.pipe_end(a), o: $P.pipe_end(b), e: $P.pipe_end(c)): void = let
  val () = $P.pipe_end_close(i)
  val () = $P.pipe_end_close(o)
in $P.pipe_end_close(e) end

(* spawn_unreaped of /bin/sh with argv, the streams as given *)
fn launch {sin,sout,serr:bool} (argv: $L.listv($P.arg_entry),
  i: $P.stream_config(sin), o: $P.stream_config(sout), e: $P.stream_config(serr))
  : $R.result($P.spawned(sin, sout, serr), int) = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_unreaped(nul | bp, argv, $L.list_vt_nil{$P.arg_entry}(), i, o, e)
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in r end

(* the exit status of sh -c script, waited for with unreaped_wait *)
fn status_of (script: $P.arg_entry): int =
  case+ launch(sh_c(script), $P.dev_null(), $P.dev_null(), $P.dev_null()) of
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val () = close_all(i, o, e)
    in ended($P.unreaped_wait(c)) end
  | ~$R.err(n) => ~n

(* the two bytes the child writes once it is ready *)
fn read_ready (o: !$P.pipe_end(true)): int = let
  val+ @$P.pipe_fd(f) = o
  val buf = $A.alloc<byte>(2)
  val n = (case+ $F.file_read(f, buf, 2) of
    | ~$R.ok(k) => k
    | ~$R.err(_) => ~1): int
  prval () = fold@(o)
  val () = $A.free<byte>(buf)
in n end

(* A child blocked in a read: unreaped_try_wait gives the handle back
   (unreaped_running), which is then signalled and waited for; its stdin
   closed, it exits 7. @(ready bytes, running 0 or ended 1000 + outcome,
   pid > 0 as 1, signal, how it ended) *)
fn running (): @(int, int, int, int, int) =
  case+ launch(sh_c(arg("trap 'exit 8' USR1; echo r; read x; exit 7")),
      $P.pipe_new(), $P.pipe_new(), $P.dev_null()) of
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val ready = read_ready(o)
    in
      case+ $P.unreaped_try_wait(c) of
      | ~$P.unreaped_running(c) => let
          val positive = (if $P.unreaped_pid(c) > 0 then 1 else 0): int
          val signal = sent($P.child_signal(c, $P.signal_user1()))
          val () = close_all(i, o, e)
        in @(ready, 0, positive, signal, ended($P.unreaped_wait(c))) end
      | ~$P.unreaped_ended(out) => let
          val () = close_all(i, o, e)
        in @(ready, 1000 + ended(out), ~1, ~1, ~1) end
    end
  | ~$R.err(n) => @(~n, ~n, ~n, ~n, ~n)

(* A child that has exited: once ps sees it a zombie (Z), unreaped_try_wait
   reaps it and answers unreaped_ended with its status, 5, and no handle.
   @(zombie seen, ended outcome or 9999 when it said running) *)
fn exited (): @(int, int) =
  case+ launch(sh_c(arg("exit 5")), $P.dev_null(), $P.dev_null(), $P.dev_null()) of
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val () = close_all(i, o, e)
      var b = $B.create()
      val () = $B.bput(b, "i=0; while [ $i -lt 100000 ]; do ps -o stat= -p ")
      val () = $B.put_int(b, $P.unreaped_pid(c))
      val () = $B.bput(b, " | grep -q Z && exit 0; i=$((i+1)); done; exit 1")
      val @(arr, len) = $B.to_arr(b)
      val seen = status_of(@(arr, len))
    in
      case+ $P.unreaped_try_wait(c) of
      | ~$P.unreaped_running(c) => let
          val _ = ended($P.unreaped_wait(c))
        in @(seen, 9999) end
      | ~$P.unreaped_ended(out) => @(seen, ended(out))
    end
  | ~$R.err(n) => @(~n, ~n)

(* spawn_inherit_env_unreaped: the parent's HOME reaches the child *)
fn inherit (): int = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_inherit_env_unreaped(nul | bp, sh_c(arg("test -n \"$HOME\" && exit 3; exit 4")),
    $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in
  case+ r of
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val () = close_all(i, o, e)
    in ended($P.unreaped_wait(c)) end
  | ~$R.err(n) => ~n
end

(* spawn_inherit_env_with_unreaped: an extra variable reaches the child *)
fn inherit_with (): int = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_inherit_env_with_unreaped(nul | bp, sh_c(arg("exit $UNREAPED_TEST")),
    $L.list_vt_cons(arg("UNREAPED_TEST=11"), $L.list_vt_nil()),
    $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in
  case+ r of
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val () = close_all(i, o, e)
    in ended($P.unreaped_wait(c)) end
  | ~$R.err(n) => ~n
end

(* a path no file has: the spawn fails with ENOENT, 2, and makes no child *)
fn missing (): int = let
  val (nul | pa) = $P.path_of_string_proved("/nonexistent/unreaped")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_unreaped(nul | bp, $L.list_vt_cons(arg("x"), $L.list_vt_nil()),
    $L.list_vt_nil{$P.arg_entry}(), $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in
  case+ r of
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val () = close_all(i, o, e)
    in 5000 + ended($P.unreaped_wait(c)) end
  | ~$R.err(n) => n
end

(* k bytes of 'a' into b *)
fun put_as {n,k:nat | n + k <= $B.BUILDER_CAP} .<k>.
  (b: !$B.builder(n) >> $B.builder(n + k), k: int k): void =
  if k <= 0 then () else let val () = $B.put_char(b, 97) in put_as(b, k - 1) end

(* an entry of 300000 bytes 'a' *)
fn big (): $P.arg_entry = let
  var b = $B.create()
  val () = put_as(b, 300000)
  val @(arr, len) = $B.to_arr(b)
in @(arr, len) end

(* two entries of 300000 bytes are more than ARG_TOTAL_MAX: E2BIG, 7 *)
fn too_big (): int = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_unreaped(nul | bp,
    $L.list_vt_cons(big(), $L.list_vt_cons(big(), $L.list_vt_nil())),
    $L.list_vt_nil{$P.arg_entry}(), $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in
  case+ r of
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val () = close_all(i, o, e)
    in 5000 + ended($P.unreaped_wait(c)) end
  | ~$R.err(n) => n
end

(* the published spawn_proved, now an unreaped spawn given as a child: its
   pid is the child's (positive) and its wait says exit 9 *)
fn old_form (): @(int, int) = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_proved(nul | bp, sh_c(arg("exit 9")), $L.list_vt_nil{$P.arg_entry}(),
    $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in
  case+ r of
  | ~$R.ok(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, o, e) = sp
      val () = close_all(i, o, e)
      val positive = (if $P.child_pid(c) > 0 then 1 else 0): int
    in @(positive, ended($P.child_wait_outcome(c))) end
  | ~$R.err(n) => @(~n, ~n)
end

implement main0 () = let
  val @(ready, tried, positive, signal, run_end) = running()
  val @(zombie, exit_end) = exited()
  val env = inherit()
  val env_with = inherit_with()
  val enoent = missing()
  val e2big = too_big()
  val @(old_positive, old_end) = old_form()
  val ok = ready = 2 && tried = 0 && positive = 1 && signal = 0 && run_end = 8
    && zombie = 0 && exit_end = 5 && env = 3 && env_with = 11
    && enoent = 2 && e2big = 7 && old_positive = 1 && old_end = 9
in
  if ok then println! ("unreaped: all cases pass")
  else let
    val () = println! ("FAIL unreaped: ready=", ready, " tried=", tried, " positive=", positive,
      " signal=", signal, " run_end=", run_end, " zombie=", zombie, " exit_end=", exit_end,
      " env=", env, " env_with=", env_with, " enoent=", enoent, " e2big=", e2big,
      " old=", old_positive, "/", old_end)
  in exit_void(1) end
end
