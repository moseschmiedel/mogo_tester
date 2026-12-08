---
title: "Test kinds"
weight: 20
---

A plain test file passes when it compiles and runs to a zero exit status.
Header markers turn it into one of the following kinds. Invalid marker
combinations fail without running; see the [reference](../reference#markers).

## Compile-only tests

`# COMPILE-PASS` passes when the file compiles:

{{< example file="compile_only/compile_pass.mojo" full=inline >}}

`# COMPILE-FAIL: TEXT` passes when an `error:` or `note:` diagnostic contains
`TEXT`, matched literally. Repeat the marker to require several texts.

{{< example file="compile_only/compile_fail.mojo" full=inline >}}

Compile-only tests are built with `--emit object`, so they need no `main` and
never run. A compiler crash (a signal, an exit status other than 1, or a crash
report) fails a compile-fail test.

## Run-fail tests

`# RUN-FAIL: TEXT` passes when the program terminates abnormally and its
output contains every `TEXT`:

{{< example file="run_fail/abort.mojo" full=inline >}}

Without `# RUN-SIGNAL`, a nonzero exit also counts. `# RUN-SIGNAL: any`
requires a signal; `# RUN-SIGNAL: SIGABRT` requires that signal. Use `any`
for `abort()`, whose signal differs between targets. A run-fail test is
killed after `--run-fail-timeout` seconds (default 60) and runs without core
dumps.

## Known-failure tests

`# KNOWN-FAILURE: REASON` keeps a test for unsupported behavior in the suite
without failing the run. The reason is typically a link to the tracking
issue. The file is built and run as usual; when it fails, the result is
`KNOWN-FAILURE` with the reason and it counts in `known_failures` instead of
`failed_compile` or `failed_run`:

{{< example file="known_failure/unsupported.mojo" full=inline >}}

Without further markers, any failure counts except a compiler crash or a
`--run-fail-timeout` kill. `# KNOWN-FAILURE-OUTPUT: TEXT` pins the failure to
its cause: the compile and run output must contain every `TEXT`, which can
also match a crash or timeout. Launch failures and failed effective-target
queries always fail the test.

A marked test that passes fails with
`passed despite # KNOWN-FAILURE; remove the marker`. The marker combines with
the compile-only and run-fail markers.

The marker applies to the whole file: any failing `TestSuite` test makes the
file a known failure, so a regression next to the known gap goes unnoticed.
Keep one gap per file and mark only that file.

## Doctests

`--doctests PATH` runs Mojo blocks from Markdown files and `.mojo` docstrings
under `PATH`. A block takes part when its fence has a
[Modo](https://mlange-42.github.io/modo/) `doctest` attribute:

{{< example file="doctests/greeting.md" full=inline >}}

Blocks with the same name in one file or docstring form one program:
`global=true` blocks go at file scope, the rest into `def main() raises:`.
Results are reported as `SOURCE:LINE#NAME`, and diagnostics point at the
documentation source.
