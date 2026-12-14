#!/usr/bin/env python3
"""Check the GCam APK and its config before they enter the product image.

What it proves, without a phone:
  * the APK is a valid zip and its AndroidManifest.xml names the expected
    package;
  * every preference key in the config XML exists as a string in the APK's
    DEX files, so a typo cannot slip through;
  * values that have a closed set (HDR+, video resolution, fps) are in it.

What it cannot prove: that LMC8.4 applies these values on the phone. Only a
test on the device does that.

Usage:
  python3 hw/camera/gcam/apkcheck.py \
      --apk hw/camera/gcam/cache/LMC8.4_R15_ruler.apk \
      --package com.samsung.android.ruler \
      --config hw/camera/gcam/configs/LMC8.4_R15_S20.xml

Exit status: 0 when every check passes, 1 when one fails, 2 on bad usage.
"""

import argparse
import re
import struct
import sys
import zipfile
import xml.etree.ElementTree as ET


# ---------------------------------------------------------------- AXML reader
# AndroidManifest.xml is binary XML. Only the small part needed to read the
# <manifest package="..."> attribute is decoded here.

RES_STRING_POOL = 0x0001
RES_XML_START_ELEMENT = 0x0102
UTF8_FLAG = 0x00000100


def _u16(data, off):
    return struct.unpack_from("<H", data, off)[0]


def _u32(data, off):
    return struct.unpack_from("<I", data, off)[0]


def _string_pool(data, off):
    """Return the list of strings of a RES_STRING_POOL chunk at off."""
    header_size = _u16(data, off + 2)
    count = _u32(data, off + 8)
    flags = _u32(data, off + 16)
    strings_start = _u32(data, off + 20)
    utf8 = bool(flags & UTF8_FLAG)
    offsets = struct.unpack_from("<%dI" % count, data, off + header_size)
    base = off + strings_start
    out = []
    for rel in offsets:
        p = base + rel
        if utf8:
            n = data[p]
            p += 1
            if n & 0x80:
                n = ((n & 0x7F) << 8) | data[p]
                p += 1
            m = data[p]
            p += 1
            if m & 0x80:
                m = ((m & 0x7F) << 8) | data[p]
                p += 1
            out.append(data[p:p + m].decode("utf-8", "replace"))
        else:
            n = _u16(data, p)
            p += 2
            if n & 0x8000:
                n = ((n & 0x7FFF) << 16) | _u16(data, p)
                p += 2
            out.append(data[p:p + n * 2].decode("utf-16-le", "replace"))
    return out


def manifest_package(apk_path):
    """Read the package attribute of <manifest> in AndroidManifest.xml."""
    try:
        with zipfile.ZipFile(apk_path) as z:
            data = z.read("AndroidManifest.xml")
    except (zipfile.BadZipFile, KeyError) as exc:
        raise ValueError("not a readable APK: %s" % exc)

    if len(data) < 8:
        raise ValueError("AndroidManifest.xml is too short")

    strings = []
    off = 8  # skip the RES_XML_TYPE header
    while off + 8 <= len(data):
        ctype = _u16(data, off)
        header_size = _u16(data, off + 2)
        size = _u32(data, off + 4)
        if size < 8:
            break
        if ctype == RES_STRING_POOL:
            strings = _string_pool(data, off)
        elif ctype == RES_XML_START_ELEMENT:
            name_idx = _u32(data, off + 20)
            name = strings[name_idx] if name_idx < len(strings) else ""
            if name == "manifest":
                attr_start = _u16(data, off + 24)
                attr_size = _u16(data, off + 26)
                attr_count = _u16(data, off + 28)
                # The attribute extension starts 16 bytes after the chunk
                # header (lineNumber + comment).
                base = off + 16 + attr_start
                for i in range(attr_count):
                    a = base + i * attr_size
                    if a + 20 > len(data):
                        break
                    aname_idx = _u32(data, a + 4)
                    raw_idx = _u32(data, a + 8)
                    dtype = data[a + 15]
                    ddata = _u32(data, a + 16)
                    aname = strings[aname_idx] if aname_idx < len(strings) else ""
                    if aname != "package":
                        continue
                    if raw_idx != 0xFFFFFFFF and raw_idx < len(strings):
                        return strings[raw_idx]
                    if dtype == 0x03 and ddata < len(strings):
                        return strings[ddata]
                    raise ValueError("package attribute has no string value")
        off += size

    raise ValueError("no <manifest package> found in AndroidManifest.xml")


# ---------------------------------------------------------------- DEX keys
def dex_pref_keys(apk_path):
    """Return every pref_* literal found in the DEX files of the APK."""
    keys = set()
    with zipfile.ZipFile(apk_path) as z:
        for name in z.namelist():
            if not re.match(r"classes\d*\.dex$", name):
                continue
            blob = z.read(name)
            for m in re.finditer(rb"pref_[A-Za-z0-9_]{2,60}", blob):
                keys.add(m.group(0).decode("ascii"))
    return keys


# ---------------------------------------------------------------- config
STRING_TAGS = {"string", "boolean", "int", "long", "float", "set"}
BOOL_KEYS = {
    "pref_enable_manual_array_key",
    "pref_aux_key",
    "pref_aux_wide_key",
    "pref_aux_tele_key",
    "pref_sabre_key_main",
    "pref_sabre_key_wide",
    "pref_sabre_key_tele",
    "pref_video_stabilization_key",
}
DIGIT_KEYS = {
    "pref_frames_hdr_key",
    "pref_qjpg_key",
}
HDR_VALUES = {"off", "auto", "on"}
RESOLUTION_VALUES = {"full", "medium", "small"}


def config_keys(path):
    """Parse the config and return [(key, value, tag)]."""
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as exc:
        raise ValueError("%s is not valid XML: %s" % (path, exc))
    if root.tag != "map":
        raise ValueError("%s: root element is <%s>, expected <map>" % (path, root.tag))
    out = []
    seen = set()
    for node in root:
        if node.tag not in STRING_TAGS:
            raise ValueError("%s: unsupported element <%s>" % (path, node.tag))
        key = node.get("name")
        if not key:
            raise ValueError("%s: element <%s> has no name" % (path, node.tag))
        if key in seen:
            raise ValueError("%s: duplicate key %s" % (path, key))
        seen.add(key)
        out.append((key, (node.text or "").strip(), node.tag))
    if not out:
        raise ValueError("%s: no settings" % path)
    return out


def check_values(entries):
    errors = []
    for key, value, tag in entries:
        if not value:
            errors.append("%s has an empty value" % key)
            continue
        if key in BOOL_KEYS and value not in {"0", "1"}:
            errors.append("%s must be 0 or 1, got %r" % (key, value))
        if key in DIGIT_KEYS and not value.isdigit():
            errors.append("%s must be a number, got %r" % (key, value))
        if key == "pref_camera_hdr_plus_key" and value not in HDR_VALUES:
            errors.append("%s must be one of %s, got %r" %
                          (key, sorted(HDR_VALUES), value))
        if key == "pref_camera_resolution" and value not in RESOLUTION_VALUES:
            errors.append("%s must be one of %s, got %r" %
                          (key, sorted(RESOLUTION_VALUES), value))
        if key.startswith("pref_video_resolution") and not value.startswith("RES_"):
            errors.append("%s must start with RES_, got %r" % (key, value))
        if key == "pref_video_fps_key" or key == "pref_video_fps_4k_key":
            if value not in {"FPS_30", "FPS_60", "FPS_AUTO"}:
                errors.append("%s must be FPS_30, FPS_60 or FPS_AUTO" % key)
        if key.startswith("pref_manual_cameraid_") and value not in {"auto"}:
            if not re.fullmatch(r"\d+", value):
                errors.append("%s must be a camera id or 'auto', got %r" %
                              (key, value))
        if key == "pref_manual_array_key":
            if not re.fullmatch(r"\d+(,\d+)*", value):
                errors.append("%s must be a comma list of ids, got %r" %
                              (key, value))
    return errors


def main():
    ap = argparse.ArgumentParser(description="check the GCam APK and config")
    ap.add_argument("--apk", required=True)
    ap.add_argument("--package", required=True)
    ap.add_argument("--config")
    args = ap.parse_args()

    try:
        package = manifest_package(args.apk)
    except (ValueError, OSError) as exc:
        print("FAIL manifest: %s" % exc, file=sys.stderr)
        return 1

    print("package in APK: %s" % package)
    if package != args.package:
        print("FAIL package: expected %s, found %s" % (args.package, package),
              file=sys.stderr)
        return 1

    try:
        keys = dex_pref_keys(args.apk)
    except (zipfile.BadZipFile, OSError) as exc:
        print("FAIL dex: %s" % exc, file=sys.stderr)
        return 1
    print("pref_* keys in APK: %d" % len(keys))
    if not keys:
        print("FAIL dex: no pref_* key found", file=sys.stderr)
        return 1

    if not args.config:
        print("OK apk")
        return 0

    try:
        entries = config_keys(args.config)
    except (ValueError, OSError) as exc:
        print("FAIL config: %s" % exc, file=sys.stderr)
        return 1

    unknown = [k for k, _v, _t in entries if k not in keys]
    value_errors = check_values(entries)
    print("config keys: %d" % len(entries))
    if unknown:
        print("FAIL config: key(s) not found in the APK: %s" %
              ", ".join(unknown), file=sys.stderr)
    if value_errors:
        for err in value_errors:
            print("FAIL config: %s" % err, file=sys.stderr)
    if unknown or value_errors:
        return 1

    print("OK apk and config")
    return 0


if __name__ == "__main__":
    sys.exit(main())
