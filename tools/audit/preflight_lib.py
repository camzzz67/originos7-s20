import gzip
import hashlib
import io
import lzma
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile

ZIP, IMAGES, REPO = sys.argv[1], sys.argv[2], sys.argv[3]

MIB = 1024 * 1024
SUPER_DEVICE_BYTES = 9437184000
GROUP_MARGIN_MIN = 64 * MIB
EXPECTED_LLNDK = "202604"
EXPECTED_SDK = "37"
EXPECTED_VNDK = "30"
EXPECTED_BRAND = "for x1s by tt:@flobrg59"
FULL_BRAND = "Origin OS 7 " + EXPECTED_BRAND
ACCEPTED_BRAND_MARKERS = (
    EXPECTED_BRAND,
    FULL_BRAND,
    "Origin OS 7 for S20 by camzzz | TikTok: flobrg59",
    "Ported by camzzz - TikTok: flobrg59",
)
BRAND_KEYS = (
    "ro.camzzz.rom",
    "ro.build.display.id",
    "ro.mi.os.version.incremental",
    "ro.vivo.os.version.incremental",
)
STAGED_TREES = {}
STAGED_IMAGES = {}
REQUIRED_PARTS = ("system", "system_ext", "product", "vendor", "odm")
UPDATE_BINARY_FALLBACK_SHA = "e2feb4d788f130934cf5d7047976372b086a9715cc85f1eee7b0fbfe4d08cd36"
INSTALLER_SCRIPTS = (
    ("META-INF/com/google/android/update-binary", "assets/update-binary", False),
    ("install-logical.sh", "assets/install-logical.sh", False),
    ("check-super.sh", "assets/check-super.sh", True),
)
# The unchanged published v6 zip was built before the FORMAT=1 installer chain
# landed on main.  Control 8 accepts those exact three released scripts so the
# untouched v6 release keeps its preflight verdict; any other mismatch fails.
LEGACY_V6_INSTALLER_SHA256 = {
    "META-INF/com/google/android/update-binary": "c5d21e025f58a715dd2ca24768bdd6d1af75c7c56997a226ebcd827243469bf9",
    "install-logical.sh": "947f04c078277a0cf7312f3eb932217a37ee7a8cfae031a5e7421ad3bf42414c",
    "check-super.sh": "c4c0498403f92e8ef64fee2b9e3ed97ecfd307ecfa7a59cfa06941c073b75a4f",
}

DOMAINS = (
    "hal_audio_default", "hal_authfw_default", "hal_blockchain_default",
    "hal_bluetooth_default", "hal_camera_default", "hal_cas_default",
    "hal_configstore_default", "hal_ddar_default", "hal_drk_default",
    "hal_drm_default", "hal_dumpstate_default", "hal_engmode_default",
    "hal_face_default", "hal_fingerprint_default", "hal_gatekeeper_default",
    "hal_geotrns_default", "hal_gnss_default",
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


def sha256_bytes(data):
    return hashlib.sha256(data).hexdigest()


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def zip_entries(zf):
    out = {}
    dups = []
    for info in zf.infolist():
        if info.filename in out:
            dups.append(info.filename)
        out[info.filename] = info
    return out, dups


def tree_root(part):
    """Directory holding one extracted partition, or None."""
    p = STAGED_TREES.get(part)
    if p and os.path.isdir(p):
        return p
    if not os.path.isdir(IMAGES):
        return None
    for name in (part, part + ".root"):
        p = os.path.join(IMAGES, name)
        if os.path.isdir(p):
            return p
    return None


def image_file(part):
    p = STAGED_IMAGES.get(part)
    if p and os.path.isfile(p):
        return p
    if not os.path.isdir(IMAGES):
        return None
    p = os.path.join(IMAGES, part + ".img")
    return p if os.path.isfile(p) else None


def tree_path(root, part, rel):
    """Find rel in an extracted tree, with or without a <part>/ prefix."""
    rel = rel.lstrip("/")
    cands = [os.path.join(root, rel), os.path.join(root, part, rel)]
    for c in cands:
        if os.path.exists(c):
            return c
    return None


def part_lookup(part, rel):
    root = tree_root(part)
    if root is None:
        return None
    return tree_path(root, part, rel)


def walk_files(root):
    for base, dirs, files in os.walk(root):
        for name in files:
            yield os.path.join(base, name), os.path.relpath(os.path.join(base, name), root)


def has_nonempty_file(root):
    try:
        for path, _ in walk_files(root):
            if os.path.isfile(path) and os.path.getsize(path) > 0:
                return True
    except OSError:
        return False
    return False


# ---------------------------------------------------------------- liblp parser
GEOM_MAGIC = 0x616C4467
HDR_MAGIC = 0x414C5030
SECTOR = 512


def parse_geometry(blob):
    if len(blob) < 52:
        raise ValueError("geometry shorter than 52 bytes")
    magic, struct_size = struct.unpack_from("<II", blob, 0)
    if magic != GEOM_MAGIC:
        raise ValueError("no liblp geometry magic at offset 4096")
    if struct_size != 52:
        raise ValueError("geometry struct_size is %d, want 52" % struct_size)
    body = bytearray(blob[:52])
    body[8:40] = b"\0" * 32
    if blob[8:40] != hashlib.sha256(bytes(body)).digest():
        raise ValueError("geometry checksum does not match")
    max_size, slots, block = struct.unpack_from("<III", blob, 40)
    return max_size, slots, block


def parse_liblp_header(blob, off):
    if len(blob) < off + 128:
        raise ValueError("metadata header is cut")
    magic, major, minor, header_size = struct.unpack_from("<IHHI", blob, off)
    if magic != HDR_MAGIC:
        raise ValueError("no liblp metadata header magic at offset 12288")
    if major != 10:
        raise ValueError("metadata major version is %d, want 10" % major)
    if header_size < 128:
        raise ValueError("metadata header_size is %d" % header_size)
    head = bytearray(blob[off:off + header_size])
    head[12:44] = b"\0" * 32
    if blob[off + 12:off + 44] != hashlib.sha256(bytes(head)).digest():
        raise ValueError("metadata header checksum does not match")
    tables_size = struct.unpack_from("<I", blob, off + 44)[0]
    tables = blob[off + header_size:off + header_size + tables_size]
    if len(tables) != tables_size:
        raise ValueError("liblp tables are cut")
    if tables and blob[off + 48:off + 80] != hashlib.sha256(tables).digest():
        raise ValueError("liblp tables checksum does not match")
    desc = [struct.unpack_from("<III", blob, off + 80 + 12 * i) for i in range(4)]
    return major, minor, header_size, tables_size, tables, desc


def parse_liblp_tables(tables, desc):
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
        gname, flags, max_size = struct.unpack_from("<36sIQ", e, 0)
        groups.append({
            "name": gname.split(b"\0", 1)[0].decode("ascii", "replace"),
            "flags": flags, "max_size": max_size,
        })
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
        mine = extents[first:first + nextents]
        size = sum(x["sectors"] for x in mine) * SECTOR
        parts.append({
            "name": pname.split(b"\0", 1)[0].decode("ascii", "replace"),
            "attributes": attrs, "first_extent": first, "num_extents": nextents,
            "group": group, "size": size, "extents": mine,
        })
    return {"groups": groups, "partitions": parts, "extents": extents,
            "block_devices": bdevs}


def read_super_metadata(path):
    try:
        size = os.path.getsize(path)
        with open(path, "rb") as fh:
            head = fh.read(4096 * 1024)
            if len(head) < 12288 + 256:
                raise ValueError("image is shorter than the liblp metadata area")
            if head[:4] == b"\x3a\xff\x26\xed":
                raise ValueError("sparse image, not a raw super.img")
            max_size, slots, block = parse_geometry(head[4096:4096 + 52])
            if head[8192:8192 + 52] != head[4096:4096 + 52]:
                raise ValueError("the second liblp geometry copy differs")
            major, minor, header_size, tables_size, tables, desc = \
                parse_liblp_header(head, 12288)
            meta = parse_liblp_tables(tables, desc)
            meta.update({"size": size, "major": major, "minor": minor,
                         "max_size": max_size, "slots": slots, "block": block})
            return meta
    except (OSError, struct.error) as exc:
        raise ValueError(str(exc))


def temp_base_dir():
    base = os.environ.get("ORIGINOS_PREFLIGHT_TMPDIR")
    if not base:
        work = os.path.join(REPO, "work")
        if os.path.isdir(work) or os.access(REPO, os.W_OK):
            base = work
    if base:
        try:
            os.makedirs(base, exist_ok=True)
            return base
        except OSError:
            pass
    return None


def make_tmpdir(prefix):
    base = temp_base_dir()
    if base:
        return tempfile.mkdtemp(prefix=prefix, dir=base)
    return tempfile.mkdtemp(prefix=prefix)


def find_fsck_erofs():
    exe = shutil.which("fsck.erofs")
    if exe:
        return exe, os.environ.copy()
    cand = os.path.join(REPO, "work", "bin", "fsck.erofs")
    if os.path.isfile(cand) and os.access(cand, os.X_OK):
        env = os.environ.copy()
        libdir = os.path.join(REPO, "work", "tools", "libroot", "usr", "lib", "x86_64-linux-gnu")
        old = env.get("LD_LIBRARY_PATH", "")
        env["LD_LIBRARY_PATH"] = libdir + ((":" + old) if old else "")
        return cand, env
    return None, None


def stage_zip_partitions(zf, entries, tmpdir):
    """Read super.img from the zip and extract its five EROFS trees.

    The logical partition slices are streamed straight from zip super.img into
    sparse image files, then fsck.erofs extracts each tree from that file.
    Nothing is read from symlinks or from the staging directory here.
    """
    info = entries.get("super.img")
    if info is None or info.is_dir():
        return False
    fs, env = find_fsck_erofs()
    if not fs:
        return False
    meta_path = os.path.join(tmpdir, "stage-super-meta.img")
    try:
        extract_zip_metadata(zf, info, meta_path)
        meta = read_super_metadata(meta_path)
    except (OSError, ValueError, zipfile.BadZipFile, struct.error):
        return False
    finally:
        try:
            os.unlink(meta_path)
        except OSError:
            pass

    images_dir = os.path.join(tmpdir, "images")
    trees_dir = os.path.join(tmpdir, "trees")
    os.makedirs(images_dir, exist_ok=True)
    os.makedirs(trees_dir, exist_ok=True)
    by_name = {p["name"]: p for p in meta["partitions"]}
    slices = []
    out_paths = {}
    for name in REQUIRED_PARTS:
        part = by_name.get(name)
        if not part or part["size"] <= 0:
            continue
        extents = [e for e in part["extents"] if e["type"] == 0]
        if not extents:
            continue
        total = sum(e["sectors"] for e in extents) * SECTOR
        if total <= 0:
            continue
        out_path = os.path.join(images_dir, name + ".img")
        try:
            with open(out_path, "wb") as fh:
                fh.truncate(total)
        except OSError:
            return False
        out_paths[name] = out_path
        off = 0
        for ext in extents:
            length = ext["sectors"] * SECTOR
            start = ext["target_data"] * SECTOR
            slices.append((start, start + length, out_path, off))
            off += length
    if not slices:
        return False
    slices.sort(key=lambda x: x[0])
    try:
        with zf.open(info) as src:
            pos = 0
            for start, end, out_path, out_off in slices:
                if start < pos:
                    return False
                skip = start - pos
                while skip > 0:
                    chunk = src.read(min(1 << 20, skip))
                    if not chunk:
                        raise ValueError("super.img is cut")
                    skip -= len(chunk)
                    pos += len(chunk)
                remaining = end - start
                with open(out_path, "r+b") as dst:
                    dst.seek(out_off)
                    while remaining > 0:
                        chunk = src.read(min(4 << 20, remaining))
                        if not chunk:
                            raise ValueError("super.img is cut")
                        if not chunk.strip(b"\x00"):
                            dst.seek(len(chunk), os.SEEK_CUR)
                        else:
                            dst.write(chunk)
                        pos += len(chunk)
                        remaining -= len(chunk)
    except (OSError, ValueError, zipfile.BadZipFile, RuntimeError):
        return False

    for name, out_path in list(out_paths.items()):
        tree = os.path.join(trees_dir, name)
        try:
            os.makedirs(tree, exist_ok=True)
            proc = subprocess.run(
                [fs, "--extract=" + tree, "--no-preserve-owner", out_path],
                capture_output=True, text=True, env=env, timeout=300)
        except (OSError, subprocess.SubprocessError):
            continue
        if proc.returncode == 0 and has_nonempty_file(tree):
            STAGED_TREES[name] = tree
            try:
                os.unlink(out_path)
            except OSError:
                STAGED_IMAGES[name] = out_path
        else:
            STAGED_IMAGES[name] = out_path
    return bool(STAGED_TREES) or bool(STAGED_IMAGES)


def extract_zip_metadata(zf, info, dest):
    """Copy at most the first 16 MiB, keep the real size as a sparse tail."""
    with zf.open(info) as src, open(dest, "wb") as out:
        left = min(info.file_size, 16 * MIB)
        while left > 0:
            chunk = src.read(min(1 << 20, left))
            if not chunk:
                break
            out.write(chunk)
            left -= len(chunk)
        written = out.tell()
    if info.file_size > written:
        with open(dest, "r+b") as fh:
            fh.truncate(info.file_size)


def check_table(zf, entries, tmpdir):
    info = entries.get("super.img")
    if info is None:
        return "FAIL", "super.img is not in the zip; no partition table to read."
    path = os.path.join(tmpdir, "super.img")
    try:
        extract_zip_metadata(zf, info, path)
        meta = read_super_metadata(path)
    except (OSError, ValueError, zipfile.BadZipFile) as exc:
        return "FAIL", "super.img cannot be read as liblp: %s" % exc

    problems = []
    by_name = {p["name"]: p for p in meta["partitions"]}
    groups = {g["name"]: g for g in meta["groups"]}
    if "vendor_dlkm" in by_name:
        problems.append("vendor_dlkm is in the table")
    for part in REQUIRED_PARTS:
        if part not in by_name:
            problems.append("%s is absent from the table" % part)
    if "system_ext" not in by_name:
        problems.append("system_ext is absent from the table")
    if "group_basic" not in groups:
        problems.append("group_basic is absent (groups: %s)" %
                        (", ".join(groups) or "none"))

    block = meta.get("block") or 4096
    for p in meta["partitions"]:
        if p["group"] >= len(meta["groups"]):
            problems.append("%s points to a missing group" % p["name"])
        elif p["name"] in REQUIRED_PARTS and meta["groups"][p["group"]]["name"] != "group_basic":
            problems.append("%s is in %s, not group_basic" %
                            (p["name"], meta["groups"][p["group"]]["name"]))
        if p["name"] in REQUIRED_PARTS and p["size"] <= 0:
            problems.append("%s has size 0" % p["name"])
        # lpmake/liblp rounds a partition size up to the logical block size
        # (4096 B here), not to 1 MiB.  A 10 MiB + 16 KiB size was accepted
        # unchanged by lpmake android-15.0.0_r25.
        if p["size"] % block != 0:
            problems.append("%s size %d is not %d-byte aligned" %
                            (p["name"], p["size"], block))
        for ext in p["extents"]:
            ext_bytes = ext["sectors"] * SECTOR
            if ext_bytes % block != 0:
                problems.append("%s extent length %d is not %d-byte aligned" %
                                (p["name"], ext_bytes, block))
            # lpmake default extent alignment remains 1 MiB.
            if ext["type"] == 0 and (ext["target_data"] * SECTOR) % MIB != 0:
                problems.append("%s extent starts at %d, not 1 MiB aligned" %
                                (p["name"], ext["target_data"] * SECTOR))
    # lpmake accepted a group maximum of 60 MiB - 1 byte; liblp stores it as
    # given, so do not require 1 MiB alignment of the group maximum.

    total = sum(p["size"] for p in meta["partitions"])
    if total > SUPER_DEVICE_BYTES:
        problems.append("partition sum %d exceeds super %d" %
                        (total, SUPER_DEVICE_BYTES))
    last_end = 0
    for p in meta["partitions"]:
        for ext in p["extents"]:
            if ext["type"] == 0:
                last_end = max(last_end, (ext["target_data"] + ext["sectors"]) * SECTOR)
    tail_margin = SUPER_DEVICE_BYTES - last_end
    if "group_basic" in groups:
        gmax = groups["group_basic"]["max_size"]
        if gmax > SUPER_DEVICE_BYTES:
            problems.append("group_basic maximum %d exceeds super %d" %
                            (gmax, SUPER_DEVICE_BYTES))
        if total > gmax:
            problems.append("partition sum %d exceeds group_basic maximum %d" %
                            (total, gmax))
        if total > SUPER_DEVICE_BYTES - GROUP_MARGIN_MIN:
            problems.append("partition sum %d leaves less than 64 MiB under super" %
                            total)
    if tail_margin < GROUP_MARGIN_MIN:
        problems.append("free tail %d B (%.2f MiB) after the last extent is below 64 MiB" %
                        (tail_margin, tail_margin / float(MIB)))

    # Optional lpdump: if installed, its exit status must agree with the reader.
    lpd = shutil.which("lpdump")
    if lpd:
        try:
            proc = subprocess.run([lpd, path], capture_output=True, text=True,
                                  timeout=120)
            if proc.returncode != 0:
                problems.append("lpdump exited %d: %s" %
                                (proc.returncode,
                                 (proc.stderr or proc.stdout).strip()[:120]))
        except (OSError, subprocess.SubprocessError) as exc:
            problems.append("lpdump failed: %s" % exc)
    tool = "lpdump+python liblp" if lpd else "python liblp fallback (lpdump absent)"

    names = " ".join("%s=%d" % (p["name"], p["size"])
                     for p in meta["partitions"])
    margin_txt = "n/a"
    if "group_basic" in groups:
        margin_txt = "%.2f MiB" % ((groups["group_basic"]["max_size"] - total) / float(MIB))
    detail = ("%s; sum=%d B vs super=%d B; group_basic margin=%s; "
              "tail margin=%.2f MiB; %s" % (
                  names, total, SUPER_DEVICE_BYTES, margin_txt,
                  tail_margin / float(MIB), tool))
    if problems:
        return "FAIL", detail + "; " + "; ".join(problems)
    return "PASS", detail


# -------------------------------------------------------------------- content
def check_content():
    problems = []
    missing = []
    detail_parts = []
    skips = []
    for part in REQUIRED_PARTS:
        root = tree_root(part)
        img = image_file(part)
        if root is not None and has_nonempty_file(root):
            detail_parts.append("%s tree" % part)
        elif img is not None and os.path.getsize(img) > 0:
            detail_parts.append("%s image %d B" % (part, os.path.getsize(img)))
        else:
            missing.append(part)
    if missing:
        problems.append("missing or empty: " + ", ".join(missing))
    for bad in ("vendor_dlkm",):
        if os.path.exists(os.path.join(IMAGES, bad)) or \
           os.path.exists(os.path.join(IMAGES, bad + ".img")):
            problems.append("%s is present in the image directory" % bad)

    se_root = tree_root("system_ext")
    if se_root is None:
        skips.append("system_ext tree absent (packed image only)")
    else:
        hw = tree_path(se_root, "system_ext", "bin/hwservicemanager")
        if hw is None or not os.path.isfile(hw):
            problems.append("system_ext/bin/hwservicemanager is absent")
        else:
            size = os.path.getsize(hw)
            if size != 136760:
                problems.append("system_ext/bin/hwservicemanager is %d B, want 136760" % size)
        rc = tree_path(se_root, "system_ext", "etc/init/hwservicemanager.rc")
        if rc is None:
            rc = tree_path(se_root, "system_ext", "bin/hwservicemanager.rc")
        if rc is None or not os.path.isfile(rc) or os.path.getsize(rc) == 0:
            problems.append("hwservicemanager.rc is absent or empty")
    if problems:
        return "FAIL", "; ".join(problems)
    if skips:
        return "SKIP", "; ".join(detail_parts) + "; " + "; ".join(skips)
    return "PASS", ", ".join(detail_parts) + \
        "; hwservicemanager=136760 B and its .rc present; no vendor_dlkm"


# ----------------------------------------------------------------- libraries
def parse_manifest(path):
    rows = []
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        for lineno, line in enumerate(fh, 1):
            line = line.rstrip("\r\n")
            if not line or line.startswith("#"):
                continue
            cols = line.split("\t")
            if len(cols) < 5:
                raise ValueError("manifest line %d has %d columns, need 5+" %
                                 (lineno, len(cols)))
            name, abi, dest, size, sha = cols[0], cols[1], cols[2], cols[3], cols[4]
            try:
                isize = int(size)
            except ValueError:
                raise ValueError("manifest line %d has non-numeric size" % lineno)
            if not re.fullmatch(r"[0-9a-fA-F]{64}", sha):
                raise ValueError("manifest line %d has a bad sha256" % lineno)
            rows.append({"name": name, "abi": abi, "dest": dest,
                         "size": isize, "sha256": sha.lower()})
    return rows


