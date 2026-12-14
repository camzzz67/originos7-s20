#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0
"""
Check that an EROFS image can be read by the *staging* EROFS driver of
Linux 4.19 (drivers/staging/erofs, EROFS_VERSION "1.0pre1").

This driver is the one that ships in the Samsung 4.19 kernel of the
Exynos 990 (x1s) device. It is NOT the final EROFS format:

  * it reads the superblock at offset 1024 and *ignores* feature_incompat
    (that field is reserved2[] in 4.19), so an image built for a newer
    kernel mounts and then misbehaves or fails on the first read;
  * it only accepts on-disk inode data mappings 0 (plain), 1 (VLE
    compressed) and 2 (plain + inline); mapping 3 (compressed, compact
    indexes) returns -EIO "unknown data mapping mode";
  * sbi->clusterbits is hardcoded to 12, so compressed clusters must be
    4096 bytes;
  * it has no LZMA support (CONFIG_EROFS_FS_ZIP_LZMA does not exist in
    4.19), and no 0padding / COMPR_CFGS / fragments / dedupe / 48-bit.

Usage:
  erofs_check_419.py --image system.img --config .config [--verbose]

Exit status: 0 = the 4.19 staging driver can read it, 1 = it cannot,
2 = the check itself could not run (missing file, bad arguments).
"""

import argparse
import gzip
import struct
import sys

EROFS_SUPER_MAGIC = 0xE0F5E1E2
SUPER_OFFSET = 1024
BLOCK = 4096

# On-disk inode data layouts (final format, include/uapi/linux/erofs_fs.h)
FLAT_PLAIN = 0
COMPRESSED_FULL = 1
FLAT_INLINE = 2
COMPRESSED_COMPACT = 3

# 4.19 drivers/staging/erofs/erofs_fs.h: datamapping >= EROFS_INODE_LAYOUT_MAX (3)
MAX_419_DATALAYOUT = 3

# feature_incompat bits (final format)
INCOMPAT_NAMES = [
    (0x00000001, "LZ4_0PADDING"),
    (0x00000002, "COMPR_CFGS/BIG_PCLUSTER"),
    (0x00000004, "CHUNKED_FILE"),
    (0x00000008, "DEVICE_TABLE/COMPR_HEAD2"),
    (0x00000010, "ZTAILPACKING"),
    (0x00000020, "FRAGMENTS/DEDUPE"),
    (0x00000040, "XATTR_PREFIXES"),
    (0x00000080, "48BIT"),
    (0x00000100, "METABOX"),
]

# Compression algorithm bitmap at superblock offset 84 (available_compr_algs)
ALG_LZ4 = 0x1
ALG_LZMA = 0x2


def incompat_str(bits):
    names = [n for bit, n in INCOMPAT_NAMES if bits & bit]
    rest = bits & ~sum(bit for bit, _ in INCOMPAT_NAMES)
    if rest:
        names.append("unknown(%#x)" % rest)
    return ", ".join(names) if names else "none"


def read_config(path):
    """Parse a kernel .config (possibly gzip-compressed). Returns dict."""
    f = gzip.open(path, "rt") if path.endswith(".gz") else open(path, "r")
    cfg = {}
    with f:
        for line in f:
            line = line.strip()
            if line.startswith("CONFIG_") and "=" in line:
                k, v = line.split("=", 1)
                cfg[k] = v.strip('"')
            elif line.startswith("# CONFIG_") and line.endswith(" is not set"):
                cfg[line[2:-11]] = "n"
    return cfg


class Inode:
    __slots__ = ("nid", "fmt", "version", "datalayout", "xattr_icount",
                 "mode", "nb", "size", "i_u", "off", "isize", "xattr_size")

    def __init__(self, nid, fmt, xattr_icount, mode, nb, size, i_u, off):
        self.nid = nid
        self.fmt = fmt
        self.version = fmt & 1
        self.datalayout = (fmt >> 1) & 0x7
        self.xattr_icount = xattr_icount
        self.mode = mode
        self.nb = nb
        self.size = size
        self.i_u = i_u
        self.off = off
        self.isize = 32 if self.version == 0 else 64
        self.xattr_size = 0 if xattr_icount == 0 else 12 + 4 * (xattr_icount - 1)

    @property
    def is_dir(self):
        return (self.mode & 0o170000) == 0o040000


class Image:
    def __init__(self, path):
        self.path = path
        self.data = open(path, "rb").read()
        o = SUPER_OFFSET
        sb = self.data
        self.magic = struct.unpack_from("<I", sb, o)[0]
        self.checksum = struct.unpack_from("<I", sb, o + 4)[0]
        self.feature_compat = struct.unpack_from("<I", sb, o + 8)[0]
        self.blkszbits = sb[o + 12]
        self.sb_extslots = sb[o + 13]
        self.root_nid = struct.unpack_from("<H", sb, o + 14)[0]
        self.inos = struct.unpack_from("<Q", sb, o + 16)[0]
        self.blocks = struct.unpack_from("<I", sb, o + 36)[0]
        self.meta_blkaddr = struct.unpack_from("<I", sb, o + 40)[0]
        self.xattr_blkaddr = struct.unpack_from("<I", sb, o + 44)[0]
        self.feature_incompat = struct.unpack_from("<I", sb, o + 80)[0]
        # offset 84 is a union: available_compr_algs only when COMPR_CFGS is
        # set, otherwise lz4_max_distance of the legacy layout (0xffff).
        self.u1 = struct.unpack_from("<H", sb, o + 84)[0]
        self.compr_algs = (self.u1 if self.feature_incompat & 0x2 else None)
        # 4.19 reads build_time at 24, blocks at 36, meta at 40: same offsets
        # as epoch/blocks_lo/meta_blkaddr in the final format.
        self.rootnid_8b = struct.unpack_from("<Q", sb, o + 112)[0]

    def inode(self, nid):
        off = self.meta_blkaddr * BLOCK + nid * 32
        if off + 64 > len(self.data):
            raise ValueError("nid %d outside image (offset %d)" % (nid, off))
        fmt, xc, mode, nb = struct.unpack_from("<HHHH", self.data, off)
        if fmt & 1:  # 64-byte extended inode
            size = struct.unpack_from("<Q", self.data, off + 8)[0]
        else:
            size = struct.unpack_from("<I", self.data, off + 8)[0]
        i_u = struct.unpack_from("<I", self.data, off + 16)[0]
        return Inode(nid, fmt, xc, mode, nb, size, i_u, off)

    def _block(self, index):
        """Return bytes of the logical block `index` of an uncompressed inode."""
        raise NotImplementedError

    def inode_block(self, ino, index):
        nblocks = (ino.size + BLOCK - 1) // BLOCK
        if ino.datalayout == FLAT_INLINE and index == nblocks - 1:
            # inline tail: stored right after the inode and its xattrs, in
            # the metadata area (may cross a block boundary)
            start = ino.off + ino.isize + ino.xattr_size
            tail = self.data[start:start + (ino.size - index * BLOCK)]
            return tail + b"\0" * (BLOCK - len(tail))
        start = (ino.i_u + index) * BLOCK
        return self.data[start:start + BLOCK]

    def dirents(self, ino):
        """Yield (name, nid) for a directory inode."""
        if ino.datalayout == COMPRESSED_FULL or ino.datalayout > 2:
            return
        nblocks = (ino.size + BLOCK - 1) // BLOCK
        for b in range(nblocks):
            blk = self.inode_block(ino, b)
            if len(blk) < 12:
                return
            nameoff0 = struct.unpack_from("<H", blk, 8)[0]
            if nameoff0 < 12 or nameoff0 > BLOCK or nameoff0 % 12:
                return
            count = nameoff0 // 12
            nameoffs = []
            for i in range(count):
                if 12 * i + 12 > len(blk):
                    return
                nid = struct.unpack_from("<Q", blk, 12 * i)[0]
                nameoffs.append((struct.unpack_from("<H", blk, 12 * i + 8)[0], nid))
            for i, (noff, nid) in enumerate(nameoffs):
                end = nameoffs[i + 1][0] if i + 1 < count else len(blk)
                name = blk[noff:end].split(b"\0", 1)[0]
                yield name, nid


class Stats:
    def __init__(self):
        self.seen = set()
        self.layouts = {}
        self.versions = {}
        self.layout_bad = []
        self.nlink1_bad = []
        self.xattrs = 0
        self.compressed = 0
        self.read_error = None


def walk(img, st, errors, verbose):
    stack = [img.root_nid]
    while stack:
        nid = stack.pop()
        if nid in st.seen:
            continue
        st.seen.add(nid)
        try:
            ino = img.inode(nid)
        except (ValueError, struct.error) as e:
            errors.append("nid %d: %s" % (nid, e))
            continue
        st.layouts[ino.datalayout] = st.layouts.get(ino.datalayout, 0) + 1
        st.versions[ino.version] = st.versions.get(ino.version, 0) + 1
        if ino.xattr_icount:
            st.xattrs += 1
        if ino.datalayout == COMPRESSED_FULL:
            st.compressed += 1
        if verbose:
            print("  nid %-8d mode %06o size %-8d fmt %#06x version %d "
                  "datalayout %d xattr_icount %d"
                  % (nid, ino.mode, ino.size, ino.fmt, ino.version,
                     ino.datalayout, ino.xattr_icount))
        if ino.datalayout > COMPRESSED_FULL and ino.datalayout != FLAT_INLINE:
            st.layout_bad.append((nid, ino.mode, ino.datalayout))
        if ino.version == 0 and (ino.fmt & 0x10):
            st.nlink1_bad.append((nid, ino.is_dir))
        if ino.is_dir and ino.datalayout <= 2:
            try:
                for name, child in img.dirents(ino):
                    if name in (b".", b".."):
                        continue
                    if child:
                        stack.append(child)
            except Exception as e:  # malformed directory: report, keep going
                st.read_error = "nid %d: cannot read directory: %s" % (nid, e)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--image", required=True)
    ap.add_argument("--config", required=True,
                    help="kernel .config (or .config.gz) of the kernel that "
                         "will mount this image")
    ap.add_argument("--verbose", action="store_true",
                    help="print every inode found")
    args = ap.parse_args()

    try:
        img = Image(args.image)
        cfg = read_config(args.config)
    except (OSError, struct.error) as e:
        print("EROFS-CHECK: cannot run: %s" % e)
        return 2

    errors, warnings = [], []

    # ---- superblock -------------------------------------------------------
    if img.magic != EROFS_SUPER_MAGIC:
        errors.append("bad magic %#x at offset %d (expected %#x)"
                      % (img.magic, SUPER_OFFSET, EROFS_SUPER_MAGIC))
    if img.blkszbits != 12:
        errors.append("blkszbits %d: 4.19 needs blkszbits == PAGE_SHIFT == 12 "
                      "(4 KiB blocks)" % img.blkszbits)
    if img.sb_extslots:
        warnings.append("superblock extension slots = %d" % img.sb_extslots)
    if img.feature_incompat:
        errors.append(
            "feature_incompat = %#x (%s): 4.19 has no feature_incompat field "
            "(reserved2[]) and ignores it; the image is in the >= 5.4 layout"
            % (img.feature_incompat, incompat_str(img.feature_incompat)))
    if img.feature_compat:
        warnings.append("feature_compat = %#x ignored by 4.19 (harmless)"
                        % img.feature_compat)
    if img.compr_algs is not None and img.compr_algs & ~ALG_LZ4:
        errors.append("compression algorithm bitmap %#x: 4.19 has LZ4 only "
                      "(no CONFIG_EROFS_FS_ZIP_LZMA, no zstd)" % img.compr_algs)
    elif img.compr_algs is None and img.u1 not in (0, 0xFFFF):
        errors.append("lz4_max_distance = %d: 4.19 decodes LZ4 with a fixed "
                      "64 KiB window" % img.u1)
    if img.rootnid_8b and img.feature_incompat & 0x80:
        errors.append("48-bit root nid %#x: 4.19 reads a 16-bit root_nid"
                      % img.rootnid_8b)
    if img.root_nid == 0:
        errors.append("root_nid 0")

    # ---- kernel config ----------------------------------------------------
    erofs = cfg.get("CONFIG_EROFS_FS", "n")
    if erofs != "y":
        errors.append("CONFIG_EROFS_FS=%s: the kernel has no EROFS driver%s"
                      % (erofs, "" if erofs != "m" else
                         " (a module cannot be loaded before first-stage init "
                         "mounts /system)"))
    zip_enabled = cfg.get("CONFIG_EROFS_FS_ZIP", "n") == "y"
    lzma_enabled = cfg.get("CONFIG_EROFS_FS_ZIP_LZMA", "n") == "y"
    xattr = cfg.get("CONFIG_EROFS_FS_XATTR", "n") == "y"
    security = cfg.get("CONFIG_EROFS_FS_SECURITY", "n") == "y"
    cluster_limit = int(cfg.get("CONFIG_EROFS_FS_CLUSTER_PAGE_LIMIT", "1") or 1)
    if lzma_enabled:
        warnings.append("CONFIG_EROFS_FS_ZIP_LZMA is not a 4.19 symbol; "
                        "ignore it")

    # ---- inode tree -------------------------------------------------------
    st = Stats()
    walk(img, st, errors, args.verbose)
    if st.read_error:
        errors.append(st.read_error)

    if st.layout_bad:
        sample = ", ".join(str(n) for n, _, _ in st.layout_bad[:5])
        layout = st.layout_bad[0][2]
        errors.append(
            "%d inode(s) use data layout %d (compacted indexes), e.g. nid %s: "
            "the 4.19 driver only knows 0/1/2 and returns -EIO 'unknown data "
            "mapping mode' (drivers/staging/erofs/inode.c)"
            % (len(st.layout_bad), layout, sample))

    if st.nlink1_bad:
        sample = ", ".join(str(n) for n, _ in st.nlink1_bad[:5])
        errors.append(
            "%d compact inode(s) set i_format bit 4 (NLINK_1/DOT_OMITTED), "
            "e.g. nid %s: 4.19 reads that field as i_nlink"
            % (len(st.nlink1_bad), sample))

    # compressed inodes and their requirements
    if st.compressed and not zip_enabled:
        errors.append("%d compressed inode(s) but CONFIG_EROFS_FS_ZIP is not y"
                      % st.compressed)
    if zip_enabled and cluster_limit < 1:
        errors.append("CONFIG_EROFS_FS_CLUSTER_PAGE_LIMIT must be >= 1")
    if not xattr and st.xattrs:
        errors.append("%d inode(s) carry inline xattrs but "
                      "CONFIG_EROFS_FS_XATTR is not y (SELinux labels would "
                      "be dropped)" % st.xattrs)
    # An image whose labels the kernel ignores cannot boot: init execs
    # app_process64 as a generic label and SELinux refuses it. A warning is not
    # enough here, because the zip would look complete.
    elif st.xattrs and not security:
        errors.append("CONFIG_EROFS_FS_SECURITY is not y: the image carries "
                      "security.selinux xattrs and the kernel ignores them, "
                      "so every file takes a generic label")

    # ---- report -----------------------------------------------------------
    print("EROFS 4.19 compatibility check")
    print("  image          : %s (%d bytes, %d blocks)"
          % (args.image, len(img.data), img.blocks))
    print("  config         : %s" % args.config)
    print("  kernel         : CONFIG_EROFS_FS=%s ZIP=%s ZIP_LZMA=%s "
          "CLUSTER_PAGE_LIMIT=%d"
          % (erofs, cfg.get("CONFIG_EROFS_FS_ZIP", "n"),
             cfg.get("CONFIG_EROFS_FS_ZIP_LZMA", "n"), cluster_limit))
    print("  superblock     : magic %#x blkszbits %d feature_compat %#x "
          "feature_incompat %#x" % (img.magic, img.blkszbits,
                                    img.feature_compat, img.feature_incompat))
    print("  inodes walked  : %d  (layouts %s, inode versions %s)"
          % (len(st.seen), st.layouts, st.versions))
    for w in warnings:
        print("  WARN: %s" % w)
    for e in errors:
        print("  FAIL: %s" % e)
    if errors:
        print("RESULT: FAIL - this image will not boot on a 4.19 kernel")
        return 1
    print("RESULT: OK - the 4.19 staging driver can read this image")
    return 0


if __name__ == "__main__":
    sys.exit(main())
