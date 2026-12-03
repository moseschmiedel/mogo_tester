"""Outcome and options of a child process run."""

from ..posix.env import Environment


struct ProcessResult(Copyable, Movable):
    """Captured output and exit information for one finished process.

    `error` is empty when the process exited with status zero; otherwise it
    describes the failure, such as `exit status 1` or `signal: killed`.
    When `combined` is set, `stdout` holds interleaved stdout and stderr
    captured through a PTY.
    """

    var stdout: String
    var stderr: String
    var combined: Bool
    var exit_code: Int
    """Exit status, or -1 if the process was not started or was signalled."""
    var duration_ns: Int
    var error: String
    var signal: Int
    """Number of the signal that terminated the process; 0 if none did."""
    var timed_out: Bool
    """Whether the process was killed for exceeding its timeout."""

    def __init__(
        out self,
        var stdout: String,
        var stderr: String,
        combined: Bool,
        exit_code: Int,
        duration_ns: Int,
        var error: String,
        signal: Int = 0,
        timed_out: Bool = False,
    ):
        self.stdout = stdout^
        self.stderr = stderr^
        self.combined = combined
        self.exit_code = exit_code
        self.duration_ns = duration_ns
        self.error = error^
        self.signal = signal
        self.timed_out = timed_out

    @staticmethod
    def empty() -> Self:
        return Self("", "", False, 0, 0, "")

    @staticmethod
    def failed(var message: String) -> Self:
        return Self("", "", False, -1, 0, message^)

    def succeeded(self) -> Bool:
        """Reports whether the process exited zero without an error."""
        return self.error == "" and self.exit_code == 0

    def launch_failed(self) -> Bool:
        """Reports whether the process could not be started."""
        return self.exit_code == -1 and self.signal == 0 and not self.timed_out


struct CommandOptions(Copyable, Movable):
    """Execution options: PTY-backed output, environment variables that
    override the inherited environment, core dumps, and a timeout."""

    var fake_tty: Bool
    var env: Environment
    var core_dumps: Bool
    """Whether the process may write a core dump when it crashes."""
    var timeout_ns: Int
    """Time after which the process group is killed; 0 for no limit."""

    def __init__(
        out self,
        fake_tty: Bool,
        var env: Environment,
        core_dumps: Bool = True,
        timeout_ns: Int = 0,
    ):
        self.fake_tty = fake_tty
        self.env = env^
        self.core_dumps = core_dumps
        self.timeout_ns = timeout_ns

    @staticmethod
    def plain() -> Self:
        return Self(False, Environment())

    @staticmethod
    def tty() -> Self:
        return Self(True, Environment())
