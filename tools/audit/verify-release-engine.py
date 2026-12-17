#!/usr/bin/env python3
"""verify-release.py - engine behind tools/audit/verify-release.sh.

It streams a super.img out of a local or remote zip/tar/raw source, verifies
its size and SHA-256, carves the system and vendor partition images from the
liblp table, extracts only the required files with fsck.erofs, checks them,
and runs tools/audit/hidl-closure.sh on the real files.  It never downloads
the whole archive to disk and it removes its own work directory.
"""

import argparse
import hashlib
import http.client
import importlib.util
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.request
from urllib.parse import quote
import xml.etree.ElementTree as ET
import zipfile

MIN_FREE_DEFAULT = 12 * 1024 * 1024 * 1024
PREFIX_LEN = 1024 * 1024
CHUNK = 1024 * 1024
RUNTIME_NAMES = ("libc.so", "libdl.so", "libm.so")

# Exact 60 vendor domains marked permissive at first boot, from
# docs/BOOT-PATH.md section 1.4 and docs/REBASE-BUILD.md section 4.6.
PERMISSIVE_DOMAINS = (
    "hal_audio_default", "hal_authfw_default", "hal_blockchain_default",
    "hal_bluetooth_default", "hal_camera_default", "hal_cas_default",
    "hal_configstore_default", "hal_ddar_default", "hal_drk_default",
    "hal_drm_default", "hal_dumpstate_default", "hal_engmode_default",
    "hal_face_default", "hal_fingerprint_default", "hal_gatekeeper_default",
    "hal_geotrans_default", "hal_gnss_default",
    "hal_graphics_allocator_default", "hal_graphics_composer_default",
    "hal_hdcp_default", "hal_hdm_default", "hal_health_default",
    "hal_hqm_default", "hal_hyper_default", "hal_iccc_default",
    "hal_keymaster_default", "hal_light_default", "hal_memtrack_default",
    "hal_mpp_default", "hal_neuralnetworks_eden_drv_default",
    "hal_nfc_default", "hal_ofi_default", "hal_payment_default",
    "hal_power_default", "hal_proca_default", "hal_sec_inputdev_default",
    "hal_secure_element_default", "hal_securesnap_default", "hal_sem_default",
    "hal_sensors_default", "hal_skpm_default", "hal_snapsec_default",
    "hal_thermal_default", "hal_ucmtlc_default", "hal_usb_default",
    "hal_vendor_configstore_default", "hal_vendor_eden_runtime_default",
    "hal_vendor_epic_service_default", "hal_vendor_hwcservice_default",
    "hal_vibrator_default", "hal_wifi_default", "hal_wifi_hostapd_default",
    "hal_wifi_supplicant_default", "hal_wsm_default", "hal_wvkprov_default",
    "hermesd", "mediacodec", "rild", "snap_hidl", "wvkprov",
)

VINTF_REQUIRED = (
    ("manifest.xml", "manifest"),
    ("compatibility_matrix.xml", "compatibility-matrix"),
    ("manifest/deviceManifest.xml", "manifest"),
)

GEOM_MAGIC = 0x616C4467
HDR_MAGIC = 0x414C5030
SECTOR = 512


class Fail(Exception):
    pass


class Verdict:
    def __init__(self):
        self.failures = []
        self.items = []

    def ok(self, label, detail=""):
        self.items.append(("OK", label))
        print("  [ OK ]  %s%s" % (label, (" - " + detail) if detail else ""))

    def fail(self, label, detail=""):
        self.items.append(("FAIL", label))
        self.failures.append(label)
        print("  [FAIL]  %s%s" % (label, (" - " + detail) if detail else ""))

    def note(self, label, detail=""):
        self.items.append(("INFO", label))
        print("  [INFO]  %s%s" % (label, (" - " + detail) if detail else ""))

    def section(self, title):
        print("")
        print(title)


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(CHUNK), b""):
            h.update(chunk)
    return h.hexdigest()


def file_size(path):
    return os.path.getsize(path)


def elf_class(path):
    try:
        with open(path, "rb") as f:
            h = f.read(5)
    except OSError:
        return None
    if h[:4] != b"\x7fELF" or len(h) < 5:
        return None
    return 64 if h[4] == 2 else 32


def is_elf_file(path):
    return os.path.isfile(path) and elf_class(path) in (32, 64)


def readelf_dynamic(path):
    r = subprocess.run(["readelf", "-W", "-d", path], capture_output=True,
                       text=True, errors="replace")
    needed = re.findall(r"\(NEEDED\)\s+Shared library: \[(.*?)\]", r.stdout)
    return needed


def readelf_exports(path):
    r = subprocess.run(["readelf", "-W", "--dyn-syms", path],
                       capture_output=True, text=True, errors="replace")
    defined = set()
    undef = set()
    sym_re = re.compile(
        r"^\s*\d+:\s+[0-9a-fA-F]+\s+\d+\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)")
    for line in r.stdout.splitlines():
        m = sym_re.match(line)
        if not m:
            continue
        typ, bind, vis, ndx, token = m.groups()
        if bind == "LOCAL":
            continue
        name = token.split("@", 1)[0]
        if not name:
            continue
        if ndx == "UND":
            undef.add(name)
        else:
            defined.add(name)
    return defined, undef


# --------------------------------------------------------------- HTTP source

class HttpRangeFile:
    """Seekable read-only file over HTTP Range requests, without disk copies."""

    def __init__(self, url, headers=None, block=64 * 1024 * 1024):
        self.url = url
        self.headers = dict(headers or {})
        self.block = block
        self.pos = 0
        self.buf_start = 0
        self.buf = b""
        self.size = None
        self._probe()
        if self.size is None:
            raise Fail("HTTP source does not expose a length")

    def _request(self, start, end):
        h = dict(self.headers)
        h["Range"] = "bytes=%d-%d" % (start, end)
        h.setdefault("User-Agent", "verify-release/1")
        req = urllib.request.Request(self.url, headers=h)
        return urllib.request.urlopen(req, timeout=30)

    def _fetch(self, start, end):
        """Fetch one range, retrying a stalled or cut transfer."""
        want = end - start + 1
        last = None
        for attempt in range(5):
            try:
                with self._request(start, end) as resp:
                    if resp.status not in (200, 206):
                        raise Fail("HTTP range request returned %d" % resp.status)
                    data = resp.read()
                if len(data) >= want:
                    return data[:want]
                last = "short range: %d of %d bytes" % (len(data), want)
            except Fail:
                raise
            except (urllib.error.URLError, TimeoutError, OSError, http.client.HTTPException) as e:
                last = str(e)
            if attempt < 4:
                time.sleep(1 + attempt)
        raise Fail("HTTP range request failed after 5 attempts: %s" % last)

    def _probe(self):
        h = dict(self.headers)
        h["Range"] = "bytes=0-0"
        h.setdefault("User-Agent", "verify-release/1")
        req = urllib.request.Request(self.url, headers=h)
        try:
            with urllib.request.urlopen(req, timeout=120) as resp:
                status = resp.status
                cr = resp.headers.get("Content-Range", "")
                if status == 206 and "/" in cr:
                    total = cr.rsplit("/", 1)[1].strip()
                    if total.isdigit():
                        self.size = int(total)
                        data = resp.read(1)
                        self.buf = data
                        self.buf_start = 0
                        return
        except urllib.error.URLError as e:
            raise Fail("HTTP request failed: %s" % e)
        raise Fail("server does not support HTTP Range requests")

    def seek(self, off, whence=0):
        if whence == 0:
            self.pos = off
        elif whence == 1:
            self.pos += off
        elif whence == 2:
            self.pos = self.size + off
        else:
            raise ValueError("bad whence")
        if self.pos < 0:
            self.pos = 0
        return self.pos

    def tell(self):
        return self.pos

    def seekable(self):
        return True

    def readable(self):
        return True

    def read(self, n=-1):
        if n is None or n < 0:
            n = self.size - self.pos
        if n <= 0 or self.pos >= self.size:
            return b""
        n = min(n, self.size - self.pos)
        out = bytearray()
        while n > 0:
            if self.pos >= self.buf_start and self.pos < self.buf_start + len(self.buf):
                take = min(n, self.buf_start + len(self.buf) - self.pos)
                off = self.pos - self.buf_start
                out += self.buf[off:off + take]
                self.pos += take
                n -= take
                continue
            start = self.pos
            want = max(self.block, min(n, self.block))
            end = min(self.size - 1, start + want - 1)
            data = self._fetch(start, end)
            if not data:
                break
            self.buf = data
            self.buf_start = start
        return bytes(out)

    def close(self):
        pass

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.close()


def _http_open(url, headers=None, method="GET", data=None):
    h = dict(headers or {})
    h.setdefault("User-Agent", "verify-release/1")
    req = urllib.request.Request(url, headers=h, method=method, data=data)
    return urllib.request.urlopen(req, timeout=180)


def _gofile_metadata_paths(cid, root):
    """Yield local GoFile publish metadata files that may describe cid."""
    seen = set()
    env = os.environ.get("GOFILE_METADATA")
    cands = []
    if env:
        cands.append(env)
    bases = []
    if root:
        bases.extend([os.path.join(root, "work", "out", "publish"),
                      os.path.join(root, "releases")])
    bases.append(os.getcwd())
    for d in bases:
        if not os.path.isdir(d):
            continue
        for fn in sorted(os.listdir(d)):
            if fn.startswith("gofile") and fn.endswith(".json"):
                cands.append(os.path.join(d, fn))
    for p in cands:
        rp = os.path.abspath(p)
        if rp in seen or not os.path.isfile(rp):
            continue
        seen.add(rp)
        yield rp


def _gofile_direct_from_metadata(cid, root):
    """Build the CDN direct URL from the upload descriptor, without the API."""
    errors = []
    cdn_base = os.environ.get("GOFILE_CDN_BASE", "").rstrip("/")
    for path in _gofile_metadata_paths(cid, root):
        try:
            with open(path, "r", encoding="utf-8") as f:
                obj = json.load(f)
        except (OSError, ValueError) as e:
            errors.append("%s: %s" % (path, e))
            continue
        records = []
        if isinstance(obj, dict):
            if isinstance(obj.get("data"), dict):
                d = obj["data"]
                records.append(d)
                for key in ("children", "files"):
                    v = d.get(key)
                    if isinstance(v, dict):
                        records.extend(x for x in v.values() if isinstance(x, dict))
                    elif isinstance(v, list):
                        records.extend(x for x in v if isinstance(x, dict))
            else:
                records.append(obj)
        elif isinstance(obj, list):
            records.extend(x for x in obj if isinstance(x, dict))
        for d in records:
            code = d.get("parentFolderCode") or d.get("code") or d.get("folderCode")
            page = d.get("downloadPage") or ""
            if code != cid and ("/d/" + cid) not in page:
                continue
            link = d.get("direct_url") or d.get("directLink")
            if not link and d.get("link") and "gofile.io/download" in d.get("link"):
                link = d["link"]
            if not link:
                fid = d.get("id")
                name = d.get("name") or "file"
                servers = d.get("servers") or []
                server = (servers[0] if isinstance(servers, list) and servers
                          else d.get("server"))
                if not fid or not server:
                    continue
                if cdn_base:
                    base = cdn_base
                elif server.startswith("http"):
                    base = server.rstrip("/")
                else:
                    base = "https://%s.gofile.io" % server
                link = base + "/download/web/%s/%s" % (fid, quote(name))
                token = d.get("guestToken") or d.get("accountToken") or ""
                if token:
                    link += ("&" if "?" in link else "?") + "accountToken=" + token
            return link, path
        errors.append("%s: no record for %s" % (path, cid))
    return None, "; ".join(errors) if errors else "no local GoFile metadata"


def resolve_gofile(url, root=None):
    m = re.search(r"gofile\.(?:io|com)/(?:d|f)/([A-Za-z0-9_-]+)", url)
    if not m:
        raise Fail("cannot read a GoFile content id from %s" % url)
    cid = m.group(1)
    api_base = os.environ.get("GOFILE_API_BASE", "https://api.gofile.io").rstrip("/")
    timeout = float(os.environ.get("GOFILE_API_TIMEOUT", "20"))
    headers = {}
    token = None
    api_err = None
    for _ in range(2):
        api = "%s/contents/%s?wt=4fd6sg89d7s6" % (api_base, cid)
        h = dict(headers)
        if token:
            h["Authorization"] = "Bearer " + token
        req = urllib.request.Request(api, headers=h)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                obj = json.loads(resp.read().decode("utf-8", "replace"))
        except (urllib.error.URLError, TimeoutError, OSError, ValueError) as e:
            api_err = str(e)
            break
        if obj.get("status") == "ok":
            data = obj.get("data") or {}
            children = data.get("children") or {}
            files = []
            if data.get("type") == "file" and data.get("link"):
                files.append(data)
            for child in children.values():
                if child.get("type") == "file" and child.get("link"):
                    files.append(child)
            if len(files) == 1:
                link = files[0]["link"]
                if "?" not in link:
                    link += "?accountToken=" + (token or "")
                elif token:
                    link += "&accountToken=" + token
                return link, None
            if len(files) > 1:
                api_err = "GoFile folder has %d files; use its direct link" % len(files)
            else:
                api_err = "GoFile returned no file in the folder"
            break
        api_err = "GoFile API status %r" % obj.get("status")
        if token is None:
            try:
                acc = api_base + "/accounts"
                req = urllib.request.Request(
                    acc, data=b"{}",
                    headers={"User-Agent": "verify-release/1",
                             "Content-Type": "application/json"},
                    method="POST")
                with urllib.request.urlopen(req, timeout=timeout) as resp:
                    aobj = json.loads(resp.read().decode("utf-8", "replace"))
                token = (aobj.get("data") or {}).get("token")
                headers["Cookie"] = "accountToken=" + token if token else ""
            except (urllib.error.URLError, TimeoutError, OSError, ValueError) as e:
                api_err = "GoFile API refused (%s)" % e
                break
            continue
        break
    # API unreachable or refused: automatically use the CDN descriptor from
    # the publish metadata, with no manual relay or intervention.
    direct, src = _gofile_direct_from_metadata(cid, root)
    if direct:
        rel = src
        if root:
            try:
                rel = os.path.relpath(src, root)
            except ValueError:
                rel = src
        print("  GoFile API unavailable (%s); CDN fallback from %s" % (api_err, rel))
        return direct, None
    return None, "GoFile API unavailable (%s); CDN fallback unavailable (%s)" % (api_err, src)

class Source:
    """A stream of the super.img member and a description of the source."""

    def __init__(self, kind, opener, close_cb=None, detail=""):
        self.kind = kind
        self.opener = opener
        self.close_cb = close_cb
        self.detail = detail

    def open_super(self):
        return self.opener()

    def close(self):
        if self.close_cb:
            self.close_cb()


def _find_super_in_zip(zf):
    names = [n for n in zf.namelist()
             if not n.endswith("/") and n.rsplit("/", 1)[-1] == "super.img"]
    if not names:
        raise Fail("no super.img member in the zip")
    root = [n for n in names if "/" not in n]
    if len(root) > 1 or (not root and len(names) > 1):
        raise Fail("several super.img members in the zip: %s" % ", ".join(names))
    return root[0] if root else names[0]


def _find_super_in_tar(tf):
    for m in tf:
        if m.isfile() and m.name.rsplit("/", 1)[-1] == "super.img":
            return m
    raise Fail("no super.img member in the tar")


def open_source(source, work, root=None):
    """Return a Source whose open_super() gives a readable binary stream."""
    headers = {}
    if re.match(r"https?://", source):
        url = source
        if re.search(r"gofile\.(?:io|com)/(?:d|f)/", url):
            direct, err = resolve_gofile(url, root=root)
            if not direct:
                raise Fail("GoFile resolution failed: %s" % err)
            print("  GoFile resolved: %s" % direct.split("?", 1)[0])
            url = direct
            if "accountToken" in direct:
                token = direct.split("accountToken=", 1)[1].split("&", 1)[0]
                headers["Cookie"] = "accountToken=" + token
        try:
            head = HttpRangeFile(url, headers=headers)
        except Fail:
            # A non-seekable raw image can still be streamed without Range.
            with _http_open(url, headers=headers) as resp:
                first = resp.read(4)
            if first[:2] == b"PK":
                raise
            def opener():
                return _http_open(url, headers=headers)
            return Source("raw", opener, detail=url)
        # Detect the container from the first bytes.
        first = head.read(4)
        head.seek(0)
        if first[:2] == b"PK":
            zf = zipfile.ZipFile(head, "r")
            member = _find_super_in_zip(zf)
            def opener():
                return zf.open(member, "r")
            return Source("zip", opener, close_cb=zf.close,
                          detail="%s member %s" % (url, member))
        return Source("raw", lambda: head, detail=url)

    if not os.path.exists(source):
        raise Fail("no such file: %s" % source)
    if zipfile.is_zipfile(source):
        zf = zipfile.ZipFile(source, "r")
        member = _find_super_in_zip(zf)
        def opener():
            return zf.open(member, "r")
        return Source("zip", opener, close_cb=zf.close,
                      detail="%s member %s" % (source, member))
    try:
        with open(source, "rb") as f:
            head = f.read(512)
    except OSError as e:
        raise Fail("cannot read %s: %s" % (source, e))
    is_tar = ((len(head) >= 262 and head[257:262] == b"ustar") or
              head[:2] == b"\x1f\x8b" or head[:3] == b"BZh" or
              head[:6] == b"\xfd7zXZ\x00")
    if is_tar:
        try:
            tf = tarfile.open(source, "r:*")
            member = _find_super_in_tar(tf)
        except (tarfile.TarError, OSError) as e:
            raise Fail("cannot read tar %s: %s" % (source, e))
        def opener():
            return tf.extractfile(member)
        return Source("tar", opener, close_cb=tf.close,
                      detail="%s member %s" % (source, member.name))
    return Source("raw", lambda: open(source, "rb"), detail=source)


# --------------------------------------------------------------- liblp parser

def _sha(data):
    return hashlib.sha256(data).digest()


def parse_liblp(prefix):
    if len(prefix) < 12288 + 128:
        raise Fail("super.img is shorter than the liblp metadata header")
    if prefix[:4] == b"\x3a\xff\x26\xed":
        raise Fail("super.img is sparse, not raw")
    if prefix[4096:4100] != struct.pack("<I", GEOM_MAGIC):
        raise Fail("no liblp geometry magic at offset 4096")
    g = prefix[4096:4096 + 52]
    if struct.unpack_from("<I", g, 4)[0] != 52:
        raise Fail("liblp geometry struct size is not 52")
    body = bytearray(g)
    body[8:40] = b"\0" * 32
    if g[8:40] != _sha(bytes(body)):
        raise Fail("liblp geometry checksum mismatch")
    max_size, slots, block = struct.unpack_from("<III", g, 40)
    if prefix[8192:8192 + 52] != g:
        raise Fail("second liblp geometry copy differs")
    if max_size == 0 or slots == 0:
        raise Fail("liblp geometry has zero max_size or slots")
    need = 12288 + max_size * max(1, slots)
    if len(prefix) < 12288 + 128:
        raise Fail("metadata header is cut")
    h = prefix[12288:12288 + 128]
    magic, major, minor, header_size = struct.unpack_from("<IHHI", h, 0)
    if magic != HDR_MAGIC:
        raise Fail("no liblp metadata header magic at offset 12288")
    if major != 10:
        raise Fail("liblp metadata major version is %d, want 10" % major)
    if header_size < 128:
        raise Fail("liblp header_size is %d" % header_size)
    if len(prefix) < 12288 + header_size:
        raise Fail("metadata header extends past the prefix")
    head = bytearray(prefix[12288:12288 + header_size])
    head[12:44] = b"\0" * 32
    if bytes(prefix[12288 + 12:12288 + 44]) != _sha(bytes(head)):
        raise Fail("liblp metadata header checksum mismatch")
    tables_size = struct.unpack_from("<I", prefix, 12288 + 44)[0]
    if len(prefix) < 12288 + header_size + tables_size:
        raise Fail("liblp tables extend past the read prefix")
    tables = prefix[12288 + header_size:12288 + header_size + tables_size]
    if tables and prefix[12288 + 48:12288 + 80] != _sha(tables):
        raise Fail("liblp tables checksum mismatch")
    desc = []
    for i in range(4):
        desc.append(struct.unpack_from("<III", prefix, 12288 + 80 + 12 * i))
    part_d, ext_d, grp_d, bdev_d = desc
    def check(name, d):
        off, num, size = d
        if num and (off + num * size > len(tables)):
            raise Fail("liblp %s table runs past the tables block" % name)
    for nm, d in (("partition", part_d), ("extent", ext_d),
                  ("group", grp_d), ("block device", bdev_d)):
        check(nm, d)
    off, num, size = ext_d
    extents = []
    for i in range(num):
        e = tables[off + i * size:off + (i + 1) * size]
        if len(e) < 24:
            raise Fail("short liblp extent entry")
        sectors, ttype, tdata, tsource = struct.unpack_from("<QIQI", e, 0)
        extents.append((sectors, ttype, tdata, tsource))
    off, num, size = part_d
    parts = {}
    for i in range(num):
        e = tables[off + i * size:off + (i + 1) * size]
        if len(e) < 52:
            raise Fail("short liblp partition entry")
        pname, attrs, first, n, group = struct.unpack_from("<36sIIII", e, 0)
        name = pname.split(b"\0", 1)[0].decode("ascii", "replace")
        mine = extents[first:first + n]
        if len(mine) != n:
            raise Fail("partition %s extents are cut" % name)
        size_bytes = sum(x[0] for x in mine) * SECTOR
        parts[name] = {"size": size_bytes, "extents": mine}
    return {"max_size": max_size, "slots": slots, "block": block,
            "partitions": parts}


class Carver:
    """Write only bytes of the system and vendor partitions from the stream."""

    def __init__(self, work, partitions, expected_size):
        self.files = {}
        self.ranges = {}
        for name in ("system", "vendor"):
            if name not in partitions:
                raise Fail("partition %s is absent from the liblp table" % name)
            info = partitions[name]
            if info["size"] <= 0:
                raise Fail("partition %s has zero size in the liblp table" % name)
            path = os.path.join(work, name + ".img")
            f = open(path, "wb")
            f.truncate(info["size"])
            self.files[name] = f
            rs = []
            pos = 0
            for sectors, ttype, tdata, tsource in info["extents"]:
                nbytes = sectors * SECTOR
                if nbytes == 0:
                    continue
                if ttype == 0:
                    sup_off = tdata * SECTOR
                    if sup_off + nbytes > expected_size:
                        raise Fail("partition %s extent passes the expected super size" % name)
                    rs.append((sup_off, sup_off + nbytes, pos))
                elif ttype == 1:
                    pass
                else:
                    raise Fail("partition %s has unsupported extent type %d" % (name, ttype))
                pos += nbytes
            rs.sort()
            self.ranges[name] = rs
        self.active = {n: 0 for n in self.ranges}

    def feed(self, data, base_off):
        if not data:
            return
        end = base_off + len(data)
        for name, rs in self.ranges.items():
            idx = self.active[name]
            while idx < len(rs) and rs[idx][1] <= base_off:
                idx += 1
            self.active[name] = idx
            j = idx
            while j < len(rs) and rs[j][0] < end:
                s0, s1, p0 = rs[j]
                a = max(s0, base_off)
                b = min(s1, end)
                if b > a:
                    chunk = data[a - base_off:b - base_off]
                    off = p0 + (a - s0)
                    if chunk.count(0) != len(chunk):
                        f = self.files[name]
                        f.seek(off)
                        f.write(chunk)
                j += 1

    def close(self):
        for f in self.files.values():
            f.close()


def stream_super(src, work, expected_size, opt, v):
    """Stream super.img, verify size/hash, carve system.img and vendor.img."""
    print("  source: %s" % src.detail)
    fh = src.open_super()
    hasher = hashlib.sha256()
    total = 0
    prefix = bytearray()
    parsed = None
    carver = None
    last_report = 0
    try:
        while True:
            chunk = fh.read(CHUNK)
            if not chunk:
                break
            base = total
            hasher.update(chunk)
            total += len(chunk)
            if total > expected_size:
                raise Fail("super.img is larger than the expected %d bytes" % expected_size)
            if parsed is None:
                take = min(len(chunk), max(0, PREFIX_LEN - len(prefix)))
                prefix.extend(chunk[:take])
                rest = chunk[take:]
                rest_off = base + take
                if len(prefix) >= PREFIX_LEN:
                    parsed = parse_liblp(bytes(prefix))
                    parts = parsed["partitions"]
                    need_bytes = parts.get("system", {}).get("size", 0) + \
                        parts.get("vendor", {}).get("size", 0)
                    free = shutil.disk_usage(work).free
                    if free - need_bytes < opt.min_free:
                        raise Fail("not enough free space: need %d bytes for system+vendor "
                                   "and keep %d bytes free, available %d"
                                   % (need_bytes, opt.min_free, free))
                    carver = Carver(work, parts, expected_size)
                    carver.feed(bytes(prefix), 0)
                    prefix = bytearray()
                    if rest:
                        carver.feed(rest, rest_off)
            else:
                carver.feed(chunk, base)
            if total - last_report >= 256 * 1024 * 1024:
                last_report = total
                print("  stream: %d / %d bytes" % (total, expected_size))
        if parsed is None:
            parsed = parse_liblp(bytes(prefix))
            parts = parsed["partitions"]
            need_bytes = parts.get("system", {}).get("size", 0) + \
                parts.get("vendor", {}).get("size", 0)
            free = shutil.disk_usage(work).free
            if free - need_bytes < opt.min_free:
                raise Fail("not enough free space: need %d bytes for system+vendor "
                           "and keep %d bytes free, available %d"
                           % (need_bytes, opt.min_free, free))
            carver = Carver(work, parts, expected_size)
            carver.feed(bytes(prefix), 0)
    finally:
        try:
            fh.close()
        except Exception:
            pass
        if carver:
            carver.close()
    got_sha = hasher.hexdigest()
    if total != expected_size:
        raise Fail("super.img size mismatch: got %d, expected %d" % (total, expected_size))
    print("  super.img: %d bytes, sha256 %s" % (total, got_sha))
    if got_sha.lower() != opt.sha256_expected:
        raise Fail("super.img SHA-256 mismatch: got %s, expected %s"
                   % (got_sha, opt.sha256_expected))
    v.ok("super.img stream size and SHA-256",
         "%d bytes, sha256 %s" % (total, got_sha))
    for name in ("system", "vendor"):
        p = os.path.join(work, name + ".img")
        size = parsed["partitions"][name]["size"]
        v.ok("partition %s carved" % name, "%d bytes" % size)
    return parsed


# ------------------------------------------------------------ fsck extraction

def fsck_version(fsck):
    """Return one printable line naming the fsck.erofs version."""
    for flag in ("--version", "-V"):
        try:
            r = subprocess.run([fsck, flag], capture_output=True, text=True,
                               errors="replace", timeout=20)
        except (OSError, subprocess.SubprocessError):
            continue
        out = ((r.stdout or "") + "\n" + (r.stderr or "")).strip()
        for line in out.splitlines():
            line = line.strip()
            if not line or "unrecognized option" in line or "usage:" in line.lower():
                continue
            if "no image" in line or "no such image" in line:
                break
            if "fsck.erofs" in line or re.search(r"\b\d+\.\d+(\.\d+)?\b", line):
                if "fsck.erofs" not in line:
                    return "fsck.erofs " + line
                return line
    return os.path.basename(fsck) + " (version unknown)"


class FsckExtractor:
    """Extract files with fsck.erofs, with or without --path support.

    If --path works on the carved image, each file is extracted alone. If it
    does not (erofs-utils < 1.9.4, or a build that rejects legacy images),
    the whole image is extracted once into a temporary directory after a free
    space check, and files are copied from that tree. close() removes the
    temporary tree; the shell wrapper removes the rest on every exit path.
    """

    def __init__(self, fsck, work, min_free, images, v):
        self.fsck = fsck
        self.work = work
        self.min_free = min_free
        self.images = images
        self.version = fsck_version(fsck)
        self.mode = None
        self.reason = ""
        self.full_roots = {}
        self.full_base = os.path.join(work, "full")

    def _run_path(self, img, rpath, dest):
        os.makedirs(dest, exist_ok=True)
        cmd = [self.fsck, "--extract=" + dest, "--path=" + rpath, img]
        r = subprocess.run(cmd, capture_output=True, text=True, errors="replace")
        return r.returncode, (r.stderr or r.stdout or "").strip()

    @staticmethod
    def _find_path(tmp, rpath):
        rel = rpath.lstrip("/")
        candidates = [os.path.join(tmp, rel),
                      os.path.join(tmp, os.path.basename(rel)),
                      os.path.join(tmp, "system", rel),
                      os.path.join(tmp, "vendor", rel)]
        for c in candidates:
            if os.path.lexists(c):
                return c
        return None

    def detect(self, v):
        probe = os.path.join(self.work, "fsck-probe")
        shutil.rmtree(probe, ignore_errors=True)
        probe_img = self.images.get("vendor") or next(iter(self.images.values()))
        probe_path = "/etc/selinux/vendor_sepolicy.cil"
        rc, err = self._run_path(probe_img, probe_path, probe)
        found = self._find_path(probe, probe_path) if rc == 0 else None
        if rc == 0 and found:
            self.mode = "path"
            detail = "mode --path (single-file extraction)"
        else:
            self.mode = "full"
            self.reason = err or "probe path missing"
            detail = ("mode full-image extraction to a temporary directory "
                      "(--path unavailable or failed: %s)" % self.reason[:120])
        shutil.rmtree(probe, ignore_errors=True)
        line = "%s (%s), %s" % (self.version, self.fsck, detail)
        print("  fsck.erofs: %s" % line)
        v.note("fsck.erofs", line)
        if self.mode == "full":
            total = 0
            for img in self.images.values():
                if os.path.exists(img):
                    total += os.path.getsize(img)
            need = total * 2 + 64 * 1024 * 1024
            free = shutil.disk_usage(self.work).free
            if free < need + self.min_free:
                raise Fail(
                    "not enough free space for full fsck.erofs extraction: "
                    "need about %d bytes plus %d kept free, available %d"
                    % (need, self.min_free, free))

    def _ensure_full(self, img):
        if img in self.full_roots:
            return self.full_roots[img]
        os.makedirs(self.full_base, exist_ok=True)
        root = os.path.join(self.full_base,
                            os.path.basename(img).replace(".", "_") + ".d")
        shutil.rmtree(root, ignore_errors=True)
        os.makedirs(root, exist_ok=True)
        r = subprocess.run([self.fsck, "--extract=" + root, img],
                           capture_output=True, text=True, errors="replace")
        if r.returncode != 0:
            err = (r.stderr or r.stdout or "").strip()
            shutil.rmtree(root, ignore_errors=True)
            raise Fail("fsck.erofs full extraction failed for %s (%s): %s; "
                       "use erofs-utils 1.8.1 for legacy-compress images"
                       % (os.path.basename(img), self.version, err[:160]))
        self.full_roots[img] = root
        return root

    def _full_source(self, img, rpath, want_dir=False):
        root = self._ensure_full(img)
        rel = rpath.lstrip("/")
        candidates = [os.path.join(root, rel),
                      os.path.join(root, "system", rel),
                      os.path.join(root, "vendor", rel),
                      os.path.join(root, os.path.basename(rel))]
        for c in candidates:
            if want_dir:
                if os.path.isdir(c) and not os.path.islink(c):
                    return c
            elif os.path.lexists(c):
                return c
        return None

    @staticmethod
    def _replace(dest):
        if os.path.lexists(dest):
            if os.path.isdir(dest) and not os.path.islink(dest):
                shutil.rmtree(dest)
            else:
                os.unlink(dest)

    def extract_file(self, img, rpath, dest, tag):
        if self.mode == "path":
            tmp = os.path.join(self.work, "x-" + tag)
            if os.path.exists(tmp):
                shutil.rmtree(tmp, ignore_errors=True)
            rc, err = self._run_path(img, rpath, tmp)
            if rc != 0:
                shutil.rmtree(tmp, ignore_errors=True)
                return False, "fsck.erofs exit %d%s" % (rc, (": " + err[:120]) if err else "")
            found = self._find_path(tmp, rpath)
            if found is None:
                for r, dirs, files in os.walk(tmp):
                    for fn in files:
                        if fn == os.path.basename(rpath.lstrip("/")):
                            found = os.path.join(r, fn)
                            break
                    if found:
                        break
            if found is None:
                shutil.rmtree(tmp, ignore_errors=True)
                return False, "not found at %s" % rpath
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            self._replace(dest)
            shutil.move(found, dest)
            shutil.rmtree(tmp, ignore_errors=True)
            return True, ""
        found = self._full_source(img, rpath, want_dir=False)
        if found is None:
            return False, "not found at %s in extracted image" % rpath
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        self._replace(dest)
        if os.path.isdir(found) and not os.path.islink(found):
            return False, "path is a directory: %s" % rpath
        shutil.copy2(found, dest, follow_symlinks=False)
        return True, ""

    def extract_dir(self, img, rpath, dest_dir, tag):
        if self.mode == "path":
            tmp = os.path.join(self.work, "x-" + tag)
            if os.path.exists(tmp):
                shutil.rmtree(tmp, ignore_errors=True)
            rc, err = self._run_path(img, rpath, tmp)
            if rc != 0:
                shutil.rmtree(tmp, ignore_errors=True)
                return False, "fsck.erofs exit %d%s" % (rc, (": " + err[:120]) if err else "")
            rel = rpath.lstrip("/")
            candidates = [os.path.join(tmp, rel),
                          os.path.join(tmp, os.path.basename(rel)),
                          os.path.join(tmp, "system", rel),
                          os.path.join(tmp, "vendor", rel)]
            root = None
            for c in candidates:
                if os.path.isdir(c):
                    root = c
                    break
            if root is None:
                root = tmp
            if os.path.exists(dest_dir):
                shutil.rmtree(dest_dir, ignore_errors=True)
            os.makedirs(os.path.dirname(dest_dir), exist_ok=True)
            shutil.move(root, dest_dir)
            if os.path.isdir(tmp):
                shutil.rmtree(tmp, ignore_errors=True)
            return True, ""
        found = self._full_source(img, rpath, want_dir=True)
        if found is None:
            return False, "not found at %s in extracted image" % rpath
        if os.path.exists(dest_dir):
            shutil.rmtree(dest_dir, ignore_errors=True)
        os.makedirs(os.path.dirname(dest_dir), exist_ok=True)
        shutil.copytree(found, dest_dir, symlinks=True)
        return True, ""

    def find_full_lib(self, img, abidir, name):
        """Find a library by basename anywhere under the extracted lib root."""
        if self.mode != "full":
            return None
        root = self._ensure_full(img)
        bases = []
        for base in (os.path.join(root, abidir),
                     os.path.join(root, "system", abidir),
                     os.path.join(root, "vendor", abidir)):
            if os.path.isdir(base):
                bases.append(base)
        for base in bases:
            for dirpath, dirs, files in os.walk(base):
                dirs.sort()
                for fn in sorted(files):
                    if fn == name:
                        p = os.path.join(dirpath, fn)
                        if os.path.lexists(p):
                            return p
        return None

    def close(self):
        if os.path.isdir(self.full_base):
            shutil.rmtree(self.full_base, ignore_errors=True)
        self.full_roots.clear()

# ------------------------------------------------------------------- checks

def load_manifest(path, v):
    rows = []
    with open(path, newline="") as f:
        for line in f:
            if not line.strip() or line.startswith("#"):
                continue
            cols = line.rstrip("\n").split("\t")
            if len(cols) < 8:
                v.fail("manifest row format", line[:80])
                continue
            rows.append({"name": cols[0], "abi": cols[1], "dest": cols[2],
                         "size": int(cols[3]), "sha256": cols[4].lower(),
                         "source": cols[5], "url": cols[6], "licence": cols[7]})
    return rows


def check_libraries(ex, sys_img, ven_img, manifest, work, stage, v):
    lib64dir = os.path.join(stage, "lib64")
    libdir = os.path.join(stage, "lib")
    os.makedirs(lib64dir, exist_ok=True)
    os.makedirs(libdir, exist_ok=True)
    ok = 0
    bad = []
    in_vendor = 0
    for row in manifest:
        abidir = "lib64" if row["abi"] == "arm64" else "lib"
        dest = os.path.join(lib64dir if abidir == "lib64" else libdir,
                            row["name"])
        rpath = "/" + abidir + "/" + row["name"]
        okx, err = ex.extract_file(sys_img, rpath, dest, "lib-" + row["name"])
        source_part = "system"
        if not okx:
            # Some releases place the 48 vendor-required libraries in the
            # vendor partition instead of the manifest /system destination.
            okx2, err2 = ex.extract_file(ven_img, rpath, dest, "libv-" + row["name"])
            if okx2:
                okx, err = okx2, err2
                source_part = "vendor"
                in_vendor += 1
        if not okx:
            bad.append("%s: missing at /system%s and /vendor%s (%s)"
                       % (row["name"], rpath, rpath, err))
            continue
        if not os.path.isfile(dest) or os.path.islink(dest):
            bad.append("%s: not a regular file at %s/%s"
                       % (row["name"], source_part, rpath))
            continue
        size = file_size(dest)
        digest = sha256_file(dest)
        if size != row["size"] or digest != row["sha256"]:
            bad.append("%s: size %d/%d sha256 %s/%s"
                       % (row["name"], size, row["size"], digest, row["sha256"]))
            continue
        ok += 1
    if ok == len(manifest) and not bad and len(manifest) == 48:
        detail = "size and SHA-256 match the manifest"
        if in_vendor:
            detail += " (%d from vendor/lib*, %d from system/lib*)" % (
                in_vendor, 48 - in_vendor)
        else:
            detail += " at their /system/lib* destinations"
        v.ok("48/48 HIDL/AIDL libraries", detail)
    else:
        v.fail("HIDL/AIDL libraries %d/%d" % (ok, len(manifest)),
               "; ".join(bad[:8]) + (" ..." if len(bad) > 8 else ""))
        for b in bad[8:]:
            print("          %s" % b)
    return ok, bad


def check_runtime_libs(ex, sys_img, work, tree, v):
    found = {}
    missing = []
    for abidir in ("lib64", "lib"):
        target_dir = os.path.join(tree, "system", abidir)
        os.makedirs(target_dir, exist_ok=True)
        for name in RUNTIME_NAMES:
            main_rpath = "/%s/%s" % (abidir, name)
            dest = os.path.join(target_dir, name)
            okx, err = ex.extract_file(sys_img, main_rpath, dest,
                                       "rt-%s-%s" % (abidir, name))
            chosen = None
            if okx and os.path.isfile(dest) and not os.path.islink(dest) \
                    and is_elf_file(dest):
                chosen = main_rpath
            else:
                # vivo/bionic often stores symlinks in /lib{64}; the real
                # bootstrap copy is in /lib{64}/bootstrap.
                boot_rpath = "/%s/bootstrap/%s" % (abidir, name)
                dest2 = os.path.join(target_dir, name)
                if os.path.lexists(dest2):
                    os.unlink(dest2)
                ok2, err2 = ex.extract_file(sys_img, boot_rpath, dest2,
                                            "rtboot-%s-%s" % (abidir, name))
                if ok2 and os.path.isfile(dest2) and not os.path.islink(dest2) \
                        and is_elf_file(dest2):
                    chosen = boot_rpath
                else:
                    missing.append("%s/%s" % (abidir, name))
                    if os.path.lexists(dest2):
                        os.unlink(dest2)
                    continue
            found[abidir + "/" + name] = dest
            if chosen != main_rpath:
                v.note("runtime %s/%s" % (abidir, name),
                       "system path is not a regular ELF; used %s" % chosen)
    if missing:
        v.fail("system runtime libc/libdl/libm", "missing: " + ", ".join(missing))
    else:
        v.ok("system runtime libc.so, libdl.so, libm.so (arm64 and arm)",
             "6/6 real ELF files extracted")
    return found


def extract_vendor_and_system(ex, sys_img, ven_img, work, tree, v):
    vendor = os.path.join(tree, "vendor")
    os.makedirs(vendor, exist_ok=True)
    for rel in ("bin", "lib64", "lib"):
        okx, err = ex.extract_dir(ven_img, "/" + rel,
                                      os.path.join(vendor, rel), "ven-" + rel)
        if not okx:
            v.fail("vendor/%s extraction" % rel, err)
        else:
            v.ok("vendor/%s extracted" % rel)
    cil_dest = os.path.join(vendor, "etc", "selinux", "vendor_sepolicy.cil")
    okx, err = ex.extract_file(ven_img, "/etc/selinux/vendor_sepolicy.cil",
                                       cil_dest, "ven-cil")
    if okx and os.path.isfile(cil_dest):
        v.ok("vendor_sepolicy.cil extracted", "%d bytes" % file_size(cil_dest))
    else:
        v.fail("vendor_sepolicy.cil extraction", err or "file absent")
    vintf_dir = os.path.join(vendor, "etc", "vintf")
    okx, err = ex.extract_dir(ven_img, "/etc/vintf", vintf_dir,
                                      "ven-vintf")
    if okx:
        v.ok("vendor/etc/vintf extracted")
    else:
        v.fail("vendor/etc/vintf extraction", err)
    rc_dest = os.path.join(vendor, "etc", "init",
                           "android.hardware.wifi.supplicant-service.rc")
    okx, err = ex.extract_file(
        ven_img, "/etc/init/android.hardware.wifi.supplicant-service.rc",
        rc_dest, "ven-wifi-rc")
    if okx and os.path.isfile(rc_dest):
        txt = open(rc_dest, "r", encoding="utf-8", errors="replace").read()
        m = re.search(r"(?m)^service\s+wpa_supplicant\s+(\S+)", txt)
        if not m:
            v.fail("wpa_supplicant service rc",
                   "no 'service wpa_supplicant' line")
        else:
            svc_bin = m.group(1)
            rel = svc_bin[len("/vendor/"):] if svc_bin.startswith("/vendor/") else None
            bp = os.path.join(vendor, rel) if rel else None
            if bp and os.path.isfile(bp) and (os.stat(bp).st_mode & 0o111):
                v.ok("wpa_supplicant service rc",
                     "service wpa_supplicant -> %s present and executable"
                     % svc_bin)
            else:
                v.fail("wpa_supplicant service rc",
                       "service binary %s missing or not executable" % svc_bin)
    else:
        v.fail("wpa_supplicant service rc extraction", err or "file absent")
    return vendor, cil_dest, vintf_dir


def _lib_files_recursive(base):
    """Return (basename, path) for files under base, all vendor/system roots."""
    out = []
    if not os.path.isdir(base):
        return out
    for root, dirs, files in os.walk(base):
        dirs.sort()
        for fn in sorted(files):
            p = os.path.join(root, fn)
            if os.path.lexists(p):
                out.append((fn, p))
    return out


def _tree_has_lib(tree, roots, abidir, name):
    for rel in roots:
        base = os.path.join(tree, rel, abidir)
        if not os.path.isdir(base):
            continue
        for fn, p in _lib_files_recursive(base):
            if fn == name:
                return p
    return None


def extract_system_providers(ex, sys_img, work, tree, manifest_names, v):
    """Extract system leaf libraries needed to resolve vendor NEEDED names.

    NEEDED names are searched in every real library root, including vendor
    subdirectories such as vendor/lib64/vndk, not only the top-level lib dirs.
    """
    vendor = os.path.join(tree, "vendor")
    present = {"lib64": set(), "lib": set()}
    for abidir in ("lib64", "lib"):
        for fn, p in _lib_files_recursive(os.path.join(vendor, abidir)):
            present[abidir].add(fn)
    need = {"lib64": set(), "lib": set()}
    def scan(path):
        cls = elf_class(path)
        if cls not in (32, 64):
            return
        key = "lib64" if cls == 64 else "lib"
        for n in readelf_dynamic(path):
            need[key].add(n)
    for root, dirs, files in os.walk(os.path.join(vendor, "bin")):
        dirs.sort()
        for fn in sorted(files):
            scan(os.path.join(root, fn))
    for abidir in ("lib64", "lib"):
        for fn, p in _lib_files_recursive(os.path.join(vendor, abidir)):
            if os.path.isfile(p):
                scan(p)
    # Manifest libraries are injected through --libs, but their own NEEDED
    # names must resolve from the extracted system leaves.
    stage = os.path.join(work, "stage", "libs")
    for abidir in ("lib64", "lib"):
        for fn, p in _lib_files_recursive(os.path.join(stage, abidir)):
            if os.path.isfile(p):
                scan(p)
    extra = []
    missing = []
    system_roots = ("system",)
    candidate_dirs = ["", "bootstrap/", "vndk/", "vndk-30/",
                      "vndk-sp/", "vndk-sp-30/"]
    for abidir in ("lib64", "lib"):
        target_dir = os.path.join(tree, "system", abidir)
        os.makedirs(target_dir, exist_ok=True)
        for name in sorted(need[abidir]):
            if name in present[abidir] or name in manifest_names:
                continue
            if name in RUNTIME_NAMES:
                continue
            existing = _tree_has_lib(tree, system_roots, abidir, name)
            if existing:
                continue
            dest = os.path.join(target_dir, name)
            okx = False
            err = ""
            for sub in candidate_dirs:
                rpath = "/%s/%s%s" % (abidir, sub, name)
                okx, err = ex.extract_file(sys_img, rpath, dest,
                                           "prov-%s-%s" % (abidir, name))
                if okx and os.path.lexists(dest):
                    break
            if (not (okx and os.path.lexists(dest)) and ex.mode == "full"):
                found = ex.find_full_lib(sys_img, abidir, name)
                if found is not None:
                    os.makedirs(os.path.dirname(dest), exist_ok=True)
                    if os.path.lexists(dest):
                        os.unlink(dest)
                    shutil.copy2(found, dest, follow_symlinks=False)
                    okx = True
            if okx and os.path.lexists(dest):
                extra.append("%s/%s" % (abidir, name))
            else:
                missing.append("%s/%s" % (abidir, name))
    if extra:
        v.note("system provider leaves extracted", "%d: %s"
               % (len(extra), ", ".join(extra[:20]) +
                  (" ..." if len(extra) > 20 else "")))
    if missing:
        # Some legacy 32-bit vendor HALs reference system libraries absent
        # from this 64-bit-only system image; the closures below still require
        # every needed library of the verified executables and manifest libs.
        v.note("system provider leaves absent (not in verified closures)",
               ", ".join(missing[:12]) + (" ..." if len(missing) > 12 else ""))
    return extra, missing

def check_cil(path, v):
    if not os.path.isfile(path):
        v.fail("vendor_sepolicy.cil checks", "file not extracted")
        return
    text = open(path, "r", encoding="utf-8", errors="replace").read()
    permissive = re.findall(r"\(\s*typepermissive\s+([^\s()]+)\s*\)", text)
    declared = set(re.findall(r"\(\s*type\s+([^\s()]+)\s*\)", text))
    expected = set(PERMISSIVE_DOMAINS)
    got = set(permissive)
    missing = sorted(expected - got)
    unexpected = sorted(got - expected)
    undeclared = sorted(d for d in expected if d not in declared)
    ok = (len(permissive) == 60 and not missing and not unexpected and not undeclared)
    if not ok:
        parts = []
        if len(permissive) != 60:
            parts.append("%d statements, want 60" % len(permissive))
        if missing:
            parts.append("missing: " + ", ".join(missing[:6]) +
                         (" ..." if len(missing) > 6 else ""))
        if unexpected:
            parts.append("unexpected: " + ", ".join(unexpected[:6]) +
                         (" ..." if len(unexpected) > 6 else ""))
        if undeclared:
            parts.append("undeclared: " + ", ".join(undeclared[:6]) +
                         (" ..." if len(undeclared) > 6 else ""))
        v.fail("vendor CIL 60 typepermissive statements", "; ".join(parts))
    else:
        v.ok("vendor CIL 60 typepermissive statements",
             "60/60 expected domains, all 60 declared as (type ...)")


def check_vintf(vintf_dir, v):
    required_ok = 0
    problems = []
    if not os.path.isdir(vintf_dir):
        v.fail("VINTF manifests", "vendor/etc/vintf is absent")
        return
    xml_files = []
    for root, dirs, files in os.walk(vintf_dir):
        for fn in sorted(files):
            if fn.endswith(".xml"):
                xml_files.append(os.path.join(root, fn))
    bad_xml = []
    for p in xml_files:
        try:
            ET.parse(p)
        except ET.ParseError as e:
            bad_xml.append("%s: %s" % (os.path.relpath(p, vintf_dir), e))
    for rel, root_tag in VINTF_REQUIRED:
        p = os.path.join(vintf_dir, rel)
        if not os.path.isfile(p):
            problems.append("%s missing" % rel)
            continue
        try:
            tree = ET.parse(p)
            root = tree.getroot()
        except ET.ParseError as e:
            problems.append("%s invalid XML: %s" % (rel, e))
            continue
        tag = root.tag.split("}")[-1]
        if tag != root_tag:
            problems.append("%s root <%s>, want <%s>" % (rel, tag, root_tag))
            continue
        if root.attrib.get("type") != "device":
            problems.append("%s type=%r, want device"
                            % (rel, root.attrib.get("type")))
            continue
        hals = len(root.findall("hal"))
        print("          %s: %d bytes, <%s> type=device, %d hal(s)"
              % (rel, file_size(p), tag, hals))
        required_ok += 1
    if bad_xml:
        problems.append("malformed XML: " + "; ".join(bad_xml[:3]))
    if required_ok == 3 and not problems:
        v.ok("VINTF manifests 3/3", "manifest.xml, compatibility_matrix.xml, "
             "manifest/deviceManifest.xml valid; %d XML file(s) parsed"
             % len(xml_files))
    else:
        v.fail("VINTF manifests %d/3" % required_ok, "; ".join(problems))



def check_wpa_needed(tree, libs_dir, v):
    p = os.path.join(tree, "vendor", "bin", "hw", "wpa_supplicant")
    if not is_elf_file(p):
        v.fail("wpa_supplicant NEEDED", "binary missing from vendor/bin/hw")
        return
    needed = readelf_dynamic(p)
    missing = []
    for n in needed:
        vp = os.path.join(tree, "vendor", "lib64", n)
        sp = os.path.join(tree, "system", "lib64", n)
        bp = os.path.join(tree, "system", "lib64", "bootstrap", n)
        lp = os.path.join(libs_dir, "lib64", n)
        if (os.path.lexists(vp) or os.path.lexists(sp) or os.path.isfile(bp)
                or os.path.lexists(lp)):
            continue
        missing.append(n)
    if missing:
        v.fail("wpa_supplicant NEEDED",
               "%d/%d resolved; missing at vendor/lib64 or system/lib64: %s"
               % (len(needed) - len(missing), len(needed), ", ".join(missing)))
    else:
        v.ok("wpa_supplicant NEEDED",
             "%d/%d direct NEEDED resolved (vendor/lib64, system/lib64, "
             "bootstrap for libc/libm/libdl)" % (len(needed), len(needed)))

def run_hidl_closure(root, manifest, libs_dir, tree, runtime, work, v):
    log = os.path.join(work, "hidl-closure.log")
    jout = os.path.join(work, "hidl-closure.json")
    rt = runtime
    cmd = ["sh", os.path.join(root, "tools", "audit", "hidl-closure.sh"),
           "--manifest", manifest,
           "--libs", libs_dir,
           "--vendor-tree", os.path.join(tree, "vendor"),
           "--system-lib64", os.path.join(tree, "system", "lib64"),
           "--system-lib", os.path.join(tree, "system", "lib"),
           "--json", jout]
    with open(log, "w") as f:
        r = subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT,
                           text=True, errors="replace")
    text = open(log, "r", encoding="utf-8", errors="replace").read()
    keys = ("MANIFEST ", "BEFORE ", "AFTER ", "ABI ", "SONAME ", "INTERFACES ",
            "INTERFACE SYMBOLS ", "SHARED LIBS ", "RUNTIME SYMBOLS ",
            "LIBC versioned symbols", "RESULT ")
    for line in text.splitlines():
        if line.startswith(keys) or line.startswith("FAIL "):
            print("          " + line)
    data = None
    if os.path.isfile(jout):
        try:
            data = json.load(open(jout))
        except ValueError:
            data = None
    if r.returncode == 0 and data:
        checks = data.get("checks", {})
        failed_checks = [k for k, val in checks.items() if not val]
        if failed_checks:
            v.fail("hidl-closure.sh", "failed checks: " + ", ".join(failed_checks))
        else:
            v.ok("hidl-closure.sh", "RESULT PASS")
        targets = data.get("targets", [])
        unresolved = sum(len(x.get("unresolved_after", [])) for x in targets)
        resolved = len([x for x in targets if x.get("resolved_after")])
        baseline = data.get("baseline_binaries", 0)
        if resolved == 24 and unresolved == 0 and len(targets) == 24:
            v.ok("24/24 vendor executables NEEDED resolved",
                 "%d baseline executables, 0 unresolved after the 48 libraries"
                 % baseline)
        else:
            missing_names = sorted({n for x in targets
                                    for n in x.get("unresolved_after", [])})
            v.fail("vendor executables NEEDED closure",
                   "%d/%d resolved, %d unresolved (%s)"
                   % (resolved, len(targets), unresolved,
                      ", ".join(missing_names[:8])))
        m = data.get("manifest", {})
        if m.get("ok") == 48 and m.get("rows") == 48:
            v.ok("hidl-closure manifest gate", "48/48 rows match")
        else:
            badnames = [b.get("name") for b in m.get("bad", [])]
            v.fail("hidl-closure manifest gate",
                   "%s/48 rows match (%s)" % (m.get("ok"), ", ".join(badnames[:6])))
        if checks.get("abi_48_ok"):
            v.ok("HIDL libraries ABI 48/48")
        else:
            v.fail("HIDL libraries ABI", "one or more ABI mismatches")
        if checks.get("interfaces_all_match"):
            isum = data.get("interface_summary", {})
            v.ok("HIDL/AIDL interface versions",
                 "%d/%d requested=provided" % (isum.get("matched", 0),
                                                isum.get("total", 0)))
        else:
            v.fail("HIDL/AIDL interface versions", "one or more mismatches")
        if checks.get("interface_symbols_all_defined"):
            v.ok("interface symbols in closures", "0 missing")
        else:
            v.fail("interface symbols in closures", "one or more missing")
    else:
        v.fail("hidl-closure.sh", "exit %d (see output above)" % r.returncode)
    return data


def _find_lib_by_name(tree, abidir, name, libs_dir=None):
    bases = [os.path.join(tree, "vendor", abidir),
             os.path.join(tree, "system", abidir)]
    if libs_dir:
        bases.append(os.path.join(libs_dir, abidir))
    for base in bases:
        for fn, cand in _lib_files_recursive(base):
            if fn == name and os.path.isfile(cand):
                return cand
    return None


def _sk_dup_closure(tree, requester_path, libs_dir=None):
    """Walk the DT_NEEDED closure from requester_path; return providers."""
    queue = [os.path.abspath(requester_path)]
    seen_files = set()
    seen_names = set()
    libs = []
    unresolved = []
    while queue:
        cur = queue.pop(0)
        if cur in seen_files or not is_elf_file(cur):
            continue
        seen_files.add(cur)
        cls = elf_class(cur)
        abidir = "lib64" if cls == 64 else "lib"
        for n in readelf_dynamic(cur):
            if n in RUNTIME_NAMES:
                continue
            key = (abidir, n)
            if key in seen_names:
                continue
            seen_names.add(key)
            cand = _find_lib_by_name(tree, abidir, n, libs_dir=libs_dir)
            if not cand:
                unresolved.append(n)
                continue
            libs.append((n, cand))
            # Only vendor libraries can pull in the vendor shim; system
            # platform libraries are leaves for this check.
            if cand.startswith(os.path.join(tree, "vendor") + os.sep):
                queue.append(cand)
    return libs, unresolved


def analyze_sk_dup(data, tree, runtime, v, libs_dir=None):
    requesters = []
    weak = []
    if data:
        for bc in data.get("binary_symbol_checks", []):
            req = bc.get("binary_missing_after_all_required_symbols", [])
            w = bc.get("binary_missing_after_all_weak_symbols", [])
            if "sk_dup" in req:
                requesters.append(bc.get("path"))
            elif "sk_dup" in w:
                weak.append(bc.get("path"))
    if not requesters and not weak:
        # Fallback: read the extracted binaries directly.
        vendor_bin = os.path.join(tree, "vendor", "bin")
        for root, dirs, files in os.walk(vendor_bin):
            for fn in files:
                p = os.path.join(root, fn)
                if not is_elf_file(p):
                    continue
                _, undef = readelf_exports(p)
                if "sk_dup" in undef:
                    requesters.append("/" + os.path.relpath(p, os.path.join(tree, "vendor")))
    if not requesters and not weak:
        v.note("sk_dup", "not requested as an undefined symbol by the audited binaries")
        return
    all_req = requesters or weak
    details = []
    exported_by = []
    expected = []
    unresolved_all = []
    for rel in all_req:
        p = os.path.join(tree, "vendor", rel.lstrip("/"))
        details.append("%s requests sk_dup" % rel)
        needed = readelf_dynamic(p) if is_elf_file(p) else []
        for n in needed:
            if "crypto" in n.lower() or "ssl" in n.lower():
                expected.append(n)
        libs, unresolved = _sk_dup_closure(tree, p, libs_dir=libs_dir)
        unresolved_all.extend(unresolved)
        for n, cand in libs:
            defs, _ = readelf_exports(cand)
            if "sk_dup" in defs:
                label = "%s (%s)" % (n, cand)
                if label not in exported_by:
                    exported_by.append(label)
    exported_by = sorted(set(exported_by))
    exp_txt = ", ".join(sorted(set(expected))) or "no libcrypto/libssl in DT_NEEDED"
    detail = "%s; expected provider from DT_NEEDED: %s" % ("; ".join(details), exp_txt)
    if unresolved_all:
        detail += "; unresolved NEEDED: " + ", ".join(sorted(set(unresolved_all))[:6])
    if exported_by:
        v.ok("sk_dup", detail + "; resolved in NEEDED closure and exported by "
             + ", ".join(exported_by))
    elif requesters:
        v.fail("sk_dup", detail + "; not exported by any library in the NEEDED closure")
    else:
        v.note("sk_dup weak reference", detail + "; not exported (weak is allowed)")

def main(argv):
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("source")
    ap.add_argument("--size", required=True, type=int)
    ap.add_argument("--sha256", required=True)
    ap.add_argument("--manifest", default=None)
    ap.add_argument("--min-free", type=int, default=MIN_FREE_DEFAULT)
    ap.add_argument("--root", default=".")
    ap.add_argument("--work", required=True)
    args = ap.parse_args(argv)

    root = os.path.abspath(args.root)
    manifest = args.manifest or os.path.join(root, "assets", "hidl-libs.manifest.tsv")
    if len(args.sha256) != 64 or re.search(r"[^0-9a-fA-F]", args.sha256):
        print("verify-release: --sha256 must be 64 hexadecimal characters", file=sys.stderr)
        return 2
    if args.size <= 0:
        print("verify-release: --size must be a positive number of bytes", file=sys.stderr)
        return 2
    if not os.path.isfile(manifest):
        print("verify-release: manifest not found: %s" % manifest, file=sys.stderr)
        return 2
    for tool in ("readelf", "python3"):
        if not shutil.which(tool):
            print("verify-release: %s is required" % tool, file=sys.stderr)
            return 2
    fsck = os.environ.get("FSCK_EROFS") or shutil.which("fsck.erofs")
    if not fsck or not os.path.isfile(fsck):
        print("verify-release: fsck.erofs is required (or set FSCK_EROFS)",
              file=sys.stderr)
        return 2

    class Opt:
        pass
    opt = Opt()
    opt.sha256_expected = args.sha256.lower()
    opt.min_free = args.min_free

    work = os.path.abspath(args.work)
    if os.path.exists(work):
        shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work, exist_ok=True)
    v = Verdict()
    src = None
    print("VERIFY RELEASE")
    print("source: %s" % args.source)
    print("expected super.img: %d bytes, sha256 %s" % (args.size, opt.sha256_expected))
    try:
        v.section("1. Stream and identity of super.img")
        src = open_source(args.source, work, root=root)
        try:
            parsed = stream_super(src, work, args.size, opt, v)
        finally:
            src.close()

        sys_img = os.path.join(work, "system.img")
        ven_img = os.path.join(work, "vendor.img")
        tree = os.path.join(work, "tree")
        libs_dir = os.path.join(work, "stage", "libs")
        os.makedirs(tree, exist_ok=True)
        os.makedirs(libs_dir, exist_ok=True)
        manifest_rows = load_manifest(manifest, v)
        if len(manifest_rows) != 48:
            v.fail("manifest row count", "%d rows, want 48" % len(manifest_rows))

        v.section("2. Extract the necessary files with fsck.erofs")
        ex = FsckExtractor(fsck, work, opt.min_free,
                           {"system": sys_img, "vendor": ven_img}, v)
        try:
            ex.detect(v)
            ok_libs, lib_bad = check_libraries(ex, sys_img, ven_img,
                                               manifest_rows, work, libs_dir, v)
            runtime = check_runtime_libs(ex, sys_img, work, tree, v)
            vendor, cil_path, vintf_dir = extract_vendor_and_system(
                ex, sys_img, ven_img, work, tree, v)
            manifest_names = {r["name"] for r in manifest_rows}
            extract_system_providers(ex, sys_img, work, tree, manifest_names, v)
        finally:
            ex.close()
        for p in (sys_img, ven_img):
            try:
                os.unlink(p)
            except OSError:
                pass

        v.section("3. Vendor executables, SELinux policy and VINTF")
        check_cil(cil_path, v)
        check_vintf(vintf_dir, v)
        check_wpa_needed(tree, libs_dir, v)

        v.section("4. HIDL closure on the real files")
        data = run_hidl_closure(root, manifest, libs_dir, tree, runtime, work, v)
        analyze_sk_dup(data, tree, runtime, v, libs_dir=libs_dir)

        v.section("VERDICT")
        if v.failures:
            print("VERDICT: FAIL (%d failed check(s))" % len(v.failures))
            return 1
        print("VERDICT: PASS")
        return 0
    except Fail as e:
        v.section("VERDICT")
        if v.failures:
            print("  [FAIL]  %s" % e)
        print("VERDICT: FAIL (%s)" % e)
        return 1
    except (OSError, zipfile.BadZipFile, tarfile.TarError,
            urllib.error.URLError, subprocess.SubprocessError, ValueError) as e:
        print("verify-release: %s" % e, file=sys.stderr)
        print("VERDICT: FAIL (%s)" % e)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
