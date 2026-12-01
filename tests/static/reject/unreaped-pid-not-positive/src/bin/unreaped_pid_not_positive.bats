#include "share/atspre_staload.hats"
#use process as P

(* unreaped-child: a handle of pid 0 cannot be built, even with a view of
   pid 0 (which only $UNSAFE makes), since the pid is positive in the
   constructor's type; the guard {p:pos} is the one line this breaks *)
fn ended (o: $P.child_outcome): int =
  case+ o of
  | ~$P.child_exited(n) => n
  | ~$P.child_signaled(n) => 128 + n
  | ~$P.child_wait_failed(e) => ~e
  | ~$P.child_wait_unexpected(s) => ~s

implement main0 () = let
  prval owned = $UNSAFE begin $UNSAFE.castview0{$P.UNREAPED(0)}(unit_v()) end
  val c = $P.unreaped_child_mk(owned | 0)
  val n = ended($P.unreaped_wait(c))
in
  if n = 0 then () else ()
end
