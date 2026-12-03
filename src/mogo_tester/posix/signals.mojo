"""Ctrl-C (SIGINT) handling and signal names."""

from std.ffi import c_int
from std.sys import CompilationTarget

from . import libc
from .cffi import vp


def _sigint_disposition() -> Int:
    """Returns the handler address currently installed for SIGINT."""
    var action = List[Int](length=libc.SIGACTION_SIZE // 8, fill=0)
    if libc.sigaction(libc.SIGINT, vp(0), vp(Int(action.unsafe_ptr()))) != 0:
        return 0
    # Both the glibc and Darwin `struct sigaction` start with the handler.
    return action[0]


def _on_sigint(sig: c_int) abi("C"):
    """One-shot SIGINT handler: records the signal by switching SIGINT's
    disposition to ignored. sigaction is async-signal-safe and the action
    lives on the stack, so this does not allocate."""
    var action = Array[Int, libc.SIGACTION_SIZE // 8](fill=0)
    action[0] = libc.SIG_IGN
    _ = libc.sigaction(libc.SIGINT, vp(Int(action.unsafe_ptr())), vp(0))


struct InterruptGuard(Movable):
    """Turns SIGINT into an observable event so Ctrl-C can be handled with
    `interrupted()` instead of terminating the process immediately.

    The Mojo runtime starts threads before `main`, so blocking the signal
    with sigprocmask would not cover them, and Mojo has no global variables
    for a handler to set. The handler instead stores the event in the kernel:
    it sets SIGINT's disposition to ignored, which `interrupted()` queries.
    Further Ctrl-C presses are ignored after the first one.
    """

    var seen: Bool

    def __init__(out self):
        self.seen = False
        var handler: libc.SignalHandler = _on_sigint
        _ = libc.signal(libc.SIGINT, handler)

    def interrupted(mut self) -> Bool:
        """Reports whether SIGINT has been received since construction."""
        if not self.seen:
            self.seen = _sigint_disposition() == libc.SIG_IGN
        return self.seen


def _signal_table(out table: List[Tuple[String, Int]]):
    """Returns signal names without the `SIG` prefix and their numbers."""
    table = [
        ("HUP", 1),
        ("INT", 2),
        ("QUIT", 3),
        ("ILL", 4),
        ("TRAP", 5),
        ("ABRT", 6),
        ("FPE", 8),
        ("KILL", 9),
        ("SEGV", 11),
        ("PIPE", 13),
        ("ALRM", 14),
        ("TERM", 15),
        ("XCPU", 24),
        ("XFSZ", 25),
    ]
    comptime if CompilationTarget.is_macos():
        table.append(("EMT", 7))
        table.append(("BUS", 10))
        table.append(("SYS", 12))
        table.append(("USR1", 30))
        table.append(("USR2", 31))
    else:
        table.append(("BUS", 7))
        table.append(("USR1", 10))
        table.append(("USR2", 12))
        table.append(("STKFLT", 16))
        table.append(("SYS", 31))


def signal_number(name: String) -> Int:
    """Returns the number of the signal called name, or 0 if it is unknown.

    The name is matched case-insensitively, with or without the `SIG`
    prefix, so `SIGABRT`, `ABRT`, and `sigabrt` are equivalent.
    """
    var upper = name.upper()
    var short = String(upper.removeprefix("SIG"))
    for entry in _signal_table():
        if short == entry[0]:
            return entry[1]
    return 0


def signal_abbrev(sig: Int) -> String:
    """Returns the conventional name of a signal, such as `SIGABRT`, or
    `signal N` for a number without one."""
    for entry in _signal_table():
        if sig == entry[1]:
            return String("SIG", entry[0])
    return String("signal ", sig)
