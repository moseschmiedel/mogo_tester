# AGENTS.md

Guidance for agents working in this repository.

## Project

`mogo-tester` is a Mojo 1.3 CLI that discovers `.mojo` files in directories,
compiles each with `mojo build`, runs the produced binary, and
reports per-file results plus an aggregate summary. The CLI entry point is
`src/main.mojo`; runtime behavior lives in the `src/mogo_tester` package. The
Mojo toolchain is managed by Pixi (`pixi.toml`).

Package layout, from the lowest layer up; a package only imports from
packages listed above it:

| Package | Responsibility |
| --- | --- |
| `posix` | `libc` bindings, `cffi` pointer glue, and thin abstractions: `fd`, `pty`, `spawn`, `signals`, `env` |
| `process` | Running child processes: `result` (`ProcessResult`, `CommandOptions`), `child` (`Child`), `run` (`poll_children`, `run_command`) |
| `fs` | `paths` (`clean`, temp dirs, `remove_all`) and `sha256` |
| `toolchain` | `platform` (`Platform`), `asan` (runtime lookup), `commands` (`mojo build` argv), `target` (effective target triple) |
| `suite` | `discovery`, `exclude` (`--exclude` glob matching), `doctest` (Modo doctest extraction), `markers`, `expectations` (compile-only verdicts), `artifacts` (binary and `.mojoc` names) |
| `cli` | `args` (`Config`, `parse_args`, `usage`) |
| `report` | `output`, `format`, `results`, `progress`, `blocks` |
| `runner` | `precompile` and the compile/run `scheduler` |
| `app.mojo` | Top-level flow and the stderr logger |

`cli.args` depends on `toolchain.asan` for `ASANRuntime`, and
`toolchain.commands` builds from `cli.args.Config`.

Tests mirror the packages: `tests/test_<package>.mojo`, plus `test_libc.mojo`
for the raw bindings and `test_end_to_end.mojo` for the built binary.

## Common Commands

- Build: `make build`
- Test: `make test` (builds `bin/mogo-tester`, then runs `tests/` with it)
- Run one test file: `pixi run mojo run -I src tests/test_cli.mojo`
- Format Mojo code: `make format`

`tests/test_end_to_end.mojo` runs the built binary against a fake `mojo` script
on `PATH`; set `MOGO_TESTER_BIN` to test a different binary.

## Documentation

- Document user-facing CLI behavior in the site pages under `docs/src/`.
  `README.md` keeps only an overview, installation, and a link to the site.
- [Lantern](https://github.com/moseschmiedel/lantern) builds the site; the
  `docs` Pixi environment installs it from the `tree-d` channel. Settings
  live in `lantern.config.mjs`; pages use YAML front matter. Example test files under `docs/examples/` must pass,
  since `pixi run docs-build` runs them.
- Build the site with `pixi run docs-build`, check it with
  `pixi run docs-verify`, and preview it with `pixi run docs-serve`.
- Record notable changes in `CHANGELOG.md` under `## [Unreleased]` until a
  release is prepared.
- Mojo docstrings follow the Mojo docstring style: one-line summary, then
  details. Module docstrings open each file.

## Release Process

To prepare the next release:

1. Move current `CHANGELOG.md` Unreleased entries under a dated version heading,
   for example `## [X.Y.Z] - YYYY-MM-DD`.
2. Bump `context.version` in `recipe/recipe.yaml` and
   `recipe/recipe-mojo-community.yaml` to the same version without the leading
   `v`. The release workflow fails if either differs from the tag.
3. Run `make test`.
4. Open a `release/vX.Y.Z` PR titled `Release vX.Y.Z` and merge it once the
   required test checks pass.
5. Tag the merge commit with `git tag vX.Y.Z <merge-commit>`.
6. Push the tag with `git push origin vX.Y.Z`.

The GitHub Actions workflow `.github/workflows/ci-release.yml` runs when a
`v*` tag is pushed. It builds the conda packages from
`recipe/recipe-mojo-community.yaml`, uploads them to the `mojo-forge` and
`tree-d` prefix.dev channels, and then creates a GitHub Release without binaries. Mojo binaries
link the Mojo runtime dynamically, so standalone archives are not published.
Finally it dispatches `.github/workflows/docs.yml` on the tag, which attaches
the built docs to the release as `docs-site.tar.gz` and redeploys the site.

Uploads use prefix.dev trusted publishing, which is tied to the file name
`ci-release.yml`. The `mojo-forge` claim must be for the package name
`mogo-tester`. Install commands list `mojo-forge` last, because its packages can
share names with conda-forge packages (for example `sqlite`).

Keep the `mojo-compiler` pin in the recipes in sync with `pixi.toml`.

After pushing a tag, check the workflow with:

```sh
gh run list --repo moseschmiedel/mogo_tester --limit 10
gh run watch RUN_ID --repo moseschmiedel/mogo_tester --exit-status
gh release view TAG --repo moseschmiedel/mogo_tester
```


## Implementation Notes

- `--doctests` searches recursively (skipping dot-entries) and generates one
  program per Modo-style doctest under `<artifact-dir>/doctests`; see
  `src/mogo_tester/suite/doctest.mojo`.
- `--mojo-build-arg` is repeatable and preserves exact tokens.
- `--mojo-build-args` is split on whitespace (`String.split()`).
- Compiled artifacts use sanitized basenames plus a path hash to avoid
  collisions.
- `posix/libc.mojo` holds only direct, `@inline(.always)` translations of
  libc functions and constants. Anything built on them goes into another
  `posix` module.
- Raw pointers from `cffi.addr`/`cstr` carry no origin and do not keep their
  owner alive. Use the owning value again after the C call (`_ = value^`)
  when nothing else does, or Mojo may free it before the call reads it.
- Use `std.pathlib.Path` for filesystem paths. `fs.paths.clean` adds the lexical
  normalization (`filepath.Clean`) that `Path` lacks.
- Prefer `out` result arguments over building a local and returning it with
  `^`.
- Parallel jobs run in a single-threaded `poll` loop.
- Each child runs in its own process group with an empty signal mask and
  default SIGINT handling. Ctrl-C kills the child process groups.
- SIGINT handling cannot block the signal (the Mojo runtime starts threads
  before `main`) or set a flag (Mojo has no globals, and fixed descriptors
  fail under low `ulimit -n`). The one-shot handler sets SIGINT's
  disposition to `SIG_IGN`, and `InterruptGuard.interrupted()` queries it.
- A child is finished once it has exited: buffered output is drained, but
  the run does not wait for EOF from descendants that inherited its stdout
  or stderr.
- Test binaries run with PTY-backed combined output when supported, falling back
  to ordinary pipes if PTYs are unsupported.
- `external_call` declarations must match the stdlib's own declarations of the
  same libc symbol (pointer vs. integer types), or compilation fails with
  "existing function with conflicting signature".
- `--asan` uses `clang --print-resource-dir` or `CC` when set to locate the
  compatible AddressSanitizer runtime.
- ASAN runtime lookup is configured for `aarch64-apple-macosx` and
  `x86_64-unknown-linux-gnu`. Platforms are the `Platform` enum, written as
  Mojo target triples.
- Version metadata comes from `-D MOGO_VERSION`, `-D MOGO_COMMIT`, and
  `-D MOGO_DATE`.
- `# SKIP_ASAN`, `# SKIP_DEBUG`, and `# MOJO_BUILD_ARGS:` are read from the
  comment header only (`suite.markers.read_markers`), so marker lookup does not
  read whole files.
- `# MOJO_BUILD_ARGS[PATTERN]:` flags apply when the glob matches the triple
  from `mojo build --print-effective-target`, queried with the suite-wide
  args plus the file's unconditional header args. `toolchain.target` caches
  queries by args; files whose header args set no target flag reuse the
  run-wide query.
- `# COMPILE-PASS` and `# COMPILE-FAIL: TEXT` make a test compile-only
  (`suite.expectations`): it is built with `--emit object`, never run, and
  never uses ASAN. `COMPILE-FAIL` text matches unindented `error:` and
  `note:` diagnostic lines, not warnings or echoed source. A compiler exit
  other than status 1, or a crash report in its output, counts as a crash.
- `# RUN-FAIL: TEXT` and `# RUN-SIGNAL:` make a run-fail test
  (`suite.expectations.run_fail_failure`): it is built and run without ASAN,
  with `RLIMIT_CORE` soft limit 0 and the `--run-fail-timeout` deadline
  (`CommandOptions.core_dumps`, `timeout_ns`), and passes only on abnormal
  termination with every TEXT in its output. Invalid marker combinations are
  compiled only, so they fail without running.
- `# KNOWN-FAILURE: REASON` inverts only the final verdict
  (`FileResult.verdict_passed`): a failure becomes a known failure, counted
  in `RunSummary.known_failures`, and a pass fails as an unexpected pass.
  `suite.expectations.known_failure_mismatch` rejects compiler crashes and
  timeouts, or, with `# KNOWN-FAILURE-OUTPUT: TEXT`, output missing a TEXT.
  Step labels and `check:` lines are unchanged. Header errors are never
  known failures.
- Diagnostics go through `std.logger` on stderr (`app.logger()`).

## Agent skills

### Issue tracker

Issues live in GitHub Issues on `moseschmiedel/mogo_tester`; use the `gh`
CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default triage labels: `needs-triage`, `needs-info`,
`ready-for-agent`, `ready-for-human` and `wontfix`. See
`docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` and `docs/adr/` at the repo root. See
`docs/agents/domain.md`.
