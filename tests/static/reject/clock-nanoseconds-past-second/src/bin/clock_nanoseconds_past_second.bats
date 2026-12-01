#include "share/atspre_staload.hats"
#use process as P

(* a reading's nanoseconds taken where under 999999999 is needed: the type
   says under 1000000000 and no less *)
fn below {ns:nat | ns < 999999999} (ns: int ns): int = ns

fn monotonic (r: $P.monotonic_reading): int =
  case+ r of
  | ~$P.monotonic_at(_, ns) => below(ns)
  | ~$P.monotonic_failed(e) => ~e
  | ~$P.monotonic_unexpected(_, _) => ~1

implement main0 () = let
  val m = monotonic($P.monotonic_now())
in
  if m = 0 then () else ()
end
