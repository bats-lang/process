#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use file as F
#use list as L
#use process as P
#use result as R

(* signal-send (process#116): child_signal and pid_signal on real
   processes; detail in CLAUDE.md. A shell child traps the signal it is
   sent and exits with its own code, so each name is shown to reach the
   process as the signal it names, whatever its number. An outcome is
   written as one number: sent 0, no such process 1, not permitted 2, an
   unexpected errno e as 100 + e. *)
fn arg {sn:nat | sn <= 1024} (s: string sn): $P.arg_entry = let
  var b = $B.create()
  val () = $B.bput(b, s)
  val @(arr, len) = $B.to_arr(b)
in @(arr, len) end

fn sent (o: $P.signal_outcome): int =
  case+ o of
  | ~$P.signal_sent() => 0
  | ~$P.signal_no_process() => 1
  | ~$P.signal_not_permitted() => 2
  | ~$P.signal_unexpected(e) => 100 + e

(* an exit status n as n, a signal n as 1000 + n, a failed wait 2000 + e *)
fn ended (o: $P.child_outcome): int =
  case+ o of
  | ~$P.child_exited(n) => n
  | ~$P.child_signaled(n) => 1000 + n
  | ~$P.child_wait_failed(e) => 2000 + e
  | ~$P.child_wait_unexpected(s) => 3000 + s

(* /bin/sh -c of argv's script, stdin and stdout piped *)
fn launch (argv: $L.listv($P.arg_entry)): $R.result($P.spawn_pipes(true, true, false), int) = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_proved(nul | bp, argv, $L.list_vt_nil{$P.arg_entry}(),
    $P.pipe_new(), $P.pipe_new(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in r end

fn sh_c (script: $P.arg_entry): $L.listv($P.arg_entry) =
  $L.list_vt_cons(arg("sh"), $L.list_vt_cons(arg("-c"),
    $L.list_vt_cons(script, $L.list_vt_nil())))

(* the two bytes the child writes first, "r" and a newline: its traps are
   set once it writes them (file_read reads until its buffer is full) *)
fn read_ready (o: !$P.pipe_end(true)): int = let
  val+ @$P.pipe_fd(f) = o
  val buf = $A.alloc<byte>(2)
  val n = (case+ $F.file_read(f, buf, 2) of
    | ~$R.ok(k) => k
    | ~$R.err(_) => ~1): int
  prval () = fold@(o)
  val () = $A.free<byte>(buf)
in n end

(* the exit status of sh -c script, its stdin and stdout /dev/null *)
fn status_of (script: $P.arg_entry): int = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_proved(nul | bp, sh_c(script), $L.list_vt_nil{$P.arg_entry}(),
    $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in
  case+ r of
  | ~$R.ok(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, o, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in ended($P.child_wait_outcome(c)) end
  | ~$R.err(_) => ~3
end

(* the shell that traps one signal: it writes r, then reads its stdin; the
   signal is sent once r is read and stdin is closed after it, so the trap
   runs when the read ends. @(ready bytes, outcome, how the child ended) *)
fn trapped {sn:nat | sn <= 1024} (script: string sn, s: $P.signal_name): @(int, int, int) =
  case+ launch(sh_c(arg(script))) of
  | ~$R.ok(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, o, e) = sp
      val ready = read_ready(o)
      val outcome = sent($P.child_signal(c, s))
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in @(ready, outcome, ended($P.child_wait_outcome(c))) end
  | ~$R.err(_) => @(~3, ~3, ~3)

(* stop, then a ps of the child that must see it stopped (T), then continue,
   which its trap answers with 49. @(stop, stopped seen, continue, ended) *)
fn stopped (): @(int, int, int, int) =
  case+ launch(sh_c(arg("trap 'exit 49' CONT; echo r; read x"))) of
  | ~$R.ok(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, o, e) = sp
      val _ = read_ready(o)
      val stop = sent($P.child_signal(c, $P.signal_stop()))
      var b = $B.create()
      val () = $B.bput(b, "i=0; while [ $i -lt 1000 ]; do ps -o stat= -p ")
      val () = $B.put_int(b, $P.child_pid(c))
      val () = $B.bput(b, " | grep -q T && exit 0; i=$((i+1)); done; exit 1")
      val @(arr, len) = $B.to_arr(b)
      val seen = status_of(@(arr, len))
      val cont = sent($P.child_signal(c, $P.signal_continue()))
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in @(stop, seen, cont, ended($P.child_wait_outcome(c))) end
  | ~$R.err(_) => @(~3, ~3, ~3, ~3)

fn trap_ok (r: @(int, int, int), code: int): bool =
  r.0 > 0 && r.1 = 0 && r.2 = code

implement main0 () = let
  val hangup = trapped("trap 'exit 41' HUP; echo r; read x", $P.signal_hangup())
  val interrupt = trapped("trap 'exit 42' INT; echo r; read x", $P.signal_interrupt())
  val quit = trapped("trap 'exit 43' QUIT; echo r; read x", $P.signal_quit())
  val terminate = trapped("trap 'exit 45' TERM; echo r; read x", $P.signal_terminate())
  val user1 = trapped("trap 'exit 46' USR1; echo r; read x", $P.signal_user1())
  val user2 = trapped("trap 'exit 47' USR2; echo r; read x", $P.signal_user2())
  (* SIGKILL cannot be trapped: 9 on every POSIX system *)
  val kill = trapped("echo r; read x", $P.signal_kill())
  val @(stop, seen, cont, cont_end) = stopped()
  (* no process has a pid this large (Linux's pid_max is at most 4194304) *)
  val none_pid = sent($P.pid_signal(2000000000, $P.signal_continue()))
  val stranger = $P.child_mk(2000000000)
  val none_child = sent($P.child_signal(stranger, $P.signal_continue()))
  val _ = ended($P.child_wait_outcome(stranger))
  (* pid 1 belongs to root and is in no session of this test: SIGCONT is
     not permitted unless this test runs as root, where it is sent (and
     does nothing to a running process) *)
  val root = status_of(arg("test \"$(id -u)\" = 0"))
  val init = sent($P.pid_signal(1, $P.signal_continue()))
  val init_ok = (if root = 0 then init = 0 else init = 2): bool
  val ok = trap_ok(hangup, 41) && trap_ok(interrupt, 42) && trap_ok(quit, 43)
    && trap_ok(terminate, 45) && trap_ok(user1, 46) && trap_ok(user2, 47)
    && trap_ok(kill, 1009)
    && stop = 0 && seen = 0 && cont = 0 && cont_end = 49
    && none_pid = 1 && none_child = 1 && init_ok
in
  if ok then println! ("signalsend: all cases pass")
  else let
    val () = println! ("FAIL signalsend: hangup=", hangup.1, "/", hangup.2,
      " interrupt=", interrupt.1, "/", interrupt.2, " quit=", quit.1, "/", quit.2,
      " terminate=", terminate.1, "/", terminate.2, " user1=", user1.1, "/", user1.2,
      " user2=", user2.1, "/", user2.2, " kill=", kill.1, "/", kill.2,
      " stop=", stop, " seen=", seen, " cont=", cont, "/", cont_end,
      " none_pid=", none_pid, " none_child=", none_child, " root=", root, " init=", init)
  in exit_void(1) end
end
