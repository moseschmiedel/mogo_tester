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
| `--doctests PATH` | Run [doctests](../test-kinds#doctests) under `PATH`. Repeatable. |
| `--exclude GLOB` | Skip matching test files. Repeatable. |
| `--run-fail-timeout SECS` | Kill a [run-fail test](../test-kinds#run-fail-tests) after `SECS` seconds; `0` disables the timeout. Default: 60. |
| `--keep-artifacts` | Keep compiled binaries. |
| `--recursive` | Search directories recursively. |
| `--no-color` | Disable colors. |
| `--asan` | Use AddressSanitizer. |
| `--version`, `--help` | Print and exit. |

Options may follow operands, and `--` ends option parsing. With `--doctests`,
operands are optional.

## Markers

Mogo Tester reads markers only from the comment header: the leading lines of a
test file that are blank or start with `#`. A marker after the first other line
has no effect. See [Test kinds](../test-kinds) for explanations.

| Marker | Effect |
| --- | --- |
| `# MOJO_BUILD_ARGS: FLAGS` | Add build flags. Repeatable. |
| `# MOJO_BUILD_ARGS[GLOB]: FLAGS` | Add build flags when `GLOB` matches the target triple. |
| `# SKIP_DEBUG` | Drop the suite-wide `-g`. |
| `# SKIP_ASAN` | Build without AddressSanitizer. |
| `# COMPILE-PASS` | Pass when the test file compiles. |
| `# COMPILE-FAIL: TEXT` | Pass when an error or note contains `TEXT`. Repeatable. |
| `# RUN-FAIL: TEXT` | Pass on abnormal termination with `TEXT` in the output. Repeatable. |
| `# RUN-SIGNAL: any` or `NAME` | With `RUN-FAIL`, require any signal or the named signal. |
| `# KNOWN-FAILURE: REASON` | Report a failure as a known failure; a pass fails. |
| `# KNOWN-FAILURE-OUTPUT: TEXT` | With `KNOWN-FAILURE`, require `TEXT` in the output. Repeatable. |

These invalid comment headers fail without running and are never known failures:

- `COMPILE-PASS` with `COMPILE-FAIL` or with text.
- `COMPILE-FAIL` or `RUN-FAIL` without text.
- `RUN-FAIL` with a compile marker (`COMPILE-PASS` or `COMPILE-FAIL`).
- `RUN-SIGNAL` without `RUN-FAIL` or with an unknown name.
- A `MOJO_BUILD_ARGS[` pattern that is empty or not closed by `]:`.
- `KNOWN-FAILURE` without a reason or repeated.
- `KNOWN-FAILURE-OUTPUT` without text or without `KNOWN-FAILURE`.

## Output

Each test file gets a result block. It contains the build command, the compile
and run steps, and the last line `result: PASS`, `FAIL`, or `KNOWN-FAILURE` with
its reason. Steps are labelled `PASS` or `FAIL`, except as in the table:

| Label | Meaning |
| --- | --- |
| `XFAIL` | The step that a compile-fail or run-fail test expects to fail did fail. |
| `XPASS` | That step succeeded, so the test fails. |
| `CRASH` | The compiler crashed. |

The last line of output is a machine-readable summary:

```text
Summary: total=3 passed=2 failed_compile=1 failed_run=0 known_failures=0 elapsed=1.23s skipped=0
```

`known_failures` counts `KNOWN-FAILURE` test files that failed. Those test files
are in `total` but in no other count. `skipped` counts excluded test files,
which are not in `total`.

## Exit status

Mogo Tester exits with `0` when every test passes or is a known failure, and
with a nonzero status otherwise. Ctrl-C kills running jobs, prints the summary
so far, and exits with `1`.
