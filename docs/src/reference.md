---
title: "Reference"
weight: 30
---

## Options

```text
mogo-tester [OPTION...] [TEST-PATH...]
```

| Option | Effect |
| --- | --- |
| `--parallel N` | Run up to `N` jobs concurrently. Default: CPU count. |
| `--mojo-build-arg VALUE` | Pass one argument to `mojo build`. Repeatable. |
| `--mojo-build-args VALUE` | Pass whitespace-separated arguments to `mojo build`. |
| `--precompile PATH` | Precompile a package before the tests. Repeatable. |
| `--doctests PATH` | Run doctests under `PATH`. Repeatable. |
| `--exclude GLOB` | Skip matching test files. Repeatable. |
| `--run-fail-timeout SECS` | Kill a run-fail test after `SECS` seconds; `0` disables. Default: 60. |
| `--keep-artifacts` | Keep compiled binaries. |
| `--recursive` | Search directories recursively. |
| `--no-color` | Disable colors. |
| `--asan` | Use AddressSanitizer. |
| `--version`, `--help` | Print and exit. |

Options may follow operands; `--` ends option parsing. Operands are optional
with `--doctests`.

## Markers

Markers are read from the comment header only.

| Marker | Effect |
| --- | --- |
| `# MOJO_BUILD_ARGS: FLAGS` | Add build flags. Repeatable. |
| `# MOJO_BUILD_ARGS[GLOB]: FLAGS` | Add build flags when `GLOB` matches the target triple. |
| `# SKIP_DEBUG` | Drop the suite-wide `-g`. |
| `# SKIP_ASAN` | Build without AddressSanitizer. |
| `# COMPILE-PASS` | Pass when the file compiles. |
| `# COMPILE-FAIL: TEXT` | Pass when an error or note contains `TEXT`. Repeatable. |
| `# RUN-FAIL: TEXT` | Pass on abnormal termination with `TEXT` in the output. Repeatable. |
| `# RUN-SIGNAL: any` or `NAME` | With `RUN-FAIL`, require a signal, or that signal. |
| `# KNOWN-FAILURE: REASON` | Report a failure as a known failure; a pass fails. |
| `# KNOWN-FAILURE-OUTPUT: TEXT` | With `KNOWN-FAILURE`, require `TEXT` in the output. Repeatable. |

These fail without running: `COMPILE-PASS` with `COMPILE-FAIL` or with text;
`COMPILE-FAIL` or `RUN-FAIL` without text; `RUN-FAIL` with a compile marker;
`RUN-SIGNAL` without `RUN-FAIL` or with an unknown name; a
`MOJO_BUILD_ARGS[` pattern that is empty or not closed by `]:`;
`KNOWN-FAILURE` without a reason or repeated; `KNOWN-FAILURE-OUTPUT` without
text or without `KNOWN-FAILURE`. Such header errors are never known failures.

## Output

Each file gets a block with the build command, the compile and run steps, and
`result: PASS`, `FAIL`, or `KNOWN-FAILURE` with its reason. Steps are labelled `PASS` or `FAIL`, except:

| Label | Meaning |
| --- | --- |
| `XFAIL` | The step a compile-fail or run-fail test expects to fail failed. |
| `XPASS` | That step succeeded; the test fails. |
| `CRASH` | The compiler crashed. |

The last line is machine-readable:

```text
Summary: total=3 passed=2 failed_compile=1 failed_run=0 known_failures=0 elapsed=1.23s skipped=0
```

`known_failures` counts `KNOWN-FAILURE` files that failed; they are in
`total` but no other count. `skipped` counts excluded files, which are not in
`total`.

## Exit status

`0` when every test passes or is a known failure, nonzero otherwise. Ctrl-C kills running jobs,
prints the summary so far, and exits with `1`.
