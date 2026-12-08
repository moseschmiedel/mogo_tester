"""Per-file results and run totals."""

from std.pathlib import Path

from ..process.result import ProcessResult
from ..suite.expectations import Expectation, known_failure_mismatch


struct FileResult(Copyable, Movable):
    """Compile and run outcome for one test source file.

    A compile-only source is never run. It passes when `check_failure` is
    empty, and a failing check counts as a compile failure. A run-fail source
    passes when it compiled, ran, and `check_failure` is empty; a failing
    check after a successful build counts as a run failure.

    A source with a valid `# KNOWN-FAILURE` marker inverts the final
    verdict: failing as described by `known_failure_mismatch` makes it a
    known failure, which counts as neither passed nor failed, failing
    differently keeps the failure, and passing makes it fail as an
    unexpected pass. An unexpected pass counts as a compile failure for a
    compile-only source and as a run failure otherwise.
    """

    var path: Path
    var compile_cmd: List[String]
    var compile: ProcessResult
    var run: ProcessResult
    var did_run: Bool
    var binary_path: Path
    var expectation: Expectation
    var check_failure: String
    """Why a compile-only or run-fail source failed its expectation; empty if
    it held."""

    def __init__(
        out self,
        path: Path,
        var compile_cmd: List[String],
        var compile: ProcessResult,
        var run: ProcessResult,
        did_run: Bool,
        binary_path: Path,
        var expectation: Expectation = Expectation(),
        var check_failure: String = "",
    ):
        self.path = path
        self.compile_cmd = compile_cmd^
        self.compile = compile^
        self.run = run^
        self.did_run = did_run
        self.binary_path = binary_path
        self.expectation = expectation^
        self.check_failure = check_failure^

    def verdict_passed(self) -> Bool:
        """Reports whether the source met its expectation, before a
        `# KNOWN-FAILURE` marker is applied."""
        if self.expectation.compile_only():
            return self.check_failure == ""
        if self.expectation.run_fail():
            return (
                self.compile.succeeded()
                and self.did_run
                and self.check_failure == ""
            )
        return (
            self.compile.succeeded() and self.did_run and self.run.succeeded()
        )

    def passed(self) -> Bool:
        if self.expectation.known_failing():
            return False
        return self.verdict_passed()

    def known_failure(self) -> Bool:
        """Reports whether a `# KNOWN-FAILURE` source failed as expected."""
        return self.failed_differently() == "" and self.known_failure_hit()

    def known_failure_hit(self) -> Bool:
        """Reports whether a `# KNOWN-FAILURE` source failed in any way."""
        return self.expectation.known_failing() and not self.verdict_passed()

    def failed_differently(self, out reason: String):
        """Returns how a failed `# KNOWN-FAILURE` source differs from the
        known failure; empty when it matches or the source is not one."""
        reason = ""
        if self.known_failure_hit():
            reason = known_failure_mismatch(
                self.expectation, self.compile, self.run, self.did_run
            )

    def unexpected_pass(self) -> Bool:
        """Reports whether a `# KNOWN-FAILURE` source passed."""
        return self.expectation.known_failing() and self.verdict_passed()

    def compile_failed(self) -> Bool:
        if self.known_failure():
            return False
        if self.expectation.compile_only():
            return self.check_failure != "" or self.unexpected_pass()
        return not self.compile.succeeded()

    def run_failed(self) -> Bool:
        if self.known_failure() or self.expectation.compile_only():
            return False
        if self.unexpected_pass():
            return True
        if self.expectation.run_fail():
            return self.compile.succeeded() and (
                not self.did_run or self.check_failure != ""
            )
        return self.compile.succeeded() and (
            not self.did_run or not self.run.succeeded()
        )


@fieldwise_init
struct RunSummary(Copyable, Movable):
    """Aggregate counters for a whole run."""

    var total: Int
    var passed: Int
    var failed_compile: Int
    var failed_run: Int
    var elapsed_ns: Int
    var skipped: Int
    """Files excluded from the run; they are not counted in `total`."""
    var known_failures: Int
    """`# KNOWN-FAILURE` files that failed; they do not fail the run."""

    def __init__(out self):
        self = Self(0, 0, 0, 0, 0, 0, 0)

    def failed(self) -> Bool:
        return self.failed_compile > 0 or self.failed_run > 0

    def add(mut self, result: FileResult):
        self.total += 1
        if result.passed():
            self.passed += 1
        elif result.known_failure():
            self.known_failures += 1
        elif result.compile_failed():
            self.failed_compile += 1
        elif result.run_failed():
            self.failed_run += 1
