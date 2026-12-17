#!/usr/bin/env python3
"""Build a small synthetic release zip for tools/audit/stream-verify.py tests.

Usage: python3 tools/audit/fixtures/stream-bench.py OUTDIR [--bad-flash] [--bad-boot]

The zip has the v10 layout (FORMAT=1 FLASH-INFO, five logical partitions,
super.img, boot.img, dtbo.img, images.sha256, installer scripts) but the images
are tiny fakes. It is a bench input, never a ROM and never uploaded.
Writes OUTDIR/stream-fixture.zip, OUTDIR/devices.conf and OUTDIR/expected.env.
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

SUPER_DEVICE = 4 * 1024 * 1024
GROUP_MAX = 3 * 1024 * 1024 + 768 * 1024
PART_SIZE = 256 * 1024
PARTS = ("system", "system_ext", "product", "vendor", "odm")

FSTAB = """\
system     /system     erofs  ro wait,logical,first_stage_mount
system_ext /system_ext erofs  ro nofail,logical,first_stage_mount
product    /product    erofs  ro nofail,logical,first_stage_mount
vendor     /vendor     erofs  ro wait,logical,first_stage_mount
odm        /odm        erofs  ro wait,logical,first_stage_mount
"""


def cpio_header(mode, filesize, namesize):
    hdr = b"070701"
    for value in (0, mode, 0, 0, 1, 0, filesize, 0, 0, 0, 0, namesize, 0):
        hdr += b"%08X" % value
    return hdr


def cpio_newc(entries):
    out = io.BytesIO()
    for name, content in entries:
        nb = name.encode() + b"\0"
        out.write(cpio_header(0o100644, len(content), len(nb)))
        out.write(nb)
        out.write(b"\0" * ((4 - (110 + len(nb)) % 4) % 4))
        out.write(content)
        out.write(b"\0" * ((4 - len(content) % 4) % 4))
    nb = b"TRAILER!!!\0"
    out.write(cpio_header(0, 0, len(nb)))
    out.write(nb)
    out.write(b"\0" * ((4 - (110 + len(nb)) % 4) % 4))
    return out.getvalue()


def boot_img(ramdisk, kernel):
    page = 2048
    hdr = bytearray(page)
    hdr[0:8] = b"ANDROID!"
    struct.pack_into("<10I", hdr, 8, len(kernel), 0x10008000, len(ramdisk),
                     0x11000000, 0, 0, 0, page, 2, 0x200001a5)
    struct.pack_into("<I", hdr, 1632, 0)
    struct.pack_into("<Q", hdr, 1636, 0)
    struct.pack_into("<I", hdr, 1644, 1660)
    struct.pack_into("<I", hdr, 1648, 0)
    struct.pack_into("<Q", hdr, 1652, 0x10000000)
    sha = hashlib.sha1()
    for blob in (kernel, ramdisk, b"", b"", b""):
        sha.update(blob)
        sha.update(struct.pack("<I", len(blob)))
    hdr[576:608] = sha.digest() + b"\0" * 12
    hdr = bytes(hdr)

    def pad(blob):
        return blob + b"\0" * ((page - len(blob) % page) % page)
    return hdr + pad(kernel) + pad(ramdisk)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def main(argv):
    if len(argv) < 2:
        sys.stderr.write("usage: stream-bench.py OUTDIR [--bad-flash] [--bad-boot]\n")
        return 1
    out = os.path.abspath(argv[1])
    flags = set(argv[2:])
    here = os.path.dirname(os.path.abspath(__file__))
    repo = os.path.dirname(os.path.dirname(os.path.dirname(here)))
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(os.path.join(out, "build"))

    # super.img with a real liblp table (five partitions, group_basic).
    imgdir = os.path.join(out, "build", "parts")
    os.makedirs(imgdir)
    # lp-write requires an image path per partition that it reads.
    for n in PARTS:
        p = os.path.join(imgdir, n + ".img")
        with open(p, "wb") as f:
            f.write((b"PART-" + n.encode() + b"\n") * (PART_SIZE // 16 + 1))
            f.truncate(PART_SIZE)
    cmd = [sys.executable, os.path.join(repo, "ci/rehearse/lp-write.py"),
           "--device", "super:%d" % SUPER_DEVICE,
           "--metadata-size", "65536", "--metadata-slots", "2",
           "--group", "group_basic:%d" % GROUP_MAX]
    for n in PARTS:
        cmd += ["--partition", "%s:readonly:%d:group_basic" % (n, PART_SIZE),
                "--image", "%s=%s" % (n, os.path.join(imgdir, n + ".img"))]
    cmd += ["--output", os.path.join(out, "build", "super.img")]
    g = subprocess.run(cmd, capture_output=True, text=True)
    if g.returncode != 0:
        sys.stderr.write(g.stdout + g.stderr)
        return 1
    super_bytes = open(os.path.join(out, "build", "super.img"), "rb").read()
    super_sha = sha256(super_bytes)

    kernel = b"FAKE-KERNEL-erofs-" * 300
    if "--bad-boot" in flags:
        kernel = b"FAKE-KERNEL-NO-FS-" * 300
    ramdisk = gzip.compress(cpio_newc([
        ("fstab.exynos990", FSTAB.encode()),
    ]), mtime=0)
    boot_bytes = boot_img(ramdisk, kernel)
    dtbo_bytes = b"\x11" * 4096

    def asset(path):
        return open(os.path.join(repo, path), "rb").read()
    update_binary = asset("assets/update-binary")
    install_logical = asset("assets/install-logical.sh")
    updater_script = asset("assets/updater-script")
    check_super = asset("assets/check-super.sh").replace(
        b"EXPECTED_BYTES", str(len(super_bytes)).encode())

    info_super = len(super_bytes) + (1 if "--bad-flash" in flags else 0)
    flash_info = "\n".join([
        "FORMAT=1",
        "VERSION=stream-test",
        "SUPER_PARTITION=%d" % SUPER_DEVICE,
        "SUPER_IMAGE=%d" % info_super,
        "GROUP_NAME=group_basic",
        "GROUP_MAX=%d" % GROUP_MAX,
        "PARTITION_COUNT=5",
    ] + ["PARTITION %s %d" % (n, PART_SIZE) for n in PARTS]) + "\n"
    images = (
        ("super.img", super_bytes),
        ("boot.img", boot_bytes),
        ("dtbo.img", dtbo_bytes),
    )
    images_sha = "".join("%s  %d  %s\n" % (sha256(d), len(d), n)
                         for n, d in images)

    files = [
        ("super.img", super_bytes),
        ("boot.img", boot_bytes),
        ("dtbo.img", dtbo_bytes),
        ("META-INF/com/google/android/update-binary", update_binary),
        ("META-INF/com/google/android/updater-script", updater_script),
        ("install-logical.sh", install_logical),
        ("check-super.sh", check_super),
        ("images.sha256", images_sha.encode()),
        ("FLASH-INFO.txt", flash_info.encode()),
    ]
    dirs = [
        "META-INF/", "META-INF/com/", "META-INF/com/google/",
        "META-INF/com/google/android/",
    ]
    zip_path = os.path.join(out, "stream-fixture.zip")
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as zf:
        for d in dirs:
            zi = zipfile.ZipInfo(d)
            zi.external_attr = (0o40755 << 16)
            zf.writestr(zi, b"", compress_type=zipfile.ZIP_STORED)
        for name, data in files:
            zf.writestr(name, data, compress_type=zipfile.ZIP_DEFLATED)

    zdata = open(zip_path, "rb").read()
    conf = os.path.join(out, "devices.conf")
    with open(conf, "w") as f:
        f.write("# stream test fixture; not a device\n"
                "FIX super=%d group=%d boot=1048576 dtbo=65536 min_free=0\n" %
                (SUPER_DEVICE, GROUP_MAX))
    env = os.path.join(out, "expected.env")
    with open(env, "w") as f:
        f.write("ZIP=%s\n" % zip_path)
        f.write("CONF=%s\n" % conf)
        f.write("SIZE=%d\n" % len(zdata))
        f.write("SHA256=%s\n" % sha256(zdata))
        f.write("MD5=%s\n" % hashlib.md5(zdata).hexdigest())
        f.write("SUPER_SIZE=%d\n" % len(super_bytes))
        f.write("SUPER_SHA256=%s\n" % super_sha)
    print(zip_path)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
