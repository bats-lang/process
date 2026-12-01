#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use list as L
#use process as P

(* spawn-directory (#118): spawn_in_directory_proved starts the child in a
   directory. Each child's stdout is this process's own, so what it prints
   is in this test's output before the summary (this process prints only at
   the end, and a child that fails to start prints nothing):
   * in "/", `pwd -P` prints "/";
   * in "src/bin" (relative to this process's directory, the test's package),
     `ls` prints "spawndir.bats";
   * a missing directory is spawn_directory_failed with ENOENT (2), a file
     given as the directory is spawn_directory_failed with ENOTDIR (20 on
     Linux, macOS and the BSDs), and nothing runs in either;
   * a command found nowhere, in a directory that exists, is spawn_failed
     with ENOENT: the same errno, another constructor, so the two are not
     folded into one;
   * afterwards, in ".", `ls src/bin` prints "spawndir.bats" again: this
     process's own directory did not change.
   A status is the child's exit code, 1000 + the errno of spawn_failed or
   2000 + the errno of spawn_directory_failed. *)
fn arg {sn:nat | sn <= 1024} (s: string sn): $P.arg_entry = let
  var b = $B.create()
  val () = $B.bput(b, s)
  val @(arr, len) = $B.into_arr(b)
in @(arr, len) end

fn sh_c {sn:nat | sn <= 1024} (script: string sn): $L.listv($P.arg_entry) =
  $L.list_vt_cons(arg("sh"), $L.list_vt_cons(arg("-c"),
    $L.list_vt_cons(arg(script), $L.list_vt_nil())))

fn status {sin,sout,serr:bool} (o: $P.spawn_outcome(sin, sout, serr)): int =
  case+ o of
  | ~$P.spawn_started(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, out, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(out)
      val () = $P.pipe_end_close(e)
    in case+ $P.child_wait_outcome(c) of
       | ~$P.child_exited(n) => n
       | ~$P.child_signaled(n) => ~n
       | ~$P.child_wait_failed(_) => ~1000
       | ~$P.child_wait_unexpected(_) => ~2000
    end
  | ~$P.spawn_failed(e) => 1000 + e
  | ~$P.spawn_directory_failed(e) => 2000 + e

(* command (a name looked up on PATH) run with argv in directory *)
fn run_in {cn:nat | cn < $B.BUILDER_CAP}{dn:nat | dn < $B.BUILDER_CAP}
  (command: string cn, directory: string dn, argv: $L.listv($P.arg_entry)): int = let
  val (nul | pa) = $P.path_of_string_proved(command)
  val @(fp, bp) = $A.barr_freeze(pa)
  val (directory_nul | da) = $P.path_of_string_proved(directory)
  val @(fd, bd) = $A.barr_freeze(da)
  val code = status($P.spawn_in_directory_proved(nul, directory_nul | bp, bd, argv,
    $L.list_vt_nil{$P.arg_entry}(), $P.dev_null(), $P.inherit(), $P.inherit()))
  val () = $A.cborrow_drop(fd, bd)
  val () = $A.barr_free($A.barr_thaw(fd))
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in code end

implement main0 () = let
  val root = run_in("sh", "/", sh_c("pwd -P"))
  val relative = run_in("ls", "src/bin", $L.list_vt_cons(arg("ls"), $L.list_vt_nil()))
  val missing = run_in("sh", "/nonexistent-process-118-directory", sh_c("echo ran"))
  val not_directory = run_in("sh", "/bin/sh", sh_c("echo ran"))
  val no_command = run_in("no-such-command-process-118", "/",
    $L.list_vt_cons(arg("no-such-command-process-118"), $L.list_vt_nil()))
  val unchanged = run_in("ls", ".", $L.list_vt_cons(arg("ls"), $L.list_vt_cons(arg("src/bin"), $L.list_vt_nil())))
  val () = println! ("root=", root, " relative=", relative, " unchanged=", unchanged)
  val () = println! ("missing=", missing, " not_directory=", not_directory, " no_command=", no_command)
in
  if root = 0 && relative = 0 && unchanged = 0 && missing = 2002 && not_directory = 2020 && no_command = 1002
  then println! ("spawndir: all cases pass")
  else let
    val () = println! ("FAIL spawndir")
  in exit_void(1) end
end
