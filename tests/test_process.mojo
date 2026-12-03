"""Tests for running child processes and capturing their output."""

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from mogo_tester.posix import libc
from mogo_tester.posix.cffi import addr, vp
from mogo_tester.posix.env import Environment
from mogo_tester.posix.spawn import kill_group
from mogo_tester.process.child import Child, normalize_pty_output
from mogo_tester.process.result import CommandOptions
from mogo_tester.process.run import poll_children, run_command


def test_pipes_capture_stdout_stderr_and_exit_status() raises:
    var r = run_command(
        ["sh", "-c", "echo out; echo err >&2; exit 3"], CommandOptions.plain()
    )
    assert_equal(r.stdout, "out\n")
    assert_equal(r.stderr, "err\n")
    assert_false(r.combined)
    assert_equal(r.exit_code, 3)
    assert_equal(r.error, "exit status 3")


def test_tty_combines_output_and_is_a_terminal() raises:
    var r = run_command(
        [
            "sh",
            "-c",
            (
                "[ -t 1 ] && echo stdout-tty; [ -t 2 ] && echo stderr-tty >&2;"
                " [ -t 0 ] || echo stdin-not-tty"
            ),
        ],
        CommandOptions.tty(),
    )
    assert_true(r.combined)
    assert_equal(r.stdout, "stdout-tty\nstderr-tty\nstdin-not-tty\n")
    assert_true(r.succeeded())


def test_signal_and_missing_executable() raises:
    var killed = run_command(["sh", "-c", "kill -9 $$"], CommandOptions.tty())
    assert_equal(killed.exit_code, -1)
    assert_equal(killed.error, "signal: killed")
    assert_equal(killed.signal, 9)
    assert_false(killed.launch_failed())
    var missing = run_command(["mogo-no-such-binary"], CommandOptions.plain())
    assert_equal(missing.exit_code, -1)
    assert_equal(
        missing.error,
        'exec: "mogo-no-such-binary": executable file not found in $PATH',
    )
    assert_true(missing.launch_failed())


def test_children_start_with_default_sigint() raises:
    # A child must not inherit an ignored SIGINT from the parent.
    var r = run_command(
        ["sh", "-c", "kill -INT $$; echo survived"], CommandOptions.plain()
    )
    assert_equal(r.error, "signal: interrupt")
    assert_equal(r.stdout, "")


def finish_with_background_descendant(options: CommandOptions) raises:
    var children = List[Child]()
    children.append(
        Child(["sh", "-c", "echo before; sleep 30 & exit 0"], options)
    )
    var polls = 0
    while poll_children(children, 100):
        polls += 1
        if polls >= 50:
            kill_group(children[0].pid, libc.SIGKILL)
            raise Error(
                "child stayed active while a descendant held its output"
            )
    kill_group(children[0].pid, libc.SIGKILL)  # Clean up the background sleep.
    var r = children[0].result()
    assert_true(r.succeeded())
    assert_equal(r.stdout, "before\n")


def test_exited_child_finishes_despite_background_descendant_tty() raises:
    finish_with_background_descendant(CommandOptions.tty())


def test_exited_child_finishes_despite_background_descendant_pipes() raises:
    finish_with_background_descendant(CommandOptions.plain())


def test_try_reap_reports_exit() raises:
    var child = Child(["sh", "-c", "exit 0"], CommandOptions.plain())
    var reaped = False
    for _ in range(500):
        if child.try_reap():
            reaped = True
            break
        _ = libc.poll(vp(0), 0, 10)
    assert_true(reaped)


def test_environment_overrides_reach_child() raises:
    var env = Environment()
    env.set("MOGO_PROBE", "one two")
    env.set("HOME", "/nowhere")
    var r = run_command(
        ["sh", "-c", 'echo "$MOGO_PROBE|$HOME"'], CommandOptions(False, env^)
    )
    assert_equal(r.stdout, "one two|/nowhere\n")


def test_timeout_kills_process_group() raises:
    var r = run_command(
        ["sh", "-c", "echo started; sleep 30 & wait"],
        CommandOptions(True, Environment(), timeout_ns=300_000_000),
    )
    assert_true(r.timed_out)
    assert_equal(r.error, "timed out after 300ms")
    assert_equal(r.stdout, "started\n")
    assert_false(r.launch_failed())
    assert_true(r.duration_ns < 10_000_000_000)
    var quick = run_command(
        ["sh", "-c", "exit 3"],
        CommandOptions(False, Environment(), timeout_ns=10_000_000_000),
    )
    assert_false(quick.timed_out)
    assert_equal(quick.error, "exit status 3")


def test_core_dumps_can_be_disabled_for_one_child() raises:
    # Raise the soft limit so that lowering it for the child is observable.
    var limit = List[UInt64](length=2, fill=0)
    assert_equal(libc.getrlimit(libc.RLIMIT_CORE, addr(limit)), 0)
    var raised: List[UInt64] = [min(limit[1], UInt64(1 << 20)), limit[1]]
    assert_equal(libc.setrlimit(libc.RLIMIT_CORE, addr(raised)), 0)
    var plain = run_command(["sh", "-c", "ulimit -c"], CommandOptions.plain())
    var no_core = run_command(
        ["sh", "-c", "ulimit -c"],
        CommandOptions(False, Environment(), core_dumps=False),
    )
    var after = List[UInt64](length=2, fill=0)
    assert_equal(libc.getrlimit(libc.RLIMIT_CORE, addr(after)), 0)
    _ = libc.setrlimit(libc.RLIMIT_CORE, addr(limit))
    assert_equal(no_core.stdout, "0\n")
    assert_equal(after[0], raised[0])
    if raised[0] > 0:
        assert_true(plain.stdout != "0\n")


def test_normalize_pty_output() raises:
    assert_equal(normalize_pty_output("a\r\nb\r\r\nc\n"), "a\nb\nc\n")
    assert_equal(normalize_pty_output("50%\r100%\r\n"), "50%\r100%\n")
    assert_equal(normalize_pty_output("tail\r"), "tail\r")


def test_large_output_is_drained() raises:
    var r = run_command(
        ["sh", "-c", "yes x | head -c 300000"], CommandOptions.tty()
    )
    assert_equal(r.stdout.byte_length(), 300000)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
