#include "share/atspre_staload.hats"
#use array as A
#use list as L
#use process as P
#use result as R

fn finish {sin,sout,serr:bool}
  (r: $R.result($P.spawned(sin, sout, serr), int)): void =
  case+ r of
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in
      case+ $P.unreaped_wait(c) of
      | ~$P.child_exited(_) => ()
      | ~$P.child_signaled(_) => ()
      | ~$P.child_wait_failed(_) => ()
      | ~$P.child_wait_unexpected(_) => ()
    end
  | ~$R.err(_) => ()

(* spawn-open: the opened path's NUL is proved in one barr_alloc(n) array and the
   borrow is of a second barr_alloc(n) array of the same n, so the arrays differ
   only in their cells. *)
fn spawn_same {n:pos | n <= 1048576} (n: int n): void = let
  val (cells | a) = $A.barr_alloc(n)
  val (set | a) = $A.barr_set(a, n - 1, 0)
  prval nul = $P.NUL_mk($A.setc_len(set, cells), $A.setc_nth_same(set))
  val @(fz, cb) = $A.barr_freeze(a)
  val (ocells | oa) = $A.barr_alloc(n)
  val (oset | oa) = $A.barr_set(oa, n - 1, 0)
  prval onul = $P.NUL_mk($A.setc_len(oset, ocells), $A.setc_nth_same(oset))
  val (_ | other) = $A.barr_alloc(n)
  val @(ofz, ocb) = $A.barr_freeze(other)
  val r = $P.spawn_with_opened_path(nul, onul | cb, ocb, 0,
    $L.list_vt_nil{$P.arg_entry}(), $L.list_vt_nil{$P.arg_entry}(),
    $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = finish(r)
  val () = $A.cborrow_drop(fz, cb)
  val () = $A.barr_free($A.barr_thaw(fz))
  val () = $A.cborrow_drop(ofz, ocb)
  val () = $A.barr_free($A.barr_thaw(ofz))
  val () = $A.barr_free(oa)
in () end

implement main0 () = spawn_same(8)
