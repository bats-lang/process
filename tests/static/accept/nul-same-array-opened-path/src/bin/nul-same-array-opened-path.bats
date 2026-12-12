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

(* spawn-open: the control of the rejects of spawn_with_opened_path: each NUL and
   its borrow are of the same array, and the descriptor is 0. *)
fn spawn_same {n:pos | n <= 1048576}{m:pos | m <= 1048576} (n: int n, m: int m): void = let
  val (cells | a) = $A.barr_alloc(n)
  val (set | a) = $A.barr_set(a, n - 1, 0)
  prval len_ok = $A.setc_len(set, cells)
  prval nul_ok = $A.setc_nth_same(set)
  prval nul = $P.NUL_mk(len_ok, nul_ok)
  val @(fz, cb) = $A.barr_freeze(a)
  val (ocells | oa) = $A.barr_alloc(m)
  val (oset | oa) = $A.barr_set(oa, m - 1, 0)
  prval olen_ok = $A.setc_len(oset, ocells)
  prval onul_ok = $A.setc_nth_same(oset)
  prval onul = $P.NUL_mk(olen_ok, onul_ok)
  val @(ofz, ocb) = $A.barr_freeze(oa)
  val r = $P.spawn_with_opened_path(nul, onul | cb, ocb, 0,
    $L.list_vt_nil{$P.arg_entry}(), $L.list_vt_nil{$P.arg_entry}(),
    $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = finish(r)
  val () = $A.cborrow_drop(fz, cb)
  val () = $A.barr_free($A.barr_thaw(fz))
  val () = $A.cborrow_drop(ofz, ocb)
  val () = $A.barr_free($A.barr_thaw(ofz))
in () end

implement main0 () = spawn_same(8, 8)
