# MOJO_BUILD_ARGS: -D GREETING=hello
# MOJO_BUILD_ARGS[*-apple-darwin*]: -D PLATFORM=macos
# MOJO_BUILD_ARGS[*-linux-*]: -D PLATFORM=linux
from std.sys.defines import get_defined_string
from std.testing import assert_equal, assert_true


def main() raises:
    assert_equal(String(get_defined_string["GREETING", "none"]()), "hello")
    var platform = String(get_defined_string["PLATFORM", "none"]())
    assert_true(platform == "macos" or platform == "linux")
