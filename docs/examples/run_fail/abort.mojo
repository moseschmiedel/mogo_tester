# RUN-FAIL: invariant violated
# RUN-SIGNAL: any
from std.os import abort


def main():
    abort("invariant violated")
