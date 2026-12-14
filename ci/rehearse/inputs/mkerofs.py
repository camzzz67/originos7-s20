#!/usr/bin/env python3
"""Build a tiny EROFS image that tools/erofs-compat/erofs_check_419.py reads.

8 KiB: an empty superblock, then the superblock at 1024 and a metadata block
with one root inode.  The root is a directory with its two entries inline
(layout 2, FLAT_INLINE), the layout the 4.19 staging driver knows.  The image
holds no file, which is enough for the checks that read the superblock only:
the EROFS guard, the size guard, ci/images-check.sh section 1.

Options break one field on purpose:
  --incompat N       feature_incompat at offset 1104 (4.19 ignores the field)
  --blkszbits N      block size exponent (4.19 needs 12)
  --root-nid N       root inode number (0 is refused)

Usage: mkerofs.py --out img [--incompat N] [--blkszbits N] [--root-nid N]
"""

import argparse
import struct

MAGIC = 0xE0F5E1E2
SUPER = 1024
BLOCK = 4096


def root_inode(off, fmt, mode, size, i_u):
    b = bytearray(BLOCK)
    return b


def build(incompat=0, blkszbits=12, root_nid=1):
    img = bytearray(BLOCK * 2)
    # superblock
    struct.pack_into("<I", img, SUPER, MAGIC)
    struct.pack_into("<I", img, SUPER + 4, 0)          # checksum
    struct.pack_into("<I", img, SUPER + 8, 0)          # feature_compat
    img[SUPER + 12] = blkszbits
    img[SUPER + 13] = 0                                # sb_extslots
    struct.pack_into("<H", img, SUPER + 14, root_nid)
    struct.pack_into("<Q", img, SUPER + 16, 2)         # inos
    struct.pack_into("<I", img, SUPER + 36, 2)         # blocks
    struct.pack_into("<I", img, SUPER + 40, 1)         # meta_blkaddr
    struct.pack_into("<I", img, SUPER + 44, 0)         # xattr_blkaddr
    struct.pack_into("<I", img, SUPER + 80, incompat)  # feature_incompat
    struct.pack_into("<H", img, SUPER + 84, 0)         # u1 / lz4_max_distance

    # metadata block: nid 0 unused, nid 1 = root directory, inline dirents
    meta = BLOCK
    ino = meta + root_nid * 32
    fmt = (2 << 1) | 0            # version 0, datalayout 2 (FLAT_INLINE)
    struct.pack_into("<HHHH", img, ino, fmt, 0, 0o040755, 0)
    struct.pack_into("<I", img, ino + 8, 24)           # size: two dirents
    struct.pack_into("<I", img, ino + 16, 0)           # i_u
    d = ino + 32
    struct.pack_into("<Q", img, d, root_nid)
    struct.pack_into("<H", img, d + 8, 24)             # nameoff0
    img[d + 10] = 2                                    # file type: dir
    struct.pack_into("<Q", img, d + 12, root_nid)
    struct.pack_into("<H", img, d + 20, 26)            # nameoff1
    img[d + 22] = 2
    img[d + 24:d + 29] = b".\0..\0"
    return bytes(img)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--incompat", type=lambda s: int(s, 0), default=0)
    ap.add_argument("--blkszbits", type=int, default=12)
    ap.add_argument("--root-nid", type=int, default=1)
    a = ap.parse_args()
    data = build(a.incompat, a.blkszbits, a.root_nid)
    with open(a.out, "wb") as fh:
        fh.write(data)
    print("%s: %d bytes, incompat %#x, blkszbits %d, root_nid %d"
          % (a.out, len(data), a.incompat, a.blkszbits, a.root_nid))


if __name__ == "__main__":
    main()
