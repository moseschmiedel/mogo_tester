---
title: "Running tests"
weight: 10
---

## Select files

Operands are directories or `.mojo` files, in any mix. A directory contributes
the `.mojo` files directly inside it, sorted by path; `--recursive` includes
every `.mojo` file below it. Symlinked directories are not followed. File
operands run in the order given.

`--exclude GLOB` skips matching files; repeat it for several patterns. A
pattern matches the discovered path or the basename. `*`, `?`, and `[...]`
match within one path element, and `**` matches zero or more directories:

```sh
mogo-tester --recursive --exclude 'docs/test/**/slow_*.mojo' docs/test
```

A pattern that matches nothing logs a warning. `--exclude` does not apply to
doctests.

## Pass build arguments

Each file is built with:

```sh
mojo build [MOJO-BUILD-ARGS...] [-I PRECOMPILE-ARTIFACT-DIR] -o ARTIFACT TEST-FILE
```

`--mojo-build-args "-I src"` splits its value on whitespace;
`--mojo-build-arg VALUE` passes one exact token and is repeatable.

Markers in a file's comment header (the leading lines that are blank or start
with `#`) add flags for that file, after the suite-wide flags. A glob in
brackets applies the flags only when it matches the effective target triple
from `mojo build --print-effective-target`:

{{< example file="build_args/per_file.mojo" full=inline >}}

Match macOS with `*-apple-darwin*`, since host triples include the OS
version. `# SKIP_DEBUG` drops the exact suite-wide `-g` argument for one file.

`--precompile PATH` runs `mojo precompile` for a package before the tests and
adds the resulting `.mojoc` directory with `-I`.

## Use AddressSanitizer

`--asan` builds and runs each executable test with AddressSanitizer. The
runtime comes from `clang --print-resource-dir`, or from the `clang` in `CC`;
install it with `pixi add clang`. Lookup is configured for
`aarch64-apple-macosx` and `x86_64-unknown-linux-gnu`. `# SKIP_ASAN` opts one
file out. Compile-only and run-fail tests never use the sanitizer.

## Other options

`--parallel N` limits concurrent jobs (default: CPU count). `--keep-artifacts`
keeps the compiled binaries and prints their directory. `--no-color` disables
colors.
