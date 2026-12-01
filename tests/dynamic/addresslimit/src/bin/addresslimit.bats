#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use env as E
#use list as L
#use process as P
#use result as R

(* address-limit: the parent spawns this binary (not under valgrind) with
   and without a 64 MiB RLIMIT_AS; the child asks for 64 MiB more; detail in
   CLAUDE.md. *)

#define LIMIT 67108864

fn arg {sn:nat | sn <= 1024} (s: string sn): $P.arg_entry = let
  var b = $B.create()
  val () = $B.bput(b, s)
  val @(arr, len) = $B.to_arr(b)
in @(arr, len) end

fn argv_of {sn:nat | sn <= 1024} (mode: string sn): $L.listv($P.arg_entry) =
  $L.list_vt_cons(arg("addresslimit"), $L.list_vt_cons(arg(mode), $L.list_vt_nil()))

fn no_extra (): $L.listv($P.arg_entry) = $L.list_vt_nil()

fn outcome_of (o: $P.child_outcome): int =
  case+ o of
  | ~$P.child_exited(n) => n
  | ~$P.child_signaled(s) => 1000 + s
  | ~$P.child_wait_failed(_) => ~1
  | ~$P.child_wait_unexpected(_) => ~2

(* The child's exit status, or 2000 + the errno of a spawn that failed *)
fn waited (r: $R.result($P.spawn_pipes(false, false, false), int)): int =
  case+ r of
  | ~$R.err(e) => 2000 + e
  | ~$R.ok(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, o, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in outcome_of($P.child_wait_outcome(c)) end

(* This binary in mode, under an address space of limit bytes, or with no
   limit (the spawn without one) when limit is 0 *)
fn run {sn:nat | sn <= 1024}{b:nat} (mode: string sn, limit: int b): int = let
  val (nul | pa) = $P.path_of_string_proved("./dist/debug/addresslimit")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = (if limit > 0 then
      $P.spawn_inherit_env_with_address_limit(nul | bp, argv_of(mode), no_extra(),
        limit,
        $P.inherit(), $P.inherit(), $P.inherit())
    else
      $P.spawn_inherit_env_with_proved(nul | bp, argv_of(mode), no_extra(),
        $P.inherit(), $P.inherit(), $P.inherit())): $R.result($P.spawn_pipes(false, false, false), int)
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in waited(r) end

(* The child of mode 'a': 16777216 ints (64 MiB, more than the limit leaves
   free): exit 2 when calloc gave them, 3 when it answered NULL (arena_none) *)
fn allocate (): int =
  case+ $A.arena_create_class<int>($A.Arena16MiB() | 16777216) of
  | ~$A.arena_some(ar) => let
      val () = $A.arena_destroy<int>(ar)
    in 2 end
  | ~$A.arena_none() => 3

fun first_nul {l:agz}{n:pos}{i:nat | i <= n} .<n - i>.
  (buf: !$A.arr(byte, l, n), i: int i, n: int n): [k:nat | k <= n] int k =
  if i >= n then n
  else if byte2int0($A.get<byte>(buf, i)) = 0 then i
  else first_nul(buf, i + 1, n)

implement main0 () = let
  val buf: [lb:agz] $A.arr(byte, lb, 4096) = $A.alloc<byte>(4096)
  val got = $E.args_read(buf, 4096)
in
  case+ got of
  | ~$R.none() => let
      val () = $A.free<byte>(buf)
    in exit_void(1) end
  | ~$R.some(n) => let
      val nul = first_nul(buf, 0, 4096)
      val mode = (if nul + 1 < n then byte2int0($A.get<byte>(buf, nul + 1)) else 0): int
      val () = $A.free<byte>(buf)
    in
      if mode = char2int0('a') then exit_void(allocate())
      (* under the 64 MiB limit, a grandchild asking for 128 MiB: the hard
         limit cannot be raised, so the spawn fails with EPERM (2001) *)
      else if mode = char2int0('r') then exit_void(run("a", 2 * LIMIT) - 2000)
      else let
          val () = println! ("no limit, allocate: exit ", run("a", 0))
          val () = println! ("64 MiB limit, allocate: exit ", run("a", LIMIT))
          val () = println! ("64 MiB limit, raise to 128 MiB: errno ", run("r", LIMIT))
        in println! ("addresslimit: all cases pass") end
    end
end
