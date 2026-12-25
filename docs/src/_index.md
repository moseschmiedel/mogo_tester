---
title: "Mogo Tester"
description: "Compile and run Mojo test files, doctests, and compile-only checks with one command."
---

Mogo Tester runs a Mojo test suite in which every test is its own program. It
compiles each `.mojo` file with `mojo build`, runs the binary with
terminal-backed output, and prints a result block per file and a summary.

## Install

```sh
pixi global install \
  --channel https://prefix.dev/tree-d \
  --channel https://conda.modular.com/max \
  --channel conda-forge \
  mogo-tester
```

Mogo Tester runs on macOS on Apple silicon and on Linux (x86-64 with AVX2, or
AArch64). It compiles tests with the first `mojo` on `PATH`; on Linux,
`mojo build` also needs `cc`. Its own runtime needs Mojo 1.3, so a Mojo 1.3
project can install it in the same environment as its compiler. A project on
another Mojo version installs it in a separate Pixi environment without the
default feature and runs `.pixi/envs/<env>/bin/mogo-tester` from the project's
environment.

## Run a test

A test is a Mojo program that passes when it compiles and `main` returns
normally. Save this as `tests/test_greeting.mojo`:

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

The command exits with status 0 only when every test passes.

- [Running tests](usage): selecting files, build arguments, and
  AddressSanitizer.
- [Test kinds](test-kinds): compile-only, run-fail, and doctests.
- [Reference](reference): options, markers, and output.
