#include "share/atspre_staload.hats"
#use builder as B
#use list as L
#use process as P
#use result as R

(* run-or-fail-keeping-output: the failure of each form holds the stdout, and
   a call that takes the failure apart frees it as it frees the stderr *)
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
  val n = (case+ $P.run_or_fail_keeping_output("true", $L.list_vt_nil{$P.arg_entry}()) of
    | ~$R.ok(output) => let
        val () = free_rope(output)
      in 0 end
    | ~$R.err(failure) => let
        val+ ~$P.run_failure_with_output_mk(command, ending, output, errors) = failure
        val () = free_rope(command)
        val () = free_rope(output)
        val () = free_rope(errors)
      in describe(ending) end): int
  val m = (case+ $P.run_or_fail_in_directory_keeping_output("true", "/", $L.list_vt_nil{$P.arg_entry}()) of
    | ~$R.ok(output) => let
        val () = free_rope(output)
      in 0 end
    | ~$R.err(failure) => let
        val+ ~$P.run_directory_failure_with_output_mk(command, directory, ending, output, errors) = failure
        val () = free_rope(command)
        val () = free_rope(directory)
        val () = free_rope(output)
        val () = free_rope(errors)
      in (case+ ending of
        | ~$P.run_directory_not_entered(e) => e
        | ~$P.run_directory_ended(inner) => describe(inner)) end): int
in
  if n + m = 0 then () else ()
end
