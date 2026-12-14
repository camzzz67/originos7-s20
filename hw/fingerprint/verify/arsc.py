#!/usr/bin/env python3
"""Read one resource out of an APK without aapt2.

Why: the checks must read config_biometric_sensors and the overlayable
declaration from a real framework-res.apk on a machine where only python3 is
installed. aapt2 builds the overlay; it does not have to read the target.

Formats: resources.arsc string pools (UTF-8 and UTF-16), type specs, type
chunks (plain, 16-bit and sparse entry offsets), simple and complex entries,
and the overlayable + overlayable policy chunks.

The overlayable chunk (0x0204) holds a UTF-16 name and actor, then a policy
chunk (0x0205) with the policy bitmask and the resource ids that the policy
covers. That is why the check works on ids and not on names.

Usage:
    python3 arsc.py --apk framework-res.apk --resource array/config_biometric_sensors
    python3 arsc.py --apk a.apk --resource array/config_biometric_sensors --field id
    python3 arsc.py --apk a.apk --resource array/config_biometric_sensors --field values
    python3 arsc.py --apk a.apk --resource array/config_biometric_sensors --field overlayable

Exit codes: 0 ok, 1 resource not found, 2 unreadable file.
"""

import argparse
import json
import struct
import sys
import zipfile

CHUNK_STRING_POOL = 0x0001
CHUNK_TABLE = 0x0002
CHUNK_PACKAGE = 0x0200
CHUNK_TYPE = 0x0201
CHUNK_TYPE_SPEC = 0x0202
CHUNK_OVERLAYABLE = 0x0204
CHUNK_OVERLAYABLE_POLICY = 0x0205

FLAG_COMPLEX = 0x0001
TYPE_REFERENCE = 0x01
TYPE_STRING = 0x03
TYPE_INT_DEC = 0x10
TYPE_INT_HEX = 0x11

NO_ENTRY = 0xFFFFFFFF


def _chunks(buf, start, end):
    """Yield (offset, type, header_size, size) for the child chunks."""
    off = start
    while off + 8 <= end:
        ctype, hsize, size = struct.unpack_from("<HHI", buf, off)
        if size < 8 or hsize < 8 or off + size > end:
            break
        yield off, ctype, hsize, size
        off += (size + 3) & ~3


def _strings(buf, off):
    """Read a ResStringPool chunk into a list of str."""
    ctype, hsize, size, count, _style_count, flags, strings_start, _styles = \
        struct.unpack_from("<HHIIIIII", buf, off)
    if ctype != CHUNK_STRING_POOL:
        raise ValueError("no string pool at 0x%x (chunk 0x%04x)" % (off, ctype))
    if count == 0:
        return []
    offsets = struct.unpack_from("<%dI" % count, buf, off + hsize)
    base = off + strings_start
    out = []
    for o in offsets:
        p = base + o
        if p >= len(buf):
            out.append("")
            continue
        if flags & 0x100:  # UTF-8
            n = buf[p]
            p += 1
            if n & 0x80:
                n = ((n & 0x7F) << 8) | buf[p]
                p += 1
            m = buf[p]
            p += 1
            if m & 0x80:
                m = ((m & 0x7F) << 8) | buf[p]
                p += 1
            out.append(buf[p:p + m].decode("utf-8", "replace"))
        else:  # UTF-16
            n = struct.unpack_from("<H", buf, p)[0]
            p += 2
            if n & 0x8000:
                n = ((n & 0x7FFF) << 16) | struct.unpack_from("<H", buf, p)[0]
                p += 2
            out.append(buf[p:p + n * 2].decode("utf-16-le", "replace"))
    return out


def _utf16_field(buf, start, end):
    """A NUL-terminated char16 inline field, as str."""
    raw = buf[start:end]
    chars = []
    for i in range(0, len(raw) - 1, 2):
        unit = struct.unpack_from("<H", raw, i)[0]
        if unit == 0:
            break
        chars.append(chr(unit))
    return "".join(chars)


class Table(object):
    def __init__(self, buf):
        self.buf = buf
        ctype, hsize, size, _count = struct.unpack_from("<HHII", buf, 0)
        if ctype != CHUNK_TABLE:
            raise ValueError("not a resources.arsc (first chunk 0x%04x)" % ctype)
        self.size = size
        self.global_strings = _strings(buf, hsize) if hsize < len(buf) else []
        self.packages = []
        for off, ct, _hs, sz in _chunks(buf, hsize, min(len(buf), size)):
            if ct == CHUNK_PACKAGE:
                self.packages.append((off, sz))

    # ------------------------------------------------------------- internals

    def _value(self, vtype, vdata):
        if vtype == TYPE_STRING and 0 <= vdata < len(self.global_strings):
            return self.global_strings[vdata]
        if vtype == TYPE_REFERENCE:
            return "@0x%08x" % vdata
        if vtype == TYPE_INT_DEC:
            return str(vdata if vdata < 0x80000000 else vdata - 0x100000000)
        if vtype == TYPE_INT_HEX:
            return "0x%08x" % vdata
        return "<type 0x%02x data 0x%08x>" % (vtype, vdata)

    # ---------------------------------------------------------------- public

    def resource(self, type_name, entry_name):
        """All values of one resource. None when no package has it."""
        buf = self.buf
        hit = None
        for pkg_off, pkg_size in self.packages:
            _ct, pkg_hsize, _sz, pkg_id = struct.unpack_from("<HHII", buf, pkg_off)
            pkg_end = pkg_off + pkg_size
            try:
                type_strings = _strings(buf, pkg_off + struct.unpack_from("<I", buf, pkg_off + 268)[0])
                key_strings = _strings(buf, pkg_off + struct.unpack_from("<I", buf, pkg_off + 276)[0])
            except (ValueError, struct.error):
                continue

            for off, ct, hs, sz in _chunks(buf, pkg_off + pkg_hsize, pkg_end):
                if ct != CHUNK_TYPE:
                    continue
                type_id, flags, _res, entry_count, entries_start = \
                    struct.unpack_from("<BBHII", buf, off + 8)
                if type_id == 0 or type_id > len(type_strings):
                    continue
                if type_strings[type_id - 1] != type_name:
                    continue
                offsets_at = off + hs
                for i in range(entry_count):
                    try:
                        if flags & 0x01:  # sparse: u16 index, u16 offset / 4
                            idx, soff = struct.unpack_from("<HH", buf, offsets_at + i * 4)
                            if soff == 0xFFFF:
                                continue
                            entry_off = soff * 4
                        elif flags & 0x02:  # offset16, in 4-byte units
                            idx = i
                            soff = struct.unpack_from("<H", buf, offsets_at + i * 2)[0]
                            if soff == 0xFFFF:
                                continue
                            entry_off = soff * 4
                        else:
                            idx = i
                            soff = struct.unpack_from("<I", buf, offsets_at + i * 4)[0]
                            if soff == NO_ENTRY:
                                continue
                            entry_off = soff
                    except struct.error:
                        break

                    e = off + entries_start + entry_off
                    try:
                        esize, eflags, ekey = struct.unpack_from("<HHI", buf, e)
                    except struct.error:
                        continue
                    if ekey >= len(key_strings) or key_strings[ekey] != entry_name:
                        continue

                    values = []
                    try:
                        if eflags & FLAG_COMPLEX:
                            _parent, count = struct.unpack_from("<II", buf, e + 8)
                            for k in range(count):
                                base = e + 16 + k * 12
                                _n, _s, _r, vtype, vdata = struct.unpack_from("<IHBBI", buf, base)
                                values.append(self._value(vtype, vdata))
                        else:
                            _s, _r, vtype, vdata = struct.unpack_from("<HBBI", buf, e + esize)
                            values.append(self._value(vtype, vdata))
                    except struct.error:
                        continue

                    res_id = (pkg_id << 24) | (type_id << 16) | idx
                    if hit is None:
                        hit = {"id": "0x%08x" % res_id, "id_int": res_id,
                               "values": [], "occurrences": 0}
                    hit["occurrences"] += 1
                    for v in values:
                        if v not in hit["values"]:
                            hit["values"].append(v)
        return hit

    def overlayable(self):
        """Overlayable groups: names, policy bitmasks and covered ids."""
        buf = self.buf
        info = {"present": False, "names": [], "ids": [], "policy_flags": [], "error": ""}
        try:
            for off, ct, hs, sz in _chunks(buf, 12, min(len(buf), self.size)):
                if ct != CHUNK_PACKAGE:
                    continue
                for off2, ct2, hs2, sz2 in _chunks(buf, off + hs, off + sz):
                    if ct2 != CHUNK_OVERLAYABLE:
                        continue
                    info["present"] = True
                    # hsize can be 8 or larger: name and actor are inline char16
                    name = _utf16_field(buf, off2 + 8, off2 + hs2) if hs2 > 8 else ""
                    if name:
                        info["names"].append(name)
                    for off3, ct3, hs3, sz3 in _chunks(buf, off2 + hs2, off2 + sz2):
                        if ct3 != CHUNK_OVERLAYABLE_POLICY:
                            continue
                        flags = struct.unpack_from("<I", buf, off3 + 8)[0]
                        info["policy_flags"].append(flags)
                        for body in range(off3 + hs3, off3 + sz3 - 3, 4):
                            info["ids"].append(struct.unpack_from("<I", buf, body)[0])
        except (ValueError, struct.error) as exc:
            info["error"] = str(exc)
        info["names"] = sorted(set(info["names"]))
        info["ids"] = sorted(set(info["ids"]))
        info["policy_flags"] = sorted(set(info["policy_flags"]))
        return info

    def overlayable_status(self, res_id):
        """'yes', 'no', or 'unknown' when the table declares no overlayables."""
        info = self.overlayable()
        if not info["present"]:
            return "unknown", info
        return ("yes" if res_id in info["ids"] else "no"), info


def load(apk_path):
    with zipfile.ZipFile(apk_path) as z:
        try:
            buf = z.read("resources.arsc")
        except KeyError:
            raise ValueError("%s has no resources.arsc" % apk_path)
    return Table(buf)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apk", required=True)
    ap.add_argument("--resource", required=True,
                    help="type/name, for example array/config_biometric_sensors")
    ap.add_argument("--field", default="json", choices=["json", "id", "values", "overlayable"])
    args = ap.parse_args()

    if "/" not in args.resource:
        sys.exit("resource must be type/name")
    type_name, entry_name = args.resource.split("/", 1)

    try:
        table = load(args.apk)
    except (ValueError, zipfile.BadZipFile, OSError) as exc:
        sys.exit("cannot read %s: %s" % (args.apk, exc))

    res = table.resource(type_name, entry_name)
    status, ov = (table.overlayable_status(res["id_int"]) if res else ("unknown", table.overlayable()))

    if args.field == "id":
        print(res["id"] if res else "")
        return 0 if res else 1
    if args.field == "values":
        for v in (res["values"] if res else []):
            print(v)
        return 0 if res else 1
    if args.field == "overlayable":
        print(status)
        return 0 if res else 1

    print(json.dumps({"resource": args.resource,
                      "found": res is not None,
                      "id": res["id"] if res else None,
                      "values": res["values"] if res else [],
                      "overlayable": status,
                      "overlayable_groups": ov["names"],
                      "overlayable_flags": ["0x%x" % f for f in ov["policy_flags"]],
                      "overlayable_error": ov["error"]}, indent=2))
    return 0 if res else 1


if __name__ == "__main__":
    sys.exit(main())
