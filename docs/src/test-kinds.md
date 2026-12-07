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

## Doctests

`--doctests PATH` runs Mojo blocks from Markdown files and `.mojo` docstrings
under `PATH`. A block takes part when its fence has a
[Modo](https://mlange-42.github.io/modo/) `doctest` attribute:

{{< example file="doctests/greeting.md" full=inline >}}

Blocks with the same name in one file or docstring form one program:
`global=true` blocks go at file scope, the rest into `def main() raises:`.
Results are reported as `SOURCE:LINE#NAME`, and diagnostics point at the
documentation source.
