#!/usr/bin/env python3
"""Decode a pstore compressed file (*.enc.z) to standard output.

Android pstore files such as dmesg-ramoops-0.enc.z use either a raw DEFLATE
stream or a short first line followed by a raw DEFLATE stream. Several layouts
are tried; the first one that inflates wins. Exit status 1 if none works.
"""

import sys
import zlib


def candidates(data):
    yield data
    newline = data.find(b"\n")
    if newline != -1:
        yield data[newline + 1:]
    # Some pstore versions store a small binary header before the stream.
    for skip in (4, 5, 8):
        if len(data) > skip:
            yield data[skip:]


def decode(data):
    for chunk in candidates(data):
        for wbits in (-15, 15, 31):
            try:
                out = zlib.decompress(chunk, wbits)
            except zlib.error:
                continue
            if out:
                return out
    return None


def main():
    if len(sys.argv) != 2:
        sys.stderr.write("usage: decode-ramoops.py <file.enc.z>\n")
        return 2
    try:
        with open(sys.argv[1], "rb") as f:
            data = f.read()
    except OSError as exc:
        sys.stderr.write("read error: %s\n" % exc)
        return 1
    out = decode(data)
    if out is None:
        sys.stderr.write("unrecognized compressed format\n")
        return 1
    sys.stdout.buffer.write(out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
