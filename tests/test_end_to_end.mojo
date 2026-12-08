"""End-to-end tests for the built binary using a fake `mojo` on PATH.

The binary under test is `$MOGO_TESTER_BIN`, or `bin/mogo-tester`.
"""

from std.os import getenv, listdir, makedirs
from std.os.path import exists, realpath
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from mogo_tester.fs.paths import make_temp_dir, remove_all
from mogo_tester.posix import libc
from mogo_tester.posix.env import Environment
from mogo_tester.process.child import Child
from mogo_tester.process.result import CommandOptions, ProcessResult
from mogo_tester.process.run import poll_children, run_command

comptime FAKE_MOJO = """#!/bin/sh
echo "$*" >> "$MOGO_FAKE_LOG"
cmd=$1
shift
out=""
src=""
print_target=""
triple=arm64-apple-darwin27.0.0
while [ $# -gt 0 ]; do
  case "$1" in
    --print-effective-target) print_target=1; shift ;;
    --target-triple) triple=$2; shift 2 ;;
    -o) out=$2; shift 2 ;;
    -I|-D|--sanitize|--external-libasan|--emit) shift 2 ;;
    -*) shift ;;
    *) src=$1; shift ;;
  esac
done
if [ -n "$print_target" ]; then
  if [ "$triple" = bogus ]; then echo "unknown target triple 'bogus'" >&2; exit 1; fi
  echo "Effective target configuration:"
  echo "  --target-triple $triple"
  exit 0
fi
if [ "$cmd" = precompile ]; then
  if [ -f "$src/FAIL" ]; then echo "precompile broke" >&2; exit 4; fi
  if [ -f "$src/SLOW" ]; then sleep 30; fi
  : > "$out"
  exit 0
fi
if grep -q COMPILE_FAIL "$src"; then echo "fake compile error" >&2; exit 1; fi
if grep -q '^# FAKE-CRASH' "$src"; then echo "Stack dump:" >&2; kill -SEGV $$; fi
if grep -q '^# FAKE-NOTE: ' "$src"; then
  echo "$src:1:1: error: function instantiation failed" >&2
  sed -n "s|^# FAKE-NOTE: |$src:2:1: note: |p" "$src" >&2
  exit 1
fi
if grep -q '^# FAKE-ERROR: ' "$src"; then
  sed -n "s|^# FAKE-ERROR: |$src:1:1: error: |p" "$src" >&2
  exit 1
fi
{ echo '#!/bin/sh'; sed -n 's/^# RUN: //p' "$src"; } > "$out"
chmod +x "$out"
if grep -q '^# FAKE-NOEXEC' "$src"; then chmod -x "$out"; fi
"""


struct Sandbox(Movable):
    var root: String
    var bin: String

    def __init__(out self) raises:
        self.root = String(make_temp_dir("mogo-cli-"))
        makedirs(self.root + "/fake")
        makedirs(self.root + "/tmp")
        makedirs(self.root + "/t")
        write_file(self.root + "/fake/mojo", FAKE_MOJO)
        _ = run_command(
            ["chmod", "+x", self.root + "/fake/mojo"], CommandOptions.plain()
        )
        self.bin = realpath(getenv("MOGO_TESTER_BIN", "bin/mogo-tester"))

    def add_test(self, name: String, body: String) raises:
        write_file(self.root + "/t/" + name, body)

    def options(self) -> CommandOptions:
        var env = Environment()
        env.set("PATH", self.root + "/fake:" + getenv("PATH"))
        env.set("MOGO_FAKE_LOG", self.root + "/log")
        env.set("TMPDIR", self.root + "/tmp")
        return CommandOptions(False, env^)

    def run(self, args: List[String]) -> ProcessResult:
        var argv: List[String] = [self.bin]
        for arg in args:
            argv.append(arg)
        return run_command(argv, self.options())

    def log(self) -> String:
        try:
            with open(self.root + "/log", "r") as f:
                return f.read()
        except:
            return ""

    def artifact_dirs(self) raises -> List[String]:
        return listdir(self.root + "/tmp")

    def __deinit__(deinit self):
        try:
            remove_all(self.root)
        except:
            pass


def write_file(path: String, content: String) raises:
    with open(path, "w") as f:
        f.write(content)


def test_reports_pass_compile_failure_and_run_failure() raises:
    var box = Sandbox()
    box.add_test("a_pass.mojo", "# RUN: echo hello\n")
    box.add_test("b_compile.mojo", "# COMPILE_FAIL\n")
    box.add_test("c_run.mojo", "# RUN: echo boom\n# RUN: exit 2\n")
    var r = box.run(["--no-color", box.root + "/t"])
    assert_equal(r.exit_code, 1)
    assert_true(
        "Summary: total=3 passed=1 failed_compile=1 failed_run=1"
        " known_failures=0 elapsed="
        in r.stdout
    )
    assert_true(
        "compile stderr:\nfake compile error\nexit status 1\nrun:"
        " SKIPPED\nresult: FAIL"
        in r.stdout
    )
    assert_true("compile: FAIL exit=1 " in r.stdout)
    assert_true("run: FAIL exit=2" in r.stdout)
    assert_true("run output:\nboom\nresult: FAIL" in r.stdout)
    assert_true("run output:\nhello\nresult: PASS" in r.stdout)
    assert_false("\x1b[" in r.stdout)
    assert_true("PROGRESS [3/3]\n" in r.stdout)
    assert_true(
        "ERROR::: application failed: test run failed: 1 compile failure(s),"
        " 1 run failure(s)"
        in r.stderr
    )
    assert_true("INFO::: running mojo tests paths=[" in r.stderr)
    assert_equal(len(box.artifact_dirs()), 0)


def test_compile_pass_and_compile_fail_with_executable_tests() raises:
    var box = Sandbox()
    box.add_test("a_run.mojo", "# RUN: echo ran\n")
    box.add_test("b_pass.mojo", "# COMPILE-PASS\n")
    box.add_test(
        "c_fail.mojo", "# COMPILE-FAIL: bad type\n# FAKE-ERROR: bad type\n"
    )
    box.add_test("d_succeeds.mojo", "# COMPILE-FAIL: bad type\n")
    box.add_test(
        "e_other.mojo", "# COMPILE-FAIL: bad type\n# FAKE-ERROR: other\n"
    )
    box.add_test("f_crash.mojo", "# COMPILE-FAIL: bad type\n# FAKE-CRASH\n")
    box.add_test("g_broken.mojo", "# COMPILE-PASS\n# FAKE-ERROR: oops\n")
    box.add_test(
        "h_note.mojo", "# COMPILE-FAIL: bad type\n# FAKE-NOTE: bad type\n"
    )
    var r = box.run(["--no-color", box.root + "/t"])
    assert_equal(r.exit_code, 1)
    assert_true(
        "Summary: total=8 passed=4 failed_compile=4 failed_run=0" in r.stdout
    )
    assert_true("run output:\nran\nresult: PASS" in r.stdout)
    assert_true(
        'expect: COMPILE-FAIL "bad type"\ncompile command: mojo build'
        " --emit object -o "
        in r.stdout
    )
    assert_true("compile: XPASS exit=0 " in r.stdout)
    assert_true("compile: XFAIL exit=1 " in r.stdout)
    assert_true("compile: CRASH exit=-1 signal=SIGSEGV " in r.stdout)
    assert_true(
        "run: SKIPPED\ncheck: FAIL expected a compiler error, but compilation"
        " succeeded\nresult: FAIL"
        in r.stdout
    )
    assert_true(
        'check: FAIL expected a compiler error or note containing "bad type"'
        in r.stdout
    )
    assert_true("check: FAIL compiler crashed (signal: " in r.stdout)
    assert_true("check: FAIL expected compilation to succeed" in r.stdout)
    assert_equal(r.stdout.count("check: PASS"), 3)
    # Only the executable test is built without `--emit object`.
    var log = box.log()
    assert_equal(log.count("--emit object"), 7)
    assert_equal(log.count("build "), 8)


def test_run_fail_tests_with_executable_tests() raises:
    var box = Sandbox()
    box.add_test("a_run.mojo", "# RUN: echo ran\n")
    box.add_test(
        "b_abort.mojo",
        (
            "# RUN-FAIL: use after free\n# RUN-SIGNAL: SIGABRT\n"
            "# RUN: echo use after free >&2\n"
            # Core dumps are disabled for the expected crash.
            "# RUN: echo core=$(ulimit -c)\n"
            "# RUN: kill -ABRT $$\n"
        ),
    )
    box.add_test(
        "c_exit.mojo",
        "# RUN-FAIL: bad input\n# RUN: echo bad input\n# RUN: exit 3\n",
    )
    box.add_test(
        "d_any.mojo",
        "# RUN-FAIL: x\n# RUN-SIGNAL: any\n# RUN: echo x; kill -SEGV $$\n",
    )
    box.add_test("e_zero.mojo", "# RUN-FAIL: x\n# RUN: echo x\n")
    box.add_test("f_text.mojo", "# RUN-FAIL: x\n# RUN: echo y; exit 1\n")
    box.add_test(
        "g_any_exit.mojo",
        "# RUN-FAIL: x\n# RUN-SIGNAL: any\n# RUN: echo x; exit 1\n",
    )
    box.add_test(
        "h_wrong_signal.mojo",
        "# RUN-FAIL: x\n# RUN-SIGNAL: SIGABRT\n# RUN: echo x; kill -SEGV $$\n",
    )
    box.add_test("i_build.mojo", "# RUN-FAIL: x\n# COMPILE_FAIL\n")
    box.add_test("j_launch.mojo", "# RUN-FAIL: x\n# FAKE-NOEXEC\n")
    box.add_test(
        "k_timeout.mojo", "# RUN-FAIL: x\n# RUN: echo x; sleep 30 & wait\n"
    )
    box.add_test("l_invalid.mojo", "# RUN-FAIL: x\n# COMPILE-PASS\n")
    box.add_test("m_excluded.mojo", "# RUN-FAIL: x\n")
    var r = box.run(
        [
            "--no-color",
            "--run-fail-timeout",
            "1",
            "--exclude",
            "m_*.mojo",
            box.root + "/t",
        ]
    )
    assert_equal(r.exit_code, 1)
    assert_true(
        "Summary: total=12 passed=4 failed_compile=2 failed_run=6" in r.stdout
    )
    assert_true("skipped=1\n" in r.stdout)
    assert_true("SKIP " in r.stdout and "m_excluded.mojo" in r.stdout)
    assert_true(
        'expect: RUN-FAIL "use after free" RUN-SIGNAL SIGABRT\n' in r.stdout
    )
    assert_true("run: XFAIL exit=-1 signal=SIGABRT duration=" in r.stdout)
    assert_true("run: XFAIL exit=3 duration=" in r.stdout)
    assert_true("run: XPASS exit=0 duration=" in r.stdout)
    assert_true("core=0\n" in r.stdout)
    assert_equal(r.stdout.count("check: PASS"), 3)
    assert_true("run output:\nran\nresult: PASS" in r.stdout)
    assert_true(
        "check: FAIL expected the program to fail, but it exited with status 0"
        in r.stdout
    )
    assert_true(
        'check: FAIL expected the program output to contain "x"' in r.stdout
    )
    assert_true(
        "check: FAIL expected the program to be terminated by a signal, but it"
        " exited with status 1"
        in r.stdout
    )
    assert_true(
        "check: FAIL expected the program to be terminated by SIGABRT, but it"
        " was terminated by SIGSEGV"
        in r.stdout
    )
    assert_true("check: FAIL build failed (exit status 1)" in r.stdout)
    assert_true("run: XFAIL exit=-1 duration=" in r.stdout)
    assert_true("check: FAIL could not launch the program (" in r.stdout)
    assert_true("check: FAIL program timed out after 1s" in r.stdout)
    assert_true("run: FAIL exit=-1 timed-out duration=" in r.stdout)
    assert_true(
        "check: FAIL invalid marker: both # COMPILE-PASS and # RUN-FAIL are"
        " present"
        in r.stdout
    )
    # Only the invalid file is built as an object; run-fail tests link.
    var log = box.log()
    assert_equal(log.count("--emit object"), 1)
    assert_equal(log.count("build "), 12)


def test_known_failures_do_not_fail_the_run() raises:
    var box = Sandbox()
    box.add_test("a_run.mojo", "# RUN: echo ran\n")
    box.add_test(
        "b_exec.mojo",
        "# KNOWN-FAILURE: see #1\n# RUN: echo broken\n# RUN: exit 2\n",
    )
    box.add_test(
        "c_compile_pass.mojo",
        "# COMPILE-PASS\n# KNOWN-FAILURE: see #2\n# FAKE-ERROR: oops\n",
    )
    box.add_test(
        "d_compile_fail.mojo",
        "# COMPILE-FAIL: bad type\n# KNOWN-FAILURE: see #3\n",
    )
    box.add_test(
        "e_run_fail.mojo", "# RUN-FAIL: boom\n# KNOWN-FAILURE: see #4\n"
    )
    box.add_test("f_excluded.mojo", "# KNOWN-FAILURE: see #5\n")
    var r = box.run(["--no-color", "--exclude", "f_*.mojo", box.root + "/t"])
    assert_equal(r.exit_code, 0)
    assert_true(
        "Summary: total=5 passed=1 failed_compile=0 failed_run=0"
        " known_failures=4 elapsed="
        in r.stdout
    )
    assert_true("skipped=1\n" in r.stdout)
    # The step labels and checks keep the underlying failure visible.
    assert_true(
        "run: FAIL exit=2 duration=" in r.stdout
        and "run output:\nbroken\nresult: KNOWN-FAILURE see #1\n" in r.stdout
    )
    assert_true(
        "check: FAIL expected compilation to succeed\nresult: KNOWN-FAILURE"
        " see #2\n"
        in r.stdout
    )
    assert_true("compile: XPASS exit=0 " in r.stdout)
    assert_true(
        "check: FAIL expected a compiler error, but compilation succeeded\n"
        "result: KNOWN-FAILURE see #3\n"
        in r.stdout
    )
    assert_true("run: XPASS exit=0 " in r.stdout)
    assert_true(
        "check: FAIL expected the program to fail, but it exited with status"
        " 0\nresult: KNOWN-FAILURE see #4\n"
        in r.stdout
    )
    assert_false("application failed" in r.stderr)


def test_known_failure_that_passes_fails_the_run() raises:
    var box = Sandbox()
    box.add_test("a_exec.mojo", "# KNOWN-FAILURE: see #1\n# RUN: echo ok\n")
    box.add_test(
        "b_compile_fail.mojo",
        (
            "# COMPILE-FAIL: bad type\n# KNOWN-FAILURE: see #2\n"
            "# FAKE-ERROR: bad type\n"
        ),
    )
    box.add_test("c_bare.mojo", "# KNOWN-FAILURE\n# RUN: exit 1\n")
    var r = box.run(["--no-color", box.root + "/t"])
    assert_equal(r.exit_code, 1)
    assert_true(
        "Summary: total=3 passed=0 failed_compile=2 failed_run=1"
        " known_failures=0 elapsed="
        in r.stdout
    )
    assert_true(
        "run output:\nok\nresult: FAIL passed despite # KNOWN-FAILURE; remove"
        " the marker\n"
        in r.stdout
    )
    assert_true(
        "check: PASS\nresult: FAIL passed despite # KNOWN-FAILURE; remove the"
        " marker\n"
        in r.stdout
    )
    # A marker without a reason is a header error, not a known failure.
    assert_true(
        "check: FAIL invalid marker: # KNOWN-FAILURE needs a reason: #"
        " KNOWN-FAILURE: REASON\nresult: FAIL\n"
        in r.stdout
    )
    assert_true(
        "test run failed: 2 compile failure(s), 1 run failure(s)" in r.stderr
    )


def test_known_failure_cannot_mask_compiler_launch_failure() raises:
    var box = Sandbox()
    box.add_test("a.mojo", "# KNOWN-FAILURE: gap\n")
    write_file(box.root + "/fake/mojo", "#!" + box.root + "/missing-shell\n")
    var r = box.run(["--no-color", box.root + "/t"])
    assert_equal(r.exit_code, 1, r.stdout + r.stderr)
    assert_true(
        "failed_compile=1 failed_run=0 known_failures=0" in r.stdout, r.stdout
    )
    assert_true("could not launch the compiler (" in r.stdout)


def test_known_failure_cannot_mask_program_launch_failure() raises:
    var box = Sandbox()
    box.add_test("a.mojo", "# KNOWN-FAILURE: gap\n# FAKE-NOEXEC\n")
    var r = box.run(["--no-color", box.root + "/t"])
    assert_equal(r.exit_code, 1, r.stdout)
    assert_true("failed_compile=0 failed_run=1 known_failures=0" in r.stdout)
    assert_true("could not launch the program (" in r.stdout)


def test_known_failure_that_fails_differently_fails_the_run() raises:
    var box = Sandbox()
    box.add_test("a_crash.mojo", "# KNOWN-FAILURE: see #1\n# FAKE-CRASH\n")
    box.add_test(
        "b_pinned_crash.mojo",
        (
            "# KNOWN-FAILURE: see #2\n# KNOWN-FAILURE-OUTPUT: Stack dump\n"
            "# FAKE-CRASH\n"
        ),
    )
    box.add_test(
        "c_pinned_run.mojo",
        (
            "# KNOWN-FAILURE: see #3\n# KNOWN-FAILURE-OUTPUT: unsupported\n"
            "# RUN: echo unsupported; exit 1\n"
        ),
    )
    box.add_test(
        "d_other_output.mojo",
        (
            "# KNOWN-FAILURE: see #4\n# KNOWN-FAILURE-OUTPUT: unsupported\n"
            "# RUN: echo segfault; exit 1\n"
        ),
    )
    var r = box.run(["--no-color", box.root + "/t"])
    assert_equal(r.exit_code, 1)
    assert_true(
        "Summary: total=4 passed=0 failed_compile=1 failed_run=1"
        " known_failures=2 elapsed="
        in r.stdout
    )
    assert_true(
        "result: FAIL failed differently than the known failure: compiler"
        " crashed (signal: "
        in r.stdout
    )
    assert_true("result: KNOWN-FAILURE see #2\n" in r.stdout)
    assert_true("result: KNOWN-FAILURE see #3\n" in r.stdout)
    assert_true(
        "result: FAIL failed differently than the known failure: output does"
        ' not contain "unsupported"\n'
        in r.stdout
    )


comptime PLATFORM_VARIANTS = """# MOJO_BUILD_ARGS: -D A=1
# MOJO_BUILD_ARGS[*-apple-darwin*]: --target-accelerator apple-m1
# MOJO_BUILD_ARGS[*-linux-*]: --target-accelerator sm_80
"""


def _count(text: String, needle: String) -> Int:
    return len(text.split(needle)) - 1


def test_target_build_args_select_by_effective_target() raises:
    var box = Sandbox()
    box.add_test("a_host.mojo", PLATFORM_VARIANTS + "# RUN: echo host\n")
    box.add_test("b_host_too.mojo", PLATFORM_VARIANTS + "# COMPILE-PASS\n")
    box.add_test(
        "c_linux.mojo",
        "# MOJO_BUILD_ARGS: --target-triple x86_64-unknown-linux-gnu\n"
        + PLATFORM_VARIANTS
        + "# COMPILE-PASS\n",
    )
    box.add_test("d_plain.mojo", "# MOJO_BUILD_ARGS: -D A=1\n# RUN: true\n")
    var r = box.run(["--no-color", "--parallel", "1", box.root + "/t"])
    assert_equal(r.exit_code, 0, r.stdout)
    assert_true(
        "compile command: mojo build -D A=1 --target-accelerator apple-m1 -o "
        in r.stdout
    )
    assert_true(
        "compile command: mojo build --emit object -D A=1"
        " --target-accelerator apple-m1 -o "
        in r.stdout
    )
    assert_true(
        "compile command: mojo build --emit object --target-triple"
        " x86_64-unknown-linux-gnu -D A=1 --target-accelerator sm_80 -o "
        in r.stdout
    )
    assert_true("compile command: mojo build -D A=1 -o " in r.stdout)
    assert_equal(_count(r.stdout, "--target-accelerator"), 3)
    # One run-wide query, reused by both host files, plus one for the file
    # that sets its own target triple.
    var log = box.log()
    assert_equal(_count(log, "build --print-effective-target"), 2)
    assert_true(
        "build --print-effective-target --target-triple"
        " x86_64-unknown-linux-gnu -D A=1\n"
        in log
    )
    assert_true("build --print-effective-target\n" in log)


def test_suite_wide_target_triple_selects_target_build_args() raises:
    var box = Sandbox()
    box.add_test("a.mojo", PLATFORM_VARIANTS + "# RUN: true\n")
    var r = box.run(
        [
            "--no-color",
            "--mojo-build-arg",
            "--target-triple",
            "--mojo-build-arg",
            "aarch64-unknown-linux-gnu",
            box.root + "/t",
        ]
    )
    assert_equal(r.exit_code, 0, r.stdout)
    assert_true("-D A=1 --target-accelerator sm_80 -o " in r.stdout)
    assert_false("apple-m1" in r.stdout)


def test_target_build_args_fail_when_target_is_unknown() raises:
    var box = Sandbox()
    box.add_test(
        "a.mojo", PLATFORM_VARIANTS + "# KNOWN-FAILURE: gap\n# RUN: true\n"
    )
    box.add_test(
        "b.mojo",
        PLATFORM_VARIANTS
        + "# COMPILE-PASS\n# KNOWN-FAILURE: gap\n"
        "# KNOWN-FAILURE-OUTPUT: unknown target triple\n",
    )
    box.add_test("c.mojo", "# MOJO_BUILD_ARGS[]: -g\n# RUN: true\n")
    box.add_test("d.mojo", "# MOJO_BUILD_ARGS[*-linux-*: -g\n# RUN-FAIL: x\n")
    var r = box.run(
        [
            "--no-color",
            "--mojo-build-args",
            "--target-triple bogus",
            box.root + "/t",
        ]
    )
    assert_equal(r.exit_code, 1)
    assert_true(
        "Summary: total=4 passed=0 failed_compile=4 failed_run=0"
        " known_failures=0"
        in r.stdout
    )
    assert_true(
        "compile command: mojo build --print-effective-target --target-triple"
        " bogus\n"
        in r.stdout
    )
    assert_true(
        "unknown target triple 'bogus'\ncould not determine the effective"
        " target triple: exit status 1\n"
        in r.stdout
    )
    assert_true(
        "check: FAIL could not determine the effective target triple: exit"
        " status 1\n"
        in r.stdout
    )
    assert_true(
        "empty target pattern in marker: # MOJO_BUILD_ARGS[]: -g\n" in r.stdout
    )
    assert_true(
        "check: FAIL malformed marker, expected # MOJO_BUILD_ARGS[PATTERN]:"
        " FLAGS: # MOJO_BUILD_ARGS[*-linux-*: -g\n"
        in r.stdout
    )
    assert_equal(_count(box.log(), "--print-effective-target"), 1)
    assert_false(" -o " in box.log())


def test_runs_doctests_without_test_paths() raises:
    var box = Sandbox()
    makedirs(box.root + "/docs/nested")
    makedirs(box.root + "/docs/.hidden")
    write_file(
        box.root + "/docs/guide.md",
        (
            '```mojo {doctest="ok" global=true}\n'
            "# RUN: echo doc-ok\n"
            "```\n"
            '```mojo {doctest="ok"}\n'
            "print(1)\n"
            "```\n"
            '```mojo {doctest="clash" global=true}\n'
            "def main():\n"
            "    pass\n"
            "```\n"
            '```mojo {doctest="clash"}\n'
            "main()\n"
            "```\n"
        ),
    )
    write_file(
        box.root + "/docs/nested/lib.mojo",
        (
            'def f():\n    """Doc.\n\n    ```mojo {doctest="broken"'
            ' global=true}\n    # COMPILE_FAIL\n    ```\n    """\n'
            "    pass\n"
        ),
    )
    write_file(
        box.root + "/docs/.hidden/skip.md",
        '```mojo {doctest="hidden" global=true}\n# COMPILE_FAIL\n```\n',
    )
    var r = box.run(["--no-color", "--doctests", box.root + "/docs"])
    assert_equal(r.exit_code, 1)
    assert_true(
        "Summary: total=3 passed=1 failed_compile=2 failed_run=0" in r.stdout
    )
    var docs = box.root + "/docs"
    assert_true("=== " + docs + "/guide.md:1#ok ===" in r.stdout)
    assert_true("run output:\ndoc-ok\nresult: PASS" in r.stdout)
    assert_true("=== " + docs + "/guide.md:7#clash ===" in r.stdout)
    assert_true("doctest: global blocks define `def main`" in r.stdout)
    assert_true("=== " + docs + "/nested/lib.mojo:4#broken ===" in r.stdout)
    assert_false("hidden" in r.stdout)
    var log = box.log()
    assert_true("/doctests/guide.md_ok-" in log)
    assert_false("clash" in log)
    assert_equal(len(box.artifact_dirs()), 0)


def test_doctests_combine_with_tests_and_require_doctests() raises:
    var box = Sandbox()
    makedirs(box.root + "/docs")
    box.add_test("a.mojo", "# RUN: true\n")
    var empty_dir = box.run(["--doctests", box.root + "/docs"])
    assert_equal(empty_dir.exit_code, 1)
    assert_true("no doctests found in " in empty_dir.stderr)

    write_file(box.root + "/docs/empty.md", "No doctests here.\n")
    var none = box.run(["--doctests", box.root + "/docs", box.root + "/t"])
    assert_equal(none.exit_code, 1)
    assert_true("no doctests found in " in none.stderr)

    write_file(
        box.root + "/docs/one.md",
        '```mojo {doctest="x" global=true}\n# RUN: true\n```\n',
    )
    var both = box.run(
        ["--no-color", "--doctests", box.root + "/docs", box.root + "/t"]
    )
    assert_equal(both.exit_code, 0)
    assert_true("Summary: total=2 passed=2" in both.stdout)

    var missing = box.run(["--doctests", box.root + "/nope"])
    assert_equal(missing.exit_code, 1)
    assert_true("no such file or directory" in missing.stderr)


def test_all_passing_exits_zero_with_colors() raises:
    var box = Sandbox()
    box.add_test("ok.mojo", "# RUN: echo fine\n")
    var r = box.run([box.root + "/t/ok.mojo", "--mojo-build-args", "-I src"])
    assert_equal(r.exit_code, 0)
    assert_true("\x1b[32mPASS\x1b[0m" in r.stdout)
    assert_true("build -I src -o " in box.log())


def test_binary_sees_tty_and_build_does_not() raises:
    var box = Sandbox()
    box.add_test(
        "tty.mojo",
        (
            "# RUN: [ -t 1 ] && echo out-tty\n# RUN: [ -t 2 ] && echo err-tty"
            " >&2\n# RUN: true\n"
        ),
    )
    var r = box.run(["--no-color", box.root + "/t"])
    assert_equal(r.exit_code, 0)
    assert_true("run output:\nout-tty\nerr-tty\n" in r.stdout)
    assert_true("compile stdout:\ncompile stderr:\n" in r.stdout)


def test_precompiles_modules_before_building_tests() raises:
    var box = Sandbox()
    makedirs(box.root + "/pkg/shared")
    box.add_test("a.mojo", "# RUN: true\n")
    var r = box.run(
        [
            "--no-color",
            "--precompile",
            box.root + "/pkg/shared/",
            box.root + "/t",
        ]
    )
    assert_equal(r.exit_code, 0)
    var lines = box.log().splitlines()
    assert_equal(len(lines), 2)
    assert_true(lines[0].startswith("precompile -o "))
    assert_true(lines[0].endswith("/shared.mojoc " + box.root + "/pkg/shared/"))
    assert_true(
        lines[1].startswith("build -I " + box.root + "/tmp/mogo-tester-")
    )
    assert_true(
        "=== precompile "
        + box.root
        + "/pkg/shared/ ===\nprecompile command: mojo precompile -o "
        in r.stdout
    )


def test_rejects_duplicate_precompile_basenames() raises:
    var box = Sandbox()
    box.add_test("a.mojo", "# RUN: true\n")
    var r = box.run(
        [
            "--precompile",
            "x/shared",
            "--precompile",
            "y/shared",
            box.root + "/t",
        ]
    )
    assert_equal(r.exit_code, 1)
    assert_true(
        'precompile package basename "shared" is used by both x/shared and'
        " y/shared"
        in r.stderr
    )
    assert_equal(box.log(), "")


def test_stops_when_precompile_fails() raises:
    var box = Sandbox()
    makedirs(box.root + "/pkg")
    write_file(box.root + "/pkg/FAIL", "")
    box.add_test("a.mojo", "# RUN: true\n")
    var r = box.run(
        ["--no-color", "--precompile", box.root + "/pkg", box.root + "/t"]
    )
    assert_equal(r.exit_code, 1)
    assert_true(
        "precompile module " + box.root + "/pkg: exit status 4" in r.stderr
    )
    assert_true("precompile output:\nprecompile broke\n" in r.stdout)
    assert_false("build" in box.log())
    assert_equal(len(box.artifact_dirs()), 0)


def test_keep_artifacts_retains_directory() raises:
    var box = Sandbox()
    box.add_test("a.mojo", "# RUN: true\n")
    var r = box.run(["--keep-artifacts", box.root + "/t"])
    assert_equal(r.exit_code, 0)
    var dirs = box.artifact_dirs()
    assert_equal(len(dirs), 1)
    assert_true(
        String("artifacts: ", box.root, "/tmp/", dirs[0], "\n") in r.stdout
    )
    var artifact_dir = box.root + "/tmp/" + dirs[0]
    assert_equal(len(listdir(artifact_dir)), 1)
    _ = box^  # Keep the sandbox alive until the directory has been checked.


def test_honors_parallel_limit() raises:
    var box = Sandbox()
    for name in ["a.mojo", "b.mojo", "c.mojo"]:
        box.add_test(name, "# RUN: sleep 0.1\n")
    var r = box.run(["--parallel", "1", box.root + "/t"])
    assert_equal(r.exit_code, 0)
    for line in r.stdout.splitlines():
        if "PROGRESS" in line:
            assert_true(line.count(".mojo") <= 1, String(line))


def test_test_with_background_process_finishes() raises:
    var box = Sandbox()
    box.add_test("bg.mojo", "# RUN: echo started\n# RUN: sleep 30 &\n")
    var r = box.run(["--no-color", box.root + "/t"])
    assert_equal(r.exit_code, 0)
    assert_true("run output:\nstarted\nresult: PASS" in r.stdout)
    assert_true(r.duration_ns < 20_000_000_000, "run waited for the descendant")


def test_runs_with_low_descriptor_limit() raises:
    var box = Sandbox()
    box.add_test("a.mojo", "# RUN: echo ok\n")
    var argv: List[String] = [
        "sh",
        "-c",
        'ulimit -n 64 && exec "$0" "$@"',
        box.bin,
        "--no-color",
        box.root + "/t",
    ]
    var r = run_command(argv, box.options())
    assert_equal(r.exit_code, 0, r.stdout + r.stderr)
    assert_true("result: PASS" in r.stdout)
    _ = box^  # Keep the sandbox alive until the child has finished.


def test_recursive_discovery_and_empty_dir_warning() raises:
    var box = Sandbox()
    makedirs(box.root + "/t/nested/deep")
    makedirs(box.root + "/smoke")
    box.add_test("nested/deep/a.mojo", "# RUN: true\n")
    write_file(box.root + "/smoke/b.mojo", "# RUN: true\n")
    var plain = box.run(["--no-color", box.root + "/t", box.root + "/smoke"])
    assert_equal(plain.exit_code, 0)
    assert_true("Summary: total=1 " in plain.stdout)
    assert_true(
        String(
            "WARNING::: no .mojo files found in ",
            box.root,
            "/t (use --recursive to search subdirectories)",
        )
        in plain.stderr
    )
    var deep = box.run(["--no-color", "--recursive", box.root + "/t"])
    assert_equal(deep.exit_code, 0)
    assert_true("Summary: total=1 passed=1 " in deep.stdout)
    assert_true("/t/nested/deep/a.mojo ===" in deep.stdout)
    assert_false("WARNING" in deep.stderr)


def test_exclude_skips_files_and_warns_on_unmatched() raises:
    var box = Sandbox()
    box.add_test("a_ok.mojo", "# RUN: true\n")
    box.add_test("b_broken.mojo", "# COMPILE_FAIL\n")
    box.add_test("c_broken.mojo", "# RUN: exit 3\n")
    var r = box.run(
        [
            "--no-color",
            "--exclude",
            "b_broken.mojo",
            "--exclude",
            box.root + "/t/c_*.mojo",
            "--exclude",
            "gone.mojo",
            box.root + "/t",
        ]
    )
    assert_equal(r.exit_code, 0, r.stdout + r.stderr)
    assert_true("SKIP " + box.root + "/t/b_broken.mojo\n" in r.stdout)
    assert_true("SKIP " + box.root + "/t/c_broken.mojo\n" in r.stdout)
    assert_true(
        "Summary: total=1 passed=1 failed_compile=0 failed_run=0"
        " known_failures=0 elapsed="
        in r.stdout
    )
    assert_true(" skipped=2\n" in r.stdout)
    assert_false("broken" in box.log())
    assert_true(
        "WARNING::: --exclude pattern gone.mojo matched no test files"
        in r.stderr
    )


def test_version_and_help() raises:
    var box = Sandbox()
    var version = box.run(["--version"])
    assert_equal(version.exit_code, 0)
    assert_true(version.stdout.startswith("mogo-tester "))
    var help = box.run(["--help"])
    assert_equal(help.exit_code, 0)
    assert_true(
        help.stdout.startswith(
            "Usage: mogo-tester [OPTION...] [TEST-PATH...]\n"
        )
    )


def test_interrupt_kills_tests_and_cleans_up() raises:
    var box = Sandbox()
    box.add_test("slow.mojo", "# RUN: sleep 30\n")
    var children = List[Child]()
    children.append(
        Child([box.bin, "--no-color", box.root + "/t"], box.options())
    )
    var polls = 0
    var sent = False
    while poll_children(children, 100):
        polls += 1
        if not sent and polls >= 10:
            _ = libc.kill(children[0].pid, libc.SIGINT)
            sent = True
        assert_true(polls < 100, "mogo-tester did not stop after SIGINT")
    var r = children[0].result()
    assert_equal(r.exit_code, 1)
    assert_true("ERROR::: application failed: interrupted" in r.stderr)
    assert_true("run: FAIL exit=-1" in r.stdout)
    assert_true("signal: killed" in r.stdout)
    assert_equal(len(box.artifact_dirs()), 0)


def test_interrupt_during_precompile() raises:
    var box = Sandbox()
    makedirs(box.root + "/pkg")
    write_file(box.root + "/pkg/SLOW", "")
    box.add_test("a.mojo", "# RUN: true\n")
    var children = List[Child]()
    children.append(
        Child(
            [box.bin, "--precompile", box.root + "/pkg", box.root + "/t"],
            box.options(),
        )
    )
    var polls = 0
    while poll_children(children, 100):
        polls += 1
        if polls == 10:
            _ = libc.kill(children[0].pid, libc.SIGINT)
        assert_true(polls < 100, "mogo-tester did not stop after SIGINT")
    var r = children[0].result()
    assert_equal(r.exit_code, 1)
    assert_true("ERROR::: application failed: interrupted" in r.stderr)
    assert_false("build" in box.log())
    assert_equal(len(box.artifact_dirs()), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
