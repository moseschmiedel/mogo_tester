"""Per-file compiler settings in Mojo test sources."""

from std.pathlib import Path

from .expectations import (
    EXPECT_COMPILE_FAIL,
    EXPECT_COMPILE_PASS,
    Expectation,
)
from .exclude import glob_match

comptime HEADER_CHUNK = 512
comptime NEWLINE = Byte(ord("\n"))
comptime BUILD_ARGS_MARKER = "# MOJO_BUILD_ARGS:"
comptime TARGET_BUILD_ARGS_MARKER = "# MOJO_BUILD_ARGS["
comptime COMPILE_PASS_MARKER = "# COMPILE-PASS"
comptime COMPILE_FAIL_MARKER = "# COMPILE-FAIL"
comptime RUN_FAIL_MARKER = "# RUN-FAIL"
comptime RUN_SIGNAL_MARKER = "# RUN-SIGNAL"
comptime KNOWN_FAILURE_MARKER = "# KNOWN-FAILURE"
comptime KNOWN_FAILURE_OUTPUT_MARKER = "# KNOWN-FAILURE-OUTPUT"


@fieldwise_init
struct TargetBuildArgs(Copyable, Movable):
    """Flags from one `# MOJO_BUILD_ARGS[PATTERN]:` line."""

    var pattern: String
    """Glob matched against the file's effective target triple."""
    var args: List[String]
    """Flags passed to `mojo build` when the pattern matches."""
    var position: Int
    """Number of unconditional `build_args` that precede this line."""


@fieldwise_init
struct SourceMarkers(Copyable, Movable):
    """Markers found in the comment header of a test source file."""

    var skip_asan: Bool
    """`# SKIP_ASAN`: build and run this file without AddressSanitizer."""
    var skip_debug: Bool
    """`# SKIP_DEBUG`: drop the exact `-g` build argument for this file."""
    var build_args: List[String]
    """Arguments from `# MOJO_BUILD_ARGS:` lines, in source order."""
    var expectation: Expectation
    """`# COMPILE-PASS`, `# COMPILE-FAIL:`, `# RUN-FAIL:`, `# RUN-SIGNAL:`,
    `# KNOWN-FAILURE:`, and `# KNOWN-FAILURE-OUTPUT:` lines. By default, the
    runner builds the binary and requires it to exit successfully."""
    var target_build_args: List[TargetBuildArgs]
    """`# MOJO_BUILD_ARGS[PATTERN]:` lines, in source order."""
    var build_args_error: String
    """Describes a malformed `# MOJO_BUILD_ARGS[` line; empty when valid."""

    def __init__(out self):
        self = Self(
            False,
            False,
            List[String](),
            Expectation(),
            List[TargetBuildArgs](),
            "",
        )

    def build_args_for_target(self, triple: String, out args: List[String]):
        """Returns the header's flags for the target triple, in header order.

        Unconditional flags are always included; flags from a
        `# MOJO_BUILD_ARGS[PATTERN]:` line only when its glob matches triple.
        """
        args = List[String]()
        var next = 0
        for i in range(len(self.build_args) + 1):
            while (
                next < len(self.target_build_args)
                and self.target_build_args[next].position == i
            ):
                ref marker = self.target_build_args[next]
                if glob_match(marker.pattern, triple):
                    args.extend(marker.args.copy())
                next += 1
            if i < len(self.build_args):
                args.append(self.build_args[i])


def read_markers(path: Path, out result: SourceMarkers):
    """Reads the markers from the comment header of the file at path.

    The comment header is the run of lines at the top of the file that are
    blank or start with `#`. Only that header is read, so the cost does not
    grow with the file size. Unreadable files have no markers.
    """
    result = SourceMarkers()
    _read_header(path, result)
    result.expectation.finish()


def _read_header(path: Path, mut result: SourceMarkers):
    # Keep bytes until a line is complete so a chunk boundary cannot split a
    # UTF-8 sequence before decoding.
    var pending = List[Byte]()
    try:
        with open(path, "r") as f:
            while True:
                var chunk = f.read_bytes(HEADER_CHUNK)
                var at_eof = len(chunk) < HEADER_CHUNK
                pending.extend(Span(chunk))
                var start = 0
                for i in range(len(pending)):
                    if pending[i] != NEWLINE:
                        continue
                    var line = String(from_utf8_lossy=Span(pending)[start:i])
                    if not _apply_header_line(line, result):
                        return
                    start = i + 1
                var rest = List[Byte](Span(pending)[start:])
                if at_eof:
                    _ = _apply_header_line(String(from_utf8_lossy=rest), result)
                    return
                pending = rest^
    except:
        return


def _apply_header_line(raw: String, mut markers: SourceMarkers) -> Bool:
    """Apply a line and return whether it belongs to the comment header."""
    var line = String(raw.strip())
    if line != "" and not line.startswith("#"):
        return False
    _apply_marker(line, markers)
    return True


def _apply_marker(line: String, mut markers: SourceMarkers):
    """Apply one comment-header line to the file's settings."""
    if line.startswith(BUILD_ARGS_MARKER):
        var args = String(line[byte = BUILD_ARGS_MARKER.byte_length() :])
        for field in args.split():
            markers.build_args.append(String(field))
        return
    if line.startswith(TARGET_BUILD_ARGS_MARKER):
        _apply_target_build_args(line, markers)
        return
    if line.startswith(COMPILE_PASS_MARKER):
        markers.expectation.set_kind(EXPECT_COMPILE_PASS)
        var rest = String(line[byte = COMPILE_PASS_MARKER.byte_length() :])
        if String(rest.strip()) != "":
            markers.expectation.error = (
                "# COMPILE-PASS takes no text after the marker"
            )
        return
    if line.startswith(COMPILE_FAIL_MARKER):
        markers.expectation.set_kind(EXPECT_COMPILE_FAIL)
        var rest = String(line[byte = COMPILE_FAIL_MARKER.byte_length() :])
        var diagnostic = String(rest.removeprefix(":").strip())
        if not rest.startswith(":") or diagnostic == "":
            markers.expectation.error = (
                "# COMPILE-FAIL needs a diagnostic: # COMPILE-FAIL: TEXT"
            )
            return
        markers.expectation.diagnostics.append(diagnostic^)
        return
    if line.startswith(RUN_FAIL_MARKER):
        markers.expectation.add_run_fail(
            String(line[byte = RUN_FAIL_MARKER.byte_length() :])
        )
        return
    if line.startswith(RUN_SIGNAL_MARKER):
        markers.expectation.set_run_signal(
            String(line[byte = RUN_SIGNAL_MARKER.byte_length() :])
        )
        return
    # Checked first: `# KNOWN-FAILURE` is a prefix of this marker.
    if line.startswith(KNOWN_FAILURE_OUTPUT_MARKER):
        markers.expectation.add_known_failure_output(
            String(line[byte = KNOWN_FAILURE_OUTPUT_MARKER.byte_length() :])
        )
        return
    if line.startswith(KNOWN_FAILURE_MARKER):
        markers.expectation.set_known_failure(
            String(line[byte = KNOWN_FAILURE_MARKER.byte_length() :])
        )
        return
    if "# SKIP_ASAN" in line:
        markers.skip_asan = True
    if "# SKIP_DEBUG" in line:
        markers.skip_debug = True


def _apply_target_build_args(line: String, mut markers: SourceMarkers):
    """Apply a `# MOJO_BUILD_ARGS[PATTERN]: FLAGS` line.

    The pattern ends at the first `]:`.
    """
    var rest = String(line[byte = TARGET_BUILD_ARGS_MARKER.byte_length() :])
    guard case .some(end) = rest.find("]:") else:
        markers.build_args_error = String(
            "malformed marker, expected # MOJO_BUILD_ARGS[PATTERN]: FLAGS: ",
            line,
        )
        return
    var pattern = String(rest[byte=:end].strip())
    if pattern == "":
        markers.build_args_error = String(
            "empty target pattern in marker: ", line
        )
        return
    var args = List[String]()
    for field in rest[byte = end + 2 :].split():
        args.append(String(field))
    markers.target_build_args.append(
        TargetBuildArgs(pattern^, args^, len(markers.build_args))
    )
