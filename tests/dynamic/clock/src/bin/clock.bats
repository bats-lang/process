#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use file as F
#use list as L
#use process as P
#use result as R

(* clock (process#120) on real time: the monotonic clock measures each clock
   wait (100 ms, the tick; 1 s, the heartbeat; none) at least as long as it
   asked and under 10 s; the seconds date(1) prints are between the seconds
   of a wall reading before it and one after it. A reading that is not *_at, or a clock wait that is not
   clock_waited, fails the test with its constructor's name. *)

(* nanoseconds of a monotonic reading, or ~1 with the constructor named *)
fn monotonic_ns (r: $P.monotonic_reading): llint =
  case+ r of
  | ~$P.monotonic_at(s, ns) => s * 1000000000LL + g0int2int_int_llint(ns)
  | ~$P.monotonic_failed(e) => let
      val () = println! ("FAIL monotonic_failed ", e) in ~1LL end
  | ~$P.monotonic_unexpected(s, ns) => let
      val () = println! ("FAIL monotonic_unexpected ", s, " ", ns) in ~1LL end

(* seconds of a wall reading, or ~1 with the constructor named *)
fn wall_seconds (r: $P.wall_reading): llint =
  case+ r of
  | ~$P.wall_at(s, _) => s
  | ~$P.wall_failed(e) => let
      val () = println! ("FAIL wall_failed ", e) in ~1LL end
  | ~$P.wall_unexpected(s, ns) => let
      val () = println! ("FAIL wall_unexpected ", s, " ", ns) in ~1LL end

fn waited (o: $P.clock_wait_outcome): bool =
  case+ o of
  | ~$P.clock_waited() => true
  | ~$P.clock_wait_failed(e) => let
      val () = println! ("FAIL clock_wait_failed ", e) in false end

(* a clock wait of s seconds and ns nanoseconds, measured by the monotonic
   clock: at least what it asked, and under 10 s *)
fn measured {s:nat | s < 10}{ns:nat | ns < 1000000000}
  (s: int s, ns: int ns): bool = let
  val before = monotonic_ns($P.monotonic_now())
  val w = waited($P.clock_wait(s, ns))
  val after = monotonic_ns($P.monotonic_now())
  val asked = g0int2int_int_llint(s) * 1000000000LL + g0int2int_int_llint(ns)
  val took = after - before
  val ok = w && before >= 0LL && after >= 0LL && took >= asked && took < 10000000000LL
  val () = if ~ok then println! ("FAIL clock wait ", s, " s ", ns, " ns took ", took, " ns")
in ok end

fn arg {sn:nat | sn <= 1024} (s: string sn): $P.arg_entry = let
  var b = $B.create()
  val () = $B.bput(b, s)
  val @(arr, len) = $B.to_arr(b)
in @(arr, len) end

(* the decimal number the bytes from i start with, after acc *)
fun number_of {l:agz}{n:pos}{m:nat | m <= n}{i:nat | i <= m} .<m - i>.
  (buf: !$A.arr(byte, l, n), i: int i, m: int m, acc: llint): llint =
  if i >= m then acc
  else let val c = byte2int0($A.get<byte>(buf, i)) in
    if c >= 48 && c <= 57 then
      number_of(buf, i + 1, m, acc * 10LL + g0int2int_int_llint(c - 48))
    else acc
  end

(* the seconds date +%s prints, or ~1 *)
fn date_seconds (): llint = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val argv = $L.list_vt_cons(arg("sh"), $L.list_vt_cons(arg("-c"),
    $L.list_vt_cons(arg("date +%s"), $L.list_vt_nil())))
  val r = $P.spawn_proved(nul | bp, argv, $L.list_vt_nil{$P.arg_entry}(),
    $P.dev_null(), $P.pipe_new(), $P.inherit())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in
  case+ r of
  | ~$R.err(e) => let val () = println! ("FAIL spawn of date ", e) in ~1LL end
  | ~$R.ok(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, o, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(e)
      val+ ~$P.pipe_fd(fo) = o
      val status = (case+ $P.child_wait_outcome(c) of
        | ~$P.child_exited(n) => n
        | ~$P.child_signaled(n) => 1000 + n
        | ~$P.child_wait_failed(n) => 2000 + n
        | ~$P.child_wait_unexpected(n) => 3000 + n): int
      val out: [lo:agz] $A.arr(byte, lo, 64) = $A.alloc<byte>(64)
      val got = (case+ $F.file_read(fo, out, 64) of
        | ~$R.ok(k) => k
        | ~$R.err(_) => 0): [k:nat | k <= 64] int k
      val () = $R.discard<int><$F.io_error>($F.file_close(fo))
      val seconds = (if status = 0 && got > 0 then number_of(out, 0, got, 0LL) else ~1LL): llint
      val () = $A.free<byte>(out)
      val () = if status != 0 then println! ("FAIL date ended ", status)
    in seconds end
end

implement main0 () = let
  val tick = measured(0, 100000000)
  val heartbeat = measured(1, 0)
  val none = measured(0, 0)
  val first = wall_seconds($P.wall_now())
  val date = date_seconds()
  val last = wall_seconds($P.wall_now())
  val ok = tick && heartbeat && none && first > 0LL && first <= date && date <= last
in
  if ok then println! ("clock: all cases pass")
  else let
    val () = println! ("FAIL clock: tick=", tick, " heartbeat=", heartbeat,
      " none=", none, " wall=", first, " date=", date, " wall=", last)
  in exit_void(1) end
end
