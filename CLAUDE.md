# process

## An argument is an array of the size it needs (#59)

`arg_entry` is `[l:agz][cap:pos][n:nat | n <= cap; cap <= ARG_ENTRY_MAX]
@(arr(byte, l, cap), int n)`: an entry owns an array of its own capacity
and says how many of its bytes are the content, so the type states the
length and the bound (`ARG_ENTRY_MAX` is 524288). A builder's `into_arr` is
an entry as it is (a short argument takes 64 bytes, not 524288), and so is
a builder's `to_arr` (an array of `BUILDER_CAP` bytes), so a caller that
builds entries that way is unchanged; a caller that made an entry from an
array and a length it had no proof about must now have one.

What a spawn accepts is unchanged and now in the types: the entries of a
list and the NUL after each take at most `ARG_TOTAL_MAX` (524287) bytes,
else the result is E2BIG. `_build_from_list` joins them into a builder of
that type (`_fitted`), reads each byte at an index proved below the
entry's length and capacity, and the array spawn hands the C is that
builder's own (`into_arr`), as big as the entries are.

## Spawn keeps its old signatures; the proved ones are beside them (#61, #64)

`spawn`, `spawn_inherit_env` and `spawn_inherit_env_with` take
`path: !borrow(byte, lp, 524288)`, as they always did. They are the
**unproved forms, kept for compatibility**: their C reads the path as a
string, and nothing in the types says where its NUL is, so only an array of
524288 bytes is safe to pass. A dependent moves to the proved forms in a PR
of its own; these three are removed by a ticket of their own, once every
dependent has moved, and not before. (PR #62 replaced them in place; that
failed `verify` in the package repository for pwa, whose published source
calls the old ones, so #64 restored them.)

The proved forms, `spawn_proved`, `spawn_inherit_env_proved` and
`spawn_inherit_env_with_proved`, state the NUL in the type. `path_of_string_proved`
makes the path: the bytes of a string and a zero after them, in the builder's
own array (at least the string's length plus one, not a fixed 524288 bytes),
with the proof `NUL_AT(cs, n, k)`: byte `k` of the `n` bytes whose cells are
`cs` is zero. The proof is made from the array package's own cell proofs
(`CLEN`, `NTH` after `barr_set`), so nothing here is a runtime check. The
proved spawns take the proof and a `cborrow(lp, np, cs)` of the same cells
(`barr_freeze`), and the type of the path is the only thing the C call
relies on. `NUL_AT` is a dataprop, not linear, so one proof serves each
spawn of the path. Rejected by `tests/static/reject/`: a cell that is not
zero (`nul-not-zero`), a NUL of another array (`nul-other-array`), a byte
past the array (`index-past-end`). `nul-other-array` sets the NUL in one
`barr_alloc(n)` array and borrows a second `barr_alloc(n)` array of the same
`n`, so the arrays differ only in their cells (they used to differ in size
too, which alone would reject it) and the one failing constraint is that the
cells are the same; its control is `accept/nul-same-array`, the same program
borrowing the NUL's own array. Every reject has an `expect` (the function, the
line and patsopt's error word for word, `tests/static/expect.py`, as sha256's,
array's and arith's, process#63): a reject that fails for another constraint
(the `n <= 1048576` bound of `barr_alloc`) fails the run. `tests/dynamic/nulpath`
spawns with a 1-byte path (`"x"`, spawn's ENOENT, 1002: a NUL at the wrong
byte gives EACCES, 1013) and a path with an early NUL (`"/bin/sh"`, a zero,
`"junk"`: the C reads `/bin/sh` and the child exits 4), under valgrind. The
path at the old 524288 bound is a third case there, made on the array path the
proved spawns take (`barr_alloc`, a NUL at byte 524287, every other byte set with
the NUL's `NTH` kept by `setc_nth_other`; no string is needed): the kernel
refuses it as too long (ENAMETOOLONG, 36 on Linux and 63 on macOS and the BSDs, so the test holds no number: it takes the platform's own from a second path too long everywhere, one 4999-byte component, and the bound path must give that same status; #72); a NUL moved to byte 0 gives 1013. `tests/dynamic/oldspawn` calls each of the
three unproved forms, so an edit cannot drop them without a failing test.

The name: a stricter variant is added beside the plain one with a word that
says what it adds. arith's `and_proved` returns the number with the proof of
what it is; array adds `barr_alloc` and `cborrow_get` beside `alloc` and
`borrow_get`, never in place of them. `_proved` is arith's word, for a
function whose call carries a proof.

## The wait has outcome forms beside the old ones (#52, wait/signal)

`child_wait` and `child_try_wait` keep their types: a child ended by a
signal and a failed `waitpid` are both `err(-1)` (and `none`), which is why
bats `with-env` (bats#282) exits 1 where a shell exits 128 + n. They are
**deprecated, kept for compatibility**; process#81 removes them once every
dependent has moved.

`child_wait_outcome` and `child_try_wait_outcome` are beside them. Their
answers are linear datatypes with a constructor for each outcome, decoded
once in C from the platform's own macros (`WIFEXITED`/`WEXITSTATUS`,
`WIFSIGNALED`/`WTERMSIG`): `child_exited(status)`, `child_signaled(signal)`,
`child_wait_failed(errno)` and `child_wait_unexpected(raw status)` (neither
an exit nor a signal), plus `child_running()` / `child_ended(outcome)` for the
poll. `waitpid` is retried on EINTR, so an interrupted wait is not a failed
one. No runtime check: the match is `case+`, so a caller handles each
constructor (`tests/static/reject/outcome-not-matched`, `outcome-dropped`;
`accept/outcome-all`). `tests/dynamic/waitoutcome` runs real children (exit
0, 7, 255; SIGKILL, SIGTERM, SIGSEGV; a pid that is no child, ECHILD; a child
still running, then ended by exit and by signal) and `tests/dynamic/oldwait`
calls each old form, so an edit cannot drop them. The C writes the number through a pointer to a local, so no state is shared between waits.

## exec-replace: exec replaces the process; it returns only an errno (#90)

`exec_inherit_env_with(nul | path, argv, extra)` replaces the calling process by `execve` (the PATH search of
spawn, a name without '/' is looked up on PATH), with the parent's environment plus the NAME=VALUE entries of
`extra` (each added or replacing), and returns only when it failed: `[e:pos] int e`, the errno, so a
success that came back cannot be typed (`tests/static/reject/exec-result-not-positive`). It is new, so
nothing beside it is deprecated; it takes the proved path (`NUL_AT`) as `spawn_proved` does, and the NUL of
another array is rejected (`nul-other-array-exec`, control `accept/nul-same-array-exec`). Standard streams
and every other descriptor stay as they are; bytes this process buffered and has not written are lost (as
Rust's `CommandExt::exec` and Go's `syscall.Exec`). An argv or extra list over `ARG_TOTAL_MAX` gives E2BIG
before anything is changed. Trusted, as for spawn: the C (`_proc_exec`, sharing `_merged_environ` with
`spawn_inherit_env_with`). Tested, not proved: `tests/dynamic/exec` runs the binary as its own child and checks
that the program has the pid spawned (replaced, not forked), the environment (kept, replaced, added), stdin and
stdout inherited, and ENOENT (2), EACCES (13) and E2BIG (7) returned with the process still alive; every
case runs under valgrind (the success cases too: the C reads argv, extra and the merged environment right before execve), which finds no error or leak. bats `with-env` (bats-lang/bats#539)
moves to it once it is published.

## signal-send: a signal to a child or a pid, each answer its own constructor (#116)

`child_signal(c, s)` and `pid_signal(pid, s)` send the signal `s` with kill(2) and answer a
`signal_outcome`, a linear datatype matched with `case+`: `signal_sent()`, `signal_no_process()`
(ESRCH), `signal_not_permitted()` (EPERM) and `signal_unexpected(errno)` (anything else: kill documents
only EINVAL besides those two, and the types rule it out). New names; nothing is deprecated.

* **The signal is a name, not a number** (`signal_name`: `signal_hangup`, `signal_interrupt`,
  `signal_quit`, `signal_kill`, `signal_terminate`, `signal_user1`, `signal_user2`, `signal_stop`,
  `signal_continue`): the numbers differ by platform (SIGUSR1 is 10 on Linux, 30 on macOS and the
  BSDs), so the C maps a name's index (`[w:nat | w < 9]`, from the `case+`) to the platform's own macro
  through a table of nine; no number is written in bats and no index can fall outside the table.
* **pid > 0 in the type** (`{p:pos}`): kill(0, ...) signals this process group, kill(-n, ...) group n
  and kill(-1, ...) every process this one may signal, so none of them can be named.
* **Trusted, where it lives** (the C block): `_proc_signal` calls kill once and decodes its answer.
  `child_signal` takes an `unreaped_child` (next section): the pid is positive in the handle's type,
  and the handle a spawn made is consumed by the wait that reaps the child. The published `child`
  cannot be signalled (`reject/signal-published-child`).
* **Tested** (`tests/dynamic/signalsend`, valgrind): for each trappable name a `/bin/sh` child traps
  that one signal with its own exit code, writes two bytes, and is signalled once they are read, so a
  name mapped to another signal fails (shown by a mutant that swapped SIGUSR1 and SIGUSR2); SIGKILL
  ends a child with signal 9; `signal_stop` leaves the child in state T (read with `ps`) and
  `signal_continue` runs its CONT trap; a pid no process has (2000000000) is `signal_no_process` by
  `pid_signal`; pid 1 with SIGCONT is
  `signal_not_permitted` for a user other than root and `signal_sent` for root (SIGCONT does nothing to a running process), the uid read with `id -u`.
  `signal_unexpected` has no real call that makes it. `tests/static`: `accept/signal-all`,
  `reject/signal-outcome-not-matched` (EPERM left out of a match), `reject/signal-pid-not-positive`
  (pid 0).

## unreaped-child: a child that can be signalled is one no wait has reaped (#121)

`child_mk` is a public constructor of `child` and `child_try_wait_outcome` reaps an ended child but
keeps its handle, so a `child` proves neither that its pid is positive (a forged `child_mk(~1)` would
make kill(-1, ...) signal every process) nor that the pid is still the child's (after the reap the
kernel may give it to another process). Making `child` abstract or putting `pid > 0` in it, as the
issue suggests, changes a published type, so `child`, `child_mk` and every function on them keep
their published types (the overlap rule) and the new form is beside them. `child_signal` (#116) was
not yet published, so it takes the new form:

* `unreaped_child` is `{p:pos} unreaped_child_mk of (int p)`, a linear datavtype: the pid is positive
  in the constructor's type, so a handle of pid 0 or of a negative pid cannot be built
  (`reject/unreaped-pid-not-positive`). Nothing is fabricated or trusted for it: the spawn's C answer
  (`_proc_spawn`, a pid or minus an errno) is typed `[r:int] int r`, and the branch `if pid > 0`
  that decodes it (`pid >= 0` before) is what gives the success case `pid > 0`. The C never returns 0;
  if it did, the answer would be the error 0, not a child.
* Made by the spawns that answer `spawned` (`spawned_mk` of an `unreaped_child` and the three pipe
  ends): `spawn_unreaped`, `spawn_inherit_env_unreaped` and `spawn_inherit_env_with_unreaped`, the
  proved spawns (`NUL_AT`) with the child as an `unreaped_child`. The published proved spawns are now
  these three with the pid given as `child_mk(pid)` (`_spawned_as_pipes`), so there is one spawn
  path. The unproved spawns (`spawn`, ...) have no unreaped form: they are deprecated (#64).
* Not reaped, by linearity: `unreaped_wait` consumes the handle, and `unreaped_try_wait` consumes it
  and gives it back only as `unreaped_running(handle)` while the child runs; `unreaped_ended(outcome)`
  carries no handle. `child_signal` takes `!unreaped_child`, so the handle a spawn made cannot be
  signalled once a wait has reaped its child: it no longer exists (`reject/unreaped-signal-after-wait`,
  `reject/unreaped-signal-after-ended`). `unreaped_pid` gives the pid as `[p:pos] int p`.
* **Research.** Rust's `Child::kill` keeps the status a wait has reaped and returns `Ok(())` without
  calling kill once the child is reaped (std's `process_unix.rs`: `if self.status.is_some() { return
  Ok(()) }`), and `Child::id` stays callable, so a pid taken before the wait can still be given to
  `libc::kill`. Go's `os.Process.Signal` answers `os.ErrProcessDone` once `Wait` has reaped the
  process (a done flag checked at run time), and on Linux since Go 1.23 it signals through a pidfd,
  which cannot name another process. Both are run-time states; here the state is the handle's type:
  the reap consumes the handle, so the signal cannot be written. A pidfd (Linux 5.3 and later only) is
  not used: the package is portable to macOS and the BSDs.
* **Not done here**: an unreaped form of #119's `spawn_in_directory_proved` (it is in its own pull
  request) and moving the dependents (bats `with-env`) to the unreaped forms, each in a pull request
  of its own. Nothing is deprecated by this change, so no removal ticket is filed.
* **Tested**: `tests/dynamic/unreaped` (valgrind): a child blocked in a read is `unreaped_running`,
  its pid positive, signalled (USR1, its trap's exit 8 is its status) and waited for; a child seen a
  zombie (`ps`, state Z) is `unreaped_ended` with its exit 5; both inherit-env forms (HOME, an extra
  variable); ENOENT and E2BIG answer the errno and make no child; and the published `spawn_proved`
  still gives a positive pid and the child's exit. A fault injected in `unreaped_try_wait` (a running
  child answered as ended) fails it (the pull request shows the run). `tests/dynamic/signalsend` runs
  on the unreaped spawn. `accept/unreaped-all` is the control of the rejects.

## spawn-directory: a spawn in a working directory (#118)

`spawn_in_directory_proved(nul, directory_nul | path, directory, argv, extra, stdin, stdout, stderr)` is
`spawn_inherit_env_with_proved` (the parent's environment plus `extra`) with the child started in `directory`.
The directory is a path of its own with its NUL proved as the executable's is: a second `NUL_AT(ds, nd, kd)` and a
`cborrow(ld, nd, ds)` of the same cells (made by `path_of_string_proved`, like the path), so the C reads it as a
string only where the type says it ends. The child calls `chdir` after its streams are set and before the exec,
so a relative directory is taken from the parent's working directory, and a relative executable path or PATH
entry is then taken from the new directory (as Rust's `Command::current_dir` and `posix_spawn_file_actions_addchdir`
do). The parent's own directory never changes.

The answer is `spawn_outcome`, a linear datatype with a constructor for each outcome: `spawn_started(pipes)`,
`spawn_failed(errno)` (a pipe, a fork, an exec that could not run, or E2BIG, as the result's `err` of the other
forms) and `spawn_directory_failed(errno)` (the child could not enter the directory: ENOENT for a missing one,
ENOTDIR for a file; nothing ran). The child reports which step failed beside the errno on the close-on-exec pipe
the exec's errno already took, so a missing directory and a missing command, both ENOENT, are two constructors,
never folded into one. Nothing is deprecated: the other six spawns keep their types and their `result`; their C
call is the same function given no directory (a null pointer), so `spawn_directory_failed` cannot come for them.
Trusted, as for spawn: the C (`_proc_spawn`, one more argument and the step in its report).

Tested: `tests/dynamic/spawndir` (valgrind) runs `pwd -P` in `/` and `ls` in a relative `src/bin` with the
child's stdout the test's own (`expected` holds what they print), a missing directory (`spawn_directory_failed`,
2), a file as the directory (20), a command found nowhere in a directory that exists (`spawn_failed`, 2), and
`ls src/bin` in `.` afterwards (the parent's directory is unchanged); `tests/dynamic/oldspawn` and `nulpath` call
the forms that stay. Rejected (`tests/static/reject/`, each with its exact `expect`): the directory's NUL of
another array of the same size (`directory-nul-other-array`), the path's NUL given for the directory
(`directory-nul-of-path`), and a match of the outcome without `spawn_directory_failed`
(`spawn-outcome-directory-not-matched`); the control is `accept/directory-nul-same-array`.

## address-limit: a spawn with the child's address space limited (#92)

`spawn_inherit_env_with_address_limit(nul | path, argv, extra, address_limit_bytes, ...)` is
`spawn_inherit_env_with_proved` with the child's `RLIMIT_AS` set to `address_limit_bytes`, soft and hard
(as `ulimit -v` sets both), by `setrlimit` in the child between fork and exec, so a test runs a binary in a
tight address space without `sh -c 'ulimit -v ...'` (array's `run.sh`, bats' dynamic runner). The limit is
`{bytes:pos} int bytes`, in bytes (at most 2^31 - 1, an `int`); a limit of 0 does not type-check
(`tests/static/reject/address-limit-zero`), and the NUL of another array is rejected as for the other proved
spawns (`nul-other-array-address-limit`, control `accept/nul-same-array-address-limit`). A limit the system
refuses (one above the hard limit this process has: EPERM) fails the spawn with its errno, written back
through the same close-on-exec pipe as an exec that could not run, and the child exits without running
anything. It is new and additive: no spawn changed its type. The C is one function added to the existing
block (`_set_address_limit`) and a parameter of the spawn's C (`_proc_spawn`, where `-1` is no
limit; the child sets it before the `chdir` and the exec, and a failure is reported on the pipe as theirs
are, as a failed spawn, never `spawn_directory_failed`); every other spawn passes `-1`, so a spawn with no
limit runs the same code as before. Enforcement is the kernel's: Linux
and the BSDs enforce `RLIMIT_AS`; macOS accepts the call and does not enforce it.

Tested, not proved: `tests/dynamic/addresslimit` (the parent under valgrind) spawns itself, not under
valgrind, in a mode that asks for 16777216 ints (64 MiB, array's `arena_create_class` of `Arena16MiB`):
with no limit (`spawn_inherit_env_with_proved`) it gets them (exit 2); under the 64 MiB limit calloc answers
NULL, `arena_none` (exit 3); and a child under the 64 MiB limit that spawns a grandchild with 128 MiB fails
with EPERM (1), since the hard limit cannot be raised. A build whose C skips `setrlimit` gives exit 2 under
the limit, which `expected` refuses (shown in the pull request).

## The proofs are mutation-checked under the infinite-precision solver (bats-lang/quire#594)

The 32-bit solver can make a proof's context contradictory, so a lemma then proves nothing; CI runs
the GMP build (the bats setup action runs `bats ats2 install`), so a check of the proofs is made
with that build as `--ats-home`. quire's `tests/static/mutation_check.py` (from a clone of
bats-lang/quire) takes the statement of each `prfun`, `prfn` and `primplement` of a module, makes it
false, and the compiler must reject it:

```
python3 -B -I quire/tests/static/mutation_check.py --root . --run WORK --ats-home GMP_HOME/.bats/ats2 \
  --inplace src/lib.bats
```

`src/lib.bats` has no lemma of its own: its one proof is the dataprop `NUL_AT`, whose constructor
`NUL_mk` joins the array package's lemmas (`CLEN`, `NTH`), so the checker finds nothing to mutate
("no lemma to mutate"). What guards `NUL_AT` instead is a reject fixture for each way to break it,
in `tests/static/reject/`, each with an exact `expect` (`tests/static/expect.py`): the zero (`nul-not-zero`),
the cells of the length against the cells of the zero (`nul-cells-mixed`), the guard `k < n`
(`nul-index-equals-length`), a byte past the array (`index-past-end`), and, for each of the three
proved spawns, a NUL of another array than the path's (`nul-other-array`, `nul-other-array-spawn`,
`nul-other-array-env-with`), each with its control in `tests/static/accept/`. The fixtures
are the mutants of `NUL_AT` and of the spawns' types: weaken the dataprop (free the value, free
the cells, drop the guard) or a spawn's link of the proof to the path, and the fixture for that
link is accepted or fails its `expect`, which fails the run.

A new `prfun`, `prfn` or `primplement` is run through the checker (an accepted mutant that is
equivalent is explained in a `--known` file, `tests/static/mutation_known.txt`, as gestures' is),
and a proof that is a constructor's guard or a signature's link gets a reject fixture that fails for
that one line. `tests/static/run.sh` runs the scripts with `python3 -B -I`, so no `__pycache__` is
written into the tree that `bats upload` (its last step) needs clean.

## clock: a monotonic clock, a wall clock and a clock wait (#120)

For quire#1194 (a 100 ms tick, a 1 s heartbeat, a check that the wall clock jumped): `monotonic_now()`,
`wall_now()` and `clock_wait(seconds, nanoseconds)`, new names (nothing beside them is deprecated). The
readings are `clock_gettime` of `CLOCK_MONOTONIC` and of `CLOCK_REALTIME`, each a linear datatype of its
own, so a wall reading is never taken for a monotonic one (`tests/static/reject/clock-wall-as-monotonic`):
`monotonic_at(seconds, nanoseconds)` / `wall_at`, with the seconds an `llint` (the platform's `time_t`;
an `int` of seconds since 1970 ends in 2038) and the nanoseconds `[ns:nat | ns < 1000000000]`;
`monotonic_failed(errno)` / `wall_failed`; and `monotonic_unexpected(seconds, nanoseconds)` /
`wall_unexpected`, both raw, for nanoseconds outside [0, 1000000000), which POSIX rules out and the C
decodes once rather than passing on. `clock_wait` is `nanosleep`, resumed with the time left when a
signal interrupts it (as Rust's `thread::sleep` and Go's `time.Sleep`), answering `clock_waited()` or
`clock_wait_failed(errno)`; its arguments are timespec's, `{s:nat}` and `[ns:nat | ns < 1000000000]`,
so the EINVAL of nanosleep has no type (`reject/clock-wait-nanoseconds-over`, `clock-wait-seconds-negative`).
All three are POSIX (macOS has `clock_gettime` since 10.12); `clock_nanosleep`, which macOS lacks, is
not used. The C runtime defines no `llint` to `int` conversion (`g0int2int_llint_int` is declared by
ATS2's prelude, defined nowhere), so the errno of a failed read comes in an `int` of its own.

Trusted (the C block of the section, `_proc_clock_read`, `_proc_clock_nanoseconds`, `_proc_clock_wait`):
that kind 0 comes only with nanoseconds in range, which `_proc_clock_nanoseconds` hands back typed so.
`tests/dynamic/clock` (valgrind) measures with the monotonic clock a clock wait of 100 ms, of 1 s and of
none (each at least what it asked, under 10 s) and checks that the seconds `date +%s` prints are between
a wall reading before it and one after it; a wait that runs a tenth of its time, and a wall clock read
from `CLOCK_MONOTONIC`, each fail it. Not run by a test: the failed and unexpected constructors (no
real call gives them) and the resume after a signal. `accept/clock-all` matches every constructor and
takes the nanoseconds where under 1000000000 is needed; `reject/clock-reading-not-matched` leaves
`monotonic_unexpected` out and `clock-nanoseconds-past-second` needs less than the type gives.

## run-or-fail: run a command, take its stdout or one failure that says itself (#130)

For a tool that is in effect a shell script: `run_or_fail(program, arguments)` runs the program (a name
without '/' looked up on PATH; the program is argv[0]) with the parent's environment, stdin `/dev/null`,
and stdout and stderr read together (`poll`, so a child that fills one pipe while the other is read does
not block), waits for it, and answers `$R.result(sized_rope, run_failure)`: its stdout for an exit of 0,
else `run_failure_mk(command, run_end, stderr)`, the command (program and arguments joined by spaces), how
it ended and what it wrote to stderr. `run_end` has a constructor for each kind: `run_not_started(errno)`,
`run_exited(status)`, `run_signaled(signal)`, `run_wait_failed(errno)`, `run_wait_unexpected(raw status)`,
and two for the reading of its streams, which a pipe read can give and which are never folded into the
others: `run_output_failed(errno)` (poll or read) and `run_output_too_long()` (stdout and stderr together
over 1073741824 bytes, which an `int` counts; the bound is the drain's metric). `run_failure_message`
is the one renderer: `<command> failed: <what>`, the stderr under `its standard error:` (a newline added
when it lacks one) or `it wrote nothing to standard error`, then `next step: <step>`; what and step are
each a `case+` over `run_end`, so a kind added without words or a step does not type-check. Nothing
existing changed: it is built on `spawn_inherit_env_unreaped` and `unreaped_wait`, and maps
`child_outcome` in one total match (`_answer_of`). Trusted: the C `_proc_read_ready` (one poll and one
read; the count it answers is at most the buffer).

Research: Python's `subprocess.run(check=True)` raises `CalledProcessError(returncode, cmd, output,
stderr)` ("Command '...' returned non-zero exit status N." / "died with <Signals.SIGKILL: 9>."), a
program not found being an `OSError` apart; Go's `Cmd.Output()` gives `*exec.Error` for a program not
found and `*ExitError` ("exit status N" / "signal: killed") carrying the captured stderr; Rust xshell's
`cmd!(..).read()` gives one `xshell::Error` ("command exited with non-zero code `cmd`: N", "command was
terminated by a signal", "command not found"). Each carries the command and the end; Go's carries stderr.
Here one value carries all three and every kind, and the message adds the next step.

Tested (`bats test`, the `$UNITTEST.run` block of `src/lib.bats`): the stdout of a success; 200000 bytes of
stderr before 300000 of stdout (a read of stdout alone hangs); and the whole message of each kind: a program
found nowhere on PATH, `exit 3`, `kill -9 $$`, and through `_answer_of` (no real run gives them)
`child_wait_failed(10)`, `child_wait_unexpected(4991)` (a stderr without its newline), a failed read and an
output too long. A mutant that deletes the handling of each kind (its mapping, its words, its step) fails it
(the pull request shows the run). `tests/dynamic/runorfail` runs the real kinds under valgrind;
`tests/static`: `accept/run-end-all`, `reject/run-end-not-matched`.
