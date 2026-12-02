"""Expected outcomes of test sources and the verdicts of compile-only tests."""

from ..process.result import ProcessResult

comptime EXPECT_RUN = 0
"""Build the source and run the binary; the run must succeed."""
comptime EXPECT_COMPILE_PASS = 1
"""`# COMPILE-PASS`: the source must compile; it is not linked or run."""
comptime EXPECT_COMPILE_FAIL = 2
"""`# COMPILE-FAIL: TEXT`: the compiler must reject the source, and each TEXT
must appear in an error or note diagnostic."""

comptime COMPILER_ERROR_EXIT = 1
"""Exit status of `mojo build` when it rejects a source."""
comptime MATCHED_SEVERITIES: List[StaticString] = ["error", "note"]
"""Diagnostic severities whose messages `COMPILE-FAIL` text can match."""
comptime SEVERITIES: List[StaticString] = ["error", "note", "warning"]


@fieldwise_init
struct Expectation(Copyable, Movable):
    """What a test source must do to pass."""

    var kind: Int
    """One of `EXPECT_RUN`, `EXPECT_COMPILE_PASS`, or `EXPECT_COMPILE_FAIL`."""
    var diagnostics: List[String]
    """Texts that must each appear in a compiler error for `COMPILE-FAIL`."""
    var error: String
    """Describes conflicting or malformed markers; empty when valid."""

    def __init__(out self):
        self = Self(EXPECT_RUN, List[String](), "")

    def compile_only(self) -> Bool:
        """Reports whether the source is compiled but not linked or run."""
        return self.kind != EXPECT_RUN or self.error != ""

    def describe(self, out text: String):
        """Returns the expectation as written in the source header."""
        if self.kind == EXPECT_COMPILE_PASS:
            text = "COMPILE-PASS"
        elif self.kind == EXPECT_COMPILE_FAIL:
            text = "COMPILE-FAIL"
            for diagnostic in self.diagnostics:
                text += String(' "', diagnostic, '"')
        else:
            text = "RUN"

    def set_kind(mut self, kind: Int):
        """Records a compile-only marker and flags conflicting markers."""
        if self.kind != EXPECT_RUN and self.kind != kind:
            self.error = "both # COMPILE-PASS and # COMPILE-FAIL are present"
        self.kind = kind


def compile_only_failure(
    expectation: Expectation, compile: ProcessResult, out reason: String
):
    """Checks a finished compile-only build against its expectation.

    Returns an empty string when the expectation holds, otherwise the reason
    the test fails. A compiler that exits by signal, with a status other than
    1, or with a crash report counts as crashed, which never satisfies
    `COMPILE-FAIL`.
    """
    reason = ""
    if expectation.error != "":
        reason = "invalid marker: " + expectation.error
        return
    if expectation.kind == EXPECT_COMPILE_PASS:
        if not compile.succeeded():
            reason = "expected compilation to succeed"
        return
    if compile.succeeded():
        reason = "expected a compiler error, but compilation succeeded"
        return
    var output = compile.stdout + "\n" + compile.stderr
    if _crashed(compile, output):
        reason = String("compiler crashed (", compile.error, ")")
        return
    var messages = _error_and_note_messages(output)
    for diagnostic in expectation.diagnostics:
        var found = False
        for message in messages:
            if diagnostic in message:
                found = True
                break
        if not found:
            reason = String(
                'expected a compiler error or note containing "',
                diagnostic,
                '"',
            )
            return


def _crashed(compile: ProcessResult, output: String) -> Bool:
    if compile.exit_code != COMPILER_ERROR_EXIT:
        return True
    # LLVM-based compilers print these when they crash.
    return "Stack dump:" in output or "Please submit a bug report" in output


def _error_and_note_messages(output: String, out messages: List[String]):
    """Returns the messages of the error and note lines in compiler output.

    A diagnostic line starts without indentation and reads
    `LOCATION: SEVERITY: MESSAGE` or `SEVERITY: MESSAGE`. Indented lines,
    such as echoed source, are skipped, and the first severity on a line
    decides its kind, so a warning that quotes `error:` does not count.
    """
    messages = List[String]()
    for line in output.splitlines():
        if line.startswith(" ") or line.startswith("\t"):
            continue
        var start = -1
        var end = 0
        var severity = String("")
        for candidate in materialize[SEVERITIES]():
            var marker = String(candidate, ":")
            var at: Int
            if line.startswith(marker):
                at = 0
            else:
                at = line.find(String(": ", marker))
                if at < 0:
                    continue
                at += 2
            if start < 0 or at < start:
                start = at
                end = at + marker.byte_length()
                severity = String(candidate)
        if start < 0:
            continue
        for matched in materialize[MATCHED_SEVERITIES]():
            if severity == matched:
                messages.append(String(line[byte=end:].strip()))
