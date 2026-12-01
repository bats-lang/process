#include "share/atspre_staload.hats"
#use process as P

(* signal-send: an outcome is matched on every constructor, and pid_signal
   takes a pid that is positive in its type *)
fn describe (o: $P.signal_outcome): int =
  case+ o of
  | ~$P.signal_sent() => 0
  | ~$P.signal_no_process() => 1
  | ~$P.signal_not_permitted() => 2
  | ~$P.signal_unexpected(e) => 100 + e

implement main0 () = let
  val c = $P.child_mk(2000000000)
  val by_child = describe($P.child_signal(c, $P.signal_continue()))
  val () = (case+ $P.child_wait_outcome(c) of
    | ~$P.child_exited(_) => ()
    | ~$P.child_signaled(_) => ()
    | ~$P.child_wait_failed(_) => ()
    | ~$P.child_wait_unexpected(_) => ())
  val by_pid = describe($P.pid_signal(2000000000, $P.signal_continue()))
in
  if by_child = by_pid then () else ()
end
