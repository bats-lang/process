#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use list as L
#use process as P
#use result as R

(* the directory as bytes (process#138, keyword: run-directory-bytes) under
   valgrind: run_or_fail_in_directory_proved, its keeping form and
   run_status_in_directory_proved with a directory built from bytes at run
   time, each end printed whole (expected holds them), with nothing leaked *)
fn arg {sn:nat | sn <= 1024} (s: string sn): $P.arg_entry = let
  var b = $B.create()
  val () = $B.bput(b, s)
  val @(arr, len) = $B.into_arr(b)
in @(arr, len) end

fun print_chunks {k:nat} .<k>. (chunks: $B.rope_sized_list(k)): void =
  case+ chunks of
  | ~$B.rope_sized_nil() => ()
  | ~$B.rope_sized_cons(chunk, used, rest) => let
      fun each {l:agz}{c:pos}{u:nat | u <= c}{i:nat | i <= u} .<u - i>.
        (a: !$A.arr(byte, l, c), u: int u, i: int i): void =
        if i >= u then ()
        else let
          val () = print_char(int2char0(byte2int0($A.get<byte>(a, i))))
        in each(a, u, i + 1) end
      val () = each(chunk, used, 0)
      val () = $A.free<byte>(chunk)
    in print_chunks(rest) end

(* the bytes of s, a zero, junk the C does not read, and a zero: the NUL of
   the first zero is proved in the cells of a builder's array of BUILDER_CAP bytes *)
fn directory_of {sn:nat | sn <= 1024}{sj:nat | sj <= 1024} (s: string sn, junk: string sj)
  : [l:agz][cs:$A.cells][k:nat | k < 524288] ($P.NUL_AT(cs, 524288, k) | $A.barr(l, 524288, cs)) = let
  var b = $B.create()
  val () = $B.bput(b, s)
  val () = $B.put_char(b, 0)
  val () = $B.bput(b, junk)
  val () = $B.put_char(b, 0)
  val @(arr, len) = $B.to_arr(b)
  val (cells | a) = $A.barr_of_arr(arr)
  val (set | a) = $A.barr_set(a, len - 1, 0)
  prval len_ok = $A.setc_len(set, cells)
  prval nul_ok = $A.setc_nth_same(set)
  prval nul = $P.NUL_mk(len_ok, nul_ok)
in (nul | a) end

fn show_run (answer: $R.result($B.sized_rope, $P.run_directory_failure)): void =
  case+ answer of
  | ~$R.ok(output) => let
      val () = print_string("ok: ")
    in print_chunks($B.sized_rope_chunks(output)) end
  | ~$R.err(failure) => print_chunks($B.sized_rope_chunks($P.run_directory_failure_message(failure)))

fn show_keeping (answer: $R.result($B.sized_rope, $P.run_directory_failure_with_output)): void =
  case+ answer of
  | ~$R.ok(output) => let
      val () = print_string("ok: ")
    in print_chunks($B.sized_rope_chunks(output)) end
  | ~$R.err(failure) =>
    print_chunks($B.sized_rope_chunks($P.run_directory_failure_with_output_message(failure)))

fn show_status (answer: $R.result($P.run_exit, $P.run_directory_failure)): void =
  case+ answer of
  | ~$R.ok(exited) => let
      val+ ~$P.run_exit_mk(status, output, errors) = exited
      val () = print_string("exit ")
      val () = print_int(status)
      val () = print_string(" stdout [")
      val () = print_chunks($B.sized_rope_chunks(output))
      val () = print_string("] stderr [")
      val () = print_chunks($B.sized_rope_chunks(errors))
      val () = print_string("]\n")
    in end
  | ~$R.err(failure) => print_chunks($B.sized_rope_chunks($P.run_directory_failure_message(failure)))

fn shell {sn:nat | sn <= 1024} (script: string sn): $L.list_vt($P.arg_entry, 2) =
  $L.list_vt_cons(arg("-c"), $L.list_vt_cons(arg(script), $L.list_vt_nil()))

fn run_in {sd:nat | sd <= 1024}{sj:nat | sj <= 1024}{sn:nat | sn <= 1024}
  (directory: string sd, junk: string sj, script: string sn): void = let
  val (nul | a) = directory_of(directory, junk)
  val @(fz, cb) = $A.barr_freeze(a)
  val () = show_run($P.run_or_fail_in_directory_proved(nul | "sh", cb, 524288, shell(script)))
  val () = show_keeping($P.run_or_fail_in_directory_keeping_output_proved(nul | "sh", cb, 524288, shell(script)))
  val () = show_status($P.run_status_in_directory_proved(nul | "sh", cb, 524288, shell(script)))
  val () = $A.cborrow_drop(fz, cb)
  val () = $A.barr_free($A.barr_thaw(fz))
in end

implement main0 () = let
  val () = run_in("/", "", "pwd -P; printf oops >&2")
  val () = run_in("/", "junk", "pwd -P; exit 125")
  val () = run_in("/", "", "echo out; printf oops >&2; exit 126")
  val () = run_in("/", "", "exit 127")
  val () = run_in("/", "", "echo partial; kill -9 $$")
  val () = run_in("process-run-or-fail-no-directory", "", "echo ran")
  val () = run_in("/etc/passwd", "", "echo ran")
in end
