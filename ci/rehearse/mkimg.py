#!/usr/bin/env python3
"""A tiny image that the EROFS tools accept as an EROFS image.

This is a test double, not a filesystem. The image is:

  * 8192 bytes: a real, minimal EROFS header and one root directory inode,
    exactly the fields tools/erofs-compat/erofs_check_419.py reads;
  * after offset 8192: an uncompressed tar of the source directory.

So the checks that read the EROFS superblock and walk the root inode pass, and
`pack`/`unpack` give a lossless round trip of a directory for the rehearsal.
The file contents are NOT valid EROFS data and no kernel can mount this.

Usage:
  mkimg.py pack <out.img> <srcdir>
  mkimg.py unpack <img> <outdir>
"""

import os
import struct
import sys
import tarfile

BLOCK = 4096
OFFSET = 1024          # superblock
META = 4096            # one metadata block
PAYLOAD = 8192         # tar starts here
MAGIC = 0xE0F5E1E2


def header():
    b = bytearray(PAYLOAD)
    o = OFFSET
    struct.pack_into("<I", b, o + 0, MAGIC)       # magic
    struct.pack_into("<I", b, o + 4, 0)           # checksum
    struct.pack_into("<I", b, o + 8, 0)           # feature_compat
    b[o + 12] = 12                                # blkszbits
    b[o + 13] = 0                                 # sb_extslots
    struct.pack_into("<H", b, o + 14, 1)          # root_nid
    struct.pack_into("<Q", b, o + 16, 2)          # inos
    struct.pack_into("<I", b, o + 36, 2)          # blocks
    struct.pack_into("<I", b, o + 40, 1)          # meta_blkaddr
    struct.pack_into("<I", b, o + 44, 0)          # xattr_blkaddr
    struct.pack_into("<I", b, o + 80, 0)          # feature_incompat
    struct.pack_into("<H", b, o + 84, 0)          # lz4_max_distance

    # inode nid 1: root directory, FLAT_INLINE data
    i = META + 32
    fmt = (2 << 1)                                # datalayout 2, version 0
    struct.pack_into("<HHHH", b, i, fmt, 0, 0o040755, 0)
    struct.pack_into("<I", b, i + 8, 24)          # size: two dirents
    struct.pack_into("<I", b, i + 16, 0)          # i_u

    # inline dirent block: ".", ".."
    d = i + 32
    struct.pack_into("<QHBBI", b, d, 1, 24, 2, 0, 0)
    struct.pack_into("<QHBBI", b, d + 12, 1, 25, 2, 0, 0)
    b[d + 24:d + 29] = b".\0..\0"
    return bytes(b)


def pack(img, srcdir):
    with open(img, "wb") as f:
        f.write(header())
        with tarfile.open(fileobj=f, mode="w", format=tarfile.GNU_FORMAT) as t:
            t.add(srcdir, arcname=".", recursive=True)


def _extract(f, outdir):
    with tarfile.open(fileobj=f, mode="r:") as t:
        members = [m for m in t.getmembers()]
        try:
            t.extractall(outdir, members=members, filter="fully_trusted")
        except TypeError:                # python < 3.12
            t.extractall(outdir, members=members)


def unpack(img, outdir):
    """Two shapes: an image mkfs.erofs wrote (header then tar at PAYLOAD), and a
    plain tar, which is what ci/rehearse/fakeroot.sh puts in the fake OTA and
    base zips."""
    os.makedirs(outdir, exist_ok=True)
    # Pick the shape from the bytes, not from an exception: a tar reader
    # accepts an all-zero block as an empty archive and would extract nothing.
    with open(img, "rb") as f:
        head = f.read(2048)
    start = 0 if head[257:262] == b"ustar" else PAYLOAD
    if head[1024:1028] == b"\xe2\xe1\xf5\xe0":
        start = PAYLOAD
    with open(img, "rb") as f:
        f.seek(start)
        _extract(f, outdir)


def main():
    if len(sys.argv) != 4 or sys.argv[1] not in ("pack", "unpack"):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    try:
        if sys.argv[1] == "pack":
            pack(sys.argv[2], sys.argv[3])
        else:
            unpack(sys.argv[2], sys.argv[3])
    except (OSError, tarfile.TarError) as e:
        print("mkimg: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
