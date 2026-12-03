"""Command lines for `mojo build` and the options for running test binaries."""

from std.pathlib import Path

from ..cli.args import Config
from ..process.result import CommandOptions
from ..suite.markers import SourceMarkers


def mojo_build_args_for_file(
    args: List[String],
    markers: SourceMarkers,
    target_triple: String = "",
    out result: List[String],
):
    """Returns suite-wide arguments followed by arguments from the file header.

    The `# SKIP_DEBUG` marker drops the exact `-g` suite-wide argument.
    `# MOJO_BUILD_ARGS[PATTERN]:` flags are included when PATTERN matches
    target_triple.
    """
    result = List[String](capacity=len(args) + len(markers.build_args))
    for arg in args:
        if not (markers.skip_debug and arg == "-g"):
            result.append(arg)
    result.extend(markers.build_args_for_target(target_triple))


def compile_command(
    cfg: Config,
    path: Path,
    binary_path: Path,
    markers: SourceMarkers,
    use_asan: Bool,
    target_triple: String = "",
    out argv: List[String],
):
    """Builds the `mojo build` argv for one test file.

    Compile-only sources are built with `--emit object`, so they are not
    linked. target_triple selects the `# MOJO_BUILD_ARGS[PATTERN]:` flags.
    """
    argv = ["mojo", "build"]
    if markers.expectation.compile_only():
        argv.append("--emit")
        argv.append("object")
    argv.extend(
        mojo_build_args_for_file(cfg.mojo_build_args, markers, target_triple)
    )
    if cfg.precompile_import_dir:
        argv.append("-I")
        argv.append(String(cfg.precompile_import_dir.value()))
    if use_asan:
        argv.append("--sanitize")
        argv.append("address")
        argv.extend(cfg.asan_runtime.build_args.copy())
    argv.append("-o")
    argv.append(String(binary_path))
    argv.append(String(path))


def run_options(
    cfg: Config,
    use_asan: Bool,
    run_fail: Bool = False,
    out options: CommandOptions,
):
    """Returns PTY-backed options for a test binary, with the ASAN preload
    variable when needed.

    A run-fail binary is expected to crash, so it runs without core dumps
    and is killed after `cfg.run_fail_timeout` seconds unless that is 0.
    """
    options = CommandOptions.tty()
    if run_fail:
        options.core_dumps = False
        options.timeout_ns = cfg.run_fail_timeout * 1_000_000_000
    if use_asan:
        options.env.set(
            cfg.asan_runtime.preload_var, String(cfg.asan_runtime.lib_path)
        )
