#include "share/atspre_staload.hats"
#use process as P

(* a wall reading given where a monotonic reading is taken *)
fn monotonic (r: $P.monotonic_reading): int =
  case+ r of
  | ~$P.monotonic_at(_, ns) => ns
  | ~$P.monotonic_failed(e) => ~e
  | ~$P.monotonic_unexpected(_, _) => ~1

implement main0 () = let
  val m = monotonic($P.wall_now())
in
  if m = 0 then () else ()
end
