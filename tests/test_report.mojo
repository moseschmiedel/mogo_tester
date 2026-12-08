from std.testing import TestSuite, assert_equal, assert_false, assert_true

from mogo_tester.process.result import ProcessResult
from mogo_tester.report.blocks import print_result_block, print_summary
from mogo_tester.report.format import format_command, format_duration
from mogo_tester.report.output import Colors, Output
from mogo_tester.report.progress import (
    ProgressTracker,
    STAGE_COMPILING,
    STAGE_DONE,
    STAGE_RUNNING,
    format_progress,
    print_progress,
)
from mogo_tester.report.results import FileResult, RunSummary
from mogo_tester.suite.expectations import (
    EXPECT_COMPILE_FAIL,
    EXPECT_COMPILE_PASS,
    EXPECT_RUN,
    EXPECT_RUN_FAIL,
    Expectation,
)


def result(
    stdout: String,
    stderr: String,
    combined: Bool,
    exit_code: Int,
    error: String,
) -> ProcessResult:
    return ProcessResult(stdout, stderr, combined, exit_code, 1_500_000, error)


def test_format_command_quotes_display_only() raises:
    assert_equal(
        format_command(
            ["mojo", "build", "-I", "path with spaces", "it's", "", "a$b"]
        ),
        "mojo build -I 'path with spaces' 'it'\\''s' '' 'a$b'",
    )


def test_format_duration_matches_go() raises:
    assert_equal(format_duration(0), "0s")
    assert_equal(format_duration(999), "999ns")
    assert_equal(format_duration(1_500), "1.5µs")
    assert_equal(format_duration(12_345_678), "12.345678ms")
    assert_equal(format_duration(1_000_000_000), "1s")
    assert_equal(format_duration(1_230_000_000), "1.23s")
    assert_equal(format_duration(123_500_000_000), "2m3.5s")
    assert_equal(format_duration(3_723_000_000_000), "1h2m3s")


def test_progress_tracks_active_stages() raises:
    var progress = ProgressTracker(3)
    progress.update("t/b.mojo", STAGE_COMPILING)
    progress.update("t/a.mojo", STAGE_COMPILING)
    progress.update("t/c.mojo", STAGE_COMPILING)
    progress.update("t/c.mojo", STAGE_RUNNING)
    assert_equal(
        format_progress(progress), "C a.mojo, b.mojo, R c.mojo, PROGRESS [0/3]"
    )
    progress.update("t/c.mojo", STAGE_DONE)
    progress.update("t/c.mojo", STAGE_DONE)
    assert_equal(format_progress(progress), "C a.mojo, b.mojo, PROGRESS [1/3]")


def test_print_progress_live_overwrites_current_line() raises:
    var progress = ProgressTracker(1)
    var out = Output(capture=True)
    print_progress(out, progress, True)
    print_progress(out, progress, False)
    assert_equal(out.buffer, "\r\x1b[2KPROGRESS [0/1]PROGRESS [0/1]\n")


def test_result_block_for_compile_failure_without_color() raises:
    var file = FileResult(
        "t/a.mojo",
        ["mojo", "build", "-o", "out", "t/a.mojo"],
        result("", "error: bad", False, 1, "exit status 1"),
        ProcessResult.empty(),
        False,
        "out",
    )
    var out = Output(capture=True)
    print_result_block(out, file, Colors(False))
    assert_equal(
        out.buffer,
        "=== t/a.mojo ===\n"
        + "compile command: mojo build -o out t/a.mojo\n"
        + "compile: FAIL exit=1 duration=1.5ms\n"
        + "compile stdout:\n"
        + "compile stderr:\n"
        + "error: bad\nexit status 1\n"
        + "run: SKIPPED\n"
        + "result: FAIL\n\n",
    )


def test_result_block_for_pass_with_color() raises:
    var file = FileResult(
        "t/a.mojo",
        ["mojo", "build", "t/a.mojo"],
        result("", "", False, 0, ""),
        result("ok", "", True, 0, ""),
        True,
        "out",
    )
    var out = Output(capture=True)
    print_result_block(out, file, Colors(True))
    assert_true("\x1b[36;1m=== t/a.mojo ===\x1b[0m" in out.buffer)
    assert_true(
        "run: \x1b[32mPASS\x1b[0m exit=0 duration=1.5ms\nrun output:\nok\n"
        in out.buffer
    )
    assert_true(
        out.buffer.endswith("\x1b[1mresult:\x1b[0m \x1b[32mPASS\x1b[0m\n\n")
    )


def test_combined_output_falls_back_to_error() raises:
    var file = FileResult(
        "t/a.mojo",
        ["mojo"],
        result("", "", False, 0, ""),
        result("", "", True, -1, "signal: killed"),
        True,
        "out",
    )
    var out = Output(capture=True)
    print_result_block(out, file, Colors(False))
    assert_true("run output:\nsignal: killed\n" in out.buffer)
    assert_false(file.passed())
    assert_true(file.run_failed())


def test_result_block_for_compile_only() raises:
    var file = FileResult(
        "t/a.mojo",
        ["mojo", "build", "--emit", "object", "t/a.mojo"],
        result("", "", False, 0, ""),
        ProcessResult.empty(),
        False,
        "out.o",
        Expectation(EXPECT_COMPILE_FAIL, ["bad"], ""),
        "expected a compiler error, but compilation succeeded",
    )
    var out = Output(capture=True)
    print_result_block(out, file, Colors(False))
    assert_equal(
        out.buffer,
        "=== t/a.mojo ===\n"
        + 'expect: COMPILE-FAIL "bad"\n'
        + "compile command: mojo build --emit object t/a.mojo\n"
        + "compile: XPASS exit=0 duration=1.5ms\n"
        + "compile stdout:\n"
        + "compile stderr:\n"
        + "run: SKIPPED\n"
        + "check: FAIL expected a compiler error, but compilation succeeded\n"
        + "result: FAIL\n\n",
    )
    assert_true(file.compile_failed())
    assert_false(file.run_failed())
    file.check_failure = ""
    assert_true(file.passed())
    var summary = RunSummary()
    summary.add(file)
    assert_equal(summary.passed, 1)


def test_result_block_for_run_fail() raises:
    var run = ProcessResult(
        "boom\n", "", True, -1, 1_500_000, "signal: aborted", 6
    )
    var file = FileResult(
        "t/a.mojo",
        ["mojo", "build", "t/a.mojo"],
        result("", "", False, 0, ""),
        run^,
        True,
        "out",
        Expectation(EXPECT_RUN_FAIL, ["boom"], ""),
    )
    var out = Output(capture=True)
    print_result_block(out, file, Colors(False))
    assert_equal(
        out.buffer,
        "=== t/a.mojo ===\n"
        + 'expect: RUN-FAIL "boom"\n'
        + "compile command: mojo build t/a.mojo\n"
        + "compile: PASS exit=0 duration=1.5ms\n"
        + "compile stdout:\n"
        + "compile stderr:\n"
        + "run: XFAIL exit=-1 signal=SIGABRT duration=1.5ms\n"
        + "run output:\n"
        + "boom\n"
        + "check: PASS\n"
        + "result: PASS\n\n",
    )
    assert_true(file.passed())
    file.check_failure = "expected the program to fail"
    assert_false(file.passed())
    assert_true(file.run_failed())
    assert_false(file.compile_failed())
    # A build error counts as a compile failure.
    file.compile = result("", "error", False, 1, "exit status 1")
    file.did_run = False
    file.check_failure = "build failed (exit status 1)"
    assert_false(file.passed())
    assert_true(file.compile_failed())
    assert_false(file.run_failed())
    var summary = RunSummary()
    summary.add(file)
    assert_equal(summary.failed_compile, 1)


def test_expected_failure_status_colors() raises:
    var colors = Colors(True)
    var green_xfail = "\x1b[32mXFAIL\x1b[0m"
    var red_xpass = "\x1b[31mXPASS\x1b[0m"
    var red_fail = "\x1b[31mFAIL\x1b[0m"
    var green_pass = "\x1b[32mPASS\x1b[0m"
    # A compile-fail test rejected by the compiler.
    var file = FileResult(
        "t/a.mojo",
        ["mojo", "build", "--emit", "object", "t/a.mojo"],
        result("", "error: bad\n", False, 1, "exit status 1"),
        ProcessResult.empty(),
        False,
        "out.o",
        Expectation(EXPECT_COMPILE_FAIL, ["bad"], ""),
    )
    var out = Output(capture=True)
    print_result_block(out, file, colors)
    assert_true("compile: " + green_xfail + " exit=1 " in out.buffer)
    # A compiler crash is not the expected failure.
    var red_crash = "\x1b[31mCRASH\x1b[0m"
    file.compile = result("", "", False, 2, "exit status 2")
    file.check_failure = "compiler crashed (exit status 2)"
    out = Output(capture=True)
    print_result_block(out, file, colors)
    assert_true("compile: " + red_crash + " exit=2 " in out.buffer)
    file.compile = result("", "Stack dump:\n", False, 1, "exit status 1")
    out = Output(capture=True)
    print_result_block(out, file, colors)
    assert_true("compile: " + red_crash + " exit=1 " in out.buffer)
    # A compiler that could not be launched did not crash.
    file.compile = ProcessResult.failed("mojo: not found")
    out = Output(capture=True)
    print_result_block(out, file, colors)
    assert_true("compile: " + green_xfail + " exit=-1 " in out.buffer)
    # A compile-fail test that compiles.
    file.compile = result("", "", False, 0, "")
    file.check_failure = "expected a compiler error, but compilation succeeded"
    out = Output(capture=True)
    print_result_block(out, file, colors)
    assert_true("compile: " + red_xpass + " exit=0 " in out.buffer)
    # A run-fail test: abnormal termination, exit 0, and timeout.
    var run_fail = FileResult(
        "t/b.mojo",
        ["mojo", "build", "t/b.mojo"],
        result("", "", False, 0, ""),
        ProcessResult("", "", True, -1, 1_500_000, "signal: aborted", 6),
        True,
        "out",
        Expectation(EXPECT_RUN_FAIL, [], ""),
    )
    out = Output(capture=True)
    print_result_block(out, run_fail, colors)
    assert_true("compile: " + green_pass + " exit=0 " in out.buffer)
    assert_true(
        "run: " + green_xfail + " exit=-1 signal=SIGABRT " in out.buffer
    )
    run_fail.run = ProcessResult.failed("exec format error")
    run_fail.check_failure = "could not launch the program (exec format error)"
    out = Output(capture=True)
    print_result_block(out, run_fail, colors)
    assert_true("run: " + green_xfail + " exit=-1 " in out.buffer)
    run_fail.run = result("", "", True, 0, "")
    run_fail.check_failure = "expected the program to fail"
    out = Output(capture=True)
    print_result_block(out, run_fail, colors)
    assert_true("run: " + red_xpass + " exit=0 " in out.buffer)
    run_fail.run = ProcessResult(
        "", "", True, -1, 1_500_000, "timed out after 1s", 9, True
    )
    run_fail.check_failure = "program timed out after 1s"
    out = Output(capture=True)
    print_result_block(out, run_fail, colors)
    assert_true("run: " + red_fail + " exit=-1 timed-out " in out.buffer)
    # Executable tests keep PASS and FAIL.
    var plain = FileResult(
        "t/c.mojo",
        ["mojo", "build", "t/c.mojo"],
        result("", "", False, 0, ""),
        result("", "", True, 2, "exit status 2"),
        True,
        "out",
        Expectation(),
    )
    out = Output(capture=True)
    print_result_block(out, plain, colors)
    assert_true("compile: " + green_pass + " exit=0 " in out.buffer)
    assert_true("run: " + red_fail + " exit=2 " in out.buffer)
    plain.run = ProcessResult.failed("exec format error")
    out = Output(capture=True)
    print_result_block(out, plain, colors)
    assert_true("run: " + red_fail + " exit=-1 " in out.buffer)
    # A compiler crash is labeled for every kind of test.
    plain.compile = ProcessResult(
        "", "", False, -1, 1_500_000, "signal: segfault", 11
    )
    plain.did_run = False
    out = Output(capture=True)
    print_result_block(out, plain, colors)
    assert_true(
        "compile: " + red_crash + " exit=-1 signal=SIGSEGV " in out.buffer
    )


def known(kind: Int, var diagnostics: List[String] = []) -> Expectation:
    return Expectation(kind, diagnostics^, "", known_failure="see #34")


def test_known_failure_of_each_kind() raises:
    var summary = RunSummary()
    # An executable test that fails to run.
    var executable = FileResult(
        "t/a.mojo",
        ["mojo", "build", "t/a.mojo"],
        result("", "", False, 0, ""),
        result("boom\n", "", True, 2, "exit status 2"),
        True,
        "out",
        known(EXPECT_RUN),
    )
    # A compile-pass test that does not compile.
    var compile_pass = FileResult(
        "t/b.mojo",
        ["mojo"],
        result("", "error: x\n", False, 1, "exit status 1"),
        ProcessResult.empty(),
        False,
        "out.o",
        known(EXPECT_COMPILE_PASS),
        "expected compilation to succeed",
    )
    # A compile-fail test that compiles.
    var compile_fail = FileResult(
        "t/c.mojo",
        ["mojo"],
        result("", "", False, 0, ""),
        ProcessResult.empty(),
        False,
        "out.o",
        known(EXPECT_COMPILE_FAIL, ["bad"]),
        "expected a compiler error, but compilation succeeded",
    )
    # A run-fail test that exits with status 0.
    var run_fail = FileResult(
        "t/d.mojo",
        ["mojo"],
        result("", "", False, 0, ""),
        result("", "", True, 0, ""),
        True,
        "out",
        known(EXPECT_RUN_FAIL, ["boom"]),
        "expected the program to fail, but it exited with status 0",
    )
    var files = [executable^, compile_pass^, compile_fail^, run_fail^]
    for file in files:
        assert_true(file.known_failure())
        assert_false(file.passed())
        assert_false(file.compile_failed())
        assert_false(file.run_failed())
        assert_false(file.unexpected_pass())
        summary.add(file)
    assert_equal(summary.total, 4)
    assert_equal(summary.known_failures, 4)
    assert_equal(summary.passed, 0)
    assert_false(summary.failed())


def test_result_block_for_known_failure() raises:
    var file = FileResult(
        "t/a.mojo",
        ["mojo", "build", "--emit", "object", "t/a.mojo"],
        result("", "", False, 0, ""),
        ProcessResult.empty(),
        False,
        "out.o",
        known(EXPECT_COMPILE_FAIL, ["bad"]),
        "expected a compiler error, but compilation succeeded",
    )
    var out = Output(capture=True)
    print_result_block(out, file, Colors(False))
    # The step labels and the check keep the underlying failure visible.
    assert_equal(
        out.buffer,
        "=== t/a.mojo ===\n"
        + 'expect: COMPILE-FAIL "bad"\n'
        + "compile command: mojo build --emit object t/a.mojo\n"
        + "compile: XPASS exit=0 duration=1.5ms\n"
        + "compile stdout:\n"
        + "compile stderr:\n"
        + "run: SKIPPED\n"
        + "check: FAIL expected a compiler error, but compilation succeeded\n"
        + "result: KNOWN-FAILURE see #34\n\n",
    )
    out = Output(capture=True)
    print_result_block(out, file, Colors(True))
    assert_true(
        "\x1b[1mresult:\x1b[0m \x1b[33mKNOWN-FAILURE\x1b[0m see #34\n"
        in out.buffer
    )


def test_unexpected_pass_of_known_failure() raises:
    var executable = FileResult(
        "t/a.mojo",
        ["mojo", "build", "t/a.mojo"],
        result("", "", False, 0, ""),
        result("ok\n", "", True, 0, ""),
        True,
        "out",
        known(EXPECT_RUN),
    )
    assert_true(executable.unexpected_pass())
    assert_false(executable.known_failure())
    assert_false(executable.passed())
    assert_true(executable.run_failed())
    assert_false(executable.compile_failed())
    var out = Output(capture=True)
    print_result_block(out, executable, Colors(False))
    assert_true(
        out.buffer.endswith(
            "run output:\nok\nresult: FAIL passed despite # KNOWN-FAILURE;"
            " remove the marker\n\n"
        )
    )
    # A compile-only test that passes counts as a compile failure.
    var compile_pass = FileResult(
        "t/b.mojo",
        ["mojo"],
        result("", "", False, 0, ""),
        ProcessResult.empty(),
        False,
        "out.o",
        known(EXPECT_COMPILE_PASS),
    )
    out = Output(capture=True)
    print_result_block(out, compile_pass, Colors(False))
    assert_true(
        "check: PASS\nresult: FAIL passed despite # KNOWN-FAILURE" in out.buffer
    )
    var summary = RunSummary()
    summary.add(executable)
    summary.add(compile_pass)
    assert_equal(summary.failed_run, 1)
    assert_equal(summary.failed_compile, 1)
    assert_equal(summary.known_failures, 0)
    assert_true(summary.failed())


def test_known_failure_cannot_mask_launch_failure_with_matching_output() raises:
    var file = FileResult(
        "t/a.mojo",
        ["mojo"],
        result("unsupported", "", False, 0, ""),
        ProcessResult.failed("permission denied"),
        True,
        "out",
        known(EXPECT_RUN),
    )
    file.expectation.known_failure_output = ["unsupported"]
    assert_false(file.known_failure())
    assert_true(file.run_failed())
    assert_equal(
        file.failed_differently(),
        "could not launch the program (permission denied)",
    )


def test_known_failure_that_fails_differently() raises:
    # Without KNOWN-FAILURE-OUTPUT, a compiler crash is not the known failure.
    var crash = FileResult(
        "t/a.mojo",
        ["mojo", "build", "t/a.mojo"],
        result("", "Stack dump:\n", False, 1, "exit status 1"),
        ProcessResult.empty(),
        False,
        "out",
        known(EXPECT_RUN),
    )
    assert_false(crash.known_failure())
    assert_equal(crash.failed_differently(), "compiler crashed (exit status 1)")
    assert_true(crash.compile_failed())
    var out = Output(capture=True)
    print_result_block(out, crash, Colors(False))
    assert_true(
        "compile: CRASH exit=1 " in out.buffer
        and out.buffer.endswith(
            "result: FAIL failed differently than the known failure: compiler"
            " crashed (exit status 1)\n\n"
        )
    )
    # Neither is a timeout.
    var timeout = FileResult(
        "t/b.mojo",
        ["mojo"],
        result("", "", False, 0, ""),
        ProcessResult(
            "", "", True, -1, 1_500_000, "timed out after 1s", 9, True
        ),
        True,
        "out",
        known(EXPECT_RUN_FAIL, ["boom"]),
        "program timed out after 1s",
    )
    assert_false(timeout.known_failure())
    assert_equal(timeout.failed_differently(), "program timed out after 1s")
    assert_true(timeout.run_failed())
    # KNOWN-FAILURE-OUTPUT accepts any failure whose output has every text.
    crash.expectation.known_failure_output = ["Stack dump"]
    assert_true(crash.known_failure())
    assert_false(crash.compile_failed())
    timeout.expectation.known_failure_output = ["absent"]
    assert_equal(
        timeout.failed_differently(), 'output does not contain "absent"'
    )
    var summary = RunSummary()
    summary.add(crash)
    summary.add(timeout)
    assert_equal(summary.known_failures, 1)
    assert_equal(summary.failed_run, 1)


def test_summary_counts() raises:
    var summary = RunSummary()
    summary.total = 3
    summary.passed = 1
    summary.failed_compile = 1
    summary.failed_run = 1
    summary.elapsed_ns = 1_230_000_000
    summary.skipped = 2
    summary.known_failures = 4
    var out = Output(capture=True)
    print_summary(out, summary, Colors(False))
    assert_equal(
        out.buffer,
        (
            "Summary: total=3 passed=1 failed_compile=1 failed_run=1"
            " known_failures=4 elapsed=1.23s skipped=2\n"
        ),
    )
    assert_true(summary.failed())


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
