"""Per-file results and run totals."""

from std.pathlib import Path

from ..process.result import ProcessResult
from ..suite.expectations import Expectation


struct FileResult(Copyable, Movable):
    """Compile and run outcome for one test source file.

    A compile-only source is never run. It passes when `check_failure` is
    empty, and a failing check counts as a compile failure. A run-fail source
    passes when it compiled, ran, and `check_failure` is empty; a failing
    check after a successful build counts as a run failure.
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

    def passed(self) -> Bool:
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

    def compile_failed(self) -> Bool:
        if self.expectation.compile_only():
            return self.check_failure != ""
        return not self.compile.succeeded()

    def run_failed(self) -> Bool:
        if self.expectation.compile_only():
            return False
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

    def __init__(out self):
        self = Self(0, 0, 0, 0, 0, 0)

    def failed(self) -> Bool:
        return self.failed_compile > 0 or self.failed_run > 0

    def add(mut self, result: FileResult):
        self.total += 1
        if result.passed():
            self.passed += 1
        elif result.compile_failed():
            self.failed_compile += 1
        elif result.run_failed():
            self.failed_run += 1
