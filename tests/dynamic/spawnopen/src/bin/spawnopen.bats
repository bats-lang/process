#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use env as E
#use file as F
#use list as L
#use process as P
#use result as R

(* spawn-open (process#128): spawn_with_opened_path, whose child opens a path
   on a descriptor before the exec. Every case runs in a mode of this binary
   that main spawns, not in main: main runs under valgrind, which makes the
   child of posix_spawn (a clone with CLONE_VM and CLONE_VFORK) without the
   shared memory glibc reports an open's or an exec's failure through, so under
   valgrind posix_spawn answers 0 for a child that failed (a C program of
   posix_spawnp with an open of /nonexistent prints rc=2 alone and rc=0 under
   valgrind). The modes run without it. Mode o spawns /bin/true with descriptor
   0 opened from a FIFO nobody writes; the test polls that program's
   /proc/<pid>/stat until its state is D (it waits, uninterruptibly, for its
   child, which sits in open(2)), then opens the FIFO and sees it exit 0. *)

fn arg {sn:nat | sn <= 1024} (s: string sn): $P.arg_entry = let
  var b = $B.create()
  val () = $B.bput(b, s)
  val @(arr, len) = $B.to_arr(b)
in @(arr, len) end

(* an exit status n as n, a signal n as 1000 + n, a failed wait 2000 + e *)
fn ended (o: $P.child_outcome): int =
  case+ o of
  | ~$P.child_exited(n) => n
  | ~$P.child_signaled(n) => 1000 + n
  | ~$P.child_wait_failed(e) => 2000 + e
  | ~$P.child_wait_unexpected(s) => 3000 + s

fn no_extra (): $L.listv($P.arg_entry) = $L.list_vt_nil()

fn argv1 {sn:nat | sn <= 1024} (s: string sn): $L.listv($P.arg_entry) =
  $L.list_vt_cons(arg(s), $L.list_vt_nil())

fn argv2 {sn:nat | sn <= 1024}{sm:nat | sm <= 1024} (s: string sn, t: string sm)
  : $L.listv($P.arg_entry) =
  $L.list_vt_cons(arg(s), $L.list_vt_cons(arg(t), $L.list_vt_nil()))

(* the exit status of sh -c of script, its streams /dev/null; the script is
   one the process polls, so it may take a while (a poll of up to 30 s) *)
fn status_of (script: $P.arg_entry): int = let
  val (nul | pa) = $P.path_of_string_proved("/bin/sh")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_proved(nul | bp,
    $L.list_vt_cons(arg("sh"), $L.list_vt_cons(arg("-c"), $L.list_vt_cons(script, $L.list_vt_nil()))),
    no_extra(), $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in
  case+ r of
  | ~$R.ok(sp) => let
      val+ ~$P.spawn_pipes_mk(c, i, o, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in ended($P.child_wait_outcome(c)) end
  | ~$R.err(_) => ~3
end

fn sh {sn:nat | sn <= 1024} (script: string sn): int = status_of(arg(script))

(* exe spawned with file opened on descriptor fd *)
fn spawn_open {sn:nat | sn <= 1024}{sm:nat | sm <= 1024}{sin:bool}{sout:bool}{fd:nat | fd <= 2}
  (exe: string sn, file: string sm, fd: int fd, argv: $L.listv($P.arg_entry),
   stdin_cfg: $P.stream_config(sin), stdout_cfg: $P.stream_config(sout))
  : $R.result($P.spawned(sin, sout, false), int) = let
  val (nul | pe) = $P.path_of_string_proved(exe)
  val @(fe, be) = $A.barr_freeze(pe)
  val (onul | po) = $P.path_of_string_proved(file)
  val @(fo, bo) = $A.barr_freeze(po)
  val r = $P.spawn_with_opened_path(nul, onul | be, bo, fd, argv, no_extra(),
    stdin_cfg, stdout_cfg, $P.inherit())
  val () = $A.cborrow_drop(fe, be)
  val () = $A.barr_free($A.barr_thaw(fe))
  val () = $A.cborrow_drop(fo, bo)
  val () = $A.barr_free($A.barr_thaw(fo))
in r end

(* the errno of a failed spawn, 0 for one that made a child (reaped here) *)
fn errno_of (r: $R.result($P.spawned(false, false, false), int)): int =
  case+ r of
  | ~$R.err(e) => e
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
      val _ = ended($P.unreaped_wait(c))
    in 0 end

(* mode 'o': /bin/true with the FIFO on descriptor 0; its exit status, or
   100 + the errno of a spawn that failed *)
fn the_program (): int =
  case+ spawn_open("/bin/true", "./spawnopen.fifo", 0, argv1("true"),
      $P.inherit(), $P.inherit()) of
  | ~$R.err(e) => 100 + e
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in ended($P.unreaped_wait(c)) end

(* this binary in mode, not under valgrind (./dist/debug is the test's own build) *)
fn spawn_self {sn:nat | sn <= 1024} (mode: string sn): $R.result($P.spawned(false, false, false), int) = let
  val (nul | pa) = $P.path_of_string_proved("./dist/debug/spawnopen")
  val @(fp, bp) = $A.barr_freeze(pa)
  val r = $P.spawn_unreaped(nul | bp, argv2("spawnopen", mode), no_extra(),
    $P.dev_null(), $P.dev_null(), $P.dev_null())
  val () = $A.cborrow_drop(fp, bp)
  val () = $A.barr_free($A.barr_thaw(fp))
in r end

(* the exit status of this binary in mode, or 3000 + the errno of a spawn that failed *)
fn self_status {sn:nat | sn <= 1024} (mode: string sn): int =
  case+ spawn_self(mode) of
  | ~$R.err(e) => 3000 + e
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in ended($P.unreaped_wait(c)) end

(* this binary in mode o, its pid polled for state D, then the FIFO opened
   for writing: @(D seen, FIFO opened, exit of the program) *)
fn fifo_case (): @(int, int, int) = let
  val r = spawn_self("o")
in
  case+ r of
  | ~$R.err(_) => @(~3, ~3, ~3)
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      var b = $B.create()
      val () = $B.bput(b, "i=0; while [ $i -lt 3000 ]; do s=$(cut -d' ' -f3 /proc/")
      val () = $B.put_int(b, $P.unreaped_pid(c))
      val () = $B.bput(b, "/stat); case $s in D) exit 0;; esac; i=$((i+1)); sleep 0.01; done; exit 1")
      val @(arr, len) = $B.to_arr(b)
      val seen = status_of(@(arr, len))
      (* the open of a FIFO for writing waits for the child's open to read it *)
      val opened = sh(": > spawnopen.fifo")
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in @(seen, opened, ended($P.unreaped_wait(c))) end
end

(* cat with the file on descriptor 0, over a stdin of /dev/null, its stdout
   piped: @(bytes read, first byte, second byte, exit of cat) *)
fn file_case (): @(int, int, int, int) =
  case+ spawn_open("/bin/cat", "./spawnopen.txt", 0, argv1("cat"),
      $P.dev_null(), $P.pipe_new()) of
  | ~$R.err(_) => @(~3, ~3, ~3, ~3)
  | ~$R.ok(sp) => let
      val+ ~$P.spawned_mk(c, i, o, e) = sp
      val buf = $A.alloc<byte>(2)
      val+ @$P.pipe_fd(f) = o
      val n = (case+ $F.file_read(f, buf, 2) of
        | ~$R.ok(k) => k
        | ~$R.err(_) => ~1): int
      prval () = fold@(o)
      val b0 = byte2int0($A.get<byte>(buf, 0))
      val b1 = byte2int0($A.get<byte>(buf, 1))
      val () = $A.free<byte>(buf)
      val () = $P.pipe_end_close(i)
      val () = $P.pipe_end_close(o)
      val () = $P.pipe_end_close(e)
    in @(n, b0, b1, ended($P.unreaped_wait(c))) end

fun first_nul {l:agz}{n:pos}{i:nat | i <= n} .<n - i>.
  (buf: !$A.arr(byte, l, n), i: int i, n: int n): [k:nat | k <= n] int k =
  if i >= n then n
  else if byte2int0($A.get<byte>(buf, i)) = 0 then i
  else first_nul(buf, i + 1, n)

(* mode m: the missing file to open; exit with the errno of the spawn (0 if it made a child) *)
fn missing_file (): int =
  errno_of(spawn_open("/bin/true", "./spawnopen.nothing", 0, argv1("true"),
    $P.inherit(), $P.inherit()))

(* mode x: an exec that fails is its own errno (EACCES for a directory): the
   path to open opens *)
fn exec_directory (): int =
  errno_of(spawn_open("/", "/dev/null", 0, argv1("x"), $P.inherit(), $P.inherit()))

(* mode c: cat's answer, 0 when it read the two bytes of the file and exited 0 *)
fn cat_file (): int = let
  val @(n, b0, b1, cat) = file_case()
in
  if n = 2 && b0 = char2int0('h') && b1 = char2int0('i') && cat = 0 then 0 else 1
end

fn run_all (): void = let
  val made = sh("rm -f spawnopen.fifo; mkfifo spawnopen.fifo")
  val () = println! ("FIFO made: ", made)
  val @(seen, opened, exited) = fifo_case()
  val () = println! ("spawner in state D while its child opens a FIFO nobody writes: ", seen)
  val () = println! ("FIFO opened for writing: ", opened)
  val () = println! ("child exit after the FIFO is opened: ", exited)
  val _ = sh("rm -f spawnopen.fifo")
  val missing = self_status("m")
  val () = println! ("missing file to open: errno ", missing)
  val file_made = sh("printf hi > spawnopen.txt")
  val () = println! ("file made: ", file_made)
  val cat = self_status("c")
  val () = println! ("file opened on stdin over /dev/null, cat read it: ", cat)
  val _ = sh("rm -f spawnopen.txt")
  val denied = self_status("x")
  val () = println! ("exec of a directory: errno ", denied)
  val ok = made = 0 && seen = 0 && opened = 0 && exited = 0 && missing = 2
    && file_made = 0 && cat = 0 && denied = 13
in
  if ok then println! ("spawnopen: all cases pass")
  else exit_void(1)
end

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
      if mode = char2int0('o') then exit_void(the_program())
      else if mode = char2int0('m') then exit_void(missing_file())
      else if mode = char2int0('x') then exit_void(exec_directory())
      else if mode = char2int0('c') then exit_void(cat_file())
      else run_all()
    end
end
