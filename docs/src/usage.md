---
title: "Running tests"
weight: 10
---

## Select files

You can pass directories or `.mojo` files as operands, in any mix. A directory
adds the `.mojo` files directly inside it, sorted by path. Add `--recursive` to
include every `.mojo` file below that directory. Mogo Tester does not follow
symlinked directories. File operands run in the order you give them.

Use `--exclude GLOB` to skip matching test files. Repeat `--exclude` to pass
several patterns. Each pattern matches either the discovered path or the
basename. `*`, `?`, and `[...]` match within one path element, and `**` matches
zero or more directories:

```sh
mogo-tester --recursive --exclude 'docs/test/**/slow_*.mojo' docs/test
```

If a pattern matches nothing, Mogo Tester logs a warning. `--exclude` does not
apply to [doctests](../test-kinds#doctests).

## Pass build arguments

Mogo Tester builds each test file with this command:

```sh
mojo build [MOJO-BUILD-ARGS...] [-I PRECOMPILE-ARTIFACT-DIR] -o ARTIFACT TEST-FILE
```

Two command-line flags set suite-wide build arguments, which apply to every test
file. `--mojo-build-args "-I src"` splits its value on whitespace.
`--mojo-build-arg VALUE` passes one exact token, and you can repeat it.

A test file can start with a comment header: the leading lines that are blank or
start with `#`. A marker is a comment in that header that Mogo Tester reads.

The `# MOJO_BUILD_ARGS:` marker adds flags for one test file, after the
suite-wide build arguments. A target triple names the CPU, vendor, and system a
build is for, such as `x86_64-unknown-linux-gnu`. A glob in brackets limits the
flags to builds whose effective target triple matches. Mogo Tester reads that
triple from `mojo build --print-effective-target`:

{{< example file="build_args/per_file.mojo" full=inline >}}

Match macOS with `*-apple-darwin*`, because host triples include the OS version.
The `# SKIP_DEBUG` marker drops the exact suite-wide `-g` argument for one test
file.

## Precompile a package

`--precompile PATH` runs `mojo precompile` for a package before the tests. Mogo
Tester then adds the directory containing the resulting `.mojoc` file with `-I`,
so test files can import the package. In the build command above, that directory
is `PRECOMPILE-ARTIFACT-DIR`.

## Use AddressSanitizer

`--asan` builds and runs each executable test with AddressSanitizer, which
detects memory errors at run time. Mogo Tester finds the runtime with
`clang --print-resource-dir`, or with the `clang` in `CC`. Install `clang` with
`pixi add clang`. Runtime lookup is configured only for `aarch64-apple-macosx`
and `x86_64-unknown-linux-gnu`.

The `# SKIP_ASAN` marker opts one test file out.
[Compile-only and run-fail tests](../test-kinds) never use AddressSanitizer.

## Other options

- `--parallel N` limits concurrent jobs (default: CPU count).
- `--keep-artifacts` keeps the compiled binaries and prints their directory.
- `--no-color` disables colors.

For all options, see the [reference](../reference#options).
