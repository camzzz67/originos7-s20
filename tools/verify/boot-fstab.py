#!/usr/bin/env python3
"""Read the fstab out of an Android boot image, without unpacking it to disk.

Usage: python3 tools/verify/boot-fstab.py BOOT.IMG

Print the content of every file whose name starts with "fstab", one block per
file, each block headed by "### <name>". Exit 0 when at least one fstab was
found, 1 when none was, 2 on a bad argument or an unreadable file.

How it reads: an Android boot image (header v2, page size 2048 on this phone)
holds the kernel, then the ramdisk. The ramdisk is a gzip stream of a cpio
archive in the "newc" format. This script finds the gzip magic after the
kernel, stops at the end of the gzip stream, and walks the cpio entries in
memory. It never writes a file and never needs cpio, which a small CI runner
may not have.
"""

import gzip
import io
import os
import struct
import sys


def read_boot(path):
    """Return the bytes of the ramdisk, or None when this is not a boot image."""
    with open(path, 'rb') as f:
        data = f.read()
    if data[:8] != b'ANDROID!':
        return None
    page = 2048
    if len(data) >= 48:
        try:
            (page,) = struct.unpack_from('<I', data, 36)
        except struct.error:
            return None
        if page not in (2048, 4096, 8192, 16384):
            page = 2048
    kernel_size = 0
    try:
        (kernel_size,) = struct.unpack_from('<I', data, 8)
    except struct.error:
        pass
    start = page + ((kernel_size + page - 1) // page) * page
    gz = data.find(b'\x1f\x8b\x08', start)
    if gz < 0:
        gz = data.find(b'\x1f\x8b\x08')
    if gz < 0:
        return None
    try:
        return gzip.GzipFile(fileobj=io.BytesIO(data[gz:])).read()
    except (OSError, EOFError):
        return None


def cpio_entries(blob):
    """Yield (name, content) for the newc cpio archive in blob."""
    pos = 0
    while pos + 110 <= len(blob):
        if blob[pos:pos + 6] not in (b'070701', b'070702'):
            return
        try:
            fields = [int(blob[pos + 6 + 8 * i:pos + 14 + 8 * i], 16) for i in range(13)]
        except ValueError:
            return
        mode, filesize, namesize = fields[1], fields[6], fields[11]
        name_at = pos + 110
        name = blob[name_at:name_at + namesize - 1].decode('utf-8', 'replace')
        data_at = name_at + ((namesize + 3) // 4) * 4
        content = blob[data_at:data_at + filesize]
        pos = data_at + ((filesize + 3) // 4) * 4
        if name == 'TRAILER!!!':
            return
        if mode & 0o170000 == 0o100000:
            yield name, content


def main():
    if len(sys.argv) != 2:
        sys.stderr.write('usage: boot-fstab.py BOOT.IMG\n')
        return 2
    path = sys.argv[1]
    if not os.path.isfile(path):
        sys.stderr.write('boot-fstab.py: no such file: %s\n' % path)
        return 2
    try:
        ramdisk = read_boot(path)
    except OSError as exc:
        sys.stderr.write('boot-fstab.py: %s\n' % exc)
        return 2
    if ramdisk is None:
        return 1
    found = 0
    for name, content in cpio_entries(ramdisk):
        base = os.path.basename(name)
        if base.startswith('fstab'):
            found += 1
            print('### ' + base)
            sys.stdout.write(content.decode('utf-8', 'replace'))
            if not content.endswith(b'\n'):
                print()
    return 0 if found else 1


if __name__ == '__main__':
    sys.exit(main())
