#include "share/atspre_staload.hats"
#use array as A
#use list as L
#use process as P
#use result as R

(* signal-send: an outcome is matched on every constructor, child_signal
   takes an unreaped child (unreaped-child) and pid_signal a pid that is
   positive in its type *)
fn describe (o: $P.signal_outcome): int =
  case+ o of
  | ~$P.signal_sent() => 0
  | ~$P.signal_no_process() => 1
  | ~$P.signal_not_permitted() => 2
  | ~$P.signal_unexpected(e) => 100 + e

fn ended (o: $P.child_outcome): int =
  case+ o of
  | ~$P.child_exited(n) => n
  | ~$P.child_signaled(n) => 128 + n
  | ~$P.child_wait_failed(e) => ~e
  | ~$P.child_wait_unexpected(s) => ~s

implement main0 () = let
  val (nul | pa) = $P.path_of_string_proved("/bin/true")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_unreaped(nul | bp, $L.list_vt_nil{$P.arg_entry}(),
    $L.list_vt_nil{$P.arg_entry}(), $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
  val by_child = (case+ r of
    | ~$R.ok(sp) => let
        val+ ~$P.spawned_mk(c, i, o, e) = sp
        val () = $P.pipe_end_close(i)
        val () = $P.pipe_end_close(o)
        val () = $P.pipe_end_close(e)
        val n = describe($P.child_signal(c, $P.signal_continue()))
        val _ = ended($P.unreaped_wait(c))
      in n end
    | ~$R.err(_) => ~1): int
  val by_pid = describe($P.pid_signal(2000000000, $P.signal_continue()))
in
  if by_child = by_pid then () else ()
end
