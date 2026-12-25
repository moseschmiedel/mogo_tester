"""Tests for target platforms, `mojo build` command lines, and
AddressSanitizer runtime lookup.
"""

from std.os import makedirs
from std.pathlib import Path
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from mogo_tester.cli.args import Config
from mogo_tester.fs.paths import make_temp_dir, remove_all
from mogo_tester.process.result import CommandOptions, ProcessResult
from mogo_tester.process.run import run_command
from mogo_tester.suite.expectations import EXPECT_COMPILE_FAIL
from mogo_tester.suite.markers import SourceMarkers, TargetBuildArgs
from mogo_tester.toolchain.asan import (
    asan_reported,
    glob_match,
    locate_asan_runtime_with,
    mark_asan_failure,
)
from mogo_tester.toolchain.commands import (
    compile_command,
    mojo_build_args_for_file,
    run_options,
)
from mogo_tester.posix.signals import InterruptGuard
from mogo_tester.toolchain.platform import Platform
from mogo_tester.toolchain.target import (
    TargetResolver,
    effective_target_command,
    parse_effective_target,
    sets_target,
)


def write_script(path: Path, content: String) raises:
    path.write_text(content)
    _ = run_command(["chmod", "+x", String(path)], CommandOptions.plain())


def fake_clang(dir: Path, resource_dir: Path) raises -> String:
    var path = dir / "fake-clang"
    write_script(path, String("#!/bin/sh\necho '", resource_dir, "'\n"))
    return String(path)


def test_platform_uses_target_triples() raises:
    assert_equal(String(Platform.AARCH64_APPLE_MACOSX), "aarch64-apple-macosx")
    assert_equal(String(Platform.X86_64_APPLE_MACOSX), "x86_64-apple-macosx")
    assert_equal(
        String(Platform.X86_64_UNKNOWN_LINUX_GNU), "x86_64-unknown-linux-gnu"
    )
    assert_equal(
        String(Platform.AARCH64_UNKNOWN_LINUX_GNU), "aarch64-unknown-linux-gnu"
    )
    assert_true(Platform.current() == Platform.current())
    assert_false(Platform.AARCH64_APPLE_MACOSX == Platform.X86_64_APPLE_MACOSX)


def test_glob_match() raises:
    assert_true(
        glob_match("libclang_rt.asan*.so", "libclang_rt.asan-x86_64.so")
    )
    assert_true(glob_match("libclang_rt.asan*.so", "libclang_rt.asan.so"))
    assert_false(
        glob_match("libclang_rt.asan*.so", "libclang_rt.asan_static.a")
    )
    assert_true(glob_match("a?c", "abc"))


def test_locate_asan_runtime_macos_arm64() raises:
    var dir = make_temp_dir("mogo-test-")
    makedirs(dir / "res" / "lib" / "darwin")
    var lib = (
        dir / "res" / "lib" / "darwin" / "libclang_rt.asan_osx_dynamic.dylib"
    )
    lib.write_text("")
    var runtime = locate_asan_runtime_with(
        Platform.AARCH64_APPLE_MACOSX, fake_clang(dir, dir / "res")
    )
    assert_equal(runtime.lib_path, lib)
    assert_equal(runtime.preload_var, "DYLD_INSERT_LIBRARIES")
    assert_equal(runtime.build_args, ["--external-libasan", String(lib)])
    remove_all(dir)


def test_locate_asan_runtime_linux_x86_64_picks_first_sorted() raises:
    var dir = make_temp_dir("mogo-test-")
    var lib_dir = dir / "res" / "lib" / "linux"
    makedirs(lib_dir)
    (lib_dir / "libclang_rt.asan-x86_64.so").write_text("")
    (lib_dir / "libclang_rt.asan-a.so").write_text("")
    var runtime = locate_asan_runtime_with(
        Platform.X86_64_UNKNOWN_LINUX_GNU, fake_clang(dir, dir / "res")
    )
    assert_equal(runtime.lib_path, lib_dir / "libclang_rt.asan-a.so")
    assert_equal(runtime.preload_var, "LD_PRELOAD")
    remove_all(dir)


def test_locate_asan_runtime_reports_resource_dir() raises:
    var dir = make_temp_dir("mogo-test-")
    var clang = fake_clang(dir, dir / "res")
    try:
        _ = locate_asan_runtime_with(Platform.X86_64_UNKNOWN_LINUX_GNU, clang)
    except e:
        var message = String(e)
        assert_true(
            "compatible AddressSanitizer runtime not found for"
            " x86_64-unknown-linux-gnu"
            in message
        )
        assert_true(String("Compiler resource dir: ", dir, "/res") in message)
        assert_true("pixi add clang --platform linux-64" in message)
        remove_all(dir)
        return
    raise Error("expected lookup failure")


def test_locate_asan_runtime_rejects_unconfigured_platform() raises:
    try:
        _ = locate_asan_runtime_with(
            Platform.AARCH64_UNKNOWN_LINUX_GNU, "clang"
        )
    except e:
        assert_equal(
            String(e),
            (
                "AddressSanitizer runtime lookup is not configured for"
                " aarch64-unknown-linux-gnu"
            ),
        )
        return
    raise Error("expected failure")


def test_asan_report_marks_failure() raises:
    var r = ProcessResult(
        "==1==ERROR: AddressSanitizer: heap-use-after-free", "", True, 0, 0, ""
    )
    assert_true(asan_reported(r))
    mark_asan_failure(r)
    assert_equal(r.exit_code, 1)
    assert_equal(r.error, "AddressSanitizer error detected")


def test_skip_debug_drops_only_exact_g() raises:
    var args: List[String] = ["-I", "src", "-g", "-D", "X=-g"]
    assert_equal(mojo_build_args_for_file(args, SourceMarkers()), args)
    var markers = SourceMarkers()
    markers.skip_debug = True
    assert_equal(
        mojo_build_args_for_file(args, markers),
        ["-I", "src", "-D", "X=-g"],
    )


def test_per_file_build_args_follow_suite_flags() raises:
    """Forward per-file compiler flags after the suite-wide arguments."""
    var args: List[String] = ["-g", "-D", "ASSERT=all"]
    var markers = SourceMarkers()
    markers.build_args = ["--debug-level", "line-tables"]
    assert_equal(
        mojo_build_args_for_file(args, markers),
        ["-g", "-D", "ASSERT=all", "--debug-level", "line-tables"],
    )
    markers.skip_debug = True
    assert_equal(
        mojo_build_args_for_file(args, markers),
        ["-D", "ASSERT=all", "--debug-level", "line-tables"],
    )


def test_target_build_args_follow_suite_flags() raises:
    var markers = SourceMarkers()
    markers.skip_debug = True
    markers.build_args = ["-D", "A=1"]
    markers.target_build_args.append(
        TargetBuildArgs("*-linux-*", ["--target-accelerator", "sm_80"], 0)
    )
    var args: List[String] = ["-g", "-I", "src"]
    assert_equal(
        mojo_build_args_for_file(args, markers, "x86_64-unknown-linux-gnu"),
        ["-I", "src", "--target-accelerator", "sm_80", "-D", "A=1"],
    )
    assert_equal(
        mojo_build_args_for_file(args, markers, "arm64-apple-darwin27.0.0"),
        ["-I", "src", "-D", "A=1"],
    )


def test_parse_effective_target() raises:
    var output = String(
        "Effective target configuration:\n"
        "  --target-triple arm64-apple-darwin27.0.0\n"
        "  --target-cpu apple-m4\n"
    )
    assert_equal(parse_effective_target(output), "arm64-apple-darwin27.0.0")
    with assert_raises(contains="no --target-triple line"):
        _ = parse_effective_target("  --target-cpu apple-m4\n")
    assert_equal(
        effective_target_command(["-g", "--target-triple", "x"]),
        [
            "mojo",
            "build",
            "--print-effective-target",
            "-g",
            "--target-triple",
            "x",
        ],
    )


def test_sets_target() raises:
    assert_false(sets_target(["-g", "-D", "TARGET=1", "-I", "src"]))
    assert_true(sets_target(["--target-triple", "x86_64-unknown-linux-gnu"]))
    assert_true(sets_target(["--target-cpu=apple-m1"]))
    assert_true(sets_target(["--march", "x86-64"]))
    assert_true(sets_target(["--mcpu", "native"]))


def test_darwin_and_linux_variants_resolve_on_host() raises:
    """Resolve the host triple with the real `mojo build` and select the
    variant for the current platform."""
    var markers = SourceMarkers()
    markers.target_build_args.append(
        TargetBuildArgs("*-apple-darwin*", ["-D", "OS=darwin"], 0)
    )
    markers.target_build_args.append(
        TargetBuildArgs("*-linux-*", ["-D", "OS=linux"], 0)
    )
    var sigint = InterruptGuard()
    var resolver = TargetResolver()
    var host = resolver.resolve(List[String](), sigint)
    assert_true(host.ok(), host.result.error + host.result.stderr)
    var expected = "OS=linux"
    var platform = Platform.current()
    if (
        platform == Platform.AARCH64_APPLE_MACOSX
        or platform == Platform.X86_64_APPLE_MACOSX
    ):
        expected = "OS=darwin"
    assert_equal(markers.build_args_for_target(host.triple), ["-D", expected])
    var linux = resolver.resolve(
        ["--target-triple", "aarch64-unknown-linux-gnu"], sigint
    )
    assert_true(linux.ok(), linux.result.error + linux.result.stderr)
    assert_equal(linux.triple, "aarch64-unknown-linux-gnu")
    assert_equal(
        markers.build_args_for_target(linux.triple), ["-D", "OS=linux"]
    )
    var bogus = resolver.resolve(["--target-triple", "bogus"], sigint)
    assert_false(bogus.ok())
    assert_true(
        "could not determine the effective target triple" in bogus.result.error
    )


def test_compile_command_with_asan_and_precompile() raises:
    var cfg = Config()
    cfg.mojo_build_args = ["-I", "src"]
    cfg.precompile_import_dir = Path("/art")
    cfg.asan_runtime.lib_path = Path("/lib/asan.so")
    cfg.asan_runtime.preload_var = "LD_PRELOAD"
    cfg.asan_runtime.build_args = ["--external-libasan", "/lib/asan.so"]
    assert_equal(
        compile_command(
            cfg, Path("t/a.mojo"), Path("/art/a-123"), SourceMarkers(), True
        ),
        [
            "mojo",
            "build",
            "-I",
            "src",
            "-I",
            "/art",
            "--sanitize",
            "address",
            "--external-libasan",
            "/lib/asan.so",
            "-o",
            "/art/a-123",
            "t/a.mojo",
        ],
    )
    var options = run_options(cfg, True)
    assert_true(options.fake_tty)
    assert_equal(options.env.entries(), ["LD_PRELOAD=/lib/asan.so"])
    assert_equal(len(run_options(cfg, False).env), 0)


def test_compile_only_command_emits_object() raises:
    var cfg = Config()
    var markers = SourceMarkers()
    markers.expectation.kind = EXPECT_COMPILE_FAIL
    assert_equal(
        compile_command(
            cfg, Path("t/a.mojo"), Path("/art/a-123.o"), markers, False
        ),
        ["mojo", "build", "--emit", "object", "-o", "/art/a-123.o", "t/a.mojo"],
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
