#include "share/atspre_staload.hats"
#use process as P

(* a clock wait of 1000000000 nanoseconds, which nanosleep refuses *)
fn waited (o: $P.clock_wait_outcome): int =
  case+ o of
  | ~$P.clock_waited() => 0
  | ~$P.clock_wait_failed(e) => e

implement main0 () = let
  val c = waited($P.clock_wait(0, 1000000000))
in
  if c = 0 then () else ()
end
