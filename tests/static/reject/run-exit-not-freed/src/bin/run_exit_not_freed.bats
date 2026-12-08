#include "share/atspre_staload.hats"
#use builder as B
#use list as L
#use process as P
#use result as R

(* run-status: an exit that is taken apart and its stdout not freed leaks it,
   the stdout being a value of its own *)
fn free_rope (r: $B.sized_rope): void = $B.rope_sized_list_free($B.sized_rope_chunks(r))

implement main0 () = let
  val n = (case+ $P.run_status("false", $L.list_vt_nil{$P.arg_entry}()) of
    | ~$R.ok(exited) => let
        val+ ~$P.run_exit_mk(status, output, errors) = exited
        val () = free_rope(errors)
      in status end
    | ~$R.err(failure) => let
        val message = $P.run_failure_message(failure)
        val () = free_rope(message)
      in 0 end): int
in
  if n = 0 then () else ()
end
