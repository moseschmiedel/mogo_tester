"""Result blocks for compiled files and precompiled packages, and the summary line."""

from std.pathlib import Path

from ..posix.signals import signal_abbrev
from ..process.result import ProcessResult
from ..suite.expectations import EXPECT_COMPILE_FAIL, compiler_crashed
from .format import (
    combined_output_with_error,
    format_command,
    format_duration,
    stderr_with_error,
)
from .output import Colors, Output
from .results import FileResult, RunSummary


def print_result_block(mut out: Output, result: FileResult, colors: Colors):
    """Writes the compile command, process output, and final status.

    The status is `PASS`, `FAIL`, or `KNOWN-FAILURE` followed by the
    marker's reason. A `# KNOWN-FAILURE` source that passes is a `FAIL` that
    asks to remove the marker, and one that fails differently than the known
    failure is a `FAIL` that says how.
    """
    out.write(colors.header(String("=== ", result.path, " ===")) + "\n")
    var checked = result.expectation.checked()
    if checked:
        out.write(
            colors.label("expect:") + " " + result.expectation.describe() + "\n"
        )
    out.write(
        colors.label("compile command:")
        + " "
        + colors.dim(format_command(result.compile_cmd))
        + "\n"
    )
    ref expectation = result.expectation
    print_process(
        out,
        "compile",
        result.compile,
        colors,
        expect_failure=expectation.kind == EXPECT_COMPILE_FAIL
        and expectation.error == "",
        crashed=_compiler_crashed(result.compile),
    )
    if result.did_run:
        print_process(
            out,
            "run",
            result.run,
            colors,
            expect_failure=expectation.run_fail(),
        )
    else:
        out.write("run: " + colors.skip("SKIPPED") + "\n")
    if checked and (result.check_failure != "" or result.verdict_passed()):
        if result.check_failure == "":
            out.write("check: " + colors.pass_("PASS") + "\n")
        else:
            out.write(
                "check: "
                + colors.fail("FAIL")
                + " "
                + result.check_failure
                + "\n"
            )
    var status: String
    if result.known_failure():
        status = colors.skip("KNOWN-FAILURE") + " " + expectation.known_failure
    elif result.failed_differently() != "":
        status = (
            colors.fail("FAIL")
            + " failed differently than the known failure: "
            + result.failed_differently()
        )
    elif result.unexpected_pass():
        status = (
            colors.fail("FAIL")
            + " passed despite # KNOWN-FAILURE; remove the marker"
        )
    elif result.passed():
        status = colors.pass_("PASS")
    else:
        status = colors.fail("FAIL")
    out.write(colors.label("result:") + " " + status + "\n\n")


def print_skipped(mut out: Output, path: Path, colors: Colors):
    """Writes the line for a file excluded from the run."""
    out.write(String(colors.skip("SKIP"), " ", path, "\n"))


def print_precompile_block(
    mut out: Output,
    path: Path,
    command: List[String],
    result: ProcessResult,
    colors: Colors,
):
    """Writes the command and captured output for one precompiled package."""
    out.write(colors.header(String("=== precompile ", path, " ===")) + "\n")
    out.write(
        colors.label("precompile command:")
        + " "
        + colors.dim(format_command(command))
        + "\n"
    )
    print_process(
        out, "precompile", result, colors, crashed=_compiler_crashed(result)
    )
    out.write("\n")


def print_process(
    mut out: Output,
    label: String,
    result: ProcessResult,
    colors: Colors,
    expect_failure: Bool = False,
    crashed: Bool = False,
):
    """Writes status and captured output for one process.

    When `expect_failure` is set, a process that fails, including one that
    could not be launched, is labeled a green `XFAIL` and one that succeeds a
    red `XPASS`. A process that timed out stays a red `FAIL`, as does any
    failure when `expect_failure` is not set. A `crashed` process is labeled
    a red `CRASH`.
    """
    var status: String
    if crashed:
        status = colors.fail("CRASH")
    elif result.succeeded():
        status = colors.fail("XPASS") if expect_failure else colors.pass_(
            "PASS"
        )
    elif expect_failure and not result.timed_out:
        status = colors.pass_("XFAIL")
    else:
        status = colors.fail("FAIL")
    var termination = String("")
    if result.timed_out:
        termination = " timed-out"
    elif result.signal != 0:
        termination = " signal=" + signal_abbrev(result.signal)
    out.write(
        String(
            label,
            ": ",
            status,
            " exit=",
            result.exit_code,
            termination,
            " duration=",
            format_duration(result.duration_ns),
            "\n",
        )
    )
    if result.combined:
        print_captured(
            out, label + " output", combined_output_with_error(result)
        )
        return
    print_captured(out, label + " stdout", result.stdout)
    print_captured(out, label + " stderr", stderr_with_error(result))


def _compiler_crashed(compile: ProcessResult) -> Bool:
    """Reports whether the compiler ran and crashed instead of finishing."""
    return (
        not compile.succeeded()
        and not compile.launch_failed()
        and compiler_crashed(compile)
    )


def print_captured(mut out: Output, label: String, value: String):
    """Writes a labeled output section, adding a missing trailing newline."""
    out.write(label + ":\n")
    if value != "":
        out.write(value)
        if not value.endswith("\n"):
            out.write("\n")


def print_summary(mut out: Output, summary: RunSummary, colors: Colors):
    """Writes the final aggregate counters."""
    out.write(
        String(
            colors.summary("Summary:"),
            " total=",
            summary.total,
            " passed=",
            summary.passed,
            " failed_compile=",
            summary.failed_compile,
            " failed_run=",
            summary.failed_run,
            " known_failures=",
            summary.known_failures,
            " elapsed=",
            format_duration(summary.elapsed_ns),
            " skipped=",
            summary.skipped,
            "\n",
        )
    )
