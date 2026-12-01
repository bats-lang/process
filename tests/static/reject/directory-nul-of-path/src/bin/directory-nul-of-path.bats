#include "share/atspre_staload.hats"
#use array as A
#use list as L
#use process as P

fn finish {sin,sout,serr:bool} (o: $P.spawn_outcome(sin, sout, serr)): void =
  case+ o of
  | ~$P.spawn_started(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, out, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(out)
      val () = $P.pipe_end_close(e)
    in case+ $P.child_wait_outcome(c) of
       | ~$P.child_exited(_) => ()
       | ~$P.child_signaled(_) => ()
       | ~$P.child_wait_failed(_) => ()
       | ~$P.child_wait_unexpected(_) => ()
    end
  | ~$P.spawn_failed(_) => ()
  | ~$P.spawn_directory_failed(_) => ()

(* The path's NUL is given as the directory's: path and directory are arrays
   of the same size, each with its NUL proved, so they differ only in their
   cells and the directory's own NUL is the one left unproved. *)
fn spawn_dir {n:pos | n <= 1048576} (n: int n): void = let
  val (path_cells | pa) = $A.barr_alloc(n)
  val (path_set | pa) = $A.barr_set(pa, n - 1, 0)
  prval path_nul = $P.NUL_mk($A.setc_len(path_set, path_cells), $A.setc_nth_same(path_set))
  val @(fp, bp) = $A.barr_freeze(pa)
  val (cells | a) = $A.barr_alloc(n)
  val (set | a) = $A.barr_set(a, n - 1, 0)
  prval nul = $P.NUL_mk($A.setc_len(set, cells), $A.setc_nth_same(set))
  val @(fz, cb) = $A.barr_freeze(a)
  val o = $P.spawn_in_directory_proved(path_nul, path_nul | bp, cb, $L.list_vt_nil{$P.arg_entry}(),
    $L.list_vt_nil{$P.arg_entry}(), $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = finish(o)
  val () = $A.cborrow_drop(fz, cb)
  val () = $A.barr_free($A.barr_thaw(fz))
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in () end

implement main0 () = spawn_dir(8)
