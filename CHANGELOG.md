# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

## [3.6.1] - 2026-12-28

### Added

- A documentation site covering installation, running tests, test kinds,
  and a reference for options, markers, and output. Its example test files
  under `docs/examples/` run on every docs build (`pixi run docs-build`).
- Releases publish a `linux-aarch64` conda package again, built for the
  generic AArch64 CPU.
- Releases are published to the Mojo Forge channel
  (`https://prefix.dev/mojo-forge`) as well as to `tree-d`. The documented
  install command now uses Mojo Forge. An unpinned install from `tree-d` gets
  version 2.3.1, because that channel is layered on `modular-community`.

### Changed

- `README.md` is reduced to an overview and installation and links to the
  documentation site for usage details.

## [3.6.0] - 2026-12-21

### Changed

- `mogo-tester` is built with Mojo 1.3 and its conda packages depend on
  `mojo` and `mojo-compiler` `>=1.3.0,<1.4`, so it can share an environment
  with a Mojo 1.3 project. It still compiles tests with whichever `mojo` is
  first on `PATH`; projects on Mojo 1.2 keep using 3.5.x or a separate
  environment.
- Diagnostics on stderr use the lower-case level names of the Mojo 1.3
  standard library logger, for example `info::: running mojo tests ...`,
  `warning::: ...`, and `error::: application failed: ...`, instead of
  `INFO:::`, `WARNING:::`, and `ERROR:::`.

## [3.5.0] - 2026-12-08

### Added

- `# KNOWN-FAILURE: REASON` comment-header markers keep a test that documents
  unsupported behavior in the run without failing it. A marked test that
  fails prints `result: KNOWN-FAILURE` with the reason and counts
  in a new `known_failures=` summary field instead of `failed_compile` or
  `failed_run`. A marked test that passes fails with a message to remove the
  marker. The marker works with executable, `COMPILE-PASS`, `COMPILE-FAIL`,
  and `RUN-FAIL` tests; a marker without a reason is a header error.
  A compiler crash or a `--run-fail-timeout` kill is not a known failure
  unless `# KNOWN-FAILURE-OUTPUT: TEXT` markers are given; with them, a
  failure is known only when its output contains every TEXT.
  Launch failures and failed effective-target queries always fail the test.

### Changed

- The summary line adds `known_failures=` after `failed_run=`.

## [3.4.0] - 2026-12-03

### Changed

- Compile and run status lines of `COMPILE-FAIL` and `RUN-FAIL` tests label
  the expected failure as a green `XFAIL` instead of a red `FAIL`, and an
  unexpected success as a red `XPASS` instead of a green `PASS`. A run
  killed by `--run-fail-timeout` still prints `FAIL`.
  Summary counts and exit status are unchanged.
- Compile and precompile status lines label a compiler crash, such as a
  signal, an exit status other than `1`, or a crash report, as a red `CRASH`
  instead of `FAIL`.

## [3.3.0] - 2026-12-03

### Added

- `# RUN-FAIL: TEXT` comment-header markers declare run-fail tests: the
  program must terminate abnormally, by a nonzero exit or a signal, and its
  output must contain each TEXT. `# RUN-SIGNAL: SIGNAME` or
  `# RUN-SIGNAL: any` requires termination by that signal or by any signal.
  Run-fail tests run without core dumps and without AddressSanitizer.
- `--run-fail-timeout SECS` kills a run-fail test that runs longer than SECS
  seconds (default 60).
- Run status lines name the terminating signal, such as `signal=SIGABRT`.
- `# MOJO_BUILD_ARGS[PATTERN]: FLAGS` passes FLAGS to `mojo build` only when
  the glob PATTERN matches the file's effective target triple, as reported by
  `mojo build --print-effective-target`. For example,
  `# MOJO_BUILD_ARGS[*-apple-darwin*]: --target-accelerator apple-m1`.

## [3.2.0] - 2026-12-03

### Added

- `# COMPILE-PASS` and `# COMPILE-FAIL: TEXT` comment-header markers declare
  compile-only tests in ordinary `.mojo` files. They are built with
  `--emit object` and not run; a compile-fail test passes only when the
  compiler rejects the file without crashing and an error or note diagnostic
  contains the text.

## [3.1.1] - 2026-11-23

### Fixed

- The `linux-64` package targets `x86-64-v3` instead of the build host's CPU,
  so it no longer crashes on machines without AVX-512.
- Releases upload only the package for the tagged version and fail before
  building when a recipe version does not match the tag.

### Documentation

- Document running `mogo-tester` from a separate Pixi environment to test
  projects on another Mojo version.

## [3.1.0] - 2026-11-23

### Added

- `# MOJO_BUILD_ARGS:` appends compiler flags for an individual test file.

## [3.0.0] - 2026-11-16

### Added

- `--doctests PATH` runs Modo-style doctests (`{doctest="name"}` code blocks)
  from Markdown files and `.mojo` docstrings. Non-global blocks run inside a
  generated `def main() raises:`, and compiler errors point at the
  documentation source.
- `--recursive` discovers `.mojo` files in all subdirectories of directory
  operands, sorted by path.
- `--exclude GLOB` skips discovered test files that match a glob pattern,
  supporting `*`, `?`, `[...]`, and `**`. Excluded files are printed as
  `SKIP PATH`, and unmatched patterns produce a warning. Repeatable.
- The summary line ends with a `skipped=N` field after `elapsed`.
- A warning is logged for each directory operand that contributes no test
  files, even when other operands found tests.

### Changed

- **Breaking:** Rewrote `mogo-tester` in Mojo 1.2. The CLI options, report
  format, and exit status are unchanged. The tool now requires macOS on Apple
  silicon or Linux; Windows and Intel macOS are no longer supported.
- **Breaking:** Releases are distributed only as conda packages on the
  `tree-d` prefix.dev channel, which now depend on `mojo-compiler` from
  `https://conda.modular.com/max`. GitHub Releases no longer attach binary
  archives.
- Ctrl-C now also kills processes started by compile and test processes.
- Version metadata is injected with `-D MOGO_VERSION=...`,
  `-D MOGO_COMMIT=...`, and `-D MOGO_DATE=...` instead of Go linker flags.
- **Breaking:** `# SKIP_ASAN` and `# SKIP_DEBUG` are only recognized in the
  comment header at the top of a file (leading blank or `#` lines).
  `# SKIP_ASAN` was previously recognized anywhere in the file.
- Diagnostics on stderr use the Mojo standard library logger, for example
  `INFO::: running mojo tests ...` and `ERROR::: application failed: ...`,
  instead of Go `slog` key-value records.
- Platform names in ASAN errors use Mojo target triples, such as
  `x86_64-unknown-linux-gnu`.

### Removed

- CodeQL scanning and its README badge. CodeQL cannot analyze Mojo sources.

## [2.3.3] - 2026-06-15

### Fixed

- Prevented conda package artifact directories from being uploaded as GitHub
  Release assets.

## [2.3.2] - 2026-06-15

### Added

- CodeQL scanning and status badge in the README.
- Published tagged releases to the `tree-d` prefix.dev channel.

## [2.3.1] - 2026-06-10

### Changed

- Printed `mojo precompile` command output in the same report block format as
  compile and run output, including captured stderr.

## [2.3.0] - 2026-06-10

### Added

- Allowed one or more test path operands, including direct `.mojo` files and
  mixed directory/file invocations.
- Added a repeatable `--precompile` option that runs `mojo precompile` for
  shared packages before compiling tests.
- Added a `# SKIP_DEBUG` source marker for omitting exact `-g` Mojo build
  arguments on affected files, addressing issue #1.

## [2.2.1] - 2026-06-08

### Changed

- Documented that `clang` is required for AddressSanitizer runtime discovery
  when using `--asan`.
- Expanded the README with installation, usage, output, exit status,
  AddressSanitizer, troubleshooting, and development guidance.
- Added Go doc comments and package documentation for the main application
  flow, argument parsing, runner, reporting, command execution, and
  AddressSanitizer helpers, following the current Go doc comment guide.

## [2.2.0] - 2026-06-05

### Added

- Added AddressSanitizer support for Mojo test runs with the `--asan` flag.
- Added a live progress line for parallel test runs.

## [2.1.0] - 2026-06-05

### Added

- Added PTY-backed test execution output capture for terminal color support.

## [2.0.0] - 2026-06-05

### Added

- Added the initial `mogo-tester` command-line application for discovering,
  compiling, running, and summarizing Mojo tests.
