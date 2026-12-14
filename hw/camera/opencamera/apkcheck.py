#!/usr/bin/env python3
"""Read an APK without a phone, and refuse it when one fact is not the expected one.

What it reads, straight from the file:
  * the package, versionCode, versionName, minSdk and targetSdk of the manifest;
  * every permission the manifest requests (uses-permission and
    uses-permission-sdk-23);
  * every activity intent filter: the actions, the categories, the priority;
  * the ABI directories of the APK (lib/<abi>/), so a native app cannot land on
    a phone with the wrong architecture;
  * the SHA-256 of the certificate that signed the APK (v2 or v3 signature),
    so the signer can be compared with the published one.

AndroidManifest.xml is binary XML. Only the chunks needed for the list above are
decoded, in plain Python: no aapt2, no java, no Android SDK.

Usage:
  python3 hw/camera/opencamera/apkcheck.py --apk FILE [--expect KEY=VALUE ...] [--dump]
  python3 hw/camera/opencamera/apkcheck.py --apk FILE --json

Exit status: 0 every fact matches, 1 one fact does not, 2 bad usage.
"""

import argparse
import hashlib
import json
import struct
import sys
import zipfile

RES_STRING_POOL = 0x0001
RES_XML_START_ELEMENT = 0x0102
RES_XML_END_ELEMENT = 0x0103
UTF8_FLAG = 0x00000100

TYPE_STRING = 0x03
TYPE_INT_DEC = 0x10
TYPE_INT_HEX = 0x11
TYPE_INT_BOOLEAN = 0x12

APK_SIG_BLOCK_MAGIC = b"APK Sig Block 42"
# v2 and v3 sign the same zip; v3.1 (0xf05368c0) is v3 with rotation.
SIG_BLOCK_IDS = (0x7109871A, 0x1B93AD61, 0xF05368C0)


def u16(d, o):
    return struct.unpack_from("<H", d, o)[0]


def u32(d, o):
    return struct.unpack_from("<I", d, o)[0]


def _string_pool(d, off):
    header = u16(d, off + 2)
    count = u32(d, off + 8)
    flags = u32(d, off + 16)
    start = u32(d, off + 20)
    utf8 = bool(flags & UTF8_FLAG)
    offsets = struct.unpack_from("<%dI" % count, d, off + header)
    base = off + start
    out = []
    for rel in offsets:
        p = base + rel
        if utf8:
            n = d[p]
            p += 1
            if n & 0x80:
                n = ((n & 0x7F) << 8) | d[p]
                p += 1
            m = d[p]
            p += 1
            if m & 0x80:
                m = ((m & 0x7F) << 8) | d[p]
                p += 1
            out.append(d[p:p + m].decode("utf-8", "replace"))
        else:
            n = u16(d, p)
            p += 2
            if n & 0x8000:
                n = ((n & 0x7FFF) << 16) | u16(d, p)
                p += 2
            out.append(d[p:p + n * 2].decode("utf-16-le", "replace"))
    return out


def _attr_value(d, a, strings):
    raw = u32(d, a + 8)
    dtype = d[a + 15]
    data = u32(d, a + 16)
    if dtype == TYPE_STRING and data < len(strings):
        return strings[data]
    if dtype == TYPE_INT_BOOLEAN:
        return bool(data)
    if dtype == TYPE_INT_DEC:
        return struct.unpack("<i", struct.pack("<I", data))[0]
    if dtype == TYPE_INT_HEX:
        return data
    if raw != 0xFFFFFFFF and raw < len(strings):
        return strings[raw]
    return data


def manifest_tree(apk):
    """Return the AndroidManifest.xml of the APK as nested dicts."""
    with zipfile.ZipFile(apk) as z:
        data = z.read("AndroidManifest.xml")
    strings = []
    off = 8
    root = None
    stack = []
    while off + 8 <= len(data):
        ctype = u16(data, off)
        size = u32(data, off + 4)
        if size < 8:
            break
        if ctype == RES_STRING_POOL:
            strings = _string_pool(data, off)
        elif ctype == RES_XML_START_ELEMENT:
            name = strings[u32(data, off + 20)]
            a_start = u16(data, off + 24)
            a_size = u16(data, off + 26) or 20
            a_count = u16(data, off + 28)
            base = off + 16 + a_start
            attrs = {}
            for i in range(a_count):
                a = base + i * a_size
                if a + 20 > len(data):
                    break
                attrs[strings[u32(data, a + 4)]] = _attr_value(data, a, strings)
            node = {"tag": name, "attrs": attrs, "children": []}
            if stack:
                stack[-1]["children"].append(node)
            else:
                root = node
            stack.append(node)
        elif ctype == RES_XML_END_ELEMENT:
            if stack:
                stack.pop()
        off += size
    if root is None or root["tag"] != "manifest":
        raise ValueError("not a readable AndroidManifest.xml")
    return root


def walk(node):
    yield node
    for child in node["children"]:
        yield from walk(child)


def signer_sha256(apk):
    """SHA-256 of the certificate that signed the APK (v2/v3 signature)."""
    with open(apk, "rb") as f:
        data = f.read()
    # The APK Signing Block sits right before the ZIP central directory, and the
    # end of central directory record gives the offset of that directory.
    eocd = data.rfind(b"PK\x05\x06")
    if eocd < 0:
        raise ValueError("no end of central directory: not a zip")
    cd = struct.unpack_from("<I", data, eocd + 16)[0]
    if cd < 32 or data[cd - 16:cd] != APK_SIG_BLOCK_MAGIC:
        raise ValueError("no APK Signing Block: the APK has no v2/v3 signature")
    size = struct.unpack_from("<Q", data, cd - 24)[0]
    start = cd - size - 8
    if start < 0:
        raise ValueError("APK Signing Block size runs before the file start")
    block = data[start:cd]
    # block: [size(8)] pairs... [size(8)] magic(16)
    pos = 8
    end = len(block) - 24
    certs = {}
    while pos + 12 <= end:
        plen = struct.unpack_from("<Q", block, pos)[0]
        pid = struct.unpack_from("<I", block, pos + 8)[0]
        value = block[pos + 12:pos + 8 + plen]
        if pid in SIG_BLOCK_IDS:
            certs[pid] = value
        pos += 8 + plen
    if not certs:
        raise ValueError("no v2/v3 signature block")
    pid = next(p for p in SIG_BLOCK_IDS if p in certs)
    value = certs[pid]
    # value: len-prefixed sequence of signers. A signer: len-prefixed signed data,
    # then the signatures, then the public key. Signed data holds the digests,
    # then the certificates, then the attributes, each len-prefixed.
    signers_len = struct.unpack_from("<I", value, 0)[0]
    signers = value[4:4 + signers_len]
    signer_len = struct.unpack_from("<I", signers, 0)[0]
    signer = signers[4:4 + signer_len]
    signed_len = struct.unpack_from("<I", signer, 0)[0]
    signed = signer[4:4 + signed_len]
    digests_len = struct.unpack_from("<I", signed, 0)[0]
    p = 4 + digests_len
    certs_len = struct.unpack_from("<I", signed, p)[0]
    p += 4
    cert_len = struct.unpack_from("<I", signed, p)[0]
    der = signed[p + 4:p + 4 + cert_len]
    if len(der) != cert_len:
        raise ValueError("truncated certificate in the signature")
    return hashlib.sha256(der).hexdigest()


def read_apk(apk):
    root = manifest_tree(apk)
    out = {
        "package": root["attrs"].get("package"),
        "versionCode": root["attrs"].get("versionCode"),
        "versionName": root["attrs"].get("versionName"),
        "permissions": [],
        "activities": [],
        "abis": [],
        "signerSha256": None,
    }
    for node in walk(root):
        tag = node["tag"]
        if tag == "uses-sdk":
            out["minSdk"] = node["attrs"].get("minSdkVersion")
            out["targetSdk"] = node["attrs"].get("targetSdkVersion")
        elif tag in ("uses-permission", "uses-permission-sdk-23"):
            name = node["attrs"].get("name")
            if name and name not in out["permissions"]:
                out["permissions"].append(name)
        elif tag in ("activity", "activity-alias"):
            filters = []
            for f in node["children"]:
                if f["tag"] != "intent-filter":
                    continue
                filters.append({
                    "priority": f["attrs"].get("priority", 0),
                    "actions": [c["attrs"].get("name") for c in f["children"]
                                if c["tag"] == "action"],
                    "categories": [c["attrs"].get("name") for c in f["children"]
                                   if c["tag"] == "category"],
                })
            if filters:
                out["activities"].append({"name": node["attrs"].get("name"),
                                          "filters": filters})
    with zipfile.ZipFile(apk) as z:
        for name in z.namelist():
            if name.startswith("lib/") and name.count("/") >= 2:
                abi = name.split("/")[1]
                if abi and abi not in out["abis"]:
                    out["abis"].append(abi)
    out["signerSha256"] = signer_sha256(apk)
    return out


def main():
    ap = argparse.ArgumentParser(description="read an APK and check its facts")
    ap.add_argument("--apk", required=True)
    ap.add_argument("--expect", action="append", default=[],
                    metavar="KEY=VALUE",
                    help="package=, versionCode=, versionName=, minSdk=, "
                         "targetSdk=, signerSha256=")
    ap.add_argument("--require-action", action="append", default=[],
                    help="an activity of the APK must declare this action")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--dump", action="store_true")
    args = ap.parse_args()

    try:
        info = read_apk(args.apk)
    except (OSError, KeyError, zipfile.BadZipFile, ValueError, StopIteration) as exc:
        print("FAIL read: %s" % exc, file=sys.stderr)
        return 1

    if args.json:
        print(json.dumps(info, indent=2, sort_keys=True))
    if args.dump and not args.json:
        print("package:     %s" % info["package"])
        print("version:     %s (%s)" % (info["versionName"], info["versionCode"]))
        print("sdk:         min %s, target %s" % (info.get("minSdk"),
                                                 info.get("targetSdk")))
        print("signer:      %s" % info["signerSha256"])
        print("abis:        %s" % (", ".join(info["abis"]) or "none (pure Java/Kotlin)"))
        print("permissions: %d" % len(info["permissions"]))
        for p in info["permissions"]:
            print("  %s" % p)
        print("activities with intent filters: %d" % len(info["activities"]))
        for a in info["activities"]:
            for f in a["filters"]:
                print("  %s prio=%s %s" % (a["name"], f["priority"],
                                           " ".join(x for x in f["actions"] if x)))

    bad = 0
    for item in args.expect:
        if "=" not in item:
            print("FAIL usage: --expect needs KEY=VALUE, got %r" % item,
                  file=sys.stderr)
            return 2
        key, want = item.split("=", 1)
        if key not in info:
            print("FAIL expect: %s is not a fact of this APK" % key, file=sys.stderr)
            bad += 1
            continue
        got = info[key]
        if str(got) != want:
            print("FAIL %s: expected %s, got %s" % (key, want, got), file=sys.stderr)
            bad += 1
        else:
            print("ok %s: %s" % (key, got))

    actions = set()
    for a in info["activities"]:
        for f in a["filters"]:
            actions.update(x for x in f["actions"] if x)
    for want in args.require_action:
        if want in actions:
            print("ok action: %s" % want)
        else:
            print("FAIL action: no activity declares %s" % want, file=sys.stderr)
            bad += 1

    return 0 if bad == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
