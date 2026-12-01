#include "share/atspre_staload.hats"
#use process as P

(* a spawn outcome whose match leaves out the directory that could not be
   entered (spawn_directory_failed) is not a complete match: it is not folded
   into spawn_failed *)
fn describe {sin,sout,serr:bool} (o: $P.spawn_outcome(sin, sout, serr)): int =
  case+ o of
  | ~$P.spawn_started(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, out, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(out)
      val () = $P.pipe_end_close(e)
      val+ ~$P.child_mk(_) = c
    in 0 end
  | ~$P.spawn_failed(e) => e

implement main0 () = let
  val o: $P.spawn_outcome(false, false, false) = $P.spawn_failed(2)
  val n = describe(o)
in
  if n = 0 then () else ()
end
