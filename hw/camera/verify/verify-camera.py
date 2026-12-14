#!/usr/bin/env python3
"""Verify the S20 camera from a PC over adb.

Saves the system camera dump, the ids, focal lengths, JPEG sizes, zoom range,
the lenses GCam offers, and one real JPEG per lens in proof/. It does not prove
that a button named 3x uses the optical telephoto, nor that video or the torch
works. No root on the phone.
"""
import argparse
import datetime as dt
import re
import subprocess
import sys
import time
from pathlib import Path

from verify_lib import (Adb, CFG_DIR, CFG_LOCAL, CFG_REMOTE, LENSES, PKG,
                        Report, center, dump_ui, jpeg_size, pick_lens,
                        pick_shutter, sha256)


def launch(adb, report, seq):
    out = adb.sh("monkey -p %s -c android.intent.category.LAUNCHER 1" % PKG, 40)
    time.sleep(3)
    for _ in range(3):
        nodes, _ = dump_ui(adb, report, "dialogs", seq)
        target = None
        for n in nodes:
            t = (n["text"] or n["desc"]).lower()
            if t in {"allow", "ok", "got it", "next", "continue", "while using the app",
                     "autoriser", "d'accord", "suivant", "continuer"}:
                target = n
                break
        if not target:
            break
        x, y = center(target)
        adb.sh("input tap %d %d" % (x, y), 20)
        time.sleep(1)
    return out


def newest(adb, marker):
    cmd = ("for f in $(find /sdcard/DCIM /sdcard/Pictures -type f -iname '*.jpg' "
           "-newer %s 2>/dev/null); do stat -c '%%Y %%s %%n' \"$f\" 2>/dev/null; done | sort -n | tail -1"
           % marker)
    out = adb.sh(cmd, 30).strip()
    if not out:
        return None, 0
    parts = out.split(" ", 2)
    if len(parts) != 3:
        return None, 0
    try:
        size = int(parts[1])
    except ValueError:
        size = 0
    return parts[2], size


def capture(adb, report, lens, manual, wait, seq):
    report.head("capture: %s" % lens)
    if lens in manual:
        x, y = manual[lens]
        adb.sh("input tap %d %d" % (x, y), 20)
        time.sleep(2)
    elif lens != "main":
        nodes, path = dump_ui(adb, report, "lens-" + lens, seq)
        node = pick_lens(nodes, lens)
        if not node:
            report.fail("no '%s' control in the UI dump (%s); use --tap %s=x,y" %
                        (lens, path.name, lens))
            return False
        x, y = center(node)
        adb.sh("input tap %d %d" % (x, y), 20)
        time.sleep(2)

    marker = "/sdcard/DCIM/.gcam-proof-marker"
    adb.sh("mkdir -p /sdcard/DCIM && touch " + marker, 20)
    time.sleep(1)
    nodes, _ = dump_ui(adb, report, "shutter-" + lens, seq)
    shutter = pick_shutter(nodes)
    if shutter:
        x, y = center(shutter)
        adb.sh("input tap %d %d" % (x, y), 20)
        method = "tap shutter"
    else:
        adb.sh("input keyevent 27", 20)
        method = "keyevent 27"
    report.say("shutter: " + method)
    time.sleep(3)

    remote = None
    deadline = time.time() + wait
    while time.time() < deadline:
        remote, size = newest(adb, marker)
        if remote and size > 50000:
            break
        remote = None
        time.sleep(2)
    if not remote:
        report.fail("no photo appeared for lens '%s' within %ds" % (lens, wait))
        return False

    local = report.out / "proof" / ("%s-%s.jpg" % (lens, dt.datetime.now().strftime("%H%M%S")))
    local.parent.mkdir(parents=True, exist_ok=True)
    if not adb.pull(remote, local):
        report.fail("photo exists on the phone (%s) but pull failed" % remote)
        return False
    w, h = jpeg_size(local)
    size = local.stat().st_size
    digest = sha256(local)
    if not w or not h:
        report.warn("cannot read JPEG size for %s" % local)
    line = "\t".join([lens, method, remote, str(size), "%dx%d" % (w, h), digest, str(local)])
    with open(report.out / "captures.tsv", "a", encoding="utf-8") as f:
        f.write(line + "\n")
    report.proofs.append(str(local))
    report.say("photo: %s (%d bytes, %dx%d)" % (local, size, w, h))
    report.say("sha256: " + digest)
    return True


def main():
    ap = argparse.ArgumentParser(description="verify the S20 camera over adb")
    ap.add_argument("--serial", help="adb serial")
    ap.add_argument("--out", help="report folder")
    ap.add_argument("--capture", default="all", help="all, none, or main,wide,tele,front")
    ap.add_argument("--push-config", action="store_true", help="push the settings file if absent")
    ap.add_argument("--tap", action="append", default=[], metavar="LENS=X,Y")
    ap.add_argument("--wait", type=int, default=30, help="seconds per photo")
    args = ap.parse_args()

    if args.capture == "all":
        wanted = list(LENSES)
    elif args.capture == "none":
        wanted = []
    else:
        wanted = [x.strip() for x in args.capture.split(",") if x.strip()]
        bad = [x for x in wanted if x not in LENSES]
        if bad:
            sys.exit("unknown lens: %s" % ",".join(bad))
        wanted = [x for x in LENSES if x in wanted]

    manual = {}
    for item in args.tap:
        try:
            lens, xy = item.split("=", 1)
            x, y = xy.split(",", 1)
            if lens not in LENSES:
                raise ValueError
            manual[lens] = (int(x), int(y))
        except ValueError:
            sys.exit("bad --tap %r, expected LENS=X,Y" % item)

    stamp = dt.datetime.now().strftime("%Y%m%d-%H%M%S")
    out = Path(args.out) if args.out else Path(__file__).resolve().parent.parent.parent / "camera-report" / stamp
    out.mkdir(parents=True, exist_ok=True)
    report = Report(out)
    adb = Adb(args.serial)

    if subprocess.run(["which", "adb"], capture_output=True).returncode != 0:
        sys.exit("adb not found in PATH")
    p = adb.run(["get-state"])
    if p.returncode != 0 or "device" not in p.stdout.lower():
        sys.exit("no adb device; check the cable, USB debugging and 'adb devices'")

    report.say("S20 camera verification, %s" % dt.datetime.now().isoformat(timespec="seconds"))
    report.head("device")
    ident = adb.sh("for p in ro.product.model ro.product.device ro.build.version.release "
                   "ro.build.fingerprint sys.boot_completed; do echo \"$p=$(getprop $p)\"; done")
    report.save("00-device.txt", ident)
    report.say(ident.strip())
    boot = re.search(r"sys\.boot_completed=(\S+)", ident)
    if not boot or boot.group(1) != "1":
        report.fail("sys.boot_completed is not 1")

    report.head("GCam package")
    path = adb.sh("pm path %s" % PKG).strip()
    report.save("01-package.txt", path + "\n\n" + adb.sh("dumpsys package %s" % PKG)[:20000])
    if not path:
        report.fail("%s is not installed" % PKG)
    else:
        report.say(path)

    report.head("settings file")
    if not CFG_LOCAL.is_file():
        report.fail("local settings file missing: %s" % CFG_LOCAL)
    else:
        local_sha = sha256(CFG_LOCAL)
        remote = adb.sh("sha256sum %s 2>/dev/null; ls -l %s 2>/dev/null" % (CFG_REMOTE, CFG_REMOTE))
        report.save("02-config-phone.txt", remote)
        if local_sha not in remote:
            if args.push_config:
                adb.sh("mkdir -p " + CFG_DIR)
                if adb.push(CFG_LOCAL, CFG_REMOTE):
                    remote = adb.sh("sha256sum %s 2>/dev/null; ls -l %s 2>/dev/null" % (CFG_REMOTE, CFG_REMOTE))
                    report.save("02-config-phone.txt", remote)
                else:
                    report.fail("cannot push " + CFG_REMOTE)
            else:
                report.warn("settings file absent or different; run --push-config")
        if local_sha in remote:
            report.say("settings file present, sha256 matches: " + local_sha)
        else:
            report.fail("settings file does not match on the phone")

    report.head("cameras seen by the system")
    cold = adb.sh("dumpsys media.camera", 120)
    report.save("03-dumpsys-camera-cold.txt", cold)
    services = adb.sh("service list | grep -i camera; echo ---; lshal 2>/dev/null | grep -i camera")
    report.save("04-services.txt", services)
    report.say(services.strip()[:1200] or "(no camera service line)")

    seq = [0]
    if path:
        launch(adb, report, seq)
        warm = adb.sh("dumpsys media.camera", 120)
        report.save("03-dumpsys-camera-warm.txt", warm)
    else:
        warm = cold
    from verify_lib import parse_camera
    parsed = parse_camera(warm if len(warm) > len(cold) else cold)
    report.save("05-parsed.txt", repr(parsed) + "\n")
    if parsed["count"] is not None:
        report.say("camera devices: %d" % parsed["count"])
    report.say("camera ids: %s" % (parsed["ids"] or "none found"))
    if parsed["facing"]:
        report.say("facing: " + ", ".join(parsed["facing"]))
    report.say("focal lengths: " + (" ; ".join(parsed["focal"]) or "not in the dump"))
    report.say("JPEG sizes: " + (" ; ".join(parsed["jpeg"]) or "not in the dump"))
    report.say("zoom range: " + (" ; ".join(parsed["zoom"]) or "not in the dump"))
    if not parsed["ids"]:
        report.fail("no camera id found in dumpsys media.camera")

    report.head("lenses offered by GCam")
    if path:
        nodes, _ = dump_ui(adb, report, "lenses", seq)
        rows = []
        for lens in LENSES:
            n = pick_lens(nodes, lens)
            rows.append("%s\t%s" % (lens, " | ".join(x for x in (n["text"], n["desc"], n["id"]) if x) if n else "not found"))
        report.save("06-lenses.txt", "\n".join(rows) + "\n")
        for row in rows:
            report.say(row)
    else:
        report.warn("GCam is not installed; lens list skipped")

    if wanted:
        ok = sum(1 for lens in wanted if capture(adb, report, lens, manual, args.wait, seq))
        report.head("captures")
        report.say("%d of %d requested lens(es) produced a photo" % (ok, len(wanted)))
        if ok < len(wanted):
            report.fail("not every requested lens produced a photo")
    else:
        report.head("captures")
        report.say("skipped (--capture none)")

    report.head("manual checks")
    report.say("- torch: turn the flashlight on and off from quick settings")
    report.say("- video: 1080p30 and 4K30, 10 s each, play the files")
    report.say("- optical identity: compare the wide and tele photos by eye")
    report.finish()
    return 1 if report.failures else 0


if __name__ == "__main__":
    sys.exit(main())
