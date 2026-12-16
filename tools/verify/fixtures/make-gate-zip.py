#!/usr/bin/env python3
"""Build a small ROM zip for tools/verify/check-zip.sh.

Usage: python3 tools/verify/fixtures/make-gate-zip.py OUTDIR [--no-mapping]
           [--bad-boot] [--bad-flash-info] [--no-dtbo]
           [--bad-update-binary] [--extract-super]

Print the path of the zip, then the path of the boot pin of that zip.

The images are small and fake: a 64 KiB super.img, a system image of a few
KiB, a boot.img of a few KiB. The paths and the checks are the ones of a real
zip. This zip is never flashed, never uploaded, and carries FIXTURE-MARKER.txt.
The system image is a real EROFS when mkfs.erofs is on the machine, and a plain
file that carries the same names when it is not.
"""

import gzip
import hashlib
import io
import os
import shutil
import struct
import subprocess
import sys
import zipfile

MARKER = b"""FAKE INPUT - verification fixture
Not a ROM. tools/verify/check-zip.sh reads this zip in a test only.
"""


def write(path, data):
    os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
    with open(path, 'wb') as f:
        f.write(data)


def cpio_header(mode, filesize, namesize):
    """A newc cpio header: 6 magic bytes, then 13 fields of 8 hex digits."""
    hdr = b'070701'
    hdr += b'%08X' % 0                                  # ino
    hdr += b'%08X' % mode                               # mode
    hdr += b'%08X' % 0                                  # uid
    hdr += b'%08X' % 0                                  # gid
    hdr += b'%08X' % 1                                  # nlink
    hdr += b'%08X' % 0                                  # mtime
    hdr += b'%08X' % filesize                           # filesize
    hdr += b'%08X' % 0                                  # devmajor
    hdr += b'%08X' % 0                                  # devminor
    hdr += b'%08X' % 0                                  # rdevmajor
    hdr += b'%08X' % 0                                  # rdevminor
    hdr += b'%08X' % namesize                           # namesize
    hdr += b'%08X' % 0                                  # check
    return hdr


def cpio_newc(entries):
    """A newc cpio archive from (name, content) pairs."""
    out = io.BytesIO()
    for name, content in entries:
        name_b = name.encode() + b'\0'
        out.write(cpio_header(0o100644, len(content), len(name_b)))
        out.write(name_b)
        out.write(b'\0' * ((4 - (110 + len(name_b)) % 4) % 4))
        out.write(content)
        out.write(b'\0' * ((4 - len(content) % 4) % 4))
    name_b = b'TRAILER!!!\0'
    out.write(cpio_header(0, 0, len(name_b)))
    out.write(name_b)
    out.write(b'\0' * ((4 - (110 + len(name_b)) % 4) % 4))
    return out.getvalue()


def boot_img(ramdisk, kernel=None, tail=b''):
    """An Android boot image, header v2, page 2048, one gzip ramdisk.

    Same layout as the S20 boot.img: the page aligned header, the kernel
    padded to the page, the ramdisk padded to the page, then optional
    trailing bytes (the stock image carries a non-zero trailing area).
    """
    page = 2048
    if kernel is None:
        kernel = b'FAKE-KERNEL-' * 300
    hdr = bytearray(page)
    hdr[0:8] = b'ANDROID!'
    struct.pack_into('<10I', hdr, 8, len(kernel), 0x10008000, len(ramdisk),
                     0x11000000, 0, 0, 0, page, 2, 0x200001a5)
    struct.pack_into('<I', hdr, 1632, 0)          # recovery_dtbo_size
    struct.pack_into('<Q', hdr, 1636, 0)          # recovery_dtbo_offset
    struct.pack_into('<I', hdr, 1644, 1660)       # header_size
    struct.pack_into('<I', hdr, 1648, 0)          # dtb_size
    struct.pack_into('<Q', hdr, 1652, 0x10000000) # dtb_addr
    sha = hashlib.sha1()
    for blob in (kernel, ramdisk, b'', b'', b''):
        sha.update(blob)
        sha.update(struct.pack('<I', len(blob)))
    hdr[576:608] = sha.digest() + b'\0' * 12
    hdr = bytes(hdr)

    def pad(blob):
        return blob + b'\0' * ((page - len(blob) % page) % page)
    return hdr + pad(kernel) + pad(ramdisk) + tail


FSTAB = """\
# fstab.exynos990, fixture, built by tools/verify
system     /system     erofs  ro wait,logical,first_stage_mount
system_ext /system_ext erofs  ro wait,logical,first_stage_mount
product    /product    erofs  ro wait,logical,first_stage_mount
vendor     /vendor     erofs  ro wait,logical,first_stage_mount
odm        /odm        erofs  ro wait,logical,first_stage_mount
vendor_dlkm /vendor_dlkm erofs ro wait,logical,first_stage_mount
"""


def system_image(path, mapping):
    """A real EROFS when mkfs.erofs is there, else a file that names the files."""
    src = os.path.join(os.path.dirname(path), 'system-src')
    shutil.rmtree(src, ignore_errors=True)
    os.makedirs(os.path.join(src, 'etc/selinux/mapping'))
    os.makedirs(os.path.join(src, 'apex'))
    for name in mapping:
        write(os.path.join(src, 'etc/selinux/mapping', name), b';; fixture mapping\n')
    write(os.path.join(src, 'apex/com.android.vndk.v30.apex'), b'FIXTURE APEX\n')
    mkfs = shutil.which('mkfs.erofs')
    if mkfs:
        r = subprocess.run([mkfs, path, src], capture_output=True)
        if r.returncode == 0:
            return 'erofs'
    lines = ['fixture system image, plain bytes, not EROFS']
    lines += ['etc/selinux/mapping/' + n for n in mapping]
    lines += ['apex/com.android.vndk.v30.apex']
    write(path, ('\n'.join(lines) + '\n').encode())
    return 'plain'


def main():
    args = [a for a in sys.argv[1:]]
    if not args:
        sys.stderr.write('usage: make-gate-zip.py OUTDIR [flags]\n')
        return 1
    out = args.pop(0)
    no_mapping = '--no-mapping' in args
    bad_boot = '--bad-boot' in args
    bad_info = '--bad-flash-info' in args
    no_dtbo = '--no-dtbo' in args
    no_super_ext = '--no-system-ext-super' in args
    boot_tail = '--boot-tail' in args
    patched_boot = '--patched-boot' in args
    bad_ub = '--bad-update-binary' in args
    extract_super = '--extract-super' in args

    pkg = os.path.join(out, 'gate', 'pkg')
    shutil.rmtree(os.path.join(out, 'gate'), ignore_errors=True)
    os.makedirs(pkg)

    mapping = ['30.0.compat.cil'] if no_mapping else ['30.0.cil', '30.0.compat.cil']
    kind = system_image(os.path.join(pkg, 'system.img'), mapping)

    ramdisk = gzip.compress(cpio_newc([
        ('prop.default', b'ro.sf.lcd_density=600\n'),
        ('debug_ramdisk', b''),
        ('fstab.exynos990', FSTAB.encode()),
    ]), mtime=0)
    tail = (b'SAMSUNG-TRAILING-DATA-' * 64) if boot_tail else b''
    boot = boot_img(ramdisk, tail=tail)
    if patched_boot:
        # The pinned boot before hw/boot/05-ramdisk-fstab.sh: another fstab.
        pre = FSTAB.replace('nofail,logical,first_stage_mount', 'wait,logical,first_stage_mount')
        before = gzip.compress(cpio_newc([
            ('prop.default', b'\n'),
            ('fstab.exynos990', pre.encode()),
        ]), mtime=0)
        pin_boot = boot_img(before, tail=tail)
    else:
        pin_boot = boot
    base_path = os.path.join(out, 'gate', 'boot-base.img')
    write(base_path, pin_boot)
    if bad_boot:
        boot += b'\0' * 4096          # the pin no longer matches this image
    write(os.path.join(pkg, 'boot.img'), boot)

    # A real liblp table, hand-written by make-super.py: the gate reads it the
    # same way it reads the 9 GiB one, through tools/verify/check-super.sh.
    here = os.path.dirname(os.path.abspath(__file__))
    super_args = [sys.executable, os.path.join(here, 'make-super.py'),
                  os.path.join(pkg, 'super.img')]
    if no_super_ext:
        super_args.append('--no-system-ext')
    subprocess.run(super_args, check=True, capture_output=True)
    if not no_dtbo:
        write(os.path.join(pkg, 'dtbo.img'), b'\0' * 4096)
    write(os.path.join(pkg, 'vendor.img'), b'F' * 8192)

    super_sz = os.path.getsize(os.path.join(pkg, 'super.img'))
    vendor_sz = os.path.getsize(os.path.join(pkg, 'vendor.img'))
    if bad_info:
        super_sz += 1                 # FLASH-INFO.txt no longer tells the truth
    info = ['Origin OS 7 - FAKE ROM zip, built by tools/verify.', '']
    info.append('  %-8s %d bytes' % ('super', super_sz))
    info.append('  %-8s %d bytes' % ('boot', len(boot)))
    info.append('  %-8s %d bytes' % ('vendor', vendor_sz))
    info.append('')
    info.append('FAKE INPUT: the images are small and fake. This zip is never flashed.')
    write(os.path.join(pkg, 'FLASH-INFO.txt'), ('\n'.join(info) + '\n').encode())

    write(os.path.join(pkg, 'check-vendor.sh'),
          ('#!/sbin/sh\n# FAKE check-vendor.sh, built by tools/verify.\n'
           'EXPECTED_VENDOR=%d\nEXPECTED_ODM=540672\nexit 0\n' % vendor_sz).encode())
    ub = (b'#!/sbin/sh\n# FAKE update-binary, built by tools/verify.\n'
          b'# calls install-logical.sh\nsh /tmp/install-logical.sh\nexit 0\n')
    if bad_ub:
        # The defect of v4: an update-binary that is not our shell installer.
        ub = (b'#!/sbin/sh\n# FAKE edify update-binary, built by tools/verify.\n'
              b'# no install step here\nexit 1\n')
    write(os.path.join(pkg, 'META-INF/com/google/android/update-binary'), ub)
    us = b'# FAKE updater-script, built by tools/verify.\n'
    if extract_super:
        us += b'package_extract_file("super.img", "/dev/block/by-name/super");\n'
    write(os.path.join(pkg, 'META-INF/com/google/android/updater-script'), us)
    write(os.path.join(pkg, 'FIXTURE-MARKER.txt'), MARKER)

    digest = hashlib.sha256(pin_boot).hexdigest()
    pin = os.path.join(out, 'gate', 'boot-pin.txt')
    write(pin, ('# pin of the fake boot.img of this fixture\n'
                '%d %s fixture/boot.img\n' % (len(pin_boot), digest)).encode())

    name = 'OriginOS7-S20-gate-fixture'
    for flag, suffix in ((no_mapping, '-nomap'), (bad_boot, '-badboot'),
                         (bad_info, '-badinfo'), (no_dtbo, '-nodtbo'),
                         (boot_tail, '-tail'), (patched_boot, '-patched'),
                         (bad_ub, '-badub'), (extract_super, '-extractsuper')):
        if flag:
            name += suffix
    zip_path = os.path.join(out, 'gate', name + '.zip')
    with zipfile.ZipFile(zip_path, 'w', zipfile.ZIP_DEFLATED) as z:
        for root, _dirs, files in os.walk(pkg):
            for f in sorted(files):
                full = os.path.join(root, f)
                z.write(full, os.path.relpath(full, pkg))
    print(zip_path)
    print(pin)
    print(base_path)
    sys.stderr.write('fixture: system image is %s\n' % kind)
    return 0


if __name__ == '__main__':
    sys.exit(main())
