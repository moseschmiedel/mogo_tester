---
title: "Mogo Tester"
description: "Compile and run Mojo test files, doctests, and compile-only checks with one command."
---

Mogo Tester runs a Mojo test suite in which every test is its own program.
For each `.mojo` file, it compiles the file with `mojo build`, runs the
binary, and prints a result block. After the last result block, Mogo Tester
prints a summary. Test output is terminal-backed: tests run attached to a
terminal, so they print as they would in an interactive terminal.

## Install

```sh
pixi global install \
  --channel https://conda.modular.com/max \
  --channel conda-forge \
  --channel https://prefix.dev/mojo-forge \
  mogo-tester
```

[Mojo Forge](https://prefix.dev/channels/mojo-forge) has the releases after 3.6.0.
To install 3.6.0 or an earlier release, use the channel
`https://prefix.dev/tree-d` instead and pin the version, for example
`mogo-tester==3.6.0`. Without the pin, Pixi installs the outdated version 2.3.1.

The package is available for:

- macOS on Apple silicon
- Linux on x86-64 with AVX2
- Linux on AArch64, in releases after 3.6.0

Releases 3.0.0 to 3.6.0 have no package for Linux on AArch64. To use one of them
on that platform, clone the [repository](https://github.com/moseschmiedel/mogo_tester) and run
`make build` instead. The binary is written to `bin/mogo-tester`.

Mogo Tester compiles tests with the first `mojo` on `PATH`. On Linux,
`mojo build` also needs `cc`.

Mogo Tester's own runtime needs Mojo 1.3, so a Mojo 1.3 project can install
Mogo Tester in the same environment as its compiler. If a project uses another
Mojo version, install Mogo Tester in a separate Pixi environment without the
default feature. Then run `.pixi/envs/<env>/bin/mogo-tester` from the
project's environment so that the project's `mojo` is first on `PATH`.

## Run a test

A test is a Mojo program. It passes when it compiles and `main` returns
normally. Save this example as `tests/test_greeting.mojo`:

{{< example file="first_run/test_greeting.mojo" full=inline >}}

Run the directory:

```sh
mogo-tester tests
```

```text
=== tests/test_greeting.mojo ===
compile command: mojo build -o /tmp/mogo-tester-Hbba3og0/test_greeting-acf0fabf18 tests/test_greeting.mojo
compile: PASS exit=0 duration=465.9ms
compile stdout:
compile stderr:
run: PASS exit=0 duration=35.31ms
run output:
greeting works
result: PASS

Summary: total=1 passed=1 failed_compile=0 failed_run=0 known_failures=0 elapsed=501.451ms skipped=0
```

The command exits with status 0 only when every test passes or is a
[known failure](test-kinds#known-failure-tests).

- [Running tests](usage): selecting files, build arguments, and
  AddressSanitizer.
- [Test kinds](test-kinds): compile-only tests, run-fail tests, known failures,
  and doctests.
- [Reference](reference): options, markers, and output.
