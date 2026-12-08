#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use list as L
#use process as P
#use result as R

fn free_rope (r: $B.sized_rope): void = $B.rope_sized_list_free($B.sized_rope_chunks(r))

fn finish (answer: $R.result($B.sized_rope, $P.run_directory_failure_with_output)): void =
  case+ answer of
  | ~$R.ok(output) => free_rope(output)
  | ~$R.err(failure) => free_rope($P.run_directory_failure_with_output_message(failure))

(* The control of run-directory-nul-other-array-keeping: the directory's NUL and its borrow are of the same array. *)
fn run_dir {n:pos | n <= 1048576} (n: int n): void = let
  val (cells | a) = $A.barr_alloc(n)
  val (set | a) = $A.barr_set(a, n - 1, 0)
  prval len_ok = $A.setc_len(set, cells)
  prval nul_ok = $A.setc_nth_same(set)
  prval nul = $P.NUL_mk(len_ok, nul_ok)
  val @(fz, cb) = $A.barr_freeze(a)
  val answer = $P.run_or_fail_in_directory_keeping_output_proved(nul | "sh", cb, n, $L.list_vt_nil{$P.arg_entry}())
  val () = finish(answer)
  val () = $A.cborrow_drop(fz, cb)
  val () = $A.barr_free($A.barr_thaw(fz))
in () end

implement main0 () = run_dir(8)
