"""The effective target triple that `mojo build` compiles for."""

from ..posix.signals import InterruptGuard
from ..process.result import CommandOptions, ProcessResult
from ..process.run import run_command

comptime TARGET_FLAG_PREFIXES: List[StaticString] = [
    "--target-",
    "--march",
    "--mcpu",
]
"""Prefixes of `mojo build` flags that can change the target triple."""
comptime TRIPLE_FIELD = "--target-triple"


def sets_target(args: List[String]) -> Bool:
    """Reports whether args contain a flag that can change the target."""
    for arg in args:
        for prefix in materialize[TARGET_FLAG_PREFIXES]():
            if arg.startswith(prefix):
                return True
    return False


def effective_target_command(args: List[String], out argv: List[String]):
    """Returns the argv that prints the effective target for args."""
    argv = ["mojo", "build", "--print-effective-target"]
    argv.extend(args.copy())


def parse_effective_target(output: String) raises -> String:
    """Returns the triple from `mojo build --print-effective-target` output.

    The output has a line such as `  --target-triple arm64-apple-darwin25.0.0`.
    """
    for line in output.splitlines():
        var fields = line.split()
        if len(fields) == 2 and fields[0] == TRIPLE_FIELD:
            return String(fields[1])
    raise Error("no ", TRIPLE_FIELD, " line in the output")


@fieldwise_init
struct EffectiveTarget(Copyable, Movable):
    """The outcome of querying the effective target for some build flags."""

    var triple: String
    """The target triple; empty when it could not be determined."""
    var command: List[String]
    """The query command."""
    var result: ProcessResult
    """The query's process result; `error` explains a failed query."""

    def ok(self) -> Bool:
        return self.result.error == ""


struct TargetResolver(Movable):
    """Queries `mojo build` for effective target triples and caches them by
    build flags, so files with the same flags share one query."""

    var keys: List[List[String]]
    var targets: List[EffectiveTarget]

    def __init__(out self):
        self.keys = List[List[String]]()
        self.targets = List[EffectiveTarget]()

    def resolve(
        mut self, args: List[String], mut sigint: InterruptGuard
    ) -> EffectiveTarget:
        """Returns the effective target for args, querying it on first use.

        An interrupted query is not cached.
        """
        for i in range(len(self.keys)):
            if self.keys[i] == args:
                return self.targets[i].copy()
        var command = effective_target_command(args)
        var outcome = run_command(command, CommandOptions.plain(), sigint)
        var result = outcome[0].copy()
        var triple = String("")
        if result.succeeded():
            try:
                triple = parse_effective_target(result.stdout)
            except e:
                result.error = String(e)
        if result.error != "":
            result.error = String(
                "could not determine the effective target triple: ",
                result.error,
            )
        var target = EffectiveTarget(triple^, command^, result^)
        if not outcome[1]:
            self.keys.append(args.copy())
            self.targets.append(target.copy())
        return target^
