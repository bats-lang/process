#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use list as L
#use process as P
#use result as R

(* run_or_fail_keeping_output and run_or_fail_in_directory_keeping_output
   (process#133, keyword: run-or-fail-keeping-output) under valgrind: the
   stdout of a success and the message of each failure a real run gives, with
   the stdout it wrote, printed whole (expected holds them), with nothing leaked *)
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

fn show (answer: $R.result($B.sized_rope, $P.run_failure_with_output)): void =
  case+ answer of
  | ~$R.ok(output) => let
      val () = print_string("ok: ")
    in print_chunks($B.sized_rope_chunks(output)) end
  | ~$R.err(failure) => print_chunks($B.sized_rope_chunks($P.run_failure_with_output_message(failure)))

fn show_in_directory (answer: $R.result($B.sized_rope, $P.run_directory_failure_with_output)): void =
  case+ answer of
  | ~$R.ok(output) => let
      val () = print_string("ok: ")
    in print_chunks($B.sized_rope_chunks(output)) end
  | ~$R.err(failure) =>
    print_chunks($B.sized_rope_chunks($P.run_directory_failure_with_output_message(failure)))

fn shell {sn:nat | sn <= 1024} (script: string sn): void =
  show($P.run_or_fail_keeping_output("sh", $L.list_vt_cons(arg("-c"), $L.list_vt_cons(arg(script), $L.list_vt_nil()))))

fn shell_in_directory {sn:nat | sn <= 1024} (script: string sn): void =
  show_in_directory($P.run_or_fail_in_directory_keeping_output("sh", "/",
    $L.list_vt_cons(arg("-c"), $L.list_vt_cons(arg(script), $L.list_vt_nil()))))

implement main0 () = let
  val () = shell("echo one; echo noise >&2")
  val () = show($P.run_or_fail_keeping_output("process-run-or-fail-nowhere", $L.list_vt_cons(arg("a"), $L.list_vt_nil())))
  val () = shell("echo out; printf oops >&2; exit 3")
  val () = shell("printf usage; exit 2")
  val () = shell("echo partial; echo going >&2; kill -9 $$")
  val () = show_in_directory($P.run_or_fail_in_directory_keeping_output("sh", "process-run-or-fail-no-directory",
    $L.list_vt_cons(arg("-c"), $L.list_vt_cons(arg("echo ran"), $L.list_vt_nil()))))
  val () = shell_in_directory("pwd -P; printf oops >&2; exit 4")
  val () = shell_in_directory("echo partial; kill -9 $$")
in end
