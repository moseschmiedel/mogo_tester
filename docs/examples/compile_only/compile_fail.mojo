# COMPILE-FAIL: cannot implicitly convert 'StringLiteral["one"]' value to 'Int'
def main():
    var x: Int = "one"
    _ = x
