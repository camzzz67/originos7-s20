#!/usr/bin/env python3
"""Streaming verifier for a release zip, with no local zip and no fsck.erofs.

It reads the archive once, sequentially, from a local file or over HTTP Range
(including the GoFile direct link resolved with tools/audit/gofile.py), and
keeps only small buffers in memory. It writes nothing to disk.

What it checks:
  - archive size / SHA-256 / MD5 when announced;
  - zip central directory, local headers, entry names, compression method;
  - every entry decompressed in streaming: size, CRC-32 and SHA-256;
  - super.img: liblp geometry/table/extents, group and partition sizes,
    last non-zero byte, expected size and SHA-256;
  - boot.img: Android header, kernel/ramdisk bounds, fstab rules;
  - dtbo.img size against the device limit;
  - FLASH-INFO.txt against the liblp table and entry sizes;
  - images.sha256 against the images in the zip;
  - installer scripts against the repository assets, FLASH-INFO and `sh -n`.

What it cannot check without fsck.erofs and local extraction:
  EROFS tree contents, preflight check_content, check_libraries (HIDL/AIDL
  libraries in system/vendor), check_properties, vendor SELinux/VINTF files
  and hidl-closure. The verdict is therefore PARTIAL, never PASS.

Exit codes: 3 PARTIAL (all streaming checks passed, EROFS checks skipped),
1 FAIL, 2 bad usage or unreadable input.
"""

import argparse
import gzip
import hashlib
import importlib.util
import io
import json
import lzma
import os
import re
import struct
import subprocess
import sys
import time
import urllib.error
import urllib.request
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
MIB = 1024 * 1024
SECTOR = 512
CHUNK = MIB
PREFIX_CAP = 4 * MIB
BOOT_CAP = 128 * MIB
TEXT_CAP = 4 * MIB
GEOM_MAGIC = 0x616C4467
HDR_MAGIC = 0x414C5030
REQUIRED_PARTS = ("system", "system_ext", "product", "vendor", "odm")
INSTALLER_SCRIPTS = (
    ("META-INF/com/google/android/update-binary", "assets/update-binary", False),
    ("install-logical.sh", "assets/install-logical.sh", False),
    ("check-super.sh", "assets/check-super.sh", True),
)

SKIPPED = (
    "EROFS tree contents inside super.img (system, system_ext, product, vendor, odm)",
    "preflight check_content (files/config inside the EROFS trees)",
    "preflight check_libraries (48 HIDL/AIDL libraries against the manifest)",
    "preflight check_properties (build.prop / branding / signed overlays)",
    "preflight check_selinux and VINTF files, and hidl-closure (need extracted files)",
)


class UsageError(Exception):
    pass


class StreamError(Exception):
    pass


def _load_gofile():
    spec = importlib.util.spec_from_file_location(
        "gofile_resolver", os.path.join(HERE, "gofile.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


gofile = _load_gofile()


# ------------------------------------------------------------ byte source
class ByteSource:
    """Read-only byte source: local file or HTTP(S) with Range support."""

    def __init__(self, source, headers=None, timeout=30.0):
        self.display = source
        self.headers = dict(headers or {})
        self.timeout = timeout
        self.local = None
        self.url = None
        self.total = None
        self.link = source
        if re.match(r"https?://", source):
            self.url = source
        else:
            self.local = source
            if not os.path.isfile(source):
                raise UsageError("no such file: %s" % source)

    def size(self):
        if self.local:
            self.total = os.path.getsize(self.local)
            return self.total
        req = self._req("bytes=0-0")
        try:
            with urllib.request.urlopen(req, timeout=self.timeout) as resp:
                code = resp.getcode()
                if code == 206:
                    cr = resp.headers.get("Content-Range", "")
                    m = re.match(r"bytes \d+-\d+/(\d+)$", cr.strip())
                    if not m:
                        raise UsageError("bad Content-Range %r from %s" % (cr, self.display))
                    self.total = int(m.group(1))
                elif code == 200:
                    cl = resp.headers.get("Content-Length")
                    if not cl:
                        raise UsageError("source gives no size and no Range support")
                    self.total = int(cl)
                else:
                    raise UsageError("HTTP %d from %s" % (code, self.display))
        except (urllib.error.URLError, TimeoutError, OSError) as e:
            raise UsageError("cannot read %s: %s" % (self.display, e))
        return self.total

    def _req(self, rng=None):
        h = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) stream-verify/1",
             "Accept": "*/*"}
        h.update(self.headers)
        if rng:
            h["Range"] = rng
        return urllib.request.Request(self.url, headers=h)

    def fetch(self, start, end):
        """Inclusive byte range [start, end]."""
        if start < 0 or end < start:
            raise StreamError("bad range %d-%d" % (start, end))
        if self.total is not None and end >= self.total:
            end = self.total - 1
        if start > end:
            return b""
        if self.local:
            with open(self.local, "rb") as fh:
                fh.seek(start)
                data = fh.read(end - start + 1)
            if len(data) != end - start + 1:
                raise StreamError("short local read at %d" % start)
            return data
        last = None
        for attempt in range(4):
            try:
                req = self._req("bytes=%d-%d" % (start, end))
                with urllib.request.urlopen(req, timeout=self.timeout) as resp:
                    code = resp.getcode()
                    if code not in (200, 206):
                        raise StreamError("HTTP %d for range %d-%d" % (code, start, end))
                    data = resp.read(end - start + 1)
                if len(data) != end - start + 1:
                    raise StreamError("short HTTP range read at %d" % start)
                return data
            except (urllib.error.URLError, TimeoutError, OSError, StreamError) as e:
                last = e
                time.sleep(min(2 ** attempt, 5))
        raise StreamError("range %d-%d failed: %s" % (start, end, last))

    def stream(self, start=0):
        if self.local:
            fh = open(self.local, "rb")
            fh.seek(start)
            return LocalReader(fh, start, self.total)
        return HttpReader(self, start, self.total)


class LocalReader:
    def __init__(self, fh, pos, total):
        self.fh = fh
        self.pos = pos
        self.total = total

    def read(self, n):
        if self.pos + n > self.total:
            raise StreamError("unexpected end of local file at %d" % self.pos)
        buf = bytearray()
        while len(buf) < n:
            part = self.fh.read(n - len(buf))
            if not part:
                raise StreamError("unexpected end of local file at %d" % (self.pos + len(buf)))
            buf.extend(part)
        self.pos += n
        return bytes(buf)

    def close(self):
        self.fh.close()


class HttpReader:
    """One sequential stream with reconnect using Range from the current offset."""

    def __init__(self, source, pos, total):
        self.source = source
        self.pos = pos
        self.total = total
        self.resp = None
        self._open()

    def _open(self):
        self._close()
        hdrs = dict(self.source.headers)
        hdrs["Range"] = "bytes=%d-" % self.pos
        req = urllib.request.Request(self.source.url, headers={
            "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) stream-verify/1",
            "Accept": "*/*", **hdrs})
        self.resp = urllib.request.urlopen(req, timeout=120)
        code = self.resp.getcode()
        if code not in (200, 206):
            raise StreamError("HTTP %d when opening stream at %d" % (code, self.pos))
        if code == 200 and self.pos != 0:
            raise StreamError("server ignored the Range start at %d" % self.pos)

    def _close(self):
        if self.resp is not None:
            try:
                self.resp.close()
            except OSError:
                pass
            self.resp = None

    def read(self, n):
        buf = bytearray()
        retries = 0
        while len(buf) < n:
            if self.pos + len(buf) >= self.total:
                raise StreamError("unexpected end of remote file at %d" % self.pos)
            try:
                want = n - len(buf)
                part = self.resp.read(want)
                if not part:
                    raise OSError("connection closed at %d" % (self.pos + len(buf)))
            except (urllib.error.URLError, TimeoutError, OSError) as e:
                retries += 1
                if retries > 6:
                    raise StreamError("stream failed at offset %d: %s" % (self.pos, e))
                # Drop the partial buffer: reconnect and refetch from self.pos.
                buf = bytearray()
                time.sleep(min(2 ** (retries - 1), 10))
                try:
                    self._open()
                except Exception as e2:
                    raise StreamError("reconnect at offset %d failed: %s" % (self.pos, e2))
                continue
            buf.extend(part)
        self.pos += n
        return bytes(buf)

    def close(self):
        self._close()


# ------------------------------------------------------------ zip directory
def _zip64_extra(extra, usize, csize, local_off, disk):
    i = 0
    while i + 4 <= len(extra):
        hid, sz = struct.unpack_from("<HH", extra, i)
        body = extra[i + 4:i + 4 + sz]
        if hid == 0x0001:
            pos = 0
            if usize == 0xFFFFFFFF and pos + 8 <= len(body):
                usize = struct.unpack_from("<Q", body, pos)[0]
                pos += 8
            if csize == 0xFFFFFFFF and pos + 8 <= len(body):
                csize = struct.unpack_from("<Q", body, pos)[0]
                pos += 8
            if local_off == 0xFFFFFFFF and pos + 8 <= len(body):
                local_off = struct.unpack_from("<Q", body, pos)[0]
                pos += 8
            if disk == 0xFFFF and pos + 4 <= len(body):
                disk = struct.unpack_from("<I", body, pos)[0]
                pos += 4
            break
        i += 4 + sz
    return usize, csize, local_off, disk


def _parse_cd(src, size):
    tail_len = min(size, 65557)
    tail_start = size - tail_len
    tail = src.fetch(tail_start, size - 1)
    eocd = tail.rfind(b"PK\x05\x06")
    if eocd < 0 or eocd + 22 > len(tail):
        raise StreamError("zip end of central directory not found")
    disk, cd_disk, n_disk, n_total, cd_size, cd_off, comment = struct.unpack_from(
        "<HHHHIIH", tail, eocd + 4)
    entries_total = n_total
    if entries_total == 0xFFFF or cd_size == 0xFFFFFFFF or cd_off == 0xFFFFFFFF:
        loc_abs = tail_start + eocd - 20
        if loc_abs < 0:
            raise StreamError("zip64 locator absent")
        loc = src.fetch(loc_abs, loc_abs + 19)
        if loc[:4] != b"PK\x06\x07":
            raise StreamError("zip64 locator signature missing")
        _disk, z_off, _disks = struct.unpack_from("<IQI", loc, 4)
        rec = src.fetch(z_off, z_off + 55)
        if rec[:4] != b"PK\x06\x06":
            raise StreamError("zip64 EOCD signature missing")
        z_entries_d, z_entries_t, z_cd_size, z_cd_off = struct.unpack_from(
            "<QQQQ", rec, 24)
        entries_total = z_entries_t
        cd_size = z_cd_size
        cd_off = z_cd_off
    if cd_off + cd_size > size:
        raise StreamError("central directory runs past the end of the file")
    if cd_size > 64 * MIB:
        raise StreamError("central directory is too large (%d bytes)" % cd_size)
    cd = src.fetch(cd_off, cd_off + cd_size - 1)
    entries = []
    pos = 0
    while pos + 46 <= len(cd):
        if cd[pos:pos + 4] != b"PK\x01\x02":
            raise StreamError("bad central directory entry at %d" % pos)
        (ver_made, ver_need, flags, method, mtime, mdate, crc, csize, usize,
         nlen, elen, clen, disk_start, iattr, eattr, local_off) = struct.unpack_from(
            "<HHHHHHIIIHHHHHII", cd, pos + 4)
        name_raw = cd[pos + 46:pos + 46 + nlen]
        extra = cd[pos + 46 + nlen:pos + 46 + nlen + elen]
        if pos + 46 + nlen + elen + clen > len(cd):
            raise StreamError("central directory entry is cut")
        usize, csize, local_off, _disk = _zip64_extra(
            extra, usize, csize, local_off, disk_start)
        try:
            name = name_raw.decode("utf-8" if flags & 0x800 else "cp437")
        except UnicodeDecodeError:
            name = name_raw.decode("utf-8", "replace")
        entries.append({
            "name": name, "flags": flags, "method": method, "crc": crc,
            "csize": csize, "usize": usize, "local_off": local_off,
            "is_dir": name.endswith("/"),
        })
        pos += 46 + nlen + elen + clen
    if len(entries) != entries_total:
        raise StreamError("central directory says %d entries, read %d" %
                          (entries_total, len(entries)))
    if pos != len(cd):
        raise StreamError("central directory has %d trailing bytes" % (len(cd) - pos))
    return entries, cd_off


# ------------------------------------------------------------ consumers
class SuperSink:
    def __init__(self):
        self.prefix = bytearray()
        self.last_nonzero = -1
        self.total = 0

    def feed(self, data, off):
        self.total += len(data)
        room = PREFIX_CAP - len(self.prefix)
        if room > 0:
            self.prefix.extend(data[:room])
        stripped = data.rstrip(b"\0")
        if stripped:
            self.last_nonzero = max(self.last_nonzero, off + len(stripped) - 1)


class BufferSink:
    def __init__(self, cap):
        self.cap = cap
        self.buf = bytearray()
        self.overflow = False

    def feed(self, data, off):
        room = self.cap - len(self.buf)
        if room > 0:
            self.buf.extend(data[:room])
            if len(data) > room:
                self.overflow = True
        else:
            self.overflow = True


class EntryStream:
    def __init__(self, entry, sink=None):
        self.entry = entry
        self.sink = sink
        self.crc = 0
        self.sha = hashlib.sha256()
        self.count = 0
        self.comp_seen = 0
        self.decomp = None
        if entry["method"] == 8:
            self.decomp = zlib.decompressobj(-15)
        elif entry["method"] != 0:
            raise StreamError("entry %s uses unsupported method %d" %
                              (entry["name"], entry["method"]))

    def _emit(self, data):
        if not data:
            return
        self.count += len(data)
        if self.count > self.entry["usize"]:
            raise StreamError("entry %s decompresses past its announced size" %
                              self.entry["name"])
        self.crc = zlib.crc32(data, self.crc)
        self.sha.update(data)
        if self.sink is not None:
            self.sink.feed(data, self.count - len(data))

    def feed(self, chunk):
        self.comp_seen += len(chunk)
        if self.comp_seen > self.entry["csize"]:
            raise StreamError("entry %s compressed data overruns its size" % self.entry["name"])
        if self.entry["method"] == 0:
            self._emit(chunk)
        else:
            out = self.decomp.decompress(chunk)
            if out:
                self._emit(out)

    def finish(self):
        if self.entry["method"] == 8:
            tail = self.decomp.flush()
            if tail:
                self._emit(tail)
            if not self.decomp.eof:
                raise StreamError("entry %s has a truncated deflate stream" % self.entry["name"])
            if self.decomp.unused_data:
                raise StreamError("entry %s has trailing data after deflate stream" %
                                  self.entry["name"])
        if self.comp_seen != self.entry["csize"]:
            raise StreamError("entry %s compressed size %d, central says %d" %
                              (self.entry["name"], self.comp_seen, self.entry["csize"]))
        if self.count != self.entry["usize"]:
            raise StreamError("entry %s decompressed to %d bytes, central says %d" %
                              (self.entry["name"], self.count, self.entry["usize"]))
        crc = self.crc & 0xFFFFFFFF
        if crc != self.entry["crc"]:
            raise StreamError("entry %s CRC-32 %08x, central says %08x" %
                              (self.entry["name"], crc, self.entry["crc"]))
        return crc, self.sha.hexdigest()


def scan_archive(src, entries, cd_off, size):
    """One sequential pass over the whole archive; returns results dict."""
    pass_state = {"pos": 0, "sha": hashlib.sha256(), "md5": hashlib.md5()}
    reader = src.stream(0)

    def take(n):
        nonlocal reader
        if n <= 0:
            return b""
        if pass_state["pos"] + n > size:
            raise StreamError("entry data runs past the archive end")
        last = None
        for attempt in range(4):
            try:
                data = reader.read(n)
                break
            except StreamError as e:
                last = e
                if src.local or attempt == 3:
                    raise
                time.sleep(1)
                reader = src.stream(pass_state["pos"])
        else:
            raise last
        pass_state["sha"].update(data)
        pass_state["md5"].update(data)
        pass_state["pos"] += n
        return data

    def skip_to(off):
        if off < pass_state["pos"]:
            raise StreamError("overlapping zip entries at offset %d" % off)
        while pass_state["pos"] < off:
            take(min(CHUNK, off - pass_state["pos"]))

    def skip_remaining():
        while pass_state["pos"] < size:
            take(min(CHUNK, size - pass_state["pos"]))

    ordered = sorted(entries, key=lambda e: e["local_off"])
    names = {}
    for e in entries:
        if e["name"] in names:
            raise StreamError("duplicate zip entry %s" % e["name"])
        names[e["name"]] = e
        if e["local_off"] + 30 > cd_off:
            raise StreamError("entry %s starts outside the file data area" % e["name"])
    results = {}
    try:
        for idx, e in enumerate(ordered):
            next_fixed = ordered[idx + 1]["local_off"] if idx + 1 < len(ordered) else cd_off
            skip_to(e["local_off"])
            lh = take(30)
            if lh[:4] != b"PK\x03\x04":
                raise StreamError("entry %s has no local header signature" % e["name"])
            (ver, lflags, lmethod, mtime, mdate, lcrc, lcsize, lusize,
             lnlen, lelen) = struct.unpack_from("<HHHHHIIIHH", lh, 4)
            lname_raw = take(lnlen)
            lextra = take(lelen)
            try:
                lname = lname_raw.decode("utf-8" if lflags & 0x800 else "cp437")
            except UnicodeDecodeError:
                lname = lname_raw.decode("utf-8", "replace")
            if lname != e["name"]:
                raise StreamError("local name %r differs from central %r" %
                                  (lname, e["name"]))
            if lmethod != e["method"]:
                raise StreamError("entry %s local method %d, central %d" %
                                  (e["name"], lmethod, e["method"]))
            if (lflags & 0x1) or (e["flags"] & 0x1):
                raise StreamError("entry %s is encrypted" % e["name"])
            if not (lflags & 0x8):
                lusize, lcsize, _lo, _ld = _zip64_extra(
                    lextra, lusize, lcsize, 0, 0)
                if lcrc != e["crc"] or lcsize != e["csize"] or lusize != e["usize"]:
                    raise StreamError("entry %s local header sizes/CRC differ from central" %
                                      e["name"])
            data_end = pass_state["pos"] + e["csize"]
            if data_end > next_fixed:
                raise StreamError("entry %s data overlaps the next header" % e["name"])
            sink = None
            if e["name"] == "super.img":
                sink = SuperSink()
            elif e["name"] == "boot.img":
                sink = BufferSink(BOOT_CAP)
            elif e["name"] in ("FLASH-INFO.txt", "images.sha256") or \
                    e["name"].endswith((".sh", "update-binary", "updater-script")):
                sink = BufferSink(TEXT_CAP)
            st = EntryStream(e, sink)
            remaining = e["csize"]
            while remaining > 0:
                chunk = take(min(CHUNK, remaining))
                st.feed(chunk)
                remaining -= len(chunk)
            crc, sha = st.finish()
            if e["is_dir"] and e["usize"] != 0:
                raise StreamError("directory entry %s carries data" % e["name"])
            res = {"crc": crc, "sha256": sha, "size": e["usize"],
                   "method": e["method"]}
            if sink is not None:
                res["sink"] = sink
            results[e["name"]] = res
        skip_remaining()
    finally:
        reader.close()
    return {
        "entries": results,
        "size": pass_state["pos"],
        "sha256": pass_state["sha"].hexdigest(),
        "md5": pass_state["md5"].hexdigest(),
    }


# ------------------------------------------------------------ liblp parser
def _u_parse_geometry(blob, off, label):
    if len(blob) < off + 52:
        raise ValueError("%s geometry is cut" % label)
    magic, struct_size = struct.unpack_from("<II", blob, off)
    if magic != GEOM_MAGIC:
        raise ValueError("no liblp geometry magic at offset %d" % off)
    if struct_size != 52:
        raise ValueError("geometry struct_size is %d, want 52" % struct_size)
    body = bytearray(blob[off:off + 52])
    body[8:40] = b"\0" * 32
    if blob[off + 8:off + 40] != hashlib.sha256(bytes(body)).digest():
        raise ValueError("geometry checksum does not match at offset %d" % off)
    return struct.unpack_from("<III", blob, off + 40)


def parse_liblp(prefix, image_size):
    if len(prefix) < 12288 + 256:
        raise ValueError("image is shorter than the liblp metadata area")
    if prefix[:4] == b"\x3a\xff\x26\xed":
        raise ValueError("sparse image, not a raw super.img")
    max_size, slots, block = _u_parse_geometry(prefix, 4096, "first")
    g2 = _u_parse_geometry(prefix, 8192, "second")
    if g2 != (max_size, slots, block):
        raise ValueError("the second liblp geometry copy differs")
    off = 12288
    if len(prefix) < off + 128:
        raise ValueError("metadata header is cut")
    magic, major, minor, header_size = struct.unpack_from("<IHHI", prefix, off)
    if magic != HDR_MAGIC:
        raise ValueError("no liblp metadata header magic at offset 12288")
    if major != 10:
        raise ValueError("metadata major version is %d, want 10" % major)
    if header_size < 128:
        raise ValueError("metadata header_size is %d" % header_size)
    head = bytearray(prefix[off:off + header_size])
    head[12:44] = b"\0" * 32
    if prefix[off + 12:off + 44] != hashlib.sha256(bytes(head)).digest():
        raise ValueError("metadata header checksum does not match")
    tables_size = struct.unpack_from("<I", prefix, off + 44)[0]
    tables = prefix[off + header_size:off + header_size + tables_size]
    if len(tables) != tables_size:
        raise ValueError("liblp tables are cut in the first %d bytes" % len(prefix))
    if tables and prefix[off + 48:off + 80] != hashlib.sha256(tables).digest():
        raise ValueError("liblp tables checksum does not match")
    desc = [struct.unpack_from("<III", prefix, off + 80 + 12 * i) for i in range(4)]
    part_d, ext_d, grp_d, bdev_d = desc
    for label, d in (("partition", part_d), ("extent", ext_d),
                     ("group", grp_d), ("block device", bdev_d)):
        o, n, s = d
        if n and o + n * s > len(tables):
            raise ValueError("the %s table runs past the tables block" % label)
    groups = []
    o, n, s = grp_d
    for i in range(n):
        e = tables[o + i * s:o + (i + 1) * s]
        gname, flags, gmax = struct.unpack_from("<36sIQ", e, 0)
        groups.append({"name": gname.split(b"\0", 1)[0].decode("ascii", "replace"),
                       "flags": flags, "max_size": gmax})
    extents = []
    o, n, s = ext_d
    for i in range(n):
        e = tables[o + i * s:o + (i + 1) * s]
        sectors, ttype, tdata, tsource = struct.unpack_from("<QIQI", e, 0)
        extents.append({"sectors": sectors, "type": ttype,
                        "target_data": tdata, "target_source": tsource})
    bdevs = []
    o, n, s = bdev_d
    for i in range(n):
        e = tables[o + i * s:o + (i + 1) * s]
        first, align, aoff, dsize, pname, flags = struct.unpack_from("<QIIQ36sI", e, 0)
        bdevs.append({"first_logical_sector": first, "alignment": align,
                      "alignment_offset": aoff, "size": dsize,
                      "name": pname.split(b"\0", 1)[0].decode("ascii", "replace"),
                      "flags": flags})
    parts = []
    o, n, s = part_d
    for i in range(n):
        e = tables[o + i * s:o + (i + 1) * s]
        pname, attrs, first, nextents, group = struct.unpack_from("<36sIIII", e, 0)
        if first + nextents > len(extents):
            raise ValueError("partition %s extents run past the extent table" %
                             pname.split(b"\0", 1)[0].decode("ascii", "replace"))
        mine = extents[first:first + nextents]
        parts.append({
            "name": pname.split(b"\0", 1)[0].decode("ascii", "replace"),
            "attributes": attrs, "first_extent": first, "num_extents": nextents,
            "group_index": group,
            "size": sum(x["sectors"] for x in mine) * SECTOR,
            "extents": mine,
        })
    return {"groups": groups, "partitions": parts, "extents": extents,
            "block_devices": bdevs, "major": major, "minor": minor,
            "max_size": max_size, "slots": slots, "block": block,
            "image_size": image_size}


def check_extents(meta, super_size):
    problems = []
    ranges = []
    for p in meta["partitions"]:
        for x in p["extents"]:
            start = x["target_data"] * SECTOR
            length = x["sectors"] * SECTOR
            end = start + length
            if x["type"] != 0:
                problems.append("%s extent type %d is not linear" % (p["name"], x["type"]))
            if end > super_size:
                problems.append("%s extent ends at %d, past super.img %d bytes" %
                                (p["name"], end, super_size))
            if start < 0 or length <= 0:
                problems.append("%s has a zero or negative extent" % p["name"])
            ranges.append((start, end, p["name"]))
    ranges.sort()
    for (s1, e1, n1), (s2, e2, n2) in zip(ranges, ranges[1:]):
        if s2 < e1:
            problems.append("extents overlap: %s [%d,%d) and %s [%d,%d)" %
                            (n1, s1, e1, n2, s2, e2))
    return problems, (max((r[1] for r in ranges), default=0))


# ------------------------------------------------------------ boot parser
def _align_up(n, a):
    return (n + a - 1) // a * a


def cpio_newc_files(data):
    files = {}
    pos = 0
    while pos + 110 <= len(data):
        if data[pos:pos + 6] not in (b"070701", b"070702"):
            break
        try:
            header = data[pos + 6:pos + 110]
            filesize = int(header[6 * 8:7 * 8], 16)
            namesize = int(header[11 * 8:12 * 8], 16)
        except ValueError:
            break
        name_at = pos + 110
        name = data[name_at:name_at + max(namesize - 1, 0)].decode("utf-8", "replace")
        data_at = _align_up(name_at + namesize, 4)
        files[name] = data[data_at:data_at + filesize]
        pos = _align_up(data_at + filesize, 4)
        if name == "TRAILER!!!":
            break
    return files


def parse_boot_image(data):
    if len(data) < 64 or data[:8] != b"ANDROID!":
        raise ValueError("not an Android boot image (magic missing)")
    kernel_size = struct.unpack_from("<I", data, 8)[0]
    ramdisk_size = struct.unpack_from("<I", data, 16)[0]
    page_size = struct.unpack_from("<I", data, 36)[0]
    if page_size < 512 or page_size > 65536 or page_size & (page_size - 1):
        page_size = 4096
    version = struct.unpack_from("<I", data, 40)[0]
    if version <= 2:
        cmdline = data[64:576].split(b"\0", 1)[0].decode("utf-8", "replace")
        extra = data[608:1632].split(b"\0", 1)[0].decode("utf-8", "replace")
        kernel_off = page_size
        ramdisk_off = _align_up(kernel_off + kernel_size, page_size)
    elif version in (3, 4):
        ramdisk_size = struct.unpack_from("<I", data, 12)[0]
        cmdline = data[44:44 + 1536].split(b"\0", 1)[0].decode("utf-8", "replace")
        extra = ""
        kernel_off = 4096
        ramdisk_off = _align_up(kernel_off + kernel_size, 4096)
        page_size = 4096
    else:
        raise ValueError("unsupported boot header version %d" % version)
    kernel = data[kernel_off:kernel_off + kernel_size]
    ramdisk = data[ramdisk_off:ramdisk_off + ramdisk_size]
    if len(kernel) != kernel_size or len(ramdisk) != ramdisk_size:
        raise ValueError("boot image is cut (kernel or ramdisk shorter than header)")
    return {"version": version, "page_size": page_size, "cmdline": cmdline,
            "extra": extra, "kernel": kernel, "ramdisk": ramdisk}


def decompress_ramdisk(blob):
    if blob[:2] == b"\x1f\x8b":
        return gzip.decompress(blob)
    if blob[:6] == b"\xfd7zXZ\x00":
        return lzma.decompress(blob)
    return blob


def parse_fstab(text):
    rows = {}
    for line in text.splitlines():
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        cols = s.split()
        if len(cols) >= 5 and cols[1].startswith("/"):
            rows[cols[1]] = {"src": cols[0], "type": cols[2],
                             "opts": cols[3], "flags": cols[4]}
    return rows


def check_boot_bytes(data):
    problems = []
    try:
        boot = parse_boot_image(data)
    except (ValueError, struct.error) as exc:
        return None, ["boot.img cannot be parsed: %s" % exc]
    kernel = boot["kernel"]
    erofs_found = b"erofs" in kernel.lower()
    if not erofs_found:
        try:
            if kernel[:2] == b"\x1f\x8b":
                erofs_found = b"erofs" in gzip.decompress(kernel).lower()
            elif kernel[:6] == b"\xfd7zXZ\x00":
                erofs_found = b"erofs" in lzma.decompress(kernel).lower()
        except (OSError, ValueError):
            pass
    if not erofs_found:
        problems.append("kernel has no 'erofs' string")
    fstab_name = None
    try:
        cpio = cpio_newc_files(decompress_ramdisk(boot["ramdisk"]))
    except (OSError, ValueError) as exc:
        cpio = {}
        problems.append("ramdisk cannot be read: %s" % exc)
    for name in cpio:
        if os.path.basename(name) in ("fstab.exynos990", "fstab.qcom") or \
                os.path.basename(name).startswith("fstab."):
            fstab_name = name
            if os.path.basename(name) == "fstab.exynos990":
                break
    if fstab_name is None:
        problems.append("no fstab in the boot ramdisk")
        rows = {}
    else:
        rows = parse_fstab(cpio[fstab_name].decode("utf-8", "replace"))
        if not rows:
            problems.append("fstab in ramdisk is empty")
        for mnt in ("/system", "/system_ext", "/product", "/vendor", "/odm"):
            if mnt not in rows:
                problems.append("%s row absent from ramdisk fstab" % mnt)

        def flags_of(mnt):
            return set(rows.get(mnt, {}).get("flags", "").split(","))
        for mnt in ("/system", "/vendor", "/odm"):
            r = rows.get(mnt)
            if r and (r["type"] != "erofs" or "logical" not in flags_of(mnt) or
                      "first_stage_mount" not in flags_of(mnt)):
                problems.append("%s row is %s %s (want erofs logical first_stage_mount)" %
                                (mnt, r["type"], r["flags"]))
        for mnt in ("/system_ext", "/product"):
            r = rows.get(mnt)
            if r and (r["type"] != "erofs" or "nofail" not in flags_of(mnt) or
                      "logical" not in flags_of(mnt) or
                      "first_stage_mount" not in flags_of(mnt)):
                problems.append("%s row is %s %s (want erofs nofail logical first_stage_mount)" %
                                (mnt, r["type"], r["flags"]))
        if rows.get("/vendor", {}).get("src") != "vendor":
            problems.append("vendor row source is %r, want vendor" %
                            rows.get("/vendor", {}).get("src"))
        for mnt, r in rows.items():
            if mnt == "/vendor_dlkm" or r["src"] == "vendor_dlkm":
                problems.append("vendor_dlkm row present in ramdisk fstab")
            for tok in re.split(r"[,\s]+", r["opts"] + " " + r["flags"]):
                if tok == "avb" or tok.startswith("avb=") or tok == "verify":
                    problems.append("AVB flag %r on %s row" % (tok, mnt))
    cmdline = (boot["cmdline"] + " " + boot["extra"]).strip()
    if re.search(r"(?i)(androidboot\.vbmeta|veritymode=enforcing|"
                 r"androidboot\.veritymode=enforcing|androidboot\.verifiedboot|"
                 r"androidboot\.avb)", cmdline):
        problems.append("kernel cmdline enables AVB/verity: %r" % cmdline[:160])
    detail = "header v%d page=%d fstab=%s kernel_erofs=%s cmdline=%r" % (
        boot["version"], boot["page_size"], fstab_name or "(none)",
        "yes" if erofs_found else "no", boot["cmdline"][:80])
    return detail, problems


# ------------------------------------------------------------ checks
def parse_flash_info(text):
    problems = []
    fi = {}
    parts = {}
    for line in text.splitlines():
        m = re.match(r"^(FORMAT|VERSION|SUPER_PARTITION|SUPER_IMAGE|"
                     r"GROUP_NAME|GROUP_MAX|PARTITION_COUNT)=(.*)$", line)
        if m:
            k, v = m.group(1), m.group(2)
            if k in fi:
                problems.append("FLASH-INFO.txt has duplicate %s" % k)
            fi[k] = v
            continue
        m = re.match(r"^PARTITION ([a-z_]+) ([0-9]+)$", line)
        if m:
            if m.group(1) in parts:
                problems.append("FLASH-INFO.txt lists PARTITION %s twice" % m.group(1))
            parts[m.group(1)] = m.group(2)
    return fi, parts, problems


def read_device(conf, device):
    if not os.path.isfile(conf):
        raise UsageError("no device file: %s" % conf)
    for line in open(conf, encoding="utf-8", errors="replace"):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        cols = s.split()
        if cols[0] != device:
            continue
        vals = {}
        for tok in cols[1:]:
            if "=" in tok:
                k, v = tok.split("=", 1)
                vals[k] = v
        need = ("super", "group", "boot", "dtbo")
        if any(k not in vals or not vals[k].isdigit() for k in need):
            raise UsageError("device %s is incomplete in %s" % (device, conf))
        out = {k: int(vals[k]) for k in need}
        out["min_free"] = int(vals.get("min_free", "0") or 0)
        return out
    raise UsageError("device %s is not in %s" % (device, conf))


def sh_syntax_ok(data):
    try:
        proc = subprocess.run(["sh", "-n"], input=data, capture_output=True, timeout=10)
    except (OSError, subprocess.SubprocessError) as e:
        return False, str(e)
    if proc.returncode != 0:
        msg = (proc.stderr or b"").decode("utf-8", "replace").strip().splitlines()
        return False, msg[-1] if msg else "sh -n failed"
    return True, ""


class Report:
    def __init__(self):
        self.failed = 0
        self.oks = 0

    def ok(self, msg):
        self.oks += 1
        print("  [ OK ]  %s" % msg)

    def fail(self, msg):
        self.failed += 1
        print("  [FAIL]  %s" % msg)

    def note(self, msg):
        print("  [note]  %s" % msg)


def main(argv=None):
    ap = argparse.ArgumentParser(
        description="Verify a release zip in streaming mode; exits 3 for PARTIAL.")
    ap.add_argument("source")
    ap.add_argument("--size", default=None)
    ap.add_argument("--sha256", default=None)
    ap.add_argument("--md5", default=None)
    ap.add_argument("--super-size", default=None)
    ap.add_argument("--super-sha256", default=None)
    ap.add_argument("--device", default="S20")
    ap.add_argument("--conf", default=os.path.join(HERE, "devices.conf"))
    ap.add_argument("--repo-dir", default=REPO)
    ap.add_argument("--no-repo-check", action="store_true")
    args = ap.parse_args(argv)

    def parse_num(name, val):
        if val is None:
            return None
        if not re.fullmatch(r"[0-9]+", str(val)):
            raise UsageError("--%s must be a decimal number" % name)
        return int(val)

    try:
        exp_size = parse_num("size", args.size)
        exp_super = parse_num("super-size", args.super_size)
        exp_sha = (args.sha256 or "").lower() or None
        exp_md5 = (args.md5 or "").lower() or None
        exp_super_sha = (args.super_sha256 or "").lower() or None
        if exp_sha and not re.fullmatch(r"[0-9a-f]{64}", exp_sha):
            raise UsageError("--sha256 must be 64 hex characters")
        if exp_super_sha and not re.fullmatch(r"[0-9a-f]{64}", exp_super_sha):
            raise UsageError("--super-sha256 must be 64 hex characters")
        if exp_md5 and not re.fullmatch(r"[0-9a-f]{32}", exp_md5):
            raise UsageError("--md5 must be 32 hex characters")
        if shutil_which("sh") is None:
            raise UsageError("sh is required")
        device_limits = read_device(args.conf, args.device)
    except UsageError as e:
        print("stream-verify: %s" % e, file=sys.stderr)
        return 2

    headers = {}
    meta_size = None
    meta_md5 = None
    display = args.source
    try:
        if re.search(r"gofile\.(?:io|com)/(?:d|f)/", args.source):
            info = gofile.resolve(args.source, root=args.repo_dir)
            display = gofile.display_link(info.get("link"))
            if info.get("via") != "api":
                print("  [note]  GoFile API unavailable (%s); local metadata %s" %
                      (info.get("api_error"), info.get("metadata_path")))
            meta_size = info.get("size")
            meta_md5 = info.get("md5")
            src = ByteSource(info["link"], headers=headers)
            if info.get("token"):
                src.headers["Cookie"] = "accountToken=" + info["token"]
        else:
            src = ByteSource(args.source, headers=headers)
        size = src.size()
    except (gofile.GoFileError, UsageError, StreamError) as e:
        print("stream-verify: %s" % e, file=sys.stderr)
        return 2

    print("VERIFY RELEASE (streaming mode)")
    print("source: %s" % display)
    print("device: %s (%s)" % (args.device, args.conf))
    print("local zip: none; fsck.erofs: not used; temporary files: none")
    print("")
    r = Report()

    print("1. Archive identity and zip entries")
    if exp_size is not None:
        if size == exp_size:
            r.ok("archive size %d bytes matches the announcement" % size)
        else:
            r.fail("archive size %d bytes, announced %d" % (size, exp_size))
    else:
        r.note("archive size measured from source: %d bytes" % size)
    if meta_size is not None:
        if int(meta_size) == size:
            r.ok("GoFile metadata size %d matches the archive" % size)
        else:
            r.fail("GoFile metadata size %s, archive is %d" % (meta_size, size))

    try:
        entries, cd_off = _parse_cd(src, size)
    except StreamError as e:
        r.fail("central directory: %s" % e)
        print("\nVERDICT: FAIL (%d failed)" % r.failed)
        return 1
    dirs = sum(1 for e in entries if e["is_dir"])
    r.ok("central directory: %d entries (%d files, %d directories)" %
         (len(entries), len(entries) - dirs, dirs))

    print("")
    print("2. Sequential stream: archive hashes and every entry (CRC-32, SHA-256)")
    try:
        scan = scan_archive(src, entries, cd_off, size)
    except (StreamError, zlib.error) as e:
        r.fail("stream scan: %s" % e)
        print("\nVERDICT: FAIL (%d failed)" % r.failed)
        return 1
    res = scan["entries"]
    if scan["size"] != size:
        r.fail("read %d bytes, source is %d" % (scan["size"], size))
    else:
        r.ok("read %d bytes sequentially in one pass" % size)
    got_sha, got_md5 = scan["sha256"], scan["md5"]
    if exp_sha:
        (r.ok if got_sha == exp_sha else r.fail)(
            "archive SHA-256 %s%s" % (got_sha, "" if got_sha == exp_sha else ", want " + exp_sha))
    else:
        r.note("archive SHA-256 %s" % got_sha)
    if exp_md5:
        (r.ok if got_md5 == exp_md5 else r.fail)(
            "archive MD5 %s%s" % (got_md5, "" if got_md5 == exp_md5 else ", want " + exp_md5))
    else:
        r.note("archive MD5 %s" % got_md5)
    if meta_md5:
        mm = meta_md5.lower()
        (r.ok if got_md5 == mm else r.fail)(
            "GoFile metadata MD5 %s%s" % (got_md5, "" if got_md5 == mm else ", want " + mm))
    shown = 0
    for name in sorted(res):
        if entries_map_is_dir(entries, name):
            continue
        er = res[name]
        r.ok("entry %s: %d bytes, method %d, crc32 %08x, sha256 %s" %
             (name, er["size"], er["method"], er["crc"], er["sha256"]))
        shown += 1
    if shown == 0:
        r.fail("archive has no file entries")

    # Entry presence expected for this release shape.
    print("")
    print("3. Required entries and images.sha256")
    required = ("super.img", "boot.img", "dtbo.img", "FLASH-INFO.txt",
                "images.sha256", "install-logical.sh", "check-super.sh",
                "META-INF/com/google/android/update-binary",
                "META-INF/com/google/android/updater-script")
    missing = [n for n in required if n not in res or entries_map_is_dir(entries, n)]
    if missing:
        r.fail("missing required entries: %s" % ", ".join(missing))
    else:
        r.ok("all required release entries are present")

    if "images.sha256" in res and isinstance(res["images.sha256"].get("sink"), BufferSink) \
            and not res["images.sha256"]["sink"].overflow:
        text = bytes(res["images.sha256"]["sink"].buf).decode("utf-8", "replace")
        listed = {}
        bad_lines = []
        for line in text.splitlines():
            s = line.strip()
            if not s or s.startswith("#"):
                continue
            cols = s.split()
            if len(cols) >= 3 and re.fullmatch(r"[0-9a-fA-F]{64}", cols[0]) and cols[1].isdigit():
                eh, esz, en = cols[0].lower(), int(cols[1]), cols[2]
            elif len(cols) >= 3 and re.fullmatch(r"[0-9a-fA-F]{64}", cols[0]) and cols[2].isdigit():
                eh, esz, en = cols[0].lower(), int(cols[2]), cols[1]
            elif len(cols) == 2 and re.fullmatch(r"[0-9a-fA-F]{64}", cols[0]):
                eh, esz, en = cols[0].lower(), None, cols[1].lstrip("*")
            else:
                bad_lines.append(s)
                continue
            en = en.lstrip("./")
            listed[en] = (eh, esz)
        if bad_lines:
            r.fail("images.sha256 has malformed line(s): %s" % bad_lines[0][:80])
        for en, (eh, esz) in sorted(listed.items()):
            er = res.get(en)
            if er is None:
                r.fail("images.sha256 lists %s, absent from the zip" % en)
            elif er["sha256"] != eh:
                r.fail("images.sha256 %s sha256 %s, zip has %s" % (en, eh, er["sha256"]))
            elif esz is not None and er["size"] != esz:
                r.fail("images.sha256 %s size %d, zip has %d" % (en, esz, er["size"]))
            else:
                r.ok("images.sha256 %s: sha256 and size match" % en)
        for need in ("super.img", "boot.img", "dtbo.img"):
            if need in res and need not in listed:
                r.fail("images.sha256 has no line for %s" % need)
        if not listed:
            r.fail("images.sha256 lists no file")
    else:
        r.fail("images.sha256 is absent or larger than %d bytes" % TEXT_CAP)

    # Super analysis.
    print("")
    print("4. super.img stream, liblp table and extents")
    super_meta = None
    super_res = res.get("super.img")
    if super_res and isinstance(super_res.get("sink"), SuperSink):
        ssink = super_res["sink"]
        ssz = super_res["size"]
        if exp_super is not None:
            if ssz == exp_super:
                r.ok("super.img size %d bytes matches the expectation" % ssz)
            else:
                r.fail("super.img size %d bytes, expected %d" % (ssz, exp_super))
        if exp_super_sha:
            if super_res["sha256"] == exp_super_sha:
                r.ok("super.img SHA-256 %s matches the expectation" % exp_super_sha)
            else:
                r.fail("super.img SHA-256 %s, expected %s" %
                       (super_res["sha256"], exp_super_sha))
        if ssz > device_limits["super"]:
            r.fail("super.img is %d bytes, the super partition holds %d" %
                   (ssz, device_limits["super"]))
        else:
            r.ok("super.img %d bytes fits the %d-byte super partition" %
                 (ssz, device_limits["super"]))
        try:
            super_meta = parse_liblp(bytes(ssink.prefix), ssz)
            r.ok("liblp table: metadata v%d, %d partitions, %d groups, device %s %d bytes" %
                 (super_meta["major"], len(super_meta["partitions"]),
                  len(super_meta["groups"]),
                  next((b["name"] for b in super_meta["block_devices"]), "?"),
                  next((b["size"] for b in super_meta["block_devices"]), 0)))
            bdev = next((b for b in super_meta["block_devices"] if b["name"] == "super"), None)
            if bdev is None:
                r.fail("liblp table has no super block device")
            elif bdev["size"] != ssz:
                r.fail("liblp super device is %d bytes, super.img is %d" %
                       (bdev["size"], ssz))
            else:
                r.ok("liblp super device %d bytes matches super.img" % bdev["size"])
            groups = {g["name"]: g for g in super_meta["groups"]}
            parts = {p["name"]: p for p in super_meta["partitions"]}
            if set(parts) != set(REQUIRED_PARTS) or len(super_meta["partitions"]) != 5:
                r.fail("liblp partitions are %s, want the five logical partitions" %
                       ",".join(sorted(parts)))
            else:
                r.ok("liblp partitions: %s" % ", ".join(
                    "%s %d" % (n, parts[n]["size"]) for n in REQUIRED_PARTS))
            for p in super_meta["partitions"]:
                gi = p["group_index"]
                gname = (super_meta["groups"][gi]["name"]
                         if 0 <= gi < len(super_meta["groups"]) else "?")
                if gname != "group_basic":
                    r.fail("partition %s is in group %r, want group_basic" % (p["name"], gname))
            total = sum(p["size"] for p in super_meta["partitions"])
            g = groups.get("group_basic")
            if g is None:
                r.fail("liblp table has no group_basic")
            else:
                if total > g["max_size"]:
                    r.fail("partitions sum %d > group_basic maximum %d" % (total, g["max_size"]))
                else:
                    r.ok("partitions sum %d <= group_basic maximum %d (%.2f MiB margin)" %
                         (total, g["max_size"], (g["max_size"] - total) / MIB))
                if g["max_size"] != device_limits["group"]:
                    r.fail("group_basic maximum %d, device group holds %d" %
                           (g["max_size"], device_limits["group"]))
                else:
                    r.ok("group_basic maximum %d matches the device" % g["max_size"])
            ext_problems, ext_end = check_extents(super_meta, ssz)
            if ext_problems:
                for msg in ext_problems:
                    r.fail("extent: %s" % msg)
            else:
                r.ok("all extents are linear, inside super.img and do not overlap; "
                     "extents end at %d (%.2f MiB tail margin)" %
                     (ext_end, (ssz - ext_end) / MIB))
            lnz = ssink.last_nonzero
            if lnz < 0:
                r.fail("super.img is entirely zero")
            else:
                tail_zero = ssz - (lnz + 1)
                r.ok("last non-zero byte at offset %d (%d zero bytes, %.2f MiB tail)" %
                     (lnz, tail_zero, tail_zero / MIB))
        except (ValueError, struct.error) as e:
            r.fail("liblp table: %s" % e)
    else:
        r.fail("super.img is absent or cannot be streamed")

    # Boot and dtbo.
    print("")
    print("5. boot.img and dtbo.img stream")
    boot_res = res.get("boot.img")
    if boot_res and isinstance(boot_res.get("sink"), BufferSink):
        bsink = boot_res["sink"]
        if bsink.overflow:
            r.fail("boot.img is larger than the %d MiB streaming buffer" % (BOOT_CAP // MIB))
        else:
            detail, problems = check_boot_bytes(bytes(bsink.buf))
            if problems:
                for msg in problems:
                    r.fail("boot.img: %s" % msg)
            else:
                r.ok("boot.img %d bytes, sha256 %s: %s" %
                     (boot_res["size"], boot_res["sha256"], detail))
        if boot_res["size"] > device_limits["boot"]:
            r.fail("boot.img is %d bytes, the boot partition holds %d" %
                   (boot_res["size"], device_limits["boot"]))
        else:
            r.ok("boot.img %d bytes fits the %d-byte boot partition" %
                 (boot_res["size"], device_limits["boot"]))
    else:
        r.fail("boot.img is absent")
    dtbo_res = res.get("dtbo.img")
    if dtbo_res:
        if dtbo_res["size"] > device_limits["dtbo"]:
            r.fail("dtbo.img is %d bytes, the dtbo partition holds %d" %
                   (dtbo_res["size"], device_limits["dtbo"]))
        else:
            r.ok("dtbo.img %d bytes, sha256 %s fits the %d-byte dtbo partition" %
                 (dtbo_res["size"], dtbo_res["sha256"], device_limits["dtbo"]))
    else:
        r.fail("dtbo.img is absent")

    # FLASH-INFO and scripts.
    print("")
    print("6. FLASH-INFO.txt, installer scripts and internal consistency")
    fi_res = res.get("FLASH-INFO.txt")
    fi = {}
    fi_parts = {}
    if fi_res and isinstance(fi_res.get("sink"), BufferSink) and not fi_res["sink"].overflow:
        fi_text = bytes(fi_res["sink"].buf).decode("utf-8", "replace")
        fi, fi_parts, fi_problems = parse_flash_info(fi_text)
        for msg in fi_problems:
            r.fail(msg)
        if fi.get("FORMAT") != "1":
            r.fail("FLASH-INFO.txt FORMAT is %r, want '1'" % fi.get("FORMAT"))
        else:
            r.ok("FLASH-INFO.txt FORMAT=1")
        ver = fi.get("VERSION", "")
        if not re.fullmatch(r"[A-Za-z0-9._/-]+", ver):
            r.fail("FLASH-INFO.txt VERSION is invalid: %r" % ver)
        else:
            r.ok("FLASH-INFO.txt VERSION=%s" % ver)
        if fi.get("SUPER_PARTITION") != str(device_limits["super"]):
            r.fail("FLASH-INFO.txt SUPER_PARTITION is %r, device super is %d" %
                   (fi.get("SUPER_PARTITION"), device_limits["super"]))
        else:
            r.ok("FLASH-INFO.txt SUPER_PARTITION=%s matches the device" %
                 fi.get("SUPER_PARTITION"))
        if super_res:
            if fi.get("SUPER_IMAGE") != str(super_res["size"]):
                r.fail("FLASH-INFO.txt SUPER_IMAGE is %r, super.img is %d bytes" %
                       (fi.get("SUPER_IMAGE"), super_res["size"]))
            else:
                r.ok("FLASH-INFO.txt SUPER_IMAGE=%s matches super.img" %
                     fi.get("SUPER_IMAGE"))
        if fi.get("GROUP_NAME") != "group_basic":
            r.fail("FLASH-INFO.txt GROUP_NAME is %r, want group_basic" %
                   fi.get("GROUP_NAME"))
        if fi.get("PARTITION_COUNT") != "5":
            r.fail("FLASH-INFO.txt PARTITION_COUNT is %r, want 5" %
                   fi.get("PARTITION_COUNT"))
        if set(fi_parts) != set(REQUIRED_PARTS):
            r.fail("FLASH-INFO.txt partitions are %s" % ",".join(sorted(fi_parts)))
        if super_meta:
            parts = {p["name"]: p["size"] for p in super_meta["partitions"]}
            g = next((x for x in super_meta["groups"] if x["name"] == "group_basic"), None)
            if g and fi.get("GROUP_MAX") != str(g["max_size"]):
                r.fail("FLASH-INFO.txt GROUP_MAX is %r, liblp group is %d" %
                       (fi.get("GROUP_MAX"), g["max_size"]))
            elif g:
                r.ok("FLASH-INFO.txt GROUP_MAX=%d matches liblp" % g["max_size"])
            for name in REQUIRED_PARTS:
                want = fi_parts.get(name)
                got = parts.get(name)
                if want is None or got is None or str(got) != want:
                    r.fail("FLASH-INFO.txt PARTITION %s is %r, liblp has %r" %
                           (name, want, got))
                else:
                    r.ok("FLASH-INFO.txt PARTITION %s=%s matches liblp" % (name, want))
            sfi = sum(int(v) for v in fi_parts.values() if v.isdigit())
            if fi.get("GROUP_MAX", "").isdigit() and sfi > int(fi["GROUP_MAX"]):
                r.fail("FLASH-INFO.txt partitions sum %d > GROUP_MAX %s" %
                       (sfi, fi["GROUP_MAX"]))
    else:
        r.fail("FLASH-INFO.txt is absent or larger than %d bytes" % TEXT_CAP)

    def text_of(name):
        er = res.get(name)
        if not er or not isinstance(er.get("sink"), BufferSink):
            return None
        if er["sink"].overflow:
            return None
        return bytes(er["sink"].buf)

    ub = text_of("META-INF/com/google/android/update-binary")
    il = text_of("install-logical.sh")
    cs = text_of("check-super.sh")
    us = text_of("META-INF/com/google/android/updater-script")
    if ub is not None:
        line1 = ub.split(b"\n", 1)[0]
        if line1 == b"#!/sbin/sh":
            r.ok("update-binary starts with #!/sbin/sh")
        else:
            r.fail("update-binary starts with %r, not #!/sbin/sh" % line1[:40])
        if b"install-logical.sh" in ub:
            r.ok("update-binary calls install-logical.sh")
        else:
            r.fail("update-binary does not call install-logical.sh")
        if len(ub) < 10000:
            r.ok("update-binary is %d bytes, under 10 000" % len(ub))
        else:
            r.fail("update-binary is %d bytes, not our shell installer" % len(ub))
        ok, why = sh_syntax_ok(ub)
        (r.ok if ok else r.fail)("sh -n update-binary%s" % ("" if ok else ": " + why))
    else:
        r.fail("update-binary is absent or too large")
    if il is not None:
        ok, why = sh_syntax_ok(il)
        (r.ok if ok else r.fail)("sh -n install-logical.sh%s" % ("" if ok else ": " + why))
        for token in (b"FLASH-INFO.txt", b"images.sha256", b"super.img"):
            if token not in il:
                r.fail("install-logical.sh does not reference %s" % token.decode())
    else:
        r.fail("install-logical.sh is absent or too large")
    expected_super = None
    if cs is not None:
        found = re.findall(rb"(?m)^EXPECTED=(\d+)$", cs)
        if len(found) != 1:
            r.fail("check-super.sh has %d EXPECTED lines, want 1" % len(found))
        else:
            expected_super = found[0].decode("ascii")
            if expected_super != str(super_res["size"] if super_res else -1):
                r.fail("check-super.sh EXPECTED=%s, super.img is %s bytes" %
                       (expected_super, super_res["size"] if super_res else "?"))
            elif fi.get("SUPER_IMAGE") is not None and expected_super != fi.get("SUPER_IMAGE"):
                r.fail("check-super.sh EXPECTED=%s, FLASH-INFO SUPER_IMAGE=%s" %
                       (expected_super, fi.get("SUPER_IMAGE")))
            else:
                r.ok("check-super.sh EXPECTED=%s matches super.img and FLASH-INFO" %
                     expected_super)
        ok, why = sh_syntax_ok(cs)
        (r.ok if ok else r.fail)("sh -n check-super.sh%s" % ("" if ok else ": " + why))
    else:
        r.fail("check-super.sh is absent or too large")
    if us is not None:
        if re.search(rb"package_extract_file\s*\([^)]*super\.img", us):
            r.fail("updater-script has package_extract_file for super.img")
        else:
            r.ok("updater-script has no package_extract_file for super.img")
    else:
        r.fail("updater-script is absent or too large")

    repo_dir = args.repo_dir
    if not args.no_repo_check:
        for entry, rel, allow_expected in INSTALLER_SCRIPTS:
            data = text_of(entry)
            path = os.path.join(repo_dir, rel)
            if data is None:
                r.fail("%s is absent or too large for the repository comparison" % entry)
                continue
            if not os.path.isfile(path):
                r.fail("%s is absent from the repository (%s)" % (rel, path))
                continue
            expected = open(path, "rb").read()
            if allow_expected:
                if b"EXPECTED=EXPECTED_BYTES" not in expected:
                    r.fail("%s has no EXPECTED_BYTES placeholder" % rel)
                    continue
                if expected_super is None:
                    r.fail("%s cannot be compared: EXPECTED missing in the zip" % entry)
                    continue
                expected = expected.replace(b"EXPECTED_BYTES", expected_super.encode("ascii"))
            if data == expected:
                r.ok("%s matches %s%s" % (
                    entry, rel,
                    " with EXPECTED=%s" % expected_super if allow_expected else ""))
            else:
                r.fail("%s differs from %s (zip sha256 %s, repo sha256 %s)" %
                       (entry, rel, hashlib.sha256(data).hexdigest(),
                        hashlib.sha256(expected).hexdigest()))
        us_data = text_of("META-INF/com/google/android/updater-script")
        repo_us = os.path.join(repo_dir, "assets/updater-script")
        if us_data is not None and os.path.isfile(repo_us):
            want = open(repo_us, "rb").read()
            if us_data == want:
                r.ok("META-INF/com/google/android/updater-script matches assets/updater-script")
            else:
                r.fail("updater-script differs from assets/updater-script")

    print("")
    print("CHECKS SKIPPED - cannot run without fsck.erofs and local extraction:")
    for item in SKIPPED:
        print("  [SKIP]  %s" % item)
    print("  [SKIP]  phone boot / flash / bootloader: never checked by this tool")
    print("")
    if r.failed:
        print("VERDICT: FAIL - %d streaming check(s) failed (%d passed)" %
              (r.failed, r.oks))
        return 1
    print("VERDICT: PARTIAL - %d streaming check(s) passed; EROFS/fsck-dependent "
          "checks were not run" % r.oks)
    return 3


def entries_map_is_dir(entries, name):
    for e in entries:
        if e["name"] == name:
            return e["is_dir"]
    return False


def shutil_which(name):
    for d in os.environ.get("PATH", "").split(os.pathsep):
        p = os.path.join(d, name)
        if os.path.isfile(p) and os.access(p, os.X_OK):
            return p
    return None


if __name__ == "__main__":
    sys.exit(main())
