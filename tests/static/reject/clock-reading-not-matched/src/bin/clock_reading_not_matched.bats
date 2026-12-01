#include "share/atspre_staload.hats"
#use process as P

(* a reading whose match leaves a constructor out (the unexpected answer) *)
fn monotonic (r: $P.monotonic_reading): int =
  case+ r of
  | ~$P.monotonic_at(_, ns) => ns
  | ~$P.monotonic_failed(e) => ~e

implement main0 () = let
  val m = monotonic($P.monotonic_now())
in
  if m = 0 then () else ()
end
