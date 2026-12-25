---
title: "Test kinds"
weight: 20
---

A plain test file passes when it compiles and runs to a zero exit status.
Markers in its comment header turn it into one of the kinds below. The comment
header consists of the leading lines that are blank or start with `#`.
Doctests are the exception because they come from documentation. Invalid
marker combinations fail without running; see the
[reference](../reference#markers).

## Compile-only tests

Compile-only tests check what the compiler does with a file. `# COMPILE-PASS`
passes when the file compiles:

{{< example file="compile_only/compile_pass.mojo" full=inline >}}

`# COMPILE-FAIL: TEXT` passes when an `error:` or `note:` diagnostic contains
`TEXT`, matched literally. Repeat the marker to require several texts:

{{< example file="compile_only/compile_fail.mojo" full=inline >}}

Mogo Tester builds compile-only tests with `--emit object`, so they need no
`main` and never run. A compiler crash fails a compile-fail test. The
compiler crashed if a signal killed it, if it exited with a status other than 1,
or if it printed a crash report.

## Run-fail tests

Run-fail tests check that a program aborts with the right message.
`# RUN-FAIL: TEXT` passes when the program terminates abnormally and its output
contains every `TEXT`:

{{< example file="run_fail/abort.mojo" full=inline >}}

Without `# RUN-SIGNAL`, a nonzero exit also counts, not only a signal.
`# RUN-SIGNAL: any` requires a signal, and `# RUN-SIGNAL: SIGABRT` requires
that signal. Use `any` for `abort()`, because its signal differs between
targets.

Mogo Tester kills a run-fail test after `--run-fail-timeout` seconds (default
60), and a timeout fails the test. Run-fail tests run without core dumps.

## Known-failure tests

`# KNOWN-FAILURE: REASON` keeps a test for unsupported behavior in the suite
without failing the run. The reason is typically a link to the tracking issue.
Mogo Tester builds and runs the test file as usual. When the test file fails,
Mogo Tester reports `KNOWN-FAILURE` with the reason. It counts the failure in
`known_failures` instead of `failed_compile` or `failed_run`:

{{< example file="known_failure/unsupported.mojo" full=inline >}}

Without further markers, any failure counts except a compiler crash or a
`--run-fail-timeout` kill. `# KNOWN-FAILURE-OUTPUT: TEXT` pins the failure to
its cause: the compile and run output must contain every `TEXT`. With that
marker, a crash or timeout can match too.

Launch failures and failed effective-target queries always fail the test. An
effective-target query fails when Mogo Tester cannot determine the target triple
for a conditional `MOJO_BUILD_ARGS` marker.

A marked test that passes fails with
`passed despite # KNOWN-FAILURE; remove the marker`. You can combine
`# KNOWN-FAILURE: REASON` with compile-only and run-fail markers.

`# KNOWN-FAILURE: REASON` applies to the whole file. Any failing `TestSuite`
test makes the file a known failure, so a regression next to the known gap
goes unnoticed. Keep one gap per file, and mark only that file.

## Doctests

`--doctests PATH` runs Mojo blocks from Markdown files and `.mojo` docstrings
under `PATH`. A block takes part when its fence has a
[Modo](https://mlange-42.github.io/modo/) `doctest` attribute:

{{< example file="doctests/greeting.md" full=inline >}}

Blocks with the same name in one file or docstring form one program.
Mogo Tester puts `global=true` blocks at file scope and the rest into
`def main() raises:`. Mogo Tester reports results as `SOURCE:LINE#NAME`, and
diagnostics point at the documentation source.
