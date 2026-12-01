#include "share/atspre_staload.hats"
#use array as A
#use list as L
#use process as P
#use result as R

(* unreaped-child: a handle of a reaped child cannot be built again from its view and pid; the control,
   accept/unreaped-all, is a handle opened and
   built again with its own view and pid, signalled while it runs, its pid
   given to pid_signal, and spent by the wait that reaps it. *)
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

fn signal_then_reap (c: $P.unreaped_child): int = let
  val+ ~$P.unreaped_child_mk(owned | pid) = c
  val c = $P.unreaped_child_mk(owned | pid)
  val by_pid = describe($P.pid_signal($P.unreaped_pid(c), $P.signal_continue()))
in
  case+ $P.unreaped_try_wait(c) of
  | ~$P.unreaped_running(c) => let
      val by_child = describe($P.child_signal(c, $P.signal_continue()))
    in by_pid + by_child + ended($P.unreaped_wait(c)) end
  | ~$P.unreaped_ended(o) => by_pid + ended(o) + ended($P.unreaped_wait($P.unreaped_child_mk(owned | pid)))
end

implement main0 () = let
  val (nul | pa) = $P.path_of_string_proved("/bin/true")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_unreaped(nul | bp, $L.list_vt_nil{$P.arg_entry}(),
    $L.list_vt_nil{$P.arg_entry}(), $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
  val n = (case+ r of
    | ~$R.ok(sp) => let
        val+ ~$P.spawned_mk(c, i, o, e) = sp
        val () = $P.pipe_end_close(i)
        val () = $P.pipe_end_close(o)
        val () = $P.pipe_end_close(e)
      in signal_then_reap(c) end
    | ~$R.err(_) => ~1): int
in
  if n = 0 then () else ()
end
