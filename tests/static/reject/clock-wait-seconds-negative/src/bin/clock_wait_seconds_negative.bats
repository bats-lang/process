#include "share/atspre_staload.hats"
#use process as P

(* a clock wait of a negative number of seconds, which nanosleep refuses *)
fn waited (o: $P.clock_wait_outcome): int =
  case+ o of
  | ~$P.clock_waited() => 0
  | ~$P.clock_wait_failed(e) => e

implement main0 () = let
  val c = waited($P.clock_wait(~1, 0))
in
  if c = 0 then () else ()
end
