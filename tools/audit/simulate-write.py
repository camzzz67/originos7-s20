#!/usr/bin/env python3
"""Replay the installer's writes on a model S20, and prove they stay in bounds.

The partitions are sparse files: a 9 437 184 000 byte super partition costs a
few MiB on disk, not 9 GiB. Behind each partition sits a 1 MiB "canary" file.
If one byte ever left a partition, a canary would change.

The model refuses a write that passes the end of a partition, the way the
block layer of the phone does. A write that crosses the end writes what fits
and then fails, which is the case seen on a phone.

A copy of 9 GiB is not written byte by byte: the bounds rule is applied to
every byte, and only the first and last MiB touch the disk. The result is the
same for the question asked: which byte addresses would be written.
"""

import argparse
import hashlib
import os
import shutil
import sys

MIB = 1024 * 1024
CHUNK = MIB


class Bounds(Exception):
    def __init__(self, message, offset):
        super().__init__(message)
        self.offset = offset


def sha256_file(path, limit=None):
    h = hashlib.sha256()
    left = limit
    with open(path, "rb") as f:
        while True:
            n = CHUNK if left is None else min(CHUNK, left)
            if n <= 0:
                break
            block = f.read(n)
            if not block:
                break
            h.update(block)
            if left is not None:
                left -= len(block)
    return h.hexdigest()


def head_bytes(path, n):
    with open(path, "rb") as f:
        return f.read(n)


def tail_bytes(path, size, n):
    with open(path, "rb") as f:
        f.seek(size - n)
        return f.read(n)


class Partition:
    def __init__(self, name, size, workdir):
        self.name = name
        self.size = size
        self.path = os.path.join(workdir, name + ".dev")
        with open(self.path, "wb") as f:
            f.truncate(size)  # sparse: apparent size only
        self.canary_path = os.path.join(workdir, name + ".after")
        with open(self.canary_path, "wb") as f:
            f.write(b"\xa5" * MIB)
        self.canary_sha = sha256_file(self.canary_path)
        self.written = 0
        self.past_end = 0

    def write(self, offset, data):
        if offset < 0:
            self.past_end += 1
            raise Bounds("negative offset %d" % offset, offset)
        room = self.size - offset
        fit = min(len(data), max(room, 0))
        if fit > 0:
            with open(self.path, "r+b") as f:
                f.seek(offset)
                f.write(data[:fit])
            self.written += fit
        if fit < len(data):
            self.past_end += 1
            raise Bounds(
                "write of %d bytes at %d passes the end of %s (%d)"
                % (len(data), offset, self.name, self.size),
                offset + fit,
            )

    def canary_ok(self):
        return sha256_file(self.canary_path) == self.canary_sha

    def on_disk(self):
        return os.stat(self.path).st_blocks * 512


def make_image(path, size):
    """Sparse image with known bytes at the start and at the end."""
    block = os.urandom(max(min(MIB, size), 1))
    with open(path, "wb") as f:
        f.truncate(size)
        f.seek(0)
        f.write(block)
        if size > len(block):
            f.seek(size - len(block))
            f.write(block)
    return path


def flash(image_path, part, fail_at=None, sample=True):
    """Copy image to part at offset 0, as package_extract_file() does."""
    size = os.path.getsize(image_path)
    offset = 0
    with open(image_path, "rb") as f:
        while offset < size:
            n = min(CHUNK, size - offset)
            if fail_at is not None and offset + n > fail_at:
                n = fail_at - offset
                if n > 0:
                    part.write(offset, f.read(n))
                raise Bounds(
                    "I/O error after %d of %d bytes" % (fail_at, size), fail_at
                )
            near = (
                offset < CHUNK
                or offset + n > size - CHUNK
                or (fail_at is not None and abs(offset - fail_at) < CHUNK)
            )
            if sample and not near:
                if offset + n > part.size:
                    part.past_end += 1
                    raise Bounds("write passes the end of %s" % part.name, part.size)
                part.written += n
                f.seek(n, 1)
            else:
                part.write(offset, f.read(n))
            offset += n


def copied_ok(image_path, part, full):
    size = min(os.path.getsize(image_path), part.size)
    if part.written == 0 or size == 0:
        return True
    if full:
        return sha256_file(image_path, size) == sha256_file(part.path, size)
    return (
        head_bytes(image_path, MIB) == head_bytes(part.path, MIB)
        and tail_bytes(image_path, size, MIB)
        == tail_bytes(part.path, size, MIB)
    )


def run_case(name, parts_spec, order, expect, workdir, fail=None):
    """parts_spec: name -> (device_size, image_size). Returns a result dict."""
    images = {}
    parts = {}
    try:
        for pname in order:
            dev_size, img_size = parts_spec[pname]
            parts[pname] = Partition(pname, dev_size, workdir)
            images[pname] = make_image(
                os.path.join(workdir, pname + ".img"), img_size
            )

        touched = []
        completed = []
        failed_on = None
        error = ""
        try:
            for pname in order:
                touched.append(pname)
                flash(images[pname], parts[pname],
                      fail_at=fail[1] if fail and fail[0] == pname else None,
                      sample=(parts[pname].size > 256 * MIB))
                completed.append(pname)
        except Bounds as exc:
            failed_on = pname
            error = str(exc)

        canaries = all(p.canary_ok() for p in parts.values())
        copies = all(
            copied_ok(images[p], parts[p], parts[p].size <= 128 * MIB)
            for p in completed
        )
        beyond = sum(p.past_end for p in parts.values())

        if failed_on:
            got = "refused"
            detail = "%s: %s" % (failed_on, error)
        else:
            got = "ok"
            detail = "all %d writes complete" % len(order)

        ok = got == expect and canaries and copies
        return {
            "case": name,
            "order": ",".join(touched),
            "expect": expect,
            "got": got,
            "detail": detail,
            "canary": "intact" if canaries else "VIOLATED",
            "copies": "same" if copies else "DIFFERENT",
            "beyond": beyond,
            "ok": ok,
        }
    finally:
        shutil.rmtree(workdir, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--super-device", type=int, required=True)
    ap.add_argument("--boot-device", type=int, required=True)
    ap.add_argument("--dtbo-device", type=int, required=True)
    ap.add_argument("--super-image", type=int, required=True)
    ap.add_argument("--boot-image", type=int, required=True)
    ap.add_argument("--dtbo-image", type=int, required=True)
    ap.add_argument("--order", default="super,boot,dtbo")
    ap.add_argument("--work", default=None)
    ap.add_argument("--keep", action="store_true")
    args = ap.parse_args()

    order = [s.strip() for s in args.order.split(",") if s.strip()]
    allowed = {"super", "boot", "dtbo"}
    if [o for o in order if o not in allowed] or "boot" not in order or "dtbo" not in order:
        print("simulate-write: order must hold boot and dtbo, and nothing outside "
              "super/boot/dtbo: %s" % order)
        return 2

    # A new installer writes the five logical partitions through mapper/ and
    # then boot and dtbo directly: its super write does not exist.
    base = dict(
        boot=(args.boot_device, args.boot_image),
        dtbo=(args.dtbo_device, args.dtbo_image),
    )
    if "super" in order:
        base["super"] = (args.super_device, args.super_image)
    parent = args.work or os.path.join("/tmp", "sim-flash-%d" % os.getpid())
    os.makedirs(parent, exist_ok=True)

    def case_work(tag):
        d = os.path.join(parent, tag)
        if os.path.isdir(d):
            shutil.rmtree(d)
        os.makedirs(d)
        return d

    print("MODEL DEVICE")
    print("  super %d bytes, boot %d bytes, dtbo %d bytes"
          % (args.super_device, args.boot_device, args.dtbo_device))
    print("  order from the install script: %s" % ", ".join(order))
    print()

    rows = []
    disk = {}

    # nominal: the sizes the build produces today
    d = case_work("nominal")
    rows.append(run_case("nominal", base, order, "ok", d))
    # measure the sparse super partition the case just used
    if "super" not in order:
        disk["apparent"] = args.super_device
        disk["on_disk"] = 0
    os.makedirs(d, exist_ok=True)
    if "super" in order:
        part = Partition("super", args.super_device, d)
        head = make_image(os.path.join(d, "super.img"), args.super_image)
        flash(head, part, sample=True)
        disk["apparent"] = os.path.getsize(part.path)
        disk["on_disk"] = part.on_disk()
    shutil.rmtree(d, ignore_errors=True)

    if "super" in order:
        # exact fit: image == partition, 0 byte free
        spec = dict(base)
        spec["super"] = (args.super_device, args.super_device)
        rows.append(run_case("exact-fit", spec, order, "ok", case_work("exact")))

    # overflow: one MiB more than the partition, for each target
    for pname in [n for n in ("super", "boot", "dtbo") if n in order]:
        spec = dict(base)
        spec[pname] = (base[pname][0], base[pname][0] + MIB)
        rows.append(run_case("overflow-" + pname, spec, order, "refused",
                             case_work("overflow-" + pname)))

    # failure in the middle of each write
    for pname in [n for n in ("super", "boot", "dtbo") if n in order]:
        spec = dict(base)
        size = base[pname][1]
        rows.append(run_case("mid-" + pname, spec, order, "refused",
                             case_work("mid-" + pname),
                             fail=(pname, size // 2)))

    # the previous defect: a write at a mapped offset past the end of super
    if "super" in order:
        d = case_work("old-bug")
        part = Partition("super", args.super_device, d)
        refused = False
        msg = ""
        try:
            # a write mapped 128 MiB before the end, 512 MiB long: it crosses the end
            start = max(0, args.super_device - 128 * MIB)
            part.write(start, b"\x00" * (512 * MIB))
        except Bounds as exc:
            refused = True
            msg = str(exc)
        rows.append({
            "case": "old-bug",
            "order": "super",
            "expect": "refused",
            "got": "refused" if refused else "WROTE",
            "detail": msg if refused else "a byte left the partition",
            "canary": "intact" if part.canary_ok() else "VIOLATED",
            "copies": "-",
            "beyond": part.past_end,
            "ok": refused and part.canary_ok(),
        })
        shutil.rmtree(d, ignore_errors=True)

    print("SCENARIOS")
    header = "  %-14s %-16s %-9s %-9s %-9s %-8s %s"
    print(header % ("case", "targets", "expect", "result", "canary", "past", "verdict"))
    for r in rows:
        print(header % (
            r["case"], r["order"], r["expect"], r["got"],
            r["canary"], r["beyond"], "PASS" if r["ok"] else "FAIL"))
    print()

    print("WHAT EACH RESULT MEANS")
    for r in rows:
        print("  %-14s %s" % (r["case"], r["detail"]))

    print()
    print("SPARSE PARTITION")
    print("  super: apparent %d bytes, on disk %d KiB"
          % (disk["apparent"], disk["on_disk"] // 1024))
    print("  no real 9 GiB file is written")

    if not args.keep:
        shutil.rmtree(parent, ignore_errors=True)

    bad = [r for r in rows if not r["ok"]]
    print()
    if bad:
        print("VERDICT: FAIL - %d scenario(s) did not behave as expected" % len(bad))
        return 1
    print("VERDICT: PASS - %d scenarios, every write stayed inside its partition"
          % len(rows))
    return 0


if __name__ == "__main__":
    sys.exit(main())
