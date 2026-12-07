from std.testing import assert_equal


def greeting(name: String) -> String:
    return "Hello, " + name + "!"


def main() raises:
    assert_equal(greeting("Mojo"), "Hello, Mojo!")
    print("greeting works")
