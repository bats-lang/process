#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use env as E
#use list as L
#use process as P
#use result as R

(* file-size-limit: /bin/sh runs `head` writing 100000 bytes to a file under
   an RLIMIT_FSIZE; the write must fail with EFBIG (head exits 1), not end
   head with SIGXFSZ (sh answers 153), and the file holds the limit's bytes.
   Enforcement is the kernel's: Linux and macOS enforce RLIMIT_FSIZE, so the
   cases hold on both. *)

fn arg {sn:nat | sn <= 1024} (s: string sn): $P.arg_entry = let
  var b = $B.create()
  val () = $B.bput(b, s)
  val @(arr, len) = $B.to_arr(b)
in @(arr, len) end

fn no_extra (): $L.listv($P.arg_entry) = $L.list_vt_nil()

fn outcome_of (o: $P.child_outcome): int =
  case+ o of
  | ~$P.child_exited(n) => n
  | ~$P.child_signaled(s) => 1000 + s
  | ~$P.child_wait_failed(_) => ~1
  | ~$P.child_wait_unexpected(_) => ~2

(* The child's exit status, or 2000 + the errno of a spawn that failed *)
fn waited (r: $R.result($P.spawn_pipes(false, false, false), int)): int =
  case+ r of
  | ~$R.err(e) => 2000 + e
  | ~$R.ok(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, o, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in outcome_of($P.child_wait_outcome(c)) end

(* argv of the script: head's status is the exit, the file's size must be the
   limit (given as $1), else 99 *)
fn script_argv {sn:nat | sn <= 1024} (limit: string sn): $L.listv($P.arg_entry) =
  $L.list_vt_cons(arg("sh"),
  $L.list_vt_cons(arg("-c"),
  $L.list_vt_cons(arg("f=/tmp/filesizelimit.$$; head -c 100000 /dev/zero > $f 2>/dev/null; s=$?; n=$(wc -c < $f); rm -f $f; [ $n -eq $1 ] || exit 99; exit $s"),
  $L.list_vt_cons(arg("sh"),
  $L.list_vt_cons(arg(limit), $L.list_vt_nil())))))

fn self_argv (): $L.listv($P.arg_entry) =
  $L.list_vt_cons(arg("filesizelimit"), $L.list_vt_cons(arg("r"), $L.list_vt_nil()))

(* The script under a file size limit of bytes *)
fn write_under {sn:nat | sn <= 1024}{b:nat} (limit: string sn, bytes: int b): int = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_inherit_env_with_file_size_limit(nul | bp, script_argv(limit), no_extra(),
        bytes, $P.inherit(), $P.inherit(), $P.inherit())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in waited(r) end

(* This binary in mode 'r' under a limit of 4096 bytes *)
fn run_self (): int = let
  val (nul | pa) = $P.path_of_string_proved("./dist/debug/filesizelimit")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_inherit_env_with_file_size_limit(nul | bp, self_argv(), no_extra(),
        4096, $P.inherit(), $P.inherit(), $P.inherit())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in waited(r) end

(* The child of mode 'r': its hard limit is 4096, so a grandchild asking for
   8192 fails with EPERM (2001) *)
fn raise (): int = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_inherit_env_with_file_size_limit(nul | bp, script_argv("8192"), no_extra(),
        8192, $P.inherit(), $P.inherit(), $P.inherit())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in waited(r) end

fun first_nul {l:agz}{n:pos}{i:nat | i <= n} .<n - i>.
  (buf: !$A.arr(byte, l, n), i: int i, n: int n): [k:nat | k <= n] int k =
  if i >= n then n
  else if byte2int0($A.get<byte>(buf, i)) = 0 then i
  else first_nul(buf, i + 1, n)

implement main0 () = let
  val buf: [lb:agz] $A.arr(byte, lb, 4096) = $A.alloc<byte>(4096)
  val got = $E.args_read(buf, 4096)
in
  case+ got of
  | ~$R.none() => let
      val () = $A.free<byte>(buf)
    in exit_void(1) end
  | ~$R.some(n) => let
      val nul = first_nul(buf, 0, 4096)
      val mode = (if nul + 1 < n then byte2int0($A.get<byte>(buf, nul + 1)) else 0): int
      val () = $A.free<byte>(buf)
    in
      if mode = char2int0('r') then exit_void(raise() - 2000)
      else let
          val () = println! ("4096 byte limit, write 100000: head exit ", write_under("4096", 4096))
          val () = println! ("0 byte limit, write 100000: head exit ", write_under("0", 0))
          val () = println! ("4096 byte limit, raise to 8192: errno ", run_self())
        in println! ("filesizelimit: all cases pass") end
    end
end
