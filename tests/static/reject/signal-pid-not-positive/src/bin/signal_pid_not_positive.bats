#include "share/atspre_staload.hats"
#use process as P

(* signal-send: pid 0 names this process group, not one process *)
fn describe (o: $P.signal_outcome): int =
  case+ o of
  | ~$P.signal_sent() => 0
  | ~$P.signal_no_process() => 1
  | ~$P.signal_not_permitted() => 2
  | ~$P.signal_unexpected(e) => 100 + e

implement main0 () = let
  val n = describe($P.pid_signal(0, $P.signal_continue()))
in
  if n = 0 then () else ()
end
