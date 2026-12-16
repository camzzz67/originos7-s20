#!/usr/bin/env python3
"""Check that a boot.img is the pinned boot with only its ramdisk replaced.

Usage: python3 tools/verify/boot-pin.py BASE_IMAGE CANDIDATE_IMAGE

Exit 0 when CANDIDATE has the same header (except ramdisk_size at offset 16
and the recomputed id at 576..608), kernel, other sections and trailing bytes
as BASE, its ramdisk section is a gzip stream, and its id is the mkbootimg
SHA-1 of its five sections. The header is Android boot v2: page aligned,
kernel then ramdisk then optional second, recovery_dtbo and dtb, all padded to
the page.

The pack applies hw/boot/05-ramdisk-fstab.sh to the pinned boot in place, so
the packed boot.img no longer has the sha256 of the pin (run 49464060665:
pin 3521f615..., packed a3965063...). This check proves that the kernel and
everything outside the ramdisk are still the pinned bytes.
"""

import hashlib
import struct
import sys


def u32(data, off):
    return struct.unpack_from('<I', data, off)[0]


def pad_len(n, page):
    return ((n + page - 1) // page) * page


def layout(data):
    if len(data) < 1660 or data[:8] != b'ANDROID!':
        raise ValueError('not an Android boot image')
    page = u32(data, 36)
    version = u32(data, 40)
    if page not in (2048, 4096, 8192, 16384):
        raise ValueError('bad page size %d' % page)
    if version != 2:
        raise ValueError('header version %d, want 2' % version)
    sizes = [u32(data, 8), u32(data, 16), u32(data, 24), u32(data, 1632), u32(data, 1648)]
    names = ('kernel', 'ramdisk', 'second', 'recovery_dtbo', 'dtb')
    secs, pos = {}, page
    for name, size in zip(names, sizes):
        secs[name] = (pos, size)
        pos += pad_len(size, page)
    if pos > len(data):
        raise ValueError('sections cut: end %d, file %d' % (pos, len(data)))
    return page, secs, pos


def main():
    if len(sys.argv) != 3:
        sys.stderr.write('usage: boot-pin.py BASE_IMAGE CANDIDATE_IMAGE\n')
        return 2
    base = open(sys.argv[1], 'rb').read()
    cand = open(sys.argv[2], 'rb').read()
    try:
        bpage, bsecs, bend = layout(base)
        cpage, csecs, cend = layout(cand)
    except (OSError, ValueError, struct.error) as exc:
        sys.stderr.write('boot-pin: %s\n' % exc)
        return 1
    if bpage != cpage:
        sys.stderr.write('boot-pin: page size differs\n')
        return 1
    if len(cand) < cend:
        sys.stderr.write('boot-pin: candidate is cut\n')
        return 1
    # Header: every byte the same except ramdisk_size (16..19) and id (576..607).
    bh, ch = bytearray(base[:bpage]), bytearray(cand[:cpage])
    bh[16:20] = b'\0\0\0\0'
    ch[16:20] = b'\0\0\0\0'
    bh[576:608] = b'\0' * 32
    ch[576:608] = b'\0' * 32
    if bh != ch:
        sys.stderr.write('boot-pin: the header is not the pinned one\n')
        return 1
    # The id field must be the mkbootimg SHA-1 of the candidate's sections.
    sha = hashlib.sha1()
    for name in ('kernel', 'ramdisk', 'second', 'recovery_dtbo', 'dtb'):
        pos, size = csecs[name]
        sha.update(cand[pos:pos + size])
        sha.update(struct.pack('<I', size))
    if cand[576:608] != sha.digest() + b'\0' * 12:
        sys.stderr.write('boot-pin: the header id is not the mkbootimg SHA-1\n')
        return 1
    # Kernel and every other section: exact bytes.
    for name in ('kernel', 'second', 'recovery_dtbo', 'dtb'):
        bpos, bsize = bsecs[name]
        cpos, csize = csecs[name]
        if bsize != csize or cand[cpos:cpos + csize] != base[bpos:bpos + bsize]:
            sys.stderr.write('boot-pin: the %s section is not the pinned one\n' % name)
            return 1
    # Bytes after the last section (Samsung trailing area): exact bytes.
    if cand[cend:] != base[bend:]:
        sys.stderr.write('boot-pin: the bytes after the sections differ from the pin\n')
        return 1
    # Ramdisk padding to the page must be zero, as bootimg_ramdisk.build writes.
    rpos, rsize = csecs['ramdisk']
    if rsize == 0 or cand[rpos:rpos + 2] != b'\x1f\x8b':
        sys.stderr.write('boot-pin: the candidate ramdisk is not gzip\n')
        return 1
    pad_end = rpos + pad_len(rsize, cpage)
    if any(cand[rpos + rsize:pad_end]):
        sys.stderr.write('boot-pin: non-zero padding after the ramdisk\n')
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
