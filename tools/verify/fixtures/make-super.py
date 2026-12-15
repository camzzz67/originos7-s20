#!/usr/bin/env python3
"""Build a small super.img with a hand-written liblp table, for the tests.

Usage: python3 tools/verify/fixtures/make-super.py OUT.img [flags]

Flags:
  --no-system-ext   leave system_ext out of the table
  --overlap         put vendor on the first sector of system
  --break-metadata  damage the header checksum of every metadata copy
  --sparse          write a sparse image (one raw chunk) instead of a raw one

The layout follows system/core/fs_mgr/liblp/include/liblp/metadata_format.h
(Android 15, metadata major 10), and the checksums are the sha256 the format
asks for. It is written by hand, not by lpmake: CI has no liblp tools, and the
test must run with nothing installed. A file built here was read back with the
real lpunpack of AOSP 15 (see docs/BOOT-CERTAINTY.md section 11), so the shapes
below are the ones a real table has.

The image is 4 MiB, each partition is 256 KiB, all in the group `main`.
"""

import hashlib
import os
import struct
import sys

SECTOR = 512
BLOCK = 4096
MAX_SIZE = 65536
SLOTS = 2
DEVICE = 4 * 1024 * 1024
ATTR_READONLY = 1
GEOM_MAGIC = 0x616C4467
HDR_MAGIC = 0x414C5030


def sha(data):
    return hashlib.sha256(data).digest()


def geometry():
    body = bytearray(52)
    struct.pack_into('<II', body, 0, GEOM_MAGIC, 52)
    body[8:40] = b'\0' * 32
    struct.pack_into('<III', body, 40, MAX_SIZE, SLOTS, BLOCK)
    body[8:40] = sha(bytes(body))
    return bytes(body) + b'\0' * (4096 - 52)


def tables(names, overlap):
    part = b''
    ext = b''
    first_sector = 2048
    for i, name in enumerate(names):
        start = 2048 if (overlap and name == 'vendor') else first_sector
        part += struct.pack('<36sIIII', name.encode(), ATTR_READONLY, i, 1, 1)
        ext += struct.pack('<QIQI', 512, 0, start, 0)   # 256 KiB, linear
        first_sector += 512
    # liblp keeps an implicit group 0 called "default": lpmake writes it with a
    # maximum of 0, and the real partitions name the group after it.
    group = struct.pack('<36sIQ', b'default', 0, 0)
    group += struct.pack('<36sIQ', b'main', 0, DEVICE - 65536 * SLOTS * 2)
    device = struct.pack('<QIIQ36sI', 2048, 1048576, 0, DEVICE, b'super', 0)
    part_off = 0
    ext_off = len(part)
    grp_off = ext_off + len(ext)
    dev_off = grp_off + len(group)
    body = part + ext + group + device
    desc = [(part_off, len(names), 52), (ext_off, len(names), 24),
            (grp_off, 2, 48), (dev_off, 1, 64)]
    return body, desc


def metadata(names, overlap, break_meta):
    body, desc = tables(names, overlap)
    header_size = 128
    head = bytearray(header_size)
    struct.pack_into('<IHHI', head, 0, HDR_MAGIC, 10, 0, header_size)
    head[12:44] = b'\0' * 32
    struct.pack_into('<I', head, 44, len(body))
    head[48:80] = sha(body)
    for i, (off, num, size) in enumerate(desc):
        struct.pack_into('<III', head, 80 + 12 * i, off, num, size)
    head[12:44] = sha(bytes(head))
    if break_meta:
        head[0] ^= 0xFF
    return bytes(head) + body


def sparse_image(raw):
    """One raw sparse chunk over the whole device."""
    blocks = len(raw) // BLOCK
    head = struct.pack('<IHHHHIIII', 0xED26FF3A, 1, 0, 28, 12, BLOCK,
                       blocks, 1, 0)
    chunk = struct.pack('<HHII', 0xCAC1, 0, blocks, 12 + len(raw))
    return head + chunk + raw


def main(argv):
    if len(argv) < 2:
        sys.stderr.write('usage: make-super.py OUT.img [flags]\n')
        return 1
    out = argv[1]
    names = ['system', 'vendor', 'product', 'system_ext', 'odm', 'vendor_dlkm']
    if '--no-system-ext' in argv:
        names.remove('system_ext')
    overlap = '--overlap' in argv
    break_meta = '--break-metadata' in argv
    sparse = '--sparse' in argv

    raw = bytearray(DEVICE)
    geo = geometry()
    raw[4096:8192] = geo
    raw[8192:12288] = geo
    meta = metadata(names, overlap, break_meta)
    for slot in range(SLOTS):
        at = 12288 + slot * MAX_SIZE
        raw[at:at + len(meta)] = meta
        backup = 12288 + (SLOTS + slot) * MAX_SIZE
        raw[backup:backup + len(meta)] = meta
    data = sparse_image(bytes(raw)) if sparse else bytes(raw)
    with open(out, 'wb') as f:
        f.write(data)
    print('%s: %d bytes, %d partition(s)%s' % (out, len(data), len(names),
                                               ', sparse' if sparse else ''))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
