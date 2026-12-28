# mogo_tester

Mogo Tester compiles each Mojo test file with `mojo build`, runs the binary, and
prints per-file results and a summary. Markers in a file's comment header turn
it into a compile-only, run-fail, or known-failure test. The `--doctests` flag
runs code blocks from Markdown and docstrings.

**Documentation:** <https://moseschmiedel.github.io/mogo_tester/>

## Installation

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

The package is available for macOS on Apple silicon and for Linux on x86-64 with
AVX2. Releases after 3.6.0 also have a package for Linux on AArch64. Mogo Tester
compiles tests with the first `mojo` on `PATH`.

## Usage

```sh
mogo-tester --mojo-build-args "-I src" --recursive tests
```

The documentation covers options, markers, and output.

## Development

Run the test suite with `make test`. It builds `bin/mogo-tester` and uses that
binary to run the Mojo test files in `tests/`:

```sh
make test
```

Format Mojo sources:

```sh
make format
```

Release builds set version metadata with Mojo defines:

```sh
make build VERSION=v1.2.3
```

`make build` sets `MOGO_COMMIT` from `git rev-parse --short HEAD` and
`MOGO_DATE` from the current UTC time. Without `VERSION`, `--version` reports
`dev`.

## Release

Push a version tag to run the release workflow:

```sh
git tag v3.0.0
git push origin v3.0.0
```

The workflow builds and uploads the conda packages for `linux-64`,
`linux-aarch64`, and `osx-arm64` to the `mojo-forge` and `tree-d` prefix.dev
channels. It then creates a GitHub Release without attached binaries. Finally, it builds the docs for the tag and
redeploys the documentation site.
