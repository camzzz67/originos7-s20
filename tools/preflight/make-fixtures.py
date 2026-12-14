#!/usr/bin/env python3
"""make-fixtures.py - build small flash zips for tools/preflight/selftest.sh.

Each fixture is a real zip with a real liblp table, a real Android boot header
and a real DTBO header, scaled to the TEST device of selftest-devices.conf. The
content probes are plain text inside the partition bytes, exactly where the
vendor build.prop and the product file names sit in a real image.

Usage: python3 make-fixtures.py <output dir>
It writes the zips and prints one line per zip: name and the result expected.
"""

import hashlib
import io
import os
import stat
import struct
import sys
import zipfile

MIB = 1024 * 1024
BLOCK = 512
META_MAX = 65536
META_SLOTS = 2
META_AT = 12288
SUPER = 8 * MIB
ALIGN = MIB

AREA = {
    "system": 768 * 1024,
    "system_ext": 64 * 1024,
    "product": 128 * 1024,
    "vendor": 256 * 1024,
    "odm": 16 * 1024,
}

TEXT = {
    "system": b"ro.build.version.sdk=37\nro.product.model=S20\n"
              b"libfs_mgr.so\nlibfs_mgr_binder.so\nservices.jar\n",
    "product": b"apns-conf.xml\nmcc=\"208\"\ngcam-first-boot.rc\n"
               b"originos-fod.rc\noriginos-display.rc\n",
    # target-level 4 is the real factory x1s vendor level (docs/VENDOR-LEVEL.md
    # section 2). It is a regression case: no control gates on this number, so
    # the "good" fixture must still pass with it.
    "vendor": b"ro.vendor.build.version.sdk=33\nro.vendor.build.version.release=13\n"
              b"ro.vendor.api_level=33\n"
              b"<manifest version=\"2.0\" type=\"device\" target-level=\"4\">\n",
    "system_ext": b"",
    "odm": b"",
}


# ------------------------------------------------------------------ builder
def build_super(parts, texts):
    """Return (image bytes, {name: sha256 of its bytes}, {name: start}).

    parts: {name: size in bytes}. The table is written like lpmake writes it:
    geometry at 4096, metadata at 12288, the partitions after a 1 MiB align.
    """
    names = list(parts)
    starts = {}
    cursor = ALIGN
    for name in names:
        starts[name] = cursor
        cursor = ((cursor + parts[name] + ALIGN - 1) // ALIGN) * ALIGN
    image_size = cursor

    # tables
    partition_blob = b""
    extent_blob = b""
    for i, name in enumerate(names):
        raw = name.encode()
        partition_blob += raw.ljust(36, b"\0")
        partition_blob += struct.pack("<IIII", 0, i, 1, 0)
        # LpMetadataExtent is packed: u64 sectors, u32 type, u64 target_data,
        # u32 target_source. No padding before target_data: an image written
        # with padding hid the parser bug for months.
        extent_blob += struct.pack("<QIQI", parts[name] // BLOCK, 0,
                                   starts[name] // BLOCK, 0)
    group_blob = b"main".ljust(36, b"\0") + struct.pack("<IQ", 0, 0)
    device_blob = struct.pack("<QIIQ", 0, ALIGN, 0, SUPER) + b"".ljust(36, b"\0") + struct.pack("<I", 0)

    t_off = 0
    p_desc = (t_off, len(names), 52)
    t_off += len(partition_blob)
    e_desc = (t_off, len(names), 24)
    t_off += len(extent_blob)
    g_desc = (t_off, 1, 48)
    t_off += len(group_blob)
    b_desc = (t_off, 1, 64)
    tables = partition_blob + extent_blob + group_blob + device_blob

    header = struct.pack("<IHHI", 0x414C5030, 10, 0, 256)
    header += b"\0" * 32                                   # header checksum
    header += struct.pack("<I", len(tables))
    header += hashlib.sha256(tables).digest()
    for desc in (p_desc, e_desc, g_desc, b_desc):
        header += struct.pack("<III", *desc)
    header += struct.pack("<I", 0)                          # flags
    header = header.ljust(256, b"\0")
    header = header[:12] + hashlib.sha256(header).digest() + header[44:]

    geom = struct.pack("<II", 0x616C4467, 52) + b"\0" * 32
    geom += struct.pack("<III", META_MAX, META_SLOTS, BLOCK)
    geom = geom[:8] + hashlib.sha256(geom).digest() + geom[40:]

    image = bytearray(image_size)
    image[4096:4096 + len(geom)] = geom
    for slot in range(META_SLOTS):
        at = META_AT + slot * META_MAX
        image[at:at + 256 + len(tables)] = header + tables

    hashes = {}
    for name in names:
        blob = bytearray(parts[name])
        text = texts.get(name, b"")
        blob[0:len(text)] = text
        image[starts[name]:starts[name] + parts[name]] = blob
        hashes[name] = hashlib.sha256(bytes(blob)).hexdigest()
    return bytes(image), hashes, starts


UPDATER = b"""getprop("ro.boot.em.model") == "SM-G981B" || abort("E3004: not an S20.");
assert(getprop("ro.product.device") == "x1s" || abort("E3004: not x1s."));
assert(run_program("/sbin/dd", "if=/dev/block/by-name/boot", "of=/sdcard/b.img") == "0", "E5001");
if (run_program("/sbin/sh", package_extract_file("check-super.sh")) != "0") then
  abort("E1002: super check failed.");
endif;
assert(package_extract_file("super.img", "/dev/block/by-name/super"), "E1001");
assert(package_extract_file("boot.img", "/dev/block/by-name/boot"), "E1001");
assert(package_extract_file("dtbo.img", "/dev/block/by-name/dtbo"), "E1001");
"""

BAD_UPDATER = UPDATER.replace(
    b'assert(package_extract_file("dtbo.img", "/dev/block/by-name/dtbo"), "E1001");\n',
    b'assert(package_extract_file("dtbo.img", "/dev/block/by-name/modem"), "E1001");\n')


def boot_img(size):
    body = bytearray(size)
    body[0:8] = b"ANDROID!"
    struct.pack_into("<I", body, 8, size)                  # kernel size, unused here
    return bytes(body)


def dtbo_img(size):
    body = bytearray(size)
    body[0:4] = b"\xd7\xb7\xab\x1e"      # DTBO magic 0xd7b7ab1e, big-endian
    return bytes(body)


def write_zip(path, files):
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as zf:
        for name, data in files:
            info = zipfile.ZipInfo(name, date_time=(2026, 12, 12, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (0o644 & 0xFFFF) << 16
            zf.writestr(info, data)


def make(out, parts=None, texts=None, boot=True, dtbo=True, script=UPDATER,
         corrupt_geom=False, sparse=False, dtbo_bad=False, dump=None):
    parts = dict(parts or AREA)
    texts = dict(texts if texts is not None else TEXT)
    image, hashes, starts = build_super(parts, texts)

    if corrupt_geom:
        image = bytearray(image)
        image[4096 + 20] ^= 0xFF
        image = bytes(image)
    if sparse:
        image = b"\x3a\xff\x26\xed" + image[4:]

    boot_bytes = boot_img(200 * 1024) if boot else None
    dtbo_bytes = dtbo_img(65536) if dtbo else None
    if dtbo_bad:
        dtbo_bytes = bytes(65536)

    lines = ["super %d bytes" % len(image)]
    sums = []
    for name in parts:
        sums.append("%s %d %s.img" % (hashes[name], parts[name], name))
    if boot:
        lines.append("boot %d bytes" % len(boot_bytes))
        sums.append("%s %d boot.img" % (hashlib.sha256(boot_bytes).hexdigest(), len(boot_bytes)))
    if dtbo:
        lines.append("dtbo %d bytes" % len(dtbo_bytes))
        sums.append("%s %d dtbo.img" % (hashlib.sha256(dtbo_bytes).hexdigest(), len(dtbo_bytes)))

    check = ("#!/sbin/sh\nEXPECTED=%d\n"
             "REAL=$(blockdev --getsize64 /dev/block/by-name/super)\n"
             "if [ \"$REAL\" -lt \"$EXPECTED\" ]; then exit 10; fi\n"
             "exit 0\n" % len(image))

    files = [("super.img", image), ("check-super.sh", check.encode()),
             ("FLASH-INFO.txt", ("\n".join(lines) + "\n").encode()),
             ("images.sha256", ("\n".join(sums) + "\n").encode()),
             ("META-INF/com/google/android/updater-script", script),
             ("META-INF/com/google/android/update-binary", b"\x7fELF" + b"\0" * 60)]
    if boot:
        files.append(("boot.img", boot_bytes))
    if dtbo:
        files.append(("dtbo.img", dtbo_bytes))
    if dump:
        # What the table says, for the selftest case that proves the reader.
        with open(dump, "w") as fh:
            for name in parts:
                fh.write("%s %d %d %s\n" % (name, starts[name], parts[name], hashes[name]))
    path = os.path.join(out, "fixture.zip")
    write_zip(path, files)
    return path


CASES = []


def case(name, expect, grep, **kwargs):
    CASES.append((name, expect, grep, kwargs))


case("good", 0, "PRÊT À FLASHER")
case("no-vendor", 1, "Z07", parts={k: v for k, v in AREA.items() if k != "vendor"})
case("other-vendor", 1, "C13", texts=dict(TEXT, vendor=(
    b"ro.vendor.build.version.sdk=30\n<manifest version=\"2.0\" type=\"device\" "
    b"target-level=\"4\">\n")))
case("unpatched-system", 1, "C06", texts=dict(TEXT, system=TEXT["system"] + b"Vivo3rdAlgoService\n"))
case("oversize-super", 1, "Z03", parts=dict(AREA, system=9 * MIB))
case("no-boot", 1, "Z02", boot=False)
case("bad-dtbo", 1, "Z10", dtbo_bad=True)
case("bad-liblp", 1, "Z05", corrupt_geom=True)
case("sparse-super", 1, "Z04", sparse=True)
case("bad-script", 1, "Z11", script=BAD_UPDATER)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)
    for name, expect, grep, kwargs in CASES:
        dump = os.path.join(out, "starts.txt") if name == "good" else None
        path = make(out, dump=dump, **kwargs)
        target = os.path.join(out, name + ".zip")
        os.replace(path, target)
        print("%-18s expect exit %d, %s" % (name, expect, grep))
        os.chmod(target, 0o644)
    trunc = open(os.path.join(out, "good.zip"), "rb").read()
    with open(os.path.join(out, "truncated.zip"), "wb") as fh:
        fh.write(trunc[:len(trunc) // 2])
    print("%-18s expect exit 1, Z01" % "truncated")


if __name__ == "__main__":
    main()
