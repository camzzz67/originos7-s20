#!/usr/bin/env python3
# Patch one method body inside a DEX file, in place, with no Java tool.
#
# Why in place: the vivo services.jar is 38 MB and framework.jar 55 MB. A
# baksmali/smali round trip rewrites every offset of the file, and a rebuild
# is not reproducible byte for byte. This tool changes only the instructions
# of one code_item:
#   - the new sequence is written at the first instruction;
#   - the rest of the method's instructions become nop (opcode 0x0000);
#   - insns_size, the code_item, and every other byte of the DEX stay put;
#   - the header checksum (adler32) and signature (SHA-1) are recomputed.
# Nop padding keeps every offset valid, so the other methods, the strings, the
# annotations and the try/catch ranges do not move. Destroying the padding is
# also how the tool proves the patch is still there later.
#
# Commands:
#   defines  FILE --class DESC
#   list     FILE --class DESC
#   codehash FILE --class DESC --method NAME --proto PROTO
#   patch    FILE --class DESC --method NAME --proto PROTO --body void|zero
#   check    FILE --class DESC --method NAME --proto PROTO --body void|zero
#
# BODY
#   void   return-void                      (0x0e)
#   zero   const/4 v0, 0x0 ; return v0      (0x12 0x00, 0x0f 0x00)
#
# PROTO is the exact signature: "()V", "(I)V", "(IZ)V", "()I". A method is
# matched on name AND prototype, so the overloads of the same name are never
# touched by accident.
#
# Exit codes: 0 done, 1 check failed, 2 bad usage, 3 method not found,
#             4 file not a DEX or not patchable, 5 already patched.
#
# FILE may be "-" to read the DEX from standard input. That is how the shell
# asks "does this DEX define the class?" without writing a 55 MB temporary
# file: a descriptor can be present in a DEX that only references the class,
# and patching that one would fail.
#
# Only the Python 3 standard library is used.

import argparse
import hashlib
import struct
import sys
import zlib

BODIES = {
    # opcode words, low unit first
    "void": [0x000E],
    "zero": [0x0012, 0x0000, 0x000F, 0x0000],
}
# return type each body can satisfy. A wrong body would be rejected by the
# Android verifier, so it is refused here, before any write.
BODY_RETURN = {"void": "V", "zero": "I"}
NOP = 0x0000


class DexError(Exception):
    pass


def uleb(data, off):
    value = 0
    shift = 0
    while True:
        if off >= len(data):
            raise DexError("ULEB128 past the end of the file")
        byte = data[off]
        off += 1
        value |= (byte & 0x7F) << shift
        if not byte & 0x80:
            return value, off
        shift += 7
        if shift > 35:
            raise DexError("ULEB128 is too long")


def uproto(text):
    """'()V' -> ('V', ()) ; '(IZ)V' -> ('V', ('Z',))"""
    if not text.startswith("(") or ")" not in text:
        raise DexError("bad prototype %r, expected e.g. '(I)V'" % text)
    params, ret = text[1:].split(")", 1)
    if not ret:
        raise DexError("bad prototype %r: no return type" % text)
    types = []
    i = 0
    while i < len(params):
        ch = params[i]
        if ch == "[":
            j = i
            while j < len(params) and params[j] == "[":
                j += 1
            if j >= len(params):
                raise DexError("bad prototype %r: array without type" % text)
            if params[j] == "L":
                k = params.index(";", j)
                types.append(params[i:k + 1])
                i = k + 1
            else:
                types.append(params[i:j + 1])
                i = j + 1
        elif ch == "L":
            k = params.index(";", i)
            types.append(params[i:k + 1])
            i = k + 1
        else:
            types.append(ch)
            i += 1
    return ret, tuple(types)


def signature(ret, params):
    return "(" + "".join(params) + ")" + ret


class Dex:
    def __init__(self, data, path="<memory>"):
        self.path = path
        self.data = bytearray(data)
        d = self.data
        if len(d) < 112:
            raise DexError("%s: %d bytes, too small for a DEX header" % (path, len(d)))
        magic = bytes(d[0:8])
        if magic[:4] != b"dex\n":
            raise DexError(
                "%s: not a standard DEX (magic %r). A compact DEX (cdex) and a "
                "compressed entry are both refused here." % (path, magic))
        try:
            version = int(magic[4:7])
        except ValueError:
            raise DexError("%s: unreadable DEX version in %r" % (path, magic))
        if magic[7] != 0 or not 35 <= version <= 41:
            raise DexError("%s: unsupported DEX version %r" % (path, magic))
        self.version = version
        file_size = self.u4(32)
        if file_size != len(d):
            raise DexError(
                "%s: header says %d bytes, file has %d. The DEX is cut."
                % (path, file_size, len(d)))
        if self.u4(40) not in (0x12345678, 0x78563412):
            raise DexError("%s: endian tag is not a DEX endian tag" % path)
        if self.u4(36) != 0x70:
            raise DexError("%s: header_size is %d, not 0x70" % (path, self.u4(36)))
        self.string_ids_size = self.u4(56)
        self.string_ids_off = self.u4(60)
        self.type_ids_size = self.u4(64)
        self.type_ids_off = self.u4(68)
        self.proto_ids_size = self.u4(72)
        self.proto_ids_off = self.u4(76)
        self.method_ids_size = self.u4(88)
        self.method_ids_off = self.u4(92)
        self.class_defs_size = self.u4(96)
        self.class_defs_off = self.u4(100)
        self.map_off = self.u4(52)
        self._check_ids()
        self._strings = {}

    # ----------------------------------------------------------- sections
    def u2(self, off):
        self._need(off, 2)
        return int.from_bytes(self.data[off:off + 2], "little")

    def u4(self, off):
        self._need(off, 4)
        return int.from_bytes(self.data[off:off + 4], "little")

    def _need(self, off, size):
        if off < 0 or off + size > len(self.data):
            raise DexError("%s: read of %d bytes at %d is past the end"
                           % (self.path, size, off))

    def _check_ids(self):
        spans = (
            ("string_ids", self.string_ids_off, 4, self.string_ids_size),
            ("type_ids", self.type_ids_off, 4, self.type_ids_size),
            ("proto_ids", self.proto_ids_off, 12, self.proto_ids_size),
            ("method_ids", self.method_ids_off, 8, self.method_ids_size),
            ("class_defs", self.class_defs_off, 32, self.class_defs_size),
        )
        for name, off, width, count in spans:
            if count and off + width * count > len(self.data):
                raise DexError("%s: %s table runs past the end of the file"
                               % (self.path, name))

    def string(self, idx):
        if idx in self._strings:
            return self._strings[idx]
        if not 0 <= idx < self.string_ids_size:
            raise DexError("%s: string index %d is out of range" % (self.path, idx))
        off = self.u4(self.string_ids_off + 4 * idx)
        _, off = uleb(self.data, off)
        end = self.data.find(b"\x00", off)
        if end < 0:
            raise DexError("%s: string %d is not terminated" % (self.path, idx))
        # MUTF-8 differs from UTF-8 only for NUL and characters outside the
        # BMP. Class, method and type names here are ASCII.
        text = bytes(self.data[off:end]).decode("utf-8", "replace")
        self._strings[idx] = text
        return text

    def type_name(self, idx):
        if not 0 <= idx < self.type_ids_size:
            raise DexError("%s: type index %d is out of range" % (self.path, idx))
        return self.string(self.u4(self.type_ids_off + 4 * idx))

    def proto(self, idx):
        if not 0 <= idx < self.proto_ids_size:
            raise DexError("%s: proto index %d is out of range" % (self.path, idx))
        base = self.proto_ids_off + 12 * idx
        ret = self.type_name(self.u4(base + 4))
        list_off = self.u4(base + 8)
        params = []
        if list_off:
            count = self.u4(list_off)
            for i in range(count):
                params.append(self.type_name(self.u2(list_off + 4 + 2 * i)))
        return ret, tuple(params)

    def method_ident(self, idx):
        if not 0 <= idx < self.method_ids_size:
            raise DexError("%s: method index %d is out of range" % (self.path, idx))
        base = self.method_ids_off + 8 * idx
        class_idx = self.u2(base)
        proto_idx = self.u2(base + 2)
        name_idx = self.u4(base + 4)
        return {
            "descriptor": self.type_name(class_idx),
            "name": self.string(name_idx),
            "proto": self.proto(proto_idx),
        }

    def class_offsets(self):
        for i in range(self.class_defs_size):
            yield self.class_defs_off + 32 * i

    def class_descriptor(self, base):
        return self.type_name(self.u4(base))

    def class_methods(self, base):
        """Yield every method of the class, in class_data order."""
        class_data_off = self.u4(base + 24)
        if not class_data_off:
            return
        off = class_data_off
        static_fields, off = uleb(self.data, off)
        instance_fields, off = uleb(self.data, off)
        direct, off = uleb(self.data, off)
        virtual, off = uleb(self.data, off)
        for _ in range(static_fields + instance_fields):
            _, off = uleb(self.data, off)  # field_idx_diff
            _, off = uleb(self.data, off)  # access_flags
        for kind, count in (("direct", direct), ("virtual", virtual)):
            idx = 0
            for _ in range(count):
                diff, off = uleb(self.data, off)
                idx += diff
                access, off = uleb(self.data, off)
                code_off, off = uleb(self.data, off)
                ident = self.method_ident(idx)
                ident["kind"] = kind
                ident["access"] = access
                ident["code_off"] = code_off
                yield ident

    def find_class(self, descriptor):
        for base in self.class_offsets():
            if self.class_descriptor(base) == descriptor:
                return base
        return None

    def find_method(self, descriptor, name, proto_text):
        ret, params = uproto(proto_text)
        want = (name, (ret, params))
        base = self.find_class(descriptor)
        if base is None:
            raise DexError("%s: class %s is not in this DEX" % (self.path, descriptor))
        found = None
        for ident in self.class_methods(base):
            if (ident["name"], ident["proto"]) == want:
                if found is not None:
                    raise DexError(
                        "%s: two methods %s.%s%s; refusing to guess"
                        % (self.path, descriptor, name, proto_text))
                found = ident
        if found is None:
            raise DexError("%s: class %s has no method %s%s"
                           % (self.path, descriptor, name, proto_text))
        return found

    # ---------------------------------------------------------- code item
    def code(self, ident):
        off = ident["code_off"]
        if not off:
            raise DexError("%s: %s%s has no code (abstract or native)"
                           % (self.path, ident["name"], signature(*ident["proto"])))
        item = {
            "off": off,
            "registers": self.u2(off),
            "ins": self.u2(off + 2),
            "outs": self.u2(off + 4),
            "tries": self.u2(off + 6),
            "debug_off": self.u4(off + 8),
            "insns_size": self.u4(off + 12),
            "insns_off": off + 16,
        }
        if item["insns_off"] + 2 * item["insns_size"] > len(self.data):
            raise DexError("%s: code of %s%s runs past the end of the file"
                           % (self.path, ident["name"], signature(*ident["proto"])))
        return item

    def insns(self, ident):
        item = self.code(ident)
        out = []
        for i in range(item["insns_size"]):
            out.append(self.u2(item["insns_off"] + 2 * i))
        return out

    def codehash(self, ident):
        item = self.code(ident)
        end = item["insns_off"] + 2 * item["insns_size"]
        return hashlib.sha256(bytes(self.data[item["off"]:end])).hexdigest()

    # ------------------------------------------------------------- write
    def write_body(self, ident, body):
        want = BODIES[body]
        ret = ident["proto"][0]
        if ret != BODY_RETURN[body]:
            raise DexError(
                "%s: body '%s' returns %s, but method returns %s"
                % (self.path, body, BODY_RETURN[body], ret))
        item = self.code(ident)
        if item["insns_size"] < len(want):
            raise DexError(
                "%s: method has %d instruction word(s), the patch needs %d"
                % (self.path, item["insns_size"], len(want)))
        old = self.insns(ident)
        if old[:len(want)] == want and all(w == NOP for w in old[len(want):]):
            return "ALREADY", item, old
        if body == "zero" and item["registers"] == 0:
            # const/4 v0 needs v0 to exist. Raising registers_size only
            # reserves a register; no offset in the file moves.
            struct.pack_into("<H", self.data, item["off"], 1)
        for i, word in enumerate(want):
            struct.pack_into("<H", self.data, item["insns_off"] + 2 * i, word)
        for i in range(len(want), item["insns_size"]):
            struct.pack_into("<H", self.data, item["insns_off"] + 2 * i, NOP)
        if item["tries"]:
            # A try range that covered the old instructions still points at
            # nop now. It is dead code; the verifier accepts it. Say it once.
            sys.stderr.write("note: %s%s has try blocks; their handlers are now "
                             "unreachable\n" % (ident["name"],
                                                signature(*ident["proto"])))
        return "PATCHED", item, old

    def fix_header(self):
        data = self.data
        data[12:32] = hashlib.sha1(bytes(data[32:])).digest()
        struct.pack_into("<I", data, 8, zlib.adler32(bytes(data[12:])) & 0xFFFFFFFF)

    def verify_header(self):
        stored_sha = bytes(self.data[12:32])
        if stored_sha != hashlib.sha1(bytes(self.data[32:])).digest():
            raise DexError("%s: DEX signature does not match the content" % self.path)
        stored_sum = self.u4(8)
        if stored_sum != (zlib.adler32(bytes(self.data[12:])) & 0xFFFFFFFF):
            raise DexError("%s: DEX checksum does not match the content" % self.path)


def load(path):
    if path == "-":
        return Dex(sys.stdin.buffer.read(), "<stdin>")
    try:
        with open(path, "rb") as handle:
            raw = handle.read()
    except OSError as exc:
        raise DexError("cannot read %s: %s" % (path, exc.strerror))
    return Dex(raw, path)


def save(dex, path):
    with open(path, "wb") as handle:
        handle.write(bytes(dex.data))


def describe(ident):
    return "%s.%s%s" % (ident["descriptor"], ident["name"],
                        signature(*ident["proto"]))


def words(insns, limit=6):
    return " ".join("%04x" % w for w in insns[:limit])


def cmd_defines(args):
    dex = load(args.file)
    if dex.find_class(args.descriptor) is None:
        print("NO %s does not define %s" % (dex.path, args.descriptor))
        return 1
    print("YES %s defines %s" % (dex.path, args.descriptor))
    return 0


def cmd_list(args):
    dex = load(args.file)
    base = dex.find_class(args.descriptor)
    if base is None:
        raise DexError("%s: class %s is not in this DEX"
                       % (args.file, args.descriptor))
    for ident in dex.class_methods(base):
        print("%s%s" % (ident["name"], signature(*ident["proto"])))
    return 0


def cmd_codehash(args):
    dex = load(args.file)
    ident = dex.find_method(args.descriptor, args.method, args.proto)
    print(dex.codehash(ident))
    return 0


def cmd_check(args):
    dex = load(args.file)
    ident = dex.find_method(args.descriptor, args.method, args.proto)
    item = dex.code(ident)
    got = dex.insns(ident)
    want = BODIES[args.body]
    if got[:len(want)] == want and all(w == NOP for w in got[len(want):]):
        print("OK %s : %s (%d insn -> %d)" % (describe(ident), args.body,
                                              len(got), len(want)))
        return 0
    print("MISSING %s : %s (first insns %s)"
          % (describe(ident), args.body, words(got)))
    print("        registers %d, ins %d, insns %d"
          % (item["registers"], item["ins"], item["insns_size"]))
    return 1


def cmd_patch(args):
    dex = load(args.file)
    ident = dex.find_method(args.descriptor, args.method, args.proto)
    status, item, old = dex.write_body(ident, args.body)
    if status == "ALREADY":
        print("ALREADY %s : already %s" % (describe(ident), args.body))
        return 5
    dex.fix_header()
    dex.verify_header()
    # Re-read from bytes: the check must run on what will be written.
    again = Dex(bytes(dex.data), args.file)
    ident2 = again.find_method(args.descriptor, args.method, args.proto)
    got = again.insns(ident2)
    want = BODIES[args.body]
    if got[:len(want)] != want or any(w != NOP for w in got[len(want):]):
        raise DexError("%s: the patch is not in the DEX after the write" % args.file)
    save(dex, args.file)
    print("PATCHED %s : %s" % (describe(ident), args.body))
    print("        dex %03d, insns %d -> %d words, registers %d"
          % (dex.version, len(old), len(want), again.code(ident2)["registers"]))
    return 0


def main(argv):
    parser = argparse.ArgumentParser(
        prog="dexpatch.py",
        description="Read or patch one method body in a DEX file, in place.")
    sub = parser.add_subparsers(dest="command", required=True)

    def common(name, help_text, method):
        cmd = sub.add_parser(name, help=help_text)
        cmd.add_argument("file")
        cmd.add_argument("--class", dest="descriptor", required=True,
                         metavar="DESC", help="e.g. Lcom/android/server/display/LogicalDisplayMapper;")
        if method:
            cmd.add_argument("--method", required=True, metavar="NAME")
            cmd.add_argument("--proto", required=True, metavar="PROTO",
                             help='e.g. "()V", "(I)V", "()I"')
        return cmd

    common("defines", "exit 0 when this DEX defines the class", False)
    common("list", "print name(proto) for every method of the class", False)
    common("codehash", "print the SHA-256 of the method's code_item", True)
    check = common("check", "exit 0 when the method holds the given body", True)
    check.add_argument("--body", required=True, choices=sorted(BODIES))
    patch = common("patch", "write the given body into the method", True)
    patch.add_argument("--body", required=True, choices=sorted(BODIES))

    args = parser.parse_args(argv)
    try:
        if args.command == "defines":
            return cmd_defines(args)
        if args.command == "list":
            return cmd_list(args)
        if args.command == "codehash":
            return cmd_codehash(args)
        if args.command == "check":
            return cmd_check(args)
        return cmd_patch(args)
    except DexError as exc:
        sys.stderr.write("ERREUR: %s\n" % exc)
        if "no method" in str(exc) or "no code" in str(exc):
            return 3
        return 4


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
