#include "share/atspre_staload.hats"
#use builder as B
#use list as L
#use process as P
#use result as R

(* run-or-fail-directory: an end of a run in a directory is matched on every
   constructor, the directory that could not be entered and each end of a run *)
fn describe (e: $P.run_directory_end): int =
  case+ e of
  | ~$P.run_directory_not_entered(n) => n
  | ~$P.run_directory_ended(inner) => (case+ inner of
    | ~$P.run_not_started(n) => n
    | ~$P.run_exited(n) => n
    | ~$P.run_signaled(n) => 128 + n
    | ~$P.run_wait_failed(n) => ~n
    | ~$P.run_wait_unexpected(n) => ~n
    | ~$P.run_output_failed(n) => ~n
    | ~$P.run_output_too_long() => 0
    | ~$P.run_output_unexpected(n) => n)

implement main0 () = let
  val n = (case+ $P.run_or_fail_in_directory("true", "/", $L.list_vt_nil{$P.arg_entry}()) of
    | ~$R.ok(output) => let
        val () = $B.rope_sized_list_free($B.sized_rope_chunks(output))
      in 0 end
    | ~$R.err(failure) => let
        val+ ~$P.run_directory_failure_mk(command, directory, ending, errors) = failure
        val () = $B.rope_sized_list_free($B.sized_rope_chunks(command))
        val () = $B.rope_sized_list_free($B.sized_rope_chunks(directory))
        val () = $B.rope_sized_list_free($B.sized_rope_chunks(errors))
      in describe(ending) end): int
in
  if n = 0 then () else ()
end
