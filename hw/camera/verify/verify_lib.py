#!/usr/bin/env python3
"""Shared helpers for verify-camera.py. No root on the phone."""
import hashlib
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent.parent
PKG = "com.samsung.android.ruler"
CFG_LOCAL = REPO / "hw/camera/gcam/configs/LMC8.4_R15_S20.xml"
CFG_REMOTE = "/sdcard/LMC8.4/LMC8.4_R15_S20.xml"
CFG_DIR = "/sdcard/LMC8.4"
LENSES = ("main", "wide", "tele", "front")


class Adb:
    def __init__(self, serial=None):
        self.base = ["adb"] + (["-s", serial] if serial else [])

    def run(self, args, timeout=60):
        try:
            p = subprocess.run(self.base + args, capture_output=True, text=True,
                               errors="replace", timeout=timeout)
        except FileNotFoundError:
            sys.exit("adb not found in PATH")
        except subprocess.TimeoutExpired:
            sys.exit("adb timed out: " + " ".join(args))
        return p

    def sh(self, cmd, timeout=60):
        return self.run(["shell", cmd], timeout).stdout.replace("\r", "")

    def pull(self, remote, local):
        return self.run(["pull", remote, str(local)], 120).returncode == 0

    def push(self, local, remote):
        return self.run(["push", str(local), remote], 180).returncode == 0


class Report:
    def __init__(self, out):
        self.out = out
        self.lines = []
        self.failures = []
        self.warnings = []
        self.proofs = []

    def say(self, line=""):
        print(line)
        self.lines.append(line)

    def head(self, title):
        self.say()
        self.say("== %s ==" % title)

    def fail(self, line):
        self.failures.append(line)
        self.say("FAIL " + line)

    def warn(self, line):
        self.warnings.append(line)
        self.say("WARN " + line)

    def save(self, name, text):
        path = self.out / name
        path.write_text(text, encoding="utf-8", errors="replace")
        return path

    def finish(self):
        self.say()
        self.say("== result ==")
        if self.failures:
            self.say("FAIL: %d required check(s) failed" % len(self.failures))
            for f in self.failures:
                self.say("  - " + f)
        else:
            self.say("PASS: every required check passed")
        for w in self.warnings:
            self.say("WARN: " + w)
        self.say("report: %s" % self.out)
        for p in self.proofs:
            self.say("proof: %s" % p)
        self.say("not proven here: optical identity of a lens, video, torch.")
        self.save("report.txt", "\n".join(self.lines) + "\n")


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def jpeg_size(path):
    data = Path(path).read_bytes()
    if data[:2] != b"\xff\xd8":
        return 0, 0
    i, n = 2, len(data)
    while i + 9 < n:
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        i += 2
        if marker in (0xD8, 0xD9) or 0xD0 <= marker <= 0xD7:
            continue
        length = int.from_bytes(data[i:i + 2], "big")
        if length < 2:
            break
        if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7,
                      0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
            if i + 7 <= n:
                h = int.from_bytes(data[i + 3:i + 5], "big")
                w = int.from_bytes(data[i + 5:i + 7], "big")
                return w, h
            break
        i += length
    return 0, 0


def bounds(value):
    m = re.match(r"\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]", value or "")
    return tuple(map(int, m.groups())) if m else None


def parse_ui(path):
    nodes = []
    try:
        root = ET.parse(path).getroot()
    except (ET.ParseError, OSError):
        return nodes
    for n in root.iter("node"):
        b = bounds(n.get("bounds"))
        if not b:
            continue
        nodes.append({
            "text": (n.get("text") or "").strip(),
            "desc": (n.get("content-desc") or "").strip(),
            "id": (n.get("resource-id") or "").strip(),
            "bounds": b,
            "area": max(0, b[2] - b[0]) * max(0, b[3] - b[1]),
        })
    return nodes


def center(node):
    b = node["bounds"]
    return (b[0] + b[2]) // 2, (b[1] + b[3]) // 2


def pick_lens(nodes, lens):
    if lens == "main":
        return None
    pats = {
        "wide": r"(^|[^0-9])(0[.,][56]x|ultra.?wide|grand.?angle|(^|\s)uw(\s|$))",
        "tele": r"(^|[^0-9])(3x|5x|10x|tele|t[ée]l[ée]|telephoto)([^a-z]|$)",
        "front": r"(switch.{0,20}camera|camera.{0,20}switch|front camera|selfie|cam[ée]ra avant|retourner)",
    }
    found = [n for n in nodes if n["area"] and re.search(pats[lens], n["text"] + " " + n["desc"] + " " + n["id"], re.I)]
    if lens == "front":
        found = [n for n in found if "shutter" not in n["id"].lower()]
    return min(found, key=lambda n: n["area"]) if found else None


def pick_shutter(nodes):
    exact = [n for n in nodes if n["id"].lower().endswith("/shutter_button")]
    if exact:
        return max(exact, key=lambda n: n["area"])
    pat = re.compile(r"(shutter|take photo|prendre une photo|d[ée]clencheur)", re.I)
    found = [n for n in nodes if n["area"] and pat.search(n["text"] + " " + n["desc"] + " " + n["id"])]
    return max(found, key=lambda n: n["area"]) if found else None


def parse_camera(text):
    info = {"ids": [], "facing": [], "focal": [], "jpeg": [], "zoom": [], "physical": [], "count": None}
    m = re.search(r"Number of camera devices:\s*(\d+)", text)
    if m:
        info["count"] = int(m.group(1))
    ids = set()
    for m in re.finditer(r"(?m)^\s*(?:Camera|Device)\s+(\d+)\b", text):
        ids.add(int(m.group(1)))
    for m in re.finditer(r"Camera ID:\s*(\d+)", text):
        ids.add(int(m.group(1)))
    info["ids"] = sorted(ids)

    def values(key):
        out = []
        for m in re.finditer(key + r"[^\[\]\n]*\[([^\[\]]+)\]", text, re.S):
            out.append(" ".join(m.group(1).split()))
        return out

    info["focal"] = values(r"availableFocalLengths")
    info["jpeg"] = values(r"availableJpegSizes")
    info["zoom"] = values(r"zoomRatioRange")
    info["physical"] = values(r"physicalIds")
    info["facing"] = re.findall(r"(?:Facing|lens\.facing)[^\n]*(BACK|FRONT|EXTERNAL)", text, re.I)
    return info


def dump_ui(adb, report, tag, seq):
    seq[0] += 1
    local = report.out / ("ui-%02d-%s.xml" % (seq[0], tag))
    remote = "/sdcard/gcam-ui.xml"
    p = adb.sh("uiautomator dump " + remote, 45)
    if not adb.pull(remote, local) or not local.exists():
        report.warn("uiautomator dump failed for %s: %s" % (tag, p.strip()[:200]))
        return [], local
    return parse_ui(local), local
