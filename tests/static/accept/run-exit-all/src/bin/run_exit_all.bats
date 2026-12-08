#include "share/atspre_staload.hats"
#use builder as B
#use list as L
#use process as P
#use result as R

(* run-status: a call matches the exit, whatever its status, and the failure
   of a run that did not exit; the exit is freed by the package's own function,
   or taken apart with each of its three parts freed *)
fn free_rope (r: $B.sized_rope): void = $B.rope_sized_list_free($B.sized_rope_chunks(r))

fn describe (e: $P.run_end): int =
  case+ e of
  | ~$P.run_not_started(n) => n
  | ~$P.run_exited(n) => n
  | ~$P.run_signaled(n) => 128 + n
  | ~$P.run_wait_failed(n) => ~n
  | ~$P.run_wait_unexpected(n) => ~n
  | ~$P.run_output_failed(n) => ~n
  | ~$P.run_output_too_long() => 0
  | ~$P.run_output_unexpected(n) => n

implement main0 () = let
  val n = (case+ $P.run_status("false", $L.list_vt_nil{$P.arg_entry}()) of
    | ~$R.ok(exited) => let
        val+ ~$P.run_exit_mk(status, output, errors) = exited
        val () = free_rope(output)
        val () = free_rope(errors)
      in status end
    | ~$R.err(failure) => let
        val+ ~$P.run_failure_mk(command, ending, errors) = failure
        val () = free_rope(command)
        val () = free_rope(errors)
      in describe(ending) end): int
  val m = (case+ $P.run_status("true", $L.list_vt_nil{$P.arg_entry}()) of
    | ~$R.ok(exited) => let
        val () = $P.run_exit_free(exited)
      in 0 end
    | ~$R.err(failure) => let
        val message = $P.run_failure_message(failure)
        val () = free_rope(message)
      in 1 end): int
in
  if n + m = 0 then () else ()
end
