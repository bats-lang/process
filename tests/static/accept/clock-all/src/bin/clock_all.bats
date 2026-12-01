#include "share/atspre_staload.hats"
#use process as P

(* clock: every constructor of the readings and the clock wait matched, a
   reading's nanoseconds taken where under 1000000000 is needed, and the
   largest nanoseconds a clock wait takes; the control of the clock rejects *)
fn below_second {ns:nat | ns < 1000000000} (ns: int ns): int = ns

fn monotonic (r: $P.monotonic_reading): int =
  case+ r of
  | ~$P.monotonic_at(_, ns) => below_second(ns)
  | ~$P.monotonic_failed(e) => ~e
  | ~$P.monotonic_unexpected(_, _) => ~1

fn wall (r: $P.wall_reading): int =
  case+ r of
  | ~$P.wall_at(_, ns) => below_second(ns)
  | ~$P.wall_failed(e) => ~e
  | ~$P.wall_unexpected(_, _) => ~1

fn waited (o: $P.clock_wait_outcome): int =
  case+ o of
  | ~$P.clock_waited() => 0
  | ~$P.clock_wait_failed(e) => e

implement main0 () = let
  val m = monotonic($P.monotonic_now())
  val w = wall($P.wall_now())
  val c = waited($P.clock_wait(0, 999999999))
in
  if m + w + c = 0 then () else ()
end
