#include "share/atspre_staload.hats"
#use process as P

(* signal-send: a match that leaves out not permitted (EPERM) is not complete *)
fn describe (o: $P.signal_outcome): int =
  case+ o of
  | ~$P.signal_sent() => 0
  | ~$P.signal_no_process() => 1
  | ~$P.signal_unexpected(e) => 100 + e

implement main0 () = let
  val n = describe($P.pid_signal(2000000000, $P.signal_continue()))
in
  if n = 0 then () else ()
end
