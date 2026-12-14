#!/usr/bin/env python3
"""Read one image on stdin and report its size, sha256 and last non-zero byte.

audit-zip.sh --deep uses it to prove two things about super.img without
unpacking 9 GiB:
  - the sha256 of the image that will be written;
  - where the real data ends, so the zero tail left by the cut is visible.

Reads a stream, keeps 4 MiB in memory, computes no copy.
"""

import hashlib
import sys

CHUNK = 4 * 1024 * 1024


def main() -> int:
    size = 0
    last_nonzero = -1
    digest = hashlib.sha256()
    while True:
        block = sys.stdin.buffer.read(CHUNK)
        if not block:
            break
        digest.update(block)
        stripped = block.rstrip(b"\x00")
        if stripped:
            last_nonzero = size + len(stripped) - 1
        size += len(block)
    print("size %d" % size)
    print("sha256 %s" % digest.hexdigest())
    print("last_nonzero %d" % last_nonzero)
    return 0


if __name__ == "__main__":
    sys.exit(main())
