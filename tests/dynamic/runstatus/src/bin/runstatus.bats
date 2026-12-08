#include "share/atspre_staload.hats"
#use array as A
#use builder as B
#use list as L
#use process as P
#use result as R

(* run_status (process#137, keyword: run-status) under valgrind: an exit of
   any status is printed with its status, its stdout and its stderr, and the
   run that did not exit as its message, whole (expected holds them), with
   nothing leaked *)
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

fn show (answer: $R.result($P.run_exit, $P.run_failure)): void =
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
  | ~$R.err(failure) => print_chunks($B.sized_rope_chunks($P.run_failure_message(failure)))

fn shell {sn:nat | sn <= 1024} (script: string sn): void =
  show($P.run_status("sh", $L.list_vt_cons(arg("-c"), $L.list_vt_cons(arg(script), $L.list_vt_nil()))))

implement main0 () = let
  val () = shell("printf out; printf err >&2")
  val () = shell("printf one; printf oops >&2; exit 1")
  val () = shell("printf last; printf bad >&2; exit 255")
  val () = shell("exit 126")
  val () = show($P.run_status("process-run-or-fail-nowhere", $L.list_vt_cons(arg("a"), $L.list_vt_nil())))
  val () = shell("echo partial; echo going >&2; kill -9 $$")
in end
