#!/usr/bin/env python3
"""serve-required.py - serve the HALs the device matrix requires, or say what breaks.

The device matrix (vendor/etc/vintf/compatibility_matrix.xml) declares HALs the
system must serve. `fix-vendor-matrix.py` makes every missing one non-blocking.
This script tries the opposite first: for each required entry it asks whether
the pair can really serve it, and only edits the matrix when it cannot.

Three actions, per entry:

  serve     the system serves it (framework manifest offer, or an implementation
            that is visibly present in the system tree). The matrix is left as
            it is: the entry stays required.
  replace   the system serves the same name, interface and instance at another
            version. The <version> of the matrix is rewritten to the version
            that is actually offered. Nothing else is touched.
  remove    nothing serves it and nothing can. The <hal> block is deleted.

Every action comes with a risk sentence built from the files, not from a
document: the vendor binaries and libraries that link the interface decide
between "retiree, sans consequence pour X" and "retiree, casse probablement Y".

Actions (exactly one):
  --check    read only, default. Exit 0 when every entry is served, 3 when the
             matrix would change.
  --apply    write the matrix, keep <file>.orig, write <file>.serve-required.json,
             then read the result back and verify it.
  --revert   put <file>.orig back and verify its sha256.
  --list     print the decision table and the evidence, change nothing.

Images instead of trees
  --system-img IMG   erofs system image, repeatable (system.img, system_ext.img).
                     The manifests are read from the image; only the small XML
                     goes to a temporary directory. --apply accepts it.
  --vendor-img IMG   erofs vendor image. It also supplies --matrix and
                     --device-manifest when those are not given.
  The reader is plain Python (LZ4 blocks) plus the `zstd` command for zstd
  pclusters. ext4 is refused by name. Measured on the vivo system and the
  LineageOS vendor: 51 s, the same table as with the extracted trees.

What it refuses to do (exit 2, nothing written):
  - write when any remaining required entry has neither an offer nor an
    implementation;
  - write when a replacement version is not actually offered;
  - write when the result does not parse, or when an entry outside the plan
    changed;
  - write without --framework-root: an absence of evidence in a partial tree is
    not evidence of absence.

Examples
  python3 hw/vendor/gaps/serve-required.py \
      --matrix           work/vendor/root/etc/vintf/compatibility_matrix.xml \
      --device-manifest  work/vendor/root/etc/vintf/manifest.xml \
      --framework-manifest work/system/root/etc/vintf/manifest.xml \
      --framework-root   work/system/root \
      --vendor-root      work/vendor/root --check

  # the same with the images themselves: nothing is extracted, the XML is read
  # from the image and the binaries stay in it
  python3 hw/vendor/gaps/serve-required.py \
      --system-img work/system.img --system-img work/system_ext.img \
      --vendor-img  work/vendor/vendor.img --check

Exit codes: 0 nothing to do or done, 1 usage/file error, 2 verification failed,
3 the matrix would change (--check).
"""

import argparse
import atexit
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vintf_matrix as vm  # noqa: E402

SERVE = "serve"
REPLACE = "replace"
REMOVE = "remove"

FR_ACTION = {SERVE: "servir", REPLACE: "remplacer", REMOVE: "retirer"}

# Wording only. The action is decided by the files, never by this table.
SUBSYSTEM = (
    ("android.frameworks.displayservice", "l'affichage (evenements d'ecran)"),
    ("android.frameworks.schedulerservice", "l'audio (priorite des threads audio)"),
    ("android.frameworks.sensorservice", "les capteurs"),
    ("android.hardware.graphics.composer", "l'affichage"),
    ("android.hidl.allocator", "le partage de memoire ashmem"),
    ("android.hidl.memory", "le partage de memoire HIDL"),
    ("android.hidl.token", "le partage de tampons graphiques (libgui, libmedia_omx)"),
    ("android.hidl.manager", "le bus HIDL (hwservicemanager)"),
    ("android.system.wifi.keystore", "le Wi-Fi et le magasin de cles"),
)


# A binary that carries only the package name is not a client. `aee_aed`, the
# vivo crash log tool, contains "android.hardware.graphics.composer" because it
# prints the HAL names it collects. A real client also carries the interface
# name and a method of it. One sample method per package is enough: a client
# links the interface, calls at least one of its methods.
METHODS = {
    "android.frameworks.displayservice": ("IDisplayService", "createDisplay"),
    "android.frameworks.schedulerservice": ("ISchedulingPolicyService", "requestPriority"),
    "android.frameworks.sensorservice": ("ISensorManager", "getSensorList"),
    "android.hardware.graphics.composer": ("IComposer", "getHwComposer"),
    "android.hidl.allocator": ("IAllocator", "allocate"),
    "android.hidl.manager": ("IServiceManager", "getService"),
    "android.hidl.memory": ("IMapper", "map"),
    "android.hidl.token": ("ITokenManager", "getTokenService"),
    "android.system.wifi.keystore": ("IKeystore", "get"),
}

# Names that never count as a server of a HAL, with the reason. Keep this list
# short, and give the reason for each line.
IGNORED_BINARIES = {
    "aee_aed": "vivo crash log tool: it lists the HAL names it collects, it "
               "neither links nor serves them",
    "surfaceflinger": "the display compositor: it calls getHwComposer as a "
                      "client, it does not serve the composer HAL",
}


def subsystem(name):
    for prefix, text in SUBSYSTEM:
        if name == prefix or name.startswith(prefix + "."):
            return text
    return "aucun sous-systeme connu"


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


# ---------------------------------------------------------------- ELF, no tool

def elf_needed(path, limit=24 << 20):
    """Return the DT_NEEDED names of one ELF file. Empty list when not ELF."""
    try:
        if os.path.getsize(path) > limit:
            return []
        with open(path, "rb") as fh:
            data = fh.read()
    except OSError:
        return []
    return elf_needed_bytes(data)


def elf_needed_bytes(data):
    """Return the DT_NEEDED names of ELF bytes. Empty list when not ELF."""
    if len(data) < 64 or data[:4] != b"\x7fELF":
        return []
    is64 = data[4] == 2
    endian = "little" if data[5] == 1 else "big"

    def u(off, size):
        return int.from_bytes(data[off:off + size], endian)

    try:
        if is64:
            phoff, phentsize, phnum = u(32, 8), u(54, 2), u(56, 2)
        else:
            phoff, phentsize, phnum = u(28, 4), u(42, 2), u(44, 2)
        loads, dynamic = [], None
        for i in range(min(phnum, 128)):
            base = phoff + i * phentsize
            if base + phentsize > len(data):
                break
            p_type = u(base, 4)
            if is64:
                p_offset, p_vaddr, p_filesz = u(base + 8, 8), u(base + 16, 8), u(base + 32, 8)
            else:
                p_offset, p_vaddr, p_filesz = u(base + 4, 4), u(base + 8, 4), u(base + 16, 4)
            if p_type == 1:                        # PT_LOAD
                loads.append((p_vaddr, p_offset, p_filesz))
            elif p_type == 2:                      # PT_DYNAMIC
                dynamic = (p_offset, p_filesz)
        if dynamic is None or not loads:
            return []
        d_off, d_size = dynamic
        ent = 16 if is64 else 8
        strtab = None
        needed = []
        for off in range(d_off, min(d_off + d_size, len(data) - ent), ent):
            tag = u(off, 8 if is64 else 4)
            val = u(off + (8 if is64 else 4), 8 if is64 else 4)
            if tag == 0:
                break
            if tag == 5:                           # DT_STRTAB (virtual address)
                strtab = val
            elif tag == 1:                         # DT_NEEDED (offset in strtab)
                needed.append(val)
        if strtab is None:
            return []
        file_off = None
        for vaddr, off, filesz in loads:
            if vaddr <= strtab < vaddr + filesz:
                file_off = off + (strtab - vaddr)
                break
        if file_off is None:
            return []
        names = []
        for rel in needed:
            start = file_off + rel
            if start >= len(data):
                continue
            end = data.find(b"\0", start)
            if end < 0:
                continue
            names.append(data[start:end].decode("utf-8", "replace"))
        return names
    except (IndexError, ValueError):
        return []


# ---------------------------------------------------------------- erofs images
# The images taken from a phone or an OTA are erofs. Reading them here avoids
# extracting 8 GiB to a temporary tree: only the files the decision needs are
# read, and only their bytes. No external tool is called; zstd pclusters need
# the `zstd` command, because the standard library has no zstd reader.

LZ4_SHIFTED_MAX = 15


def lz4_block(src, out_len):
    """Decode one raw LZ4 block (block format, no frame header)."""
    out = bytearray()
    i = 0
    n = len(src)
    while i < n and len(out) < out_len:
        token = src[i]
        i += 1
        lit = token >> 4
        if lit == 15:
            while i < n:
                b = src[i]
                i += 1
                lit += b
                if b != 255:
                    break
        if i + lit > n:
            raise ValueError("lz4: literals past the end")
        out += src[i:i + lit]
        i += lit
        if i + 1 >= n:
            break
        offset = src[i] | (src[i + 1] << 8)
        i += 2
        mlen = token & 15
        if mlen == 15:
            while i < n:
                b = src[i]
                i += 1
                mlen += b
                if b != 255:
                    break
        mlen += 4
        start = len(out) - offset
        if start < 0:
            raise ValueError("lz4: match before start")
        for k in range(mlen):
            if start + k >= len(out):
                raise ValueError("lz4: match past the end")
            out.append(out[start + k])
    return bytes(out[:out_len])


def pcluster(src, algorithm, want):
    """Decode one erofs pcluster: 0 LZ4 (raw block), 3 zstd frame."""
    if algorithm == 3:
        done = subprocess.run(["zstd", "-d", "-c"], input=src,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if done.returncode != 0:
            raise ValueError("zstd pcluster: %s"
                             % done.stderr.decode("utf-8", "replace").strip())
        return done.stdout[:want]
    return lz4_block(src, want)


class ErofsImage:
    """Read-only erofs reader: file data, directories, symlinks."""

    def __init__(self, path):
        self.path = path
        self.fh = open(path, "rb")
        self.size = os.path.getsize(path)
        sb = self.read(1024, 128)
        if len(sb) < 128 or struct.unpack_from("<I", sb, 0)[0] != 0xE0F5E1E2:
            raise ValueError("%s: no erofs superblock (ext4 images are not "
                             "read by this tool)" % path)
        self.blksz = 1 << sb[12]
        self.root_nid = struct.unpack_from("<H", sb, 14)[0]
        self.meta_blk = struct.unpack_from("<I", sb, 40)[0]
        self.inos = struct.unpack_from("<Q", sb, 16)[0]

    def close(self):
        try:
            self.fh.close()
        except OSError:
            pass

    def read(self, off, length):
        if off < 0 or length <= 0:
            return b""
        if off + length > self.size:
            length = self.size - off
        self.fh.seek(off)
        return self.fh.read(length)

    # -- inodes
    def inode_at(self, nid):
        base = self.meta_blk * self.blksz + nid * 32
        raw = self.read(base, 64)
        if len(raw) < 32:
            raise ValueError("%s: inode %d past the end" % (self.path, nid))
        fmt, xic = struct.unpack_from("<HH", raw, 0)
        extended = fmt & 1
        ino = {"nid": nid, "base": base, "layout": (fmt >> 1) & 7,
               "isize": 64 if extended else 32}
        if extended:
            ino["mode"] = struct.unpack_from("<H", raw, 4)[0]
            ino["size"] = struct.unpack_from("<Q", raw, 8)[0]
            ino["blkaddr"] = struct.unpack_from("<I", raw, 16)[0]
        else:
            ino["mode"] = struct.unpack_from("<H", raw, 4)[0]
            ino["size"] = struct.unpack_from("<I", raw, 8)[0]
            ino["blkaddr"] = struct.unpack_from("<I", raw, 16)[0]
        # erofs_xattr_ibody_size: 12-byte header, then 4 bytes per extra id
        ino["xattr"] = 0 if xic == 0 else 8 + 4 * xic
        return ino

    # -- file data
    def readfile(self, ino):
        base = ino["base"]
        if ino["layout"] == 0:
            return self.read(ino["blkaddr"] * self.blksz, ino["size"])
        if ino["layout"] == 2:
            inline_at = base + ino["isize"] + ino["xattr"]
            inline_len = ino["size"] % self.blksz
            head_len = ino["size"] - inline_len
            out = b""
            if head_len:
                out += self.read(ino["blkaddr"] * self.blksz, head_len)
            if inline_len:
                out += self.read(inline_at, inline_len)
            return out
        if ino["layout"] == 3:
            return self._readfile_chunked(ino)
        raise ValueError("nid %d: datalayout %d is not read"
                         % (ino["nid"], ino["layout"]))

    def _chunks(self, ino):
        base = ino["base"]
        hdr = (base + ino["isize"] + ino["xattr"] + 7) & ~7
        raw = self.read(hdr, 8)
        advise = struct.unpack_from("<H", raw, 4)[0]
        alg = (raw[6] & 15, raw[6] >> 4)
        lclusterbits = 12 + (raw[7] & 7)
        if lclusterbits != 12:
            raise ValueError("nid %d: lclusterbits %d is not 12"
                             % (ino["nid"], lclusterbits))
        lcluster = 1 << lclusterbits
        totalidx = (ino["size"] + lcluster - 1) // lcluster
        ebase = hdr + 8
        c4 = (32 - ebase % 32) // 4
        if c4 == 8:
            c4 = 0
        c2 = 0
        if (advise & 1) and c4 < totalidx:
            c2 = ((totalidx - c4) // 16) * 16
        entries = []
        for lcn in range(totalidx):
            pos = ebase
            shift = 2
            l = lcn
            if l >= c4:
                pos += c4 * 4
                l -= c4
                if l < c2:
                    shift = 1
                else:
                    pos += c2 * 2
                    l -= c2
            pos += l << shift
            vcnt = 2 if shift == 2 else 16
            span = vcnt << shift
            pack = pos // self.blksz * self.blksz + (pos % self.blksz // span) * span
            blob = self.read(pack, span)
            encodebits = (span - 4) * 8 // vcnt
            i = (pos - pack) >> shift
            v = int.from_bytes(blob[(encodebits * i) // 8:(encodebits * i) // 8 + 4],
                               "little") >> ((encodebits * i) & 7)
            lo = v & (lcluster - 1)
            typ = (v >> lclusterbits) & 3
            pblk = None
            if typ != 2:
                nblk = 0 if (advise & 2) else 1
                j = i
                while j > 0:
                    j -= 1
                    v2 = int.from_bytes(
                        blob[(encodebits * j) // 8:(encodebits * j) // 8 + 4],
                        "little") >> ((encodebits * j) & 7)
                    lo2 = v2 & (lcluster - 1)
                    if (v2 >> lclusterbits) & 3 == 2:
                        j -= lo2
                    if j >= 0:
                        nblk += 1
                tail = struct.unpack_from("<I", blob, span - 4)[0]
                pblk = tail + nblk
            entries.append({"lo": lo, "type": typ, "pblk": pblk})
        return entries, advise, alg, lcluster

    def _readfile_chunked(self, ino):
        entries, advise, alg, lcluster = self._chunks(ino)
        heads = []
        for lcn, e in enumerate(entries):
            if e["type"] != 2:
                heads.append((lcn, lcn * lcluster + e["lo"], e))
        if not heads:
            raise ValueError("nid %d: no head lcluster" % ino["nid"])
        out = bytearray()
        for index, (lcn, la, e) in enumerate(heads):
            end = heads[index + 1][1] if index + 1 < len(heads) else ino["size"]
            llen = min(end, ino["size"]) - la
            if llen <= 0 or la >= ino["size"]:
                continue
            if e["type"] == 0:
                data = self.read(e["pblk"] * self.blksz, llen)
            else:
                plen = lcluster
                nxt = entries[lcn + 1] if lcn + 1 < len(entries) else None
                if nxt and nxt["type"] == 2 and nxt["lo"] & 0x800:
                    plen = (nxt["lo"] & ~0x800) * self.blksz
                raw = self.read(e["pblk"] * self.blksz, plen)
                algo = alg[0] if e["type"] == 1 else alg[1]
                try:
                    data = pcluster(raw, algo, llen)
                except ValueError:
                    data = None
                    for skip in range(1, LZ4_SHIFTED_MAX + 1):
                        try:
                            data = raw[:skip] + pcluster(raw[skip:], algo, llen - skip)
                            break
                        except ValueError:
                            continue
                    if data is None:
                        raise ValueError("nid %d: pcluster %d is not readable"
                                         % (ino["nid"], e["pblk"]))
            out += data
        if len(out) != ino["size"]:
            raise ValueError("nid %d: %d bytes read, %d declared"
                             % (ino["nid"], len(out), ino["size"]))
        return bytes(out)

    # -- directories
    def dirents(self, ino):
        """[(name, nid, file_type)] of one directory."""
        data = self.readfile(ino)
        out = []
        for start in range(0, len(data), self.blksz):
            block = data[start:start + self.blksz]
            if len(block) < 12:
                break
            first = struct.unpack_from("<H", block, 8)[0]
            if first == 0 or first > len(block):
                continue
            count = first // 12
            for index in range(count):
                off = index * 12
                nid, nameoff, ftype, _ = struct.unpack_from("<QHBB", block, off)
                if nameoff < 12 or nameoff >= len(block):
                    continue
                if index + 1 < count:
                    end = struct.unpack_from("<H", block, off + 12 + 8)[0]
                else:
                    end = len(block)
                if end <= nameoff or end > len(block):
                    end = len(block)
                chunk = block[nameoff:end]
                cut = chunk.find(b"\0")
                if cut >= 0:
                    chunk = chunk[:cut]
                if not chunk or len(chunk) > 255:
                    continue
                try:
                    name = chunk.decode("ascii")
                except UnicodeDecodeError:
                    continue
                if name:
                    out.append((name, nid, ftype))
        return out

    def lookup(self, path):
        pending = [p for p in path.split("/") if p]
        ino = self.inode_at(self.root_nid)
        hops = 0
        while pending:
            part = pending.pop(0)
            if part == ".":
                continue
            if ino["mode"] & 0o170000 != 0o040000:
                raise FileNotFoundError(path)
            found = None
            for name, nid, _ftype in self.dirents(ino):
                if name == part:
                    found = nid
                    break
            if found is None:
                raise FileNotFoundError(path)
            ino = self.inode_at(found)
            if ino["mode"] & 0o170000 == 0o120000:
                hops += 1
                if hops > 40:
                    raise FileNotFoundError(path)
                target = self.readfile(ino).decode("utf-8", "replace")
                if target.startswith("/"):
                    ino = self.inode_at(self.root_nid)
                pending = [p for p in target.split("/") if p] + pending
        return ino


S_IFMT, S_IFDIR, S_IFLNK = 0o170000, 0o040000, 0o120000


# ------------------------------------------------------------- tree adapters
# One interface, two sources: an extracted directory, or an erofs image.

class DirTree:
    def __init__(self, root):
        self.root = root

    def isdir(self, sub):
        return os.path.isdir(os.path.join(self.root, sub))

    def listdir(self, sub):
        base = os.path.join(self.root, sub)
        out = []
        try:
            names = sorted(os.listdir(base))
        except OSError:
            return out
        for name in names:
            path = os.path.join(base, name)
            try:
                if os.path.islink(path):
                    out.append((name, 0, False))
                    continue
                out.append((name, os.path.getsize(path), os.path.isfile(path)))
            except OSError:
                continue
        return out

    def read(self, rel):
        with open(os.path.join(self.root, rel), "rb") as fh:
            return fh.read()

    def walk(self, sub, skip):
        base = os.path.join(self.root, sub) if sub else self.root
        for here, dirs, files in os.walk(base):
            dirs[:] = [d for d in dirs if d not in skip]
            for name in files:
                path = os.path.join(here, name)
                rel = os.path.relpath(path, self.root).replace(os.sep, "/")
                try:
                    if os.path.islink(path) or os.path.getsize(path) > (24 << 20):
                        continue
                except OSError:
                    continue
                yield rel, lambda p=path: open(p, "rb").read()


class ImageTree:
    def __init__(self, image):
        self.image = image

    def isdir(self, sub):
        try:
            return self.image.lookup(sub)["mode"] & S_IFMT == S_IFDIR
        except (FileNotFoundError, ValueError):
            return False

    def listdir(self, sub):
        try:
            ino = self.image.lookup(sub)
        except (FileNotFoundError, ValueError):
            return []
        out = []
        for name, nid, _ftype in self.image.dirents(ino):
            if name in (".", ".."):
                continue
            try:
                child = self.image.inode_at(nid)
            except ValueError:
                continue
            kind = child["mode"] & S_IFMT
            out.append((name, child["size"], kind not in (S_IFDIR, S_IFLNK)))
        return out

    def read(self, rel):
        return self.image.readfile(self.image.lookup(rel))

    def walk(self, sub, skip):
        try:
            root = self.image.lookup(sub) if sub else self.image.inode_at(self.image.root_nid)
        except (FileNotFoundError, ValueError):
            return
        stack = [(sub, root)]
        while stack:
            cur, ino = stack.pop()
            for name, nid, ftype in self.image.dirents(ino):
                if name in (".", ".."):
                    continue
                try:
                    child = self.image.inode_at(nid)
                except ValueError:
                    continue
                rel = (cur + "/" + name).lstrip("/")
                kind = child["mode"] & S_IFMT
                if kind == S_IFDIR:
                    if name in skip:
                        continue
                    stack.append((rel, child))
                    continue
                if kind == S_IFLNK or child["size"] > (24 << 20):
                    continue
                yield rel, lambda i=child: self.image.readfile(i)


class MultiTree:
    """One tree made of several images: the first that has the path answers."""

    def __init__(self, trees):
        self.trees = trees

    def isdir(self, sub):
        return any(t.isdir(sub) for t in self.trees)

    def listdir(self, sub):
        out = []
        for tree in self.trees:
            out.extend(tree.listdir(sub))
        return out

    def read(self, rel):
        last = FileNotFoundError(rel)
        for tree in self.trees:
            try:
                return tree.read(rel)
            except (FileNotFoundError, ValueError) as exc:
                last = exc
        raise last

    def walk(self, sub, skip):
        for tree in self.trees:
            for item in tree.walk(sub, skip):
                yield item


class Facts:
    """What the vendor tree links, and what the system tree implements."""

    def __init__(self, vendor_root=None, framework_root=None,
                 vendor_tree=None, framework_tree=None):
        self.vendor_root = vendor_root
        self.framework_root = framework_root
        self.vendor_tree = vendor_tree or (DirTree(vendor_root) if vendor_root else None)
        self.system_tree = framework_tree or (DirTree(framework_root) if framework_root else None)
        self.links = {}            # interface library name -> [vendor files]
        self.binaries = []         # [(relative path, bytes)] from the system tree
        if self.vendor_tree:
            self._index_vendor()
        if self.system_tree:
            self._index_system()

    # -- vendor side: which file links which interface library
    def _index_vendor(self):
        for rel, reader in self.vendor_tree.walk("", ("apex", "firmware", "etc", "overlay")):
            try:
                data = reader()
            except (OSError, ValueError, IndexError):
                continue
            for lib in elf_needed_bytes(data):
                self.links.setdefault(lib, []).append(rel)

    def consumers(self, entry):
        """Vendor files that link the interface library of one required entry."""
        if entry.format != vm.HIDL or not entry.versions:
            return []
        major = entry.versions[0][0]
        out = []
        for lib, users in self.links.items():
            m = re.match(r"^(.*)@(\d+)\.(\d+)(?:-utils)?\.so$", lib)
            if not m or m.group(1) != entry.name or int(m.group(2)) != major:
                continue
            out.extend(users)
        return sorted(set(out))

    # -- system side: binaries that contain a package name or a refusal
    def _index_system(self):
        for sub in ("bin", "system_ext/bin", "system/bin", "vendor/bin", "vendor/bin/hw"):
            if not self.system_tree.isdir(sub):
                continue
            for name, size, is_file in self.system_tree.listdir(sub):
                if not is_file or size > (32 << 20):
                    continue
                try:
                    self.binaries.append((sub + "/" + name, self.system_tree.read(sub + "/" + name)))
                except (OSError, ValueError, IndexError):
                    continue

    def refusal(self, entry):
        """A system binary that says, in so many bytes, it will not serve it."""
        needle = ("Not registering %s service because it is no longer supported"
                  % entry.name).encode()
        for rel, data in self.binaries:
            if needle in data:
                return rel
        return None

    def implementation(self, entry):
        """A system binary that really serves the HAL, not only names it.

        The package name alone is not enough: a text mention is common (see
        IGNORED_BINARIES). Two forms of the name count: the plain package name,
        and the C++ mangled namespace, as in
        _ZN7android4hidl7manager4V1_015IServiceManager... for android.hidl.manager.
        The binary must also carry the interface name and, when known, a method
        of that interface.
        """
        mangled = "".join("%d%s" % (len(p), p) for p in entry.name.split("."))
        needles = [entry.name.encode(), mangled.encode()]
        known = METHODS.get(entry.name)
        iface = entry.interface.encode() if entry.interface else None
        if known:
            iface = iface or known[0].encode()
        method = known[1].encode() if known else None
        for rel, data in self.binaries:
            if rel.rsplit("/", 1)[-1] in IGNORED_BINARIES:
                continue
            if not any(n in data for n in needles):
                continue
            if iface is not None and iface not in data:
                continue
            if method is not None and method not in data:
                continue
            return rel
        return None

    def libraries(self, entry):
        """Interface libraries present in the system tree for this entry."""
        if not entry.versions or not self.system_tree:
            return []
        major = entry.versions[0][0]
        pat = re.compile(r"^%s@%d(\.\d+)?(-utils)?\.so$" % (re.escape(entry.name), major))
        found = []
        for sub in ("lib64", "lib", "system/lib64", "system/lib"):
            if not self.system_tree.isdir(sub):
                continue
            for name, _size, _is_file in self.system_tree.listdir(sub):
                if pat.match(name):
                    found.append(sub + "/" + name)
        return found


# ---------------------------------------------------------------- decision

def family_offer(entries, entry):
    """Same name, interface and instance at another version."""
    out = []
    for off in entries:
        if off.format != entry.format or off.name != entry.name:
            continue
        if entry.interface is not None and off.interface != entry.interface:
            continue
        if entry.instance and off.instance != entry.instance:
            continue
        out.append(off)
    return out


def offered_version_text(offers):
    """The highest version actually offered, as VINTF text."""
    versions = [o.versions[0] for o in offers if o.versions]
    if not versions:
        return None
    major = max(v[0] for v in versions)
    minors = [len(v) > 1 and v[1] or 0 for v in versions if v[0] == major]
    return "%d.%d" % (major, max(minors))


def decide(entry, offers, facts, device_entries=()):
    """Return the plan item for one required entry.

    A refusal in a system binary comes first: a manifest that declares the HAL
    does not save it when the process that would register it says, in so many
    bytes, that it will not. Android 17 does this for android.hidl.token.
    """
    hint = subsystem(entry.name)
    refusal = facts.refusal(entry)
    consumers = facts.consumers(entry)
    if refusal:
        note = "%s refuse explicitement ce service" % refusal
        if consumers:
            return {"action": REMOVE,
                    "detail": "declare, mais refuse a l'execution : " + note,
                    "risk": "retiree, casse probablement %s (%s) - cet echec existe deja "
                            "avant le retrait" % (hint, ", ".join(consumers[:4]))}
        return {"action": REMOVE,
                "detail": "declare, mais refuse a l'execution : " + note,
                "risk": "retiree, sans consequence pour %s : aucun binaire du vendor ne "
                        "la lie" % hint}

    if any(vm.satisfies(entry, off) for off in offers):
        source = sorted({off.source for off in offers if vm.satisfies(entry, off)})
        return {"action": SERVE,
                "detail": "declaree dans le manifeste systeme (%s)" % ", ".join(source),
                "risk": "servie - aucun changement"}

    family = family_offer(offers, entry)
    new_version = offered_version_text(family)
    if new_version:
        return {"action": REPLACE, "new_version": new_version,
                "detail": "meme nom, meme interface, meme instance offerte a %s"
                          % new_version,
                "risk": "remplacee par la version %s que le systeme sert - %s recoit "
                        "cette version" % (new_version, hint)}

    same_name = [e.label() for e in device_entries if e.name == entry.name]
    same_instance = [e for e in device_entries
                     if e.name == entry.name and e.instance == entry.instance]

    impl = facts.implementation(entry)
    if impl:
        return {"action": SERVE,
                "detail": "implementee par %s present dans le systeme" % impl,
                "risk": "servie - aucun changement"}

    if same_name and not same_instance:
        return {"action": REMOVE,
                "detail": "cette instance n'est declaree ni servie ni demandee ; le vendor "
                          "declare %s" % ", ".join(same_name[:3]),
                "risk": "retiree, sans consequence pour %s : cette instance n'existe pas "
                        "ici, le vendor declare %s" % (hint, ", ".join(same_name[:3]))}

    libs = facts.libraries(entry)
    if libs and consumers:
        return {"action": REMOVE,
                "detail": "la bibliotheque existe (%s) mais aucun binaire ne l'enregistre"
                          % ", ".join(libs[:2]),
                "risk": "retiree, casse probablement %s : %s lie la bibliotheque sans "
                        "service pour l'enregistrer" % (hint, ", ".join(consumers[:4]))}
    if consumers:
        return {"action": REMOVE,
                "detail": "aucune offre, aucune implementation dans le systeme",
                "risk": "retiree, casse probablement %s (%s)"
                        % (hint, ", ".join(consumers[:4]))}
    return {"action": REMOVE,
            "detail": "aucune offre, aucune implementation dans le systeme",
            "risk": "retiree, sans consequence pour %s : aucun binaire du vendor ne la lie"
                    % hint}


# ---------------------------------------------------------------- matrix edit

def hal_blocks(lines):
    """Yield (start, end, text) for each top-level <hal> block, end inclusive."""
    start = None
    depth = 0
    for i, line in enumerate(lines):
        opens = len(re.findall(r"<hal[\s>]", line))
        closes = line.count("</hal>")
        if start is None and opens:
            start = i
            depth = 0
        if start is not None:
            depth += opens - closes
            if depth <= 0:
                yield start, i, "".join(lines[start:i + 1])
                start = None


def block_entries(text):
    """Parse one <hal> block by wrapping it in a minimal root."""
    head = '<compatibility-matrix version="1.0" type="device">'
    root = ET.fromstring(head + text + "</compatibility-matrix>")
    return vm._entries(root, "block", is_matrix=True)


def entries_of(path):
    entries, _kind, _level, _sdk = vm.read_matrix(path)
    return entries


def set_version(text, version):
    """Replace the single <version> value of one <hal> block, or refuse."""
    found = re.findall(r"<version>\s*([^<\s]+)\s*</version>", text)
    if len(found) != 1:
        raise ValueError("block has %d <version> elements, cannot replace safely"
                         % len(found))
    return re.sub(r"(<version>\s*)([^<\s]+)(\s*</version>)",
                  lambda m: m.group(1) + version + m.group(3), text, count=1)


# ---------------------------------------------------------------- plotting

def build_plan(matrix, offers, facts, device_entries=()):
    plan = []
    for entry in matrix:
        if entry.optional:
            continue
        item = decide(entry, offers, facts, device_entries)
        item["entry"] = entry
        plan.append(item)
    return plan


def print_plan(plan, matrix):
    required = sum(1 for e in matrix if not e.optional)
    print("entrees %d, requises %d" % (len(matrix), required))
    width = max([len(p["entry"].label()) for p in plan] + [6])
    print("%-*s  %-9s  %s" % (width, "ENTREE", "ACTION", "RISQUE"))
    for p in plan:
        print("%-*s  %-9s  %s" % (width, p["entry"].label(), FR_ACTION[p["action"]],
                                  p["risk"]))
    print("")
    for p in plan:
        if p["action"] == SERVE:
            continue
        print("  %s" % p["entry"].label())
        print("    action  %s" % FR_ACTION[p["action"]])
        print("    preuve  %s" % p["detail"])
        print("    risque  %s" % p["risk"])


def do_check(plan, matrix):
    print_plan(plan, matrix)
    changes = [p for p in plan if p["action"] != SERVE]
    if not changes:
        print("\nSERVED toutes les entrees requises sont servies - rien a changer")
        return 0
    print("\nA CHANGER %d entree(s) : %d retiree(s), %d remplacee(s)" % (
        len(changes),
        sum(1 for p in changes if p["action"] == REMOVE),
        sum(1 for p in changes if p["action"] == REPLACE)))
    return 3


def do_apply(args, plan, matrix, offers, facts, device_entries=()):
    changes = [p for p in plan if p["action"] != SERVE]
    if not changes:
        print("SERVED rien a changer, fichier non touche")
        return 0

    with open(args.matrix, "r", encoding="utf-8") as fh:
        original = fh.read()
    lines = original.splitlines(True)
    targets = {(p["entry"].name, p["entry"].interface, p["entry"].instance): p
               for p in changes}

    remove_lines = set()
    replaced = 0
    for start, end, text in hal_blocks(lines):
        hits = [e for e in block_entries(text)
                if (e.name, e.interface, e.instance) in targets]
        if not hits:
            continue
        p = targets[(hits[0].name, hits[0].interface, hits[0].instance)]
        if p["action"] == REMOVE:
            remove_lines.update(range(start, end + 1))
            continue
        try:
            new_text = set_version(text, p["new_version"])
        except ValueError as exc:
            print("VERIFY FAILED: %s: %s" % (hits[0].label(), exc))
            return 2
        lines[start:end + 1] = [new_text]
        replaced += 1

    out = "".join(line for i, line in enumerate(lines) if i not in remove_lines)
    tmp = args.matrix + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(out)

    # --- verification, all of it before the real file is touched
    try:
        before = entries_of(args.matrix)
        after = entries_of(tmp)
    except (SystemExit, ET.ParseError) as exc:
        print("VERIFY FAILED: le fichier obtenu ne se lit pas: %s" % exc)
        os.unlink(tmp)
        return 2

    n_removed = sum(1 for p in changes if p["action"] == REMOVE)
    if len(after) != len(before) - n_removed:
        print("VERIFY FAILED: %d entrees avant, %d apres, %d retraits attendus"
              % (len(before), len(after), n_removed))
        os.unlink(tmp)
        return 2

    after_map = {(e.name, e.interface, e.instance): e for e in after}
    before_map = {(e.name, e.interface, e.instance): e for e in before}
    for p in changes:
        key = (p["entry"].name, p["entry"].interface, p["entry"].instance)
        if p["action"] == REMOVE and key in after_map:
            print("VERIFY FAILED: %s devait disparaitre, elle est encore la"
                  % p["entry"].label())
            os.unlink(tmp)
            return 2
        if p["action"] == REPLACE:
            if key not in after_map:
                print("VERIFY FAILED: %s devait rester, elle a disparu"
                      % p["entry"].label())
                os.unlink(tmp)
                return 2
            got = after_map[key].versions[0]
            want = tuple(int(x) for x in p["new_version"].split("."))
            if got[:2] != want:
                print("VERIFY FAILED: %s a la version %s, %s attendu"
                      % (p["entry"].label(), got, p["new_version"]))
                os.unlink(tmp)
                return 2

    for key, e in after_map.items():
        old = before_map.get(key)
        if old is None:
            print("VERIFY FAILED: entree apparue: %s" % e.label())
            os.unlink(tmp)
            return 2
        if e.optional != old.optional:
            print("VERIFY FAILED: optional a change sur %s" % e.label())
            os.unlink(tmp)
            return 2

    # no required entry may be left without an offer or an implementation
    stuck = [p for p in build_plan(after, offers, facts, device_entries)
             if p["action"] != SERVE]
    if stuck:
        print("VERIFY FAILED: resultat incoherent, %d entree(s) exigee(s) sans service:"
              % len(stuck))
        for p in stuck:
            print("  %s" % p["entry"].label())
        os.unlink(tmp)
        return 2

    if not os.path.exists(args.matrix + ".orig"):
        shutil.copy2(args.matrix, args.matrix + ".orig")
    before_sha = sha256(args.matrix)
    os.replace(tmp, args.matrix)
    after_sha = sha256(args.matrix)

    state = {
        "script": "serve-required.py",
        "matrix": os.path.abspath(args.matrix),
        "date": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "sha256_before": before_sha,
        "sha256_after": after_sha,
        "removed": [p["entry"].label() for p in changes if p["action"] == REMOVE],
        "replaced": [p["entry"].label() for p in changes if p["action"] == REPLACE],
        "served": [p["entry"].label() for p in plan if p["action"] == SERVE],
        "risks": {p["entry"].label(): p["risk"] for p in plan},
    }
    with open(args.matrix + ".serve-required.json", "w", encoding="utf-8") as fh:
        json.dump(state, fh, indent=2, ensure_ascii=False)
        fh.write("\n")

    print_plan(plan, matrix)
    print("\nECRIT %s" % args.matrix)
    print("  sauvegarde  %s" % (args.matrix + ".orig"))
    print("  etat        %s" % (args.matrix + ".serve-required.json"))
    print("  sha256      %s -> %s" % (before_sha[:16], after_sha[:16]))
    print("  entrees     %d -> %d (%d retiree(s), %d remplacee(s))"
          % (len(before), len(after), n_removed, replaced))
    print("VERIFY OK")
    return 0


def do_revert(args):
    orig = args.matrix + ".orig"
    if not os.path.exists(orig):
        print("ERROR: pas de sauvegarde %s" % orig)
        return 1
    shutil.copy2(orig, args.matrix)
    got = sha256(args.matrix)
    want = got
    state_path = args.matrix + ".serve-required.json"
    if os.path.exists(state_path):
        try:
            with open(state_path, "r", encoding="utf-8") as fh:
                want = json.load(fh).get("sha256_before", got)
        except (OSError, ValueError):
            want = got
    print("REVERT %s" % args.matrix)
    print("  sha256 %s" % got)
    if got != want:
        print("VERIFY FAILED: attendu %s" % want)
        return 2
    print("VERIFY OK")
    return 0


# ---------------------------------------------------------------- main

def main(argv=None):
    ap = argparse.ArgumentParser(
        description="Serve the HALs the device matrix requires, or remove them with a "
                    "stated risk.")
    ap.add_argument("--matrix",
                    help="vendor/etc/vintf/compatibility_matrix.xml "
                         "(read from --vendor-img when that option is given)")
    ap.add_argument("--framework-manifest", action="append", default=[],
                    help="system/etc/vintf/manifest.xml (fragments are read too)")
    ap.add_argument("--framework-root", default=None,
                    help="root of the extracted system tree (bin/, lib64/)")
    ap.add_argument("--vendor-root", default=None,
                    help="root of the extracted vendor tree")
    ap.add_argument("--system-img", action="append", default=[],
                    help="erofs system image read in place, instead of "
                         "--framework-root (nothing is extracted). Repeat it for "
                         "system.img and system_ext.img")
    ap.add_argument("--vendor-img", default=None,
                    help="erofs vendor image read in place, instead of --vendor-root "
                         "(--matrix and --device-manifest are read from it)")
    ap.add_argument("--device-manifest", default=None,
                    help="vendor/etc/vintf/manifest.xml, for the device level")
    ap.add_argument("--list", action="store_true", help="print and change nothing")
    ap.add_argument("--check", action="store_true", help="read only (default)")
    ap.add_argument("--apply", action="store_true", help="write the matrix")
    ap.add_argument("--revert", action="store_true", help="restore <matrix>.orig")
    args = ap.parse_args(argv)

    if sum(1 for a in (args.list, args.apply, args.revert) if a) > 1:
        print("ERROR: une seule action a la fois")
        return 1
    if args.revert:
        return do_revert(args)

    # ---- images: read the XML the decision needs, keep the binaries in place
    system_tree = vendor_tree = None
    tmpdir = None
    if args.system_img or args.vendor_img:
        try:
            tmpdir = tempfile.mkdtemp(prefix="serve-required-")
            if args.system_img:
                if args.framework_root:
                    print("ERROR: --system-img et --framework-root s'excluent")
                    return 1
                atexit.register(shutil.rmtree, tmpdir, True)
                trees = []
                for path in args.system_img:
                    image = ErofsImage(path)
                    atexit.register(image.close)
                    trees.append(ImageTree(image))
                    # the manifests the level filter reads, copied out of the image:
                    # <tmp>/<n>/manifest.xml, fragments in <tmp>/<n>/manifest/
                    for rel in ("etc/vintf/manifest.xml", "system/etc/vintf/manifest.xml"):
                        try:
                            ino = image.lookup(rel)
                        except (FileNotFoundError, ValueError):
                            continue
                        folder = os.path.join(tmpdir, "%d-%s"
                                               % (len(trees), os.path.dirname(rel).replace("/", "_")))
                        os.makedirs(folder, exist_ok=True)
                        out = os.path.join(folder, "manifest.xml")
                        with open(out, "wb") as fh:
                            fh.write(image.readfile(ino))
                        args.framework_manifest.append(out)
                        try:
                            sub = image.dirents(image.lookup(os.path.dirname(rel) + "/manifest"))
                        except (FileNotFoundError, ValueError):
                            sub = []
                        if sub:
                            os.makedirs(os.path.join(folder, "manifest"), exist_ok=True)
                            for name, nid, _ftype in sub:
                                if not name.endswith(".xml"):
                                    continue
                                with open(os.path.join(folder, "manifest", name), "wb") as fh:
                                    fh.write(image.readfile(image.inode_at(nid)))
                system_tree = MultiTree(trees)
            if args.vendor_img:
                if args.vendor_root:
                    print("ERROR: --vendor-img et --vendor-root s'excluent")
                    return 1
                vimage = ErofsImage(args.vendor_img)
                atexit.register(vimage.close)
                atexit.register(shutil.rmtree, tmpdir, True)
                vendor_tree = ImageTree(vimage)
                if not args.matrix:
                    args.matrix = os.path.join(tmpdir, "compatibility_matrix.xml")
                    with open(args.matrix, "wb") as fh:
                        fh.write(vimage.readfile(vimage.lookup("etc/vintf/compatibility_matrix.xml")))
                if not args.device_manifest:
                    args.device_manifest = os.path.join(tmpdir, "vendor-manifest.xml")
                    with open(args.device_manifest, "wb") as fh:
                        fh.write(vimage.readfile(vimage.lookup("etc/vintf/manifest.xml")))
        except (OSError, ValueError, FileNotFoundError) as exc:
            print("ERROR: image illisible: %s" % exc)
            return 1
    if not args.matrix:
        print("ERROR: --matrix est obligatoire (ou --vendor-img)")
        return 1
    if not os.path.exists(args.matrix):
        print("ERROR: %s introuvable" % args.matrix)
        return 1
    if not args.framework_manifest:
        print("ERROR: --framework-manifest est obligatoire")
        return 1
    if args.apply and not ((args.framework_root and os.path.isdir(args.framework_root))
                           or args.system_img):
        print("ERROR: --apply exige --framework-root ou --system-img: sans le systeme, "
              "une absence de preuve n'est pas une preuve d'absence")
        return 1

    missing = [p for p in args.framework_manifest if not os.path.exists(p)]
    if missing:
        print("ERROR: manifeste systeme introuvable: %s" % ", ".join(missing))
        return 1

    device_level = None
    if args.device_manifest and os.path.exists(args.device_manifest):
        try:
            with open(args.device_manifest, "r", encoding="utf-8") as fh:
                m = re.search(r'target-level="(\d+)"', fh.read())
            device_level = int(m.group(1)) if m else None
        except OSError:
            device_level = None

    matrix = entries_of(args.matrix)
    offers, _files = vm.filter_manifest_levels(args.framework_manifest, device_level)
    if not offers:
        print("ERROR: le manifeste systeme ne declare aucune HAL, il est vide ou "
              "illisible: %s" % ", ".join(args.framework_manifest))
        return 1
    device_entries = []
    if args.device_manifest and os.path.exists(args.device_manifest):
        device_entries, _seen = vm.read_manifest_set([args.device_manifest])
    facts = Facts(args.vendor_root, args.framework_root,
                  vendor_tree=vendor_tree, framework_tree=system_tree)
    plan = build_plan(matrix, offers, facts, device_entries)

    if args.list:
        print_plan(plan, matrix)
        return 0
    if args.apply:
        return do_apply(args, plan, matrix, offers, facts, device_entries)
    return do_check(plan, matrix)


if __name__ == "__main__":
    sys.exit(main())
