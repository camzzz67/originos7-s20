#!/usr/bin/env python3
# Build a tiny, valid DEX 035 for the selftest of this folder.
#
# It is NOT a real vivo jar. It holds just enough of the two target classes to
# exercise the chain: three overloads of
# LogicalDisplayMapper.updateLogicalDisplaysLocked (()V, (I)V, (IZ)V) and
# PrebakedSegment.getEffectId()I plus an unrelated int method used as a
# control. The overloads are there to prove that a patch on ()V leaves (I)V
# and (IZ)V byte for byte identical.
#
# Usage: mkdex.py --out fixture.dex
#        mkdex.py --refs decoy.dex --class Lcom/example/Ref;
#
# --refs writes a DEX that only carries the string of a class descriptor, with
# no class_def for it: it is how a DEX that merely REFERENCES a class looks.
# The selftest uses it as classes.dex, so the shell has to skip it and pick the
# DEX that defines the class. A grep alone gets this wrong.
#
# Only the Python 3 standard library is used.

import argparse
import hashlib
import struct
import sys
import zlib

FIXTURE = [
    {
        "descriptor": "Lcom/android/server/display/LogicalDisplayMapper;",
        "super": "Ljava/lang/Object;",
        "methods": [
            {"name": "updateLogicalDisplaysLocked", "params": [], "ret": "V",
             "kind": "direct", "access": 0x2, "registers": 1, "ins": 0,
             "insns": [0x0000, 0x0000, 0x000E]},
            {"name": "updateLogicalDisplaysLocked", "params": ["I"], "ret": "V",
             "kind": "direct", "access": 0x2, "registers": 2, "ins": 1,
             "insns": [0x0000, 0x0000, 0x000E]},
            {"name": "updateLogicalDisplaysLocked", "params": ["I", "Z"], "ret": "V",
             "kind": "direct", "access": 0x2, "registers": 3, "ins": 2,
             "insns": [0x0000, 0x0000, 0x000E]},
        ],
    },
    {
        "descriptor": "Landroid/os/vibrator/PrebakedSegment;",
        "super": "Ljava/lang/Object;",
        "methods": [
            {"name": "getEffectId", "params": [], "ret": "I",
             "kind": "virtual", "access": 0x1, "registers": 1, "ins": 0,
             # const/16 v0, 0x2a ; return v0
             "insns": [0x0013, 0x002A, 0x000F, 0x0000]},
            {"name": "getEffectStrength", "params": [], "ret": "I",
             "kind": "virtual", "access": 0x1, "registers": 1, "ins": 0,
             "insns": [0x0013, 0x0007, 0x000F, 0x0000]},
        ],
    },
]

SHORTY = {"V": "V", "Z": "Z", "I": "I", "J": "J", "B": "B", "S": "S",
          "C": "C", "F": "F", "D": "D"}


def shorty(ret, params):
    out = SHORTY.get(ret, "L")
    for param in params:
        out += SHORTY.get(param, "L")
    return out


def uleb(value):
    out = bytearray()
    while True:
        byte = value & 0x7F
        value >>= 7
        if value:
            byte |= 0x80
        out.append(byte)
        if not value:
            return bytes(out)


def build():
    strings = set()
    types = set()
    for klass in FIXTURE:
        strings.add(klass["descriptor"])
        strings.add(klass["super"])
        types.add(klass["descriptor"])
        types.add(klass["super"])
        for method in klass["methods"]:
            strings.add(method["name"])
            strings.add(shorty(method["ret"], method["params"]))
            strings.add(method["ret"])
            types.add(method["ret"])
            for param in method["params"]:
                strings.add(param)
                types.add(param)

    # string_ids must be sorted by UTF-16 code units.
    ordered = sorted(strings, key=lambda text: text.encode("utf-16-be"))
    str_idx = {text: i for i, text in enumerate(ordered)}

    # type_ids must be sorted by descriptor index.
    type_names = sorted(types, key=lambda desc: str_idx[desc])
    tidx = {desc: i for i, desc in enumerate(type_names)}

    protos = sorted({(m["ret"], tuple(m["params"]))
                     for k in FIXTURE for m in k["methods"]},
                    key=lambda p: (tidx[p[0]], tuple(tidx[x] for x in p[1])))
    pidx = {proto: i for i, proto in enumerate(protos)}

    methods = []
    for klass in FIXTURE:
        for method in klass["methods"]:
            methods.append({
                "class_idx": tidx[klass["descriptor"]],
                "name_idx": str_idx[method["name"]],
                "proto_idx": pidx[(method["ret"], tuple(method["params"]))],
                "klass": klass,
                "method": method,
            })
    methods.sort(key=lambda m: (m["class_idx"], m["name_idx"], m["proto_idx"]))
    for i, entry in enumerate(methods):
        entry["idx"] = i
    midx = {(m["class_idx"], m["name_idx"], m["proto_idx"]): m["idx"]
            for m in methods}

    n_str, n_type, n_proto, n_method = len(ordered), len(type_names), len(protos), len(methods)
    classes = sorted(FIXTURE, key=lambda k: tidx[k["descriptor"]])
    n_class = len(classes)

    base = 112 + 4 * n_str + 4 * n_type + 12 * n_proto + 8 * n_method + 32 * n_class
    data = bytearray()

    def here():
        return base + len(data)

    def align(size):
        while here() % size:
            data.append(0)

    # ---- string data
    string_off = []
    for text in ordered:
        string_off.append(here())
        data += uleb(len(text.encode("utf-16-be")) // 2)
        data += text.encode("utf-8")
        data.append(0)

    # ---- type lists (only the protos that take parameters)
    type_list_off = {}
    for proto in protos:
        params = proto[1]
        if not params:
            continue
        align(4)
        type_list_off[params] = here()
        data += struct.pack("<I", len(params))
        for param in params:
            data += struct.pack("<H", tidx[param])

    # ---- code items
    for entry in methods:
        method = entry["method"]
        align(4)
        entry["code_off"] = here()
        insns = method["insns"]
        data += struct.pack("<HHHHII", method["registers"], method["ins"],
                            0, 0, 0, len(insns))
        for word in insns:
            data += struct.pack("<H", word)

    # ---- class data
    class_data_off = {}
    for klass in classes:
        align(1)
        class_data_off[klass["descriptor"]] = here()
        direct = [e for e in methods
                  if e["klass"] is klass and e["method"]["kind"] == "direct"]
        virtual = [e for e in methods
                   if e["klass"] is klass and e["method"]["kind"] == "virtual"]
        data += uleb(0) + uleb(0) + uleb(len(direct)) + uleb(len(virtual))
        for group in (direct, virtual):
            previous = 0
            for entry in group:
                data += uleb(entry["idx"] - previous)
                previous = entry["idx"]
                data += uleb(entry["method"]["access"])
                data += uleb(entry["code_off"])

    # ---- map list
    align(4)
    map_off = here()
    entries = [
        (0x0000, 1, 0),
        (0x0001, n_str, 112),
        (0x0002, n_type, 112 + 4 * n_str),
        (0x0003, n_proto, 112 + 4 * n_str + 4 * n_type),
        (0x0006, n_method, 112 + 4 * n_str + 4 * n_type + 12 * n_proto),
        (0x0007, n_class, 112 + 4 * n_str + 4 * n_type + 12 * n_proto + 8 * n_method),
        (0x2002, n_str, string_off[0]),
        (0x2001, n_method, min(e["code_off"] for e in methods)),
        (0x2000, n_class, min(class_data_off.values())),
        (0x1000, 1, map_off),
    ]
    if type_list_off:
        entries.append((0x1001, len(type_list_off), min(type_list_off.values())))
    entries.sort(key=lambda item: item[2])
    data += struct.pack("<I", len(entries))
    for kind, count, off in entries:
        data += struct.pack("<HHII", kind, 0, count, off)

    # ---- ids tables
    ids = bytearray()
    for off in string_off:
        ids += struct.pack("<I", off)
    for desc in type_names:
        ids += struct.pack("<I", str_idx[desc])
    for ret, params in protos:
        ids += struct.pack("<III", str_idx[shorty(ret, params)], tidx[ret],
                           type_list_off.get(params, 0))
    for entry in methods:
        ids += struct.pack("<HHI", entry["class_idx"], entry["proto_idx"],
                           entry["name_idx"])
    for klass in classes:
        ids += struct.pack("<IIIIIIII",
                           tidx[klass["descriptor"]], 0x1,
                           tidx[klass["super"]], 0, 0xFFFFFFFF, 0,
                           class_data_off[klass["descriptor"]], 0)
    if 112 + len(ids) != base:
        raise SystemExit("interne: base %d != 112 + ids %d" % (base, len(ids)))

    # ---- header
    header = struct.pack(
        "<8sI20s20I",
        b"dex\n035\x00", 0,
        b"\x00" * 20,
        base + len(data),      # file_size
        0x70,                  # header_size
        0x12345678,            # endian_tag
        0, 0,                  # link
        map_off,
        n_str, 112,
        n_type, 112 + 4 * n_str,
        n_proto, 112 + 4 * n_str + 4 * n_type,
        0, 0,                  # field_ids
        n_method, 112 + 4 * n_str + 4 * n_type + 12 * n_proto,
        n_class, 112 + 4 * n_str + 4 * n_type + 12 * n_proto + 8 * n_method,
        len(data), base,
    )
    out = bytearray(header) + ids + data
    if len(out) != base + len(data):
        raise SystemExit("interne: taille inattendue")

    out[12:32] = hashlib.sha1(bytes(out[32:])).digest()
    struct.pack_into("<I", out, 8, zlib.adler32(bytes(out[12:])) & 0xFFFFFFFF)
    return bytes(out)


def build_refs(desc):
    """A DEX with one string: the descriptor, and no class_def."""
    base = 112 + 4                 # header + one string_id
    data = bytearray()
    data += uleb(len(desc.encode("utf-16-be")) // 2)
    data += desc.encode("utf-8")
    data.append(0)
    while (base + len(data)) % 4:
        data.append(0)
    map_off = base + len(data)
    entries = [(0x0000, 1, 0), (0x0001, 1, 112), (0x2002, 1, base),
               (0x1000, 1, map_off)]
    data += struct.pack("<I", len(entries))
    for kind, count, off in entries:
        data += struct.pack("<HHII", kind, 0, count, off)

    header = struct.pack(
        "<8sI20s20I",
        b"dex\n035\x00", 0,
        b"\x00" * 20,
        base + len(data), 0x70, 0x12345678, 0, 0, map_off,
        1, 112,
        0, 0,
        0, 0,
        0, 0,
        0, 0,
        0, 0,
        len(data), base,
    )
    out = bytearray(header) + struct.pack("<I", base) + data
    out[12:32] = hashlib.sha1(bytes(out[32:])).digest()
    struct.pack_into("<I", out, 8, zlib.adler32(bytes(out[12:])) & 0xFFFFFFFF)
    return bytes(out)


def main(argv):
    parser = argparse.ArgumentParser(prog="mkdex.py")
    parser.add_argument("--out", required=True)
    parser.add_argument("--refs", action="store_true",
                        help="write a DEX that references a class, without defining it")
    parser.add_argument("--class", dest="descriptor", metavar="DESC")
    args = parser.parse_args(argv)
    if args.refs:
        if not args.descriptor:
            parser.error("--refs needs --class DESC")
        blob = build_refs(args.descriptor)
    else:
        blob = build()
    with open(args.out, "wb") as handle:
        handle.write(blob)
    print("wrote %s (%d bytes, sha256 %s)"
          % (args.out, len(blob), hashlib.sha256(blob).hexdigest()))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
