# mogo_tester

`mogo-tester` compiles each Mojo test file with `mojo build`, runs the binary,
and prints per-file results plus a summary. Header markers turn a file into a
compile-pass, compile-fail, or run-fail test, and `--doctests` runs code
blocks from Markdown and docstrings.

**Documentation:** <https://moseschmiedel.github.io/mogo_tester/>

## Installation

```sh
pixi global install \
  --channel https://prefix.dev/tree-d \
  --channel https://conda.modular.com/max \
  --channel conda-forge \
  mogo-tester
```

It runs on macOS on Apple silicon and on Linux (x86-64 with AVX2, or AArch64),
and compiles tests with the first `mojo` on `PATH`.

## Usage

```sh
mogo-tester --mojo-build-args "-I src" --recursive tests
```

See the documentation for options, header markers, and output.

## Development

Run the test suite. `make test` builds `bin/mogo-tester` and uses it to run
the Mojo test files in `tests/`:

```sh
make test
```

Format Mojo sources:

```sh
make format
```

Release builds inject version metadata with Mojo defines:

```sh
make build VERSION=v1.2.3
```

`make build` sets `MOGO_COMMIT` from `git rev-parse --short HEAD` and
`MOGO_DATE` from the current UTC time. Without `VERSION`, `--version` reports
`dev`.

## Release

Pushing a version tag runs the release workflow. It builds and uploads the
conda packages for `linux-64` and `osx-arm64` to the `tree-d` prefix.dev
channel, then creates a GitHub Release without attached binaries:

```sh
git tag v3.0.0
git push origin v3.0.0
```
