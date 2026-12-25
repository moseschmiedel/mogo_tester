"""Expected outcomes of test sources and the verdicts of compile-only and
run-fail tests."""

from ..posix.signals import signal_abbrev, signal_number
from ..process.result import ProcessResult

comptime EXPECT_RUN = 0
"""Build the source and run the binary; the run must succeed."""
comptime EXPECT_COMPILE_PASS = 1
"""`# COMPILE-PASS`: the source must compile; it is not linked or run."""
comptime EXPECT_COMPILE_FAIL = 2
"""`# COMPILE-FAIL: TEXT`: the compiler must reject the source, and each TEXT
must appear in an error or note diagnostic."""
comptime EXPECT_RUN_FAIL = 3
"""`# RUN-FAIL: TEXT`: the binary must terminate abnormally, and each TEXT must
appear in its output."""

comptime RUN_SIGNAL_NONE = 0
"""No `# RUN-SIGNAL`: a nonzero exit or any signal satisfies `RUN-FAIL`."""
comptime RUN_SIGNAL_ANY = -1
"""`# RUN-SIGNAL: any`: any terminating signal satisfies `RUN-FAIL`."""

comptime COMPILER_ERROR_EXIT = 1
"""Exit status of `mojo build` when it rejects a source."""
comptime MATCHED_SEVERITIES: List[StaticString] = ["error", "note"]
"""Diagnostic severities whose messages `COMPILE-FAIL` text can match."""
comptime SEVERITIES: List[StaticString] = ["error", "note", "warning"]


struct Expectation(Copyable, Movable):
    """What a test source must do to pass."""

    var kind: Int
    """One of `EXPECT_RUN`, `EXPECT_COMPILE_PASS`, `EXPECT_COMPILE_FAIL`, or
    `EXPECT_RUN_FAIL`."""
    var diagnostics: List[String]
    """Texts that must each appear in a compiler error for `COMPILE-FAIL`, or
    in the program output for `RUN-FAIL`."""
    var error: String
    """Describes conflicting or malformed markers; empty when valid."""
    var run_signal: Int
    """`# RUN-SIGNAL`: a signal number, `RUN_SIGNAL_ANY`, or
    `RUN_SIGNAL_NONE`."""
    var known_failure: String
    """`# KNOWN-FAILURE`: why the test is expected to fail; empty when the
    test is not marked."""
    var known_failure_output: List[String]
    """`# KNOWN-FAILURE-OUTPUT`: texts that the output of a known failure
    must each contain."""

    def __init__(
        out self,
        kind: Int,
        var diagnostics: List[String],
        var error: String,
        run_signal: Int = RUN_SIGNAL_NONE,
        var known_failure: String = "",
    ):
        self.kind = kind
        self.diagnostics = diagnostics^
        self.error = error^
        self.run_signal = run_signal
        self.known_failure = known_failure^
        self.known_failure_output = List[String]()

    def __init__(out self):
        self = Self(EXPECT_RUN, List[String](), "")

    def compile_only(self) -> Bool:
        """Reports whether the source is compiled but not linked or run.

        A source with invalid markers is compiled only, so that it fails
        without running.
        """
        return (
            self.kind == EXPECT_COMPILE_PASS
            or self.kind == EXPECT_COMPILE_FAIL
            or self.error != ""
        )

    def run_fail(self) -> Bool:
        """Reports whether the binary is run and must terminate abnormally."""
        return self.kind == EXPECT_RUN_FAIL and self.error == ""

    def known_failing(self) -> Bool:
        """Reports whether a valid `# KNOWN-FAILURE` marker turns a failing
        verdict into a known failure.

        Invalid markers are header errors, which a known failure never
        covers.
        """
        return self.known_failure != "" and self.error == ""

    def checked(self) -> Bool:
        """Reports whether passing takes more than a successful run."""
        return self.kind != EXPECT_RUN or self.error != ""

    def describe(self, out text: String):
        """Returns the expectation as written in the source header."""
        if self.kind == EXPECT_COMPILE_PASS:
            text = "COMPILE-PASS"
        elif self.kind == EXPECT_COMPILE_FAIL:
            text = "COMPILE-FAIL"
            for diagnostic in self.diagnostics:
                text += String(' "', diagnostic, '"')
        elif self.kind == EXPECT_RUN_FAIL:
            text = "RUN-FAIL"
            for diagnostic in self.diagnostics:
                text += String(' "', diagnostic, '"')
            if self.run_signal == RUN_SIGNAL_ANY:
                text += " RUN-SIGNAL any"
            elif self.run_signal != RUN_SIGNAL_NONE:
                text += " RUN-SIGNAL " + signal_abbrev(self.run_signal)
        else:
            text = "RUN"

    def set_kind(mut self, kind: Int):
        """Records an expectation marker and flags conflicting markers."""
        if self.kind != EXPECT_RUN and self.kind != kind:
            var first = min(self.kind, kind)
            var second = max(self.kind, kind)
            self.error = String(
                "both # ",
                _marker_name(first),
                " and # ",
                _marker_name(second),
                " are present",
            )
        self.kind = kind

    def add_run_fail(mut self, rest: String):
        """Records a `# RUN-FAIL` marker; rest is the text after the marker."""
        self.set_kind(EXPECT_RUN_FAIL)
        var text = String(rest.removeprefix(":").strip())
        if not rest.startswith(":") or text == "":
            self.error = (
                "# RUN-FAIL needs the expected output: # RUN-FAIL: TEXT"
            )
            return
        self.diagnostics.append(text^)

    def set_known_failure(mut self, rest: String):
        """Records a `# KNOWN-FAILURE` marker; rest is the text after the
        marker."""
        var reason = String(rest.removeprefix(":").strip())
        if not rest.startswith(":") or reason == "":
            self.error = (
                "# KNOWN-FAILURE needs a reason: # KNOWN-FAILURE: REASON"
            )
            return
        if self.known_failure != "":
            self.error = "# KNOWN-FAILURE is present more than once"
            return
        self.known_failure = reason^

    def add_known_failure_output(mut self, rest: String):
        """Records a `# KNOWN-FAILURE-OUTPUT` marker; rest is the text after
        the marker."""
        var text = String(rest.removeprefix(":").strip())
        if not rest.startswith(":") or text == "":
            self.error = (
                "# KNOWN-FAILURE-OUTPUT needs the expected output:"
                " # KNOWN-FAILURE-OUTPUT: TEXT"
            )
            return
        self.known_failure_output.append(text^)

    def set_run_signal(mut self, rest: String):
        """Records a `# RUN-SIGNAL` marker; rest is the text after the marker.
        """
        var name = String(rest.removeprefix(":").strip())
        if not rest.startswith(":") or name == "":
            self.error = (
                "# RUN-SIGNAL needs a signal name or any: # RUN-SIGNAL: SIGABRT"
            )
            return
        if self.run_signal != RUN_SIGNAL_NONE:
            self.error = "# RUN-SIGNAL is present more than once"
            return
        if name.lower() == "any":
            self.run_signal = RUN_SIGNAL_ANY
            return
        self.run_signal = signal_number(name)
        if self.run_signal == 0:
            self.error = String(
                '# RUN-SIGNAL names an unknown signal "', name, '"'
            )

    def finish(mut self):
        """Checks the markers of a complete header against each other."""
        if (
            self.error == ""
            and self.run_signal != RUN_SIGNAL_NONE
            and self.kind != EXPECT_RUN_FAIL
        ):
            self.error = "# RUN-SIGNAL requires # RUN-FAIL: TEXT"
        if (
            self.error == ""
            and len(self.known_failure_output) > 0
            and self.known_failure == ""
        ):
            self.error = (
                "# KNOWN-FAILURE-OUTPUT requires # KNOWN-FAILURE: REASON"
            )


def _marker_name(kind: Int) -> String:
    if kind == EXPECT_COMPILE_PASS:
        return "COMPILE-PASS"
    if kind == EXPECT_COMPILE_FAIL:
        return "COMPILE-FAIL"
    return "RUN-FAIL"


def run_fail_failure(
    expectation: Expectation, run: ProcessResult, out reason: String
):
    """Checks a finished run of a run-fail binary against its expectation.

    Returns an empty string when the expectation holds, otherwise the reason
    the test fails. The program must terminate abnormally: by a signal, or
    with a nonzero exit status unless `RUN-SIGNAL` is given. Its captured
    stdout and stderr must contain every `RUN-FAIL` text.
    """
    reason = ""
    if run.launch_failed():
        reason = String("could not launch the program (", run.error, ")")
        return
    if run.timed_out:
        reason = String("program ", run.error)
        return
    if run.succeeded():
        reason = "expected the program to fail, but it exited with status 0"
        return
    var termination: String
    if run.signal != 0:
        termination = "was terminated by " + signal_abbrev(run.signal)
    else:
        termination = String("exited with status ", run.exit_code)
    if expectation.run_signal == RUN_SIGNAL_ANY and run.signal == 0:
        reason = String(
            "expected the program to be terminated by a signal, but it ",
            termination,
        )
        return
    if expectation.run_signal > 0 and run.signal != expectation.run_signal:
        reason = String(
            "expected the program to be terminated by ",
            signal_abbrev(expectation.run_signal),
            ", but it ",
            termination,
        )
        return
    var output = run.stdout + "\n" + run.stderr
    for text in expectation.diagnostics:
        if text not in output:
            reason = String(
                'expected the program output to contain "', text, '"'
            )
            return


def known_failure_mismatch(
    expectation: Expectation,
    compile: ProcessResult,
    run: ProcessResult,
    did_run: Bool,
    out reason: String,
):
    """Checks a failed `# KNOWN-FAILURE` source against the known failure.

    Returns an empty string when the failure is the known one, otherwise how
    it differs. Launch failures always fail the check. With
    `KNOWN-FAILURE-OUTPUT` texts, the compile and run output must contain
    each text. Without them, compiler crashes and timeouts fail the check.
    """
    reason = ""
    if compile.launch_failed():
        reason = String("could not launch the compiler (", compile.error, ")")
        return
    if did_run and run.launch_failed():
        reason = String("could not launch the program (", run.error, ")")
        return
    if len(expectation.known_failure_output) > 0:
        var output = compile.stdout + "\n" + compile.stderr
        if did_run:
            output += "\n" + run.stdout + "\n" + run.stderr
        for text in expectation.known_failure_output:
            if text not in output:
                reason = String('output does not contain "', text, '"')
                return
        return
    if not compile.succeeded() and compiler_crashed(compile):
        reason = String("compiler crashed (", compile.error, ")")
    elif did_run and run.timed_out:
        reason = String("program ", run.error)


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
    if compiler_crashed(compile):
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


def compiler_crashed(compile: ProcessResult) -> Bool:
    """Reports whether a failed compile crashed instead of rejecting the source.

    A compiler that exits by signal, with a status other than 1, or with a
    crash report in its output counts as crashed.
    """
    if compile.exit_code != COMPILER_ERROR_EXIT:
        return True
    var output = compile.stdout + "\n" + compile.stderr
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
                guard case .some(offset) = line.find(String(": ", marker)) else:
                    continue
                at = offset + 2
            if start < 0 or at < start:
                start = at
                end = at + marker.byte_length()
                severity = String(candidate)
        if start < 0:
            continue
        for matched in materialize[MATCHED_SEVERITIES]():
            if severity == matched:
                messages.append(String(line[byte=end:].strip()))
