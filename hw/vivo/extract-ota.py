#!/usr/bin/env python3
"""Rebuild one partition image from an A/B `payload.bin`, in plain Python 3.

Usage:
  python3 hw/vivo/extract-ota.py --payload payload.bin --list
  python3 hw/vivo/extract-ota.py --payload payload.bin --partition system --out system.img
  python3 hw/vivo/extract-ota.py --payload payload.bin --partition system --out system.img \\
          --expect-sha256 <hex> [--keep-ops]

--list        print every partition, its size and its operation count.
--partition   the partition to rebuild.
--out         the image to write. The file is created at the size the payload
              declares, so the offsets are exact.
--expect-sha256  compare the SHA-256 of the finished image with this value.
--keep-ops    also keep every data blob of the payload, as stored, in
              <out>.ops/NNN-<type>.bin, for inspection.

The payload header is `CrAU`, then u64 version, u64 manifest size, u32
metadata signature size, then the manifest, then the signature, then the data.
Every number in the header and in the manifest is big-endian, as the payload
format defines it.

The manifest is a protobuf message. It is decoded here by a small decoder
(varint, 64-bit, length-delimited and 32-bit fields) because the repository
does not depend on the protobuf module. Fields used:

  manifest.partitions[13] -> partition_name[1], new_partition_info[7].size[1],
                             operations[8]
  operation.type[1], data_offset[2], data_length[3], src_extents[4],
            dst_extents[6], data_sha256_hash[8] (start_block[1], num_blocks[2])

The numbers come from system/update_engine/update_metadata.proto. Note that
new_partition_info is 7 (10 is hash_tree_data_extent) and data_sha256_hash is
8 (4 is src_extents): a wrong number here reads an extent as a hash, or a
block count as a partition size, and the image comes out wrong without an
error. The extent unit is the manifest block_size (usually 4096), read from
field 3.

Operations supported: REPLACE (0), REPLACE_BZ (1), ZERO (6), REPLACE_ZSTD (8).
Any other type stops the run with its number in the message: MOVE, BSDIFF,
SOURCE_COPY and SOURCE_BSDIFF need data that a full payload does not carry.

decompress: REPLACE and ZERO are stdlib; REPLACE_BZ uses bz2 from the stdlib;
REPLACE_ZSTD calls the `zstd` command (`zstd -d -c`), because the stdlib of
Python 3.12 has no zstd reader.

Hash check: `data_sha256_hash` is checked on the blob as it is stored in the
payload. On the vivo payload that is the value that holds (update_engine hashes
`operation.data()`, the bytes in the payload). If the stored bytes do not
match, the script tries the decompressed bytes and says which one matched:
it never reports a check it did not do.

Exit codes: 0 done, 1 verification failed, 2 bad usage.

No third-party module is used.
"""

import argparse
import bz2
import hashlib
import os
import shutil
import struct
import subprocess
import sys

BLOCK = 4096      # Extent unit; the manifest block_size replaces it when set.
HEADER = 24
OP_NAMES = {
    0: "REPLACE",
    1: "REPLACE_BZ",
    2: "MOVE",
    3: "BSDIFF",
    4: "SOURCE_COPY",
    5: "SOURCE_BSDIFF",
    6: "ZERO",
    7: "DISCARD",
    8: "REPLACE_ZSTD",
}
SUPPORTED = (0, 1, 6, 8)


class PayloadError(Exception):
    pass


# --------------------------------------------------------------- protobuf
def varint(buf, off):
    value = 0
    shift = 0
    while True:
        if off >= len(buf):
            raise PayloadError("varint past the end of the message")
        byte = buf[off]
        off += 1
        value |= (byte & 0x7F) << shift
        if not byte & 0x80:
            return value, off
        shift += 7
        if shift > 63:
            raise PayloadError("varint longer than 10 bytes")


def fields(buf):
    """Decode one message into {number: [(wire_type, value), ...]}."""
    out = {}
    off = 0
    end = len(buf)
    while off < end:
        key, off = varint(buf, off)
        number, wire = key >> 3, key & 7
        if wire == 0:
            value, off = varint(buf, off)
        elif wire == 1:
            value = buf[off:off + 8]
            off += 8
        elif wire == 2:
            length, off = varint(buf, off)
            if off + length > end:
                raise PayloadError("length-delimited field %d runs past its message" % number)
            value = buf[off:off + length]
            off += length
        elif wire == 5:
            value = buf[off:off + 4]
            off += 4
        else:
            raise PayloadError("wire type %d (field %d) is not supported" % (wire, number))
        out.setdefault(number, []).append((wire, value))
    return out


def one(message, number, default=None):
    entry = message.get(number)
    if not entry:
        return default
    wire, value = entry[0]
    return value


def text(message, number, default=""):
    value = one(message, number)
    if value is None:
        return default
    return value.decode("utf-8", "replace")


# ----------------------------------------------------------------- payload
class Payload:
    def __init__(self, path):
        self.path = path
        try:
            self.handle = open(path, "rb")
        except OSError as exc:
            raise PayloadError("cannot open %s: %s" % (path, exc.strerror))
        self.size = os.path.getsize(path)
        magic = self.handle.read(4)
        if magic != b"CrAU":
            raise PayloadError("%s: magic is %r, not CrAU: this is not a payload.bin"
                               % (path, magic))
        if self.size < HEADER:
            raise PayloadError("%s: %d bytes, too small for a payload header" % (path, self.size))
        self.version = struct.unpack(">Q", self.handle.read(8))[0]
        manifest_size = struct.unpack(">Q", self.handle.read(8))[0]
        signature_size = struct.unpack(">I", self.handle.read(4))[0]
        if HEADER + manifest_size + signature_size > self.size:
            raise PayloadError("%s: manifest %d and signature %d do not fit in %d bytes"
                               % (path, manifest_size, signature_size, self.size))
        self.manifest_size = manifest_size
        self.signature_size = signature_size
        self.data_offset = HEADER + manifest_size + signature_size
        self.manifest = self.handle.read(manifest_size)
        top = fields(self.manifest)
        self.block_size = one(top, 3, BLOCK) or BLOCK
        self.partitions = self._partitions()

    def _partitions(self):
        top = fields(self.manifest)
        out = []
        for wire, raw in top.get(13, []):
            message = fields(raw)
            info = fields(one(message, 7, b""))
            ops = []
            for wire2, op_raw in message.get(8, []):
                ops.append(self._operation(fields(op_raw)))
            out.append({
                "name": text(message, 1),
                "size": one(info, 1, 0),
                "hash": one(info, 2),
                "operations": ops,
            })
        return out

    @staticmethod
    def _operation(message):
        op = {
            "type": one(message, 1, 0),
            "data_offset": one(message, 2, 0),
            "data_length": one(message, 3, 0),
            "data_sha256": one(message, 8),
            "dst": [],
            "src": [],
        }
        for wire, raw in message.get(6, []):
            extent = fields(raw)
            op["dst"].append((one(extent, 1, 0), one(extent, 2, 0)))
        for wire, raw in message.get(7, []):
            extent = fields(raw)
            op["src"].append((one(extent, 1, 0), one(extent, 2, 0)))
        return op

    def read_blob(self, op):
        start = self.data_offset + op["data_offset"]
        length = op["data_length"]
        if start + length > self.size:
            raise PayloadError("operation data at %d+%d runs past the end of %s"
                               % (start, length, self.path))
        self.handle.seek(start)
        return self.handle.read(length)


# ------------------------------------------------------------- decompress
def zstd(blob):
    if not shutil.which("zstd"):
        raise PayloadError("REPLACE_ZSTD needs the zstd command (package zstd); it is not in PATH")
    done = subprocess.run(["zstd", "-d", "-c"], input=blob,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if done.returncode != 0:
        raise PayloadError("zstd failed: %s"
                           % done.stderr.decode("utf-8", "replace").strip())
    return done.stdout


def decompress(op, blob):
    kind = op["type"]
    if kind == 0:
        return blob
    if kind == 1:
        return bz2.decompress(blob)
    if kind == 8:
        return zstd(blob)
    if kind == 6:
        return b""
    raise PayloadError("operation type %d (%s) is not supported by this script; "
                       "supported: 0 REPLACE, 1 REPLACE_BZ, 6 ZERO, 8 REPLACE_ZSTD"
                       % (kind, OP_NAMES.get(kind, "unknown")))


def extent_length(extents, block=BLOCK):
    return sum(blocks for _, blocks in extents) * block


# ------------------------------------------------------------------- main
def list_partitions(payload):
    print("%s: payload version %d, manifest %d bytes, signature %d bytes, data at %d"
          % (payload.path, payload.version, payload.manifest_size,
             payload.signature_size, payload.data_offset))
    print("%-12s %14s %10s  %s" % ("partition", "bytes", "operations", "sha256 of new part (manifest)"))
    for part in payload.partitions:
        digest = part["hash"].hex() if part["hash"] else "-"
        print("%-12s %14d %10d  %s"
              % (part["name"], part["size"], len(part["operations"]), digest))
    return 0


def extract(payload, part, out, keep_ops, expect):
    extents_total = 0
    for op in part["operations"]:
        extents_total += extent_length(op["dst"], payload.block_size)
    if part["size"] and extents_total != part["size"]:
        # Not fatal: a payload may leave holes, which the zero fill covers.
        print("note: dst extents sum to %d bytes, the partition is %d bytes"
              % (extents_total, part["size"]))
    size = part["size"] or extents_total
    if size == 0:
        raise PayloadError("partition %s declares no size and no extents" % part["name"])

    ops_dir = None
    if keep_ops:
        ops_dir = out + ".ops"
        os.makedirs(ops_dir, exist_ok=True)

    with open(out, "wb") as image:
        image.truncate(size)
        checked = 0
        for number, op in enumerate(part["operations"]):
            kind = op["type"]
            if kind not in SUPPORTED:
                raise PayloadError(
                    "operation %d of %s has type %d (%s); only 0 REPLACE, 1 REPLACE_BZ, "
                    "6 ZERO and 8 REPLACE_ZSTD are supported"
                    % (number, part["name"], kind, OP_NAMES.get(kind, "unknown")))

            blob = payload.read_blob(op) if kind not in (6, 7) else b""
            if keep_ops and blob:
                with open(os.path.join(ops_dir, "%03d-%s.bin"
                                       % (number, OP_NAMES.get(kind, kind))), "wb") as keep:
                    keep.write(blob)

            if kind == 6:
                data = b""
            else:
                if op["data_sha256"]:
                    stored = hashlib.sha256(blob).hexdigest()
                    if stored != op["data_sha256"].hex():
                        data_try = decompress(op, blob)
                        plain = hashlib.sha256(data_try).hexdigest()
                        if plain != op["data_sha256"].hex():
                            raise PayloadError(
                                "operation %d of %s: sha256 mismatch. stored blob %s, "
                                "decompressed %s, expected %s"
                                % (number, part["name"], stored, plain,
                                   op["data_sha256"].hex()))
                        print("note: operation %d: sha256 matches the decompressed bytes, "
                              "not the stored blob" % number)
                        checked += 1
                        data = data_try
                    else:
                        checked += 1
                        data = decompress(op, blob)
                else:
                    data = decompress(op, blob)

            if kind == 6:
                data = b"\x00" * extent_length(op["dst"], payload.block_size)
            if len(data) != extent_length(op["dst"], payload.block_size):
                raise PayloadError(
                    "operation %d of %s: %d bytes of data for %d bytes of extents"
                    % (number, part["name"], len(data),
                       extent_length(op["dst"], payload.block_size)))

            position = 0
            for start_block, blocks in op["dst"]:
                length = blocks * payload.block_size
                image.seek(start_block * payload.block_size)
                image.write(data[position:position + length])
                position += length

    got = os.path.getsize(out)
    if got != size:
        raise PayloadError("%s is %d bytes, the payload declares %d" % (out, got, size))

    digest = hashlib.sha256()
    with open(out, "rb") as image:
        for chunk in iter(lambda: image.read(1024 * 1024), b""):
            digest.update(chunk)
    total = digest.hexdigest()

    print("%s: %d bytes, %d operations, %d data hashes checked"
          % (out, got, len(part["operations"]), checked))
    print("sha256: %s" % total)
    if expect:
        if total.lower() != expect.lower():
            print("VERIFICATION FAILED: sha256 %s, expected %s" % (total, expect))
            return 1
        print("sha256 matches --expect-sha256")
    return 0


def main(argv):
    parser = argparse.ArgumentParser(
        prog="extract-ota.py",
        description="Rebuild one partition image from a payload.bin, in plain Python 3.")
    parser.add_argument("--payload", required=True, help="payload.bin")
    parser.add_argument("--list", action="store_true", help="list the partitions and stop")
    parser.add_argument("--partition", help="partition to rebuild, e.g. system")
    parser.add_argument("--out", help="image to write")
    parser.add_argument("--expect-sha256", help="expected SHA-256 of the image")
    parser.add_argument("--keep-ops", action="store_true",
                        help="keep every data blob in <out>.ops/")
    args = parser.parse_args(argv)

    try:
        payload = Payload(args.payload)
    except (PayloadError, OSError) as exc:
        sys.stderr.write("ERREUR: %s\n" % exc)
        return 2

    if args.list:
        return list_partitions(payload)

    if not args.partition:
        sys.stderr.write("ERREUR: --partition est obligatoire (ou --list)\n")
        return 2
    if not args.out:
        sys.stderr.write("ERREUR: --out est obligatoire\n")
        return 2

    part = None
    for candidate in payload.partitions:
        if candidate["name"] == args.partition:
            part = candidate
            break
    if part is None:
        known = ", ".join(p["name"] for p in payload.partitions) or "(aucune)"
        sys.stderr.write("ERREUR: partition %s absente du payload. Partitions: %s\n"
                         % (args.partition, known))
        return 2

    try:
        return extract(payload, part, args.out, args.keep_ops, args.expect_sha256)
    except (PayloadError, OSError) as exc:
        sys.stderr.write("ERREUR: %s\n" % exc)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
