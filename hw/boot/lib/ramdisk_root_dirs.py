#!/usr/bin/env python3
"""ramdisk_root_dirs.py - add the root directories the AOSP 17 second stage needs.

The v10 ramdisk root has only debug_ramdisk, dev, mnt, proc and sys.  Android
17 second-stage init calls MountExtraFilesystems() before apexd and zygote:

  system/core/init/init.cpp (android17-release):
    CHECKCALL(mount("tmpfs", "/apex", "tmpfs", ...));
    if (NeedsTwoMountNamespaces()) {
        CHECKCALL(mount("tmpfs", "/bootstrap-apex", "tmpfs", ...));
    }
    CHECKCALL(mount("tmpfs", "/linkerconfig", "tmpfs", ...));

CHECKCALL is PLOG(FATAL).  mount() returns ENOENT when the target directory is
absent, so init dies before apexd.  The same init.rc early-init block runs
`mount tmpfs tmpfs /tmp` before apexd-bootstrap; /tmp is absent from v10 too.

This tool adds those four directories to the root of an existing boot.img,
with owner root, mode 0755, nlink 2, mtime 0 and an empty body.  Every other
cpio record is written back with its own header, so nothing else changes.  The
kernel, second, recovery_dtbo and dtb sections are copied byte for byte.  The
boot header is rebuilt for header v2 with the canonical page layout and its
mkbootimg SHA-1 id recomputed over the five sections.

The script reads its own output back and compares it with the source boot:
every v10 entry must be byte for byte identical, the four new entries must be
present with the expected fields, and no other entry may appear or disappear.
It also checks that the header page differs only in ramdisk_size and id, and
that the trailing bytes are identical.  Any other difference stops the script
(exit 1).

Usage:
  ramdisk_root_dirs.py --boot <v10 boot.img> --out <v11 boot.img>
                       [--diff <proof.txt>]
"""

import argparse
import gzip
import hashlib
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


bootimg = load("bootimg_ramdisk")
cpio = load("ramdisk_cpio")

# Root directories required by AOSP 17 second-stage init before apexd.
# /apex, /bootstrap-apex and /linkerconfig: MountExtraFilesystems().
# /tmp: init.rc early-init `mount tmpfs tmpfs /tmp` before apexd-bootstrap.
ROOT_DIRS = ("apex", "bootstrap-apex", "linkerconfig", "tmp")
DIR_MODE = 0o040755
DIR_UID = 0
DIR_GID = 0
DIR_NLINK = 2
DIR_MTIME = 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--boot", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--diff", default="")
    args = ap.parse_args()

    image = bootimg.read(args.boot)
    page = image["page_size"]
    raw = gzip.decompress(image["ramdisk"])
    records = cpio.read(raw)
    before = cpio.read(raw)
    print("- boot: %s (%d bytes), page %d, header %d"
          % (args.boot, len(image["_data"]), page, image["header_version"]))
    print("- ramdisk: %d entries, %d bytes gzipped"
          % (len(records), len(image["ramdisk"])))

    names = {r.name for r in records}
    present = [d for d in ROOT_DIRS if d in names]
    if present:
        raise SystemExit("ECHEC: the source ramdisk already has %s"
                         % ", ".join(present))

    next_ino = max(r.ino for r in records) + 1
    for name in ROOT_DIRS:
        records.append(cpio.Record(ino=next_ino, mode=DIR_MODE, uid=DIR_UID,
                                   gid=DIR_GID, nlink=DIR_NLINK,
                                   mtime=DIR_MTIME, data=b"", name=name))
        next_ino += 1
        print("- added root directory: /%s (mode 0755, uid 0, gid 0)" % name)

    new_raw = cpio.write(records)
    new_gz = gzip.compress(new_raw, 9, mtime=0)
    print("- ramdisk: %d -> %d bytes gzipped"
          % (len(image["ramdisk"]), len(new_gz)))

    out = bootimg.build(image, new_gz)
    with open(args.out, "wb") as fh:
        fh.write(out)
    print("- written: %s (%d bytes, sha256 %s)"
          % (args.out, len(out), hashlib.sha256(out).hexdigest()))

    # Read the file back, not the in-memory value.
    check = bootimg.read(args.out)
    for name in ("kernel", "second", "recovery_dtbo", "dtb"):
        if check[name] != image[name]:
            raise SystemExit("ECHEC: the %s section changed" % name)
    if check["_tail"] != image["_tail"]:
        raise SystemExit("ECHEC: the trailing bytes changed")

    # The header page must differ only in ramdisk_size (16..20) and id (576..608).
    old_head = image["_data"][:page]
    new_head = check["_data"][:page]
    if len(old_head) != len(new_head):
        raise SystemExit("ECHEC: the header page length changed")
    changed = [i for i in range(page) if old_head[i] != new_head[i]]
    allowed = set(range(16, 20)) | set(range(576, 608))
    wrong = [i for i in changed if i not in allowed]
    if wrong:
        raise SystemExit("ECHEC: the header changed outside ramdisk_size/id: %s"
                         % wrong[:16])
    if old_head[16:20] == new_head[16:20]:
        raise SystemExit("ECHEC: ramdisk_size did not change")
    calc = bootimg.boot_id([check[n] for n in bootimg.SECTIONS_V2])
    if check["id"][:20] != calc or check["id"][20:] != b"\0" * 12:
        raise SystemExit("ECHEC: the mkbootimg id is not the recomputed SHA-1")
    print("- kernel, second, recovery_dtbo and dtb: byte for byte identical")
    print("- header: v2 rebuilt; only ramdisk_size and id changed")
    print("- id: %s" % check["id"][:20].hex())

    if check["ramdisk"] != new_gz:
        raise SystemExit("ECHEC: the ramdisk of the new image is not the one written")
    back = cpio.read(gzip.decompress(check["ramdisk"]))
    before_by = {r.name: r for r in before}
    back_by = {r.name: r for r in back}
    expected_names = set(before_by) | set(ROOT_DIRS)
    if set(back_by) != expected_names:
        extra = sorted(set(back_by) - expected_names)
        gone = sorted(expected_names - set(back_by))
        raise SystemExit("ECHEC: entries removed (%s) or added (%s)"
                         % (", ".join(gone) or "none", ", ".join(extra) or "none"))
    same = 0
    for r in before:
        if back_by[r.name].raw() != r.raw():
            raise SystemExit("ECHEC: existing entry %s changed" % r.name)
        same += 1
    for name in ROOT_DIRS:
        r = back_by[name]
        if (r.mode != DIR_MODE or r.uid != DIR_UID or r.gid != DIR_GID or
                r.nlink != DIR_NLINK or r.mtime != DIR_MTIME or r.data != b""):
            raise SystemExit("ECHEC: added directory %s has wrong fields" % name)
    print("- entries: %d before, %d after, %d existing entries byte for byte identical"
          % (len(before), len(back), same))
    print("- added: %s; removed: none" % ", ".join(ROOT_DIRS))

    proof = []
    proof.append("boot root directories proof")
    proof.append("source: %s (%d bytes, sha256 %s)"
                 % (args.boot, len(image["_data"]),
                    hashlib.sha256(image["_data"]).hexdigest()))
    proof.append("result: %s (%d bytes, sha256 %s)"
                 % (args.out, len(out), hashlib.sha256(out).hexdigest()))
    proof.append("sections: kernel, second, recovery_dtbo, dtb byte for byte identical")
    proof.append("header: v2 rebuilt, only ramdisk_size and id changed")
    proof.append("id: %s" % check["id"][:20].hex())
    proof.append("ramdisk entries: %d before, %d after; %d existing entries byte for byte identical"
                 % (len(before), len(back), same))
    proof.append("added: %s; removed: none" % ", ".join(ROOT_DIRS))
    for name in ROOT_DIRS:
        r = back_by[name]
        proof.append("  /%s mode=%04o uid=%d gid=%d nlink=%d mtime=%d size=%d"
                     % (name, r.mode, r.uid, r.gid, r.nlink, r.mtime, len(r.data)))
    if args.diff:
        with open(args.diff, "w", encoding="utf-8") as fh:
            fh.write("\n".join(proof) + "\n")


if __name__ == "__main__":
    main()
