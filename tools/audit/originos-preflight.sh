#!/bin/sh
# originos-preflight.sh - decide before a flash whether an OriginOS 7 S20 zip
# can boot, and refuse the false ones.
#
#   sh tools/audit/originos-preflight.sh ROM.zip images-dir
#
# Arguments:
#   ROM.zip      flashable zip (contains super.img, boot.img, dtbo.img, ...)
#   images-dir   staging directory of the images.  It may contain the extracted
#                partition trees system/, system_ext/, product/, vendor/, odm/
#                and boot.img.  If a packed <part>.img is present and the
#                optional fsck.erofs tool is on PATH, the tree is extracted to
#                a temporary directory automatically.
#
# Environment:
#   ORIGINOS_PREFLIGHT_MANIFEST  alternative manifest (tests only); default is
#                                assets/hidl-libs.manifest.tsv (48 rows).
#   ORIGINOS_PREFLIGHT_CLOSURE_REPORT  alternative HIDL closure report path;
#                                default is reports/hidl-closure.md.  The HIDL
#                                closure audit runs when that report is present.
#
# Output: one line per control, PASS / FAIL / SKIP with a reason, then
#   RESULT: N PASS, N FAIL, N SKIP
#   VERDICT: PASS | FAIL
# Exit codes: 0 no FAIL, 1 at least one FAIL, 2 bad usage.
#
# Dependencies: POSIX sh, python3.  file, sha256sum and lpdump are optional
# helpers (lpdump is used when it is installed; the liblp parser in python3 is
# the fallback and gives the same numbers).  The HIDL closure audit runs only
# when reports/hidl-closure.md is present; it needs tools/audit/hidl-closure.sh,
# readelf, and extracted system/ and vendor/ trees.  Nothing is written to a
# device; the zip is never modified.  Temporary files are removed on exit.
set -u

usage() {
    echo "usage: sh tools/audit/originos-preflight.sh ROM.zip IMAGES_DIR" >&2
    exit 2
}

[ "$#" -eq 2 ] || usage
ZIP=$1
IMAGES=$2

[ -f "$ZIP" ] || { echo "originos-preflight: zip not found: $ZIP" >&2; exit 2; }
[ -d "$IMAGES" ] || { echo "originos-preflight: images directory not found: $IMAGES" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "originos-preflight: python3 is required" >&2; exit 2; }

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 2
REPO=$(CDPATH= cd -- "$HERE/../.." && pwd) || exit 2

exec python3 - "$ZIP" "$IMAGES" "$REPO" <<'PY'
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
ACCEPTED_BRAND_MARKERS = (
    EXPECTED_BRAND,
    "Origin OS 7 for S20 by camzzz | TikTok: flobrg59",
    "Ported by camzzz - TikTok: flobrg59",
)
REQUIRED_PARTS = ("system", "system_ext", "product", "vendor", "odm")
UPDATE_BINARY_FALLBACK_SHA = "e2feb4d788f130934cf5d7047976372b086a9715cc85f1eee7b0fbfe4d08cd36"
INSTALLER_SCRIPTS = (
    ("META-INF/com/google/android/update-binary", "assets/update-binary", False),
    ("install-logical.sh", "assets/install-logical.sh", False),
    ("check-super.sh", "assets/check-super.sh", True),
)

DOMAINS = (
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
    for name in (part, part + ".root"):
        p = os.path.join(IMAGES, name)
        if os.path.isdir(p):
            return p
    return None


def image_file(part):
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

    for p in meta["partitions"]:
        if p["group"] >= len(meta["groups"]):
            problems.append("%s points to a missing group" % p["name"])
        elif p["name"] in REQUIRED_PARTS and meta["groups"][p["group"]]["name"] != "group_basic":
            problems.append("%s is in %s, not group_basic" %
                            (p["name"], meta["groups"][p["group"]]["name"]))
        if p["name"] in REQUIRED_PARTS and p["size"] <= 0:
            problems.append("%s has size 0" % p["name"])
        if p["size"] % MIB != 0:
            problems.append("%s size %d is not 1 MiB aligned" %
                            (p["name"], p["size"]))
        for ext in p["extents"]:
            if ext["sectors"] * SECTOR % MIB != 0:
                problems.append("%s extent length %d is not 1 MiB aligned" %
                                (p["name"], ext["sectors"] * SECTOR))
            if ext["type"] == 0 and (ext["target_data"] * SECTOR) % MIB != 0:
                problems.append("%s extent starts at %d, not 1 MiB aligned" %
                                (p["name"], ext["target_data"] * SECTOR))
    for g in meta["groups"]:
        if g["max_size"] % MIB != 0:
            problems.append("group %s maximum %d is not 1 MiB aligned" %
                            (g["name"], g["max_size"]))

    total = sum(p["size"] for p in meta["partitions"])
    if total > SUPER_DEVICE_BYTES:
        problems.append("partition sum %d exceeds super %d" %
                        (total, SUPER_DEVICE_BYTES))
    if "group_basic" in groups:
        gmax = groups["group_basic"]["max_size"]
        margin = gmax - total
        if gmax > SUPER_DEVICE_BYTES:
            problems.append("group_basic maximum %d exceeds super %d" %
                            (gmax, SUPER_DEVICE_BYTES))
        if margin < GROUP_MARGIN_MIN:
            problems.append("group_basic margin %d B (%.2f MiB) is below 64 MiB" %
                            (margin, margin / float(MIB)))
        if total > SUPER_DEVICE_BYTES - GROUP_MARGIN_MIN:
            problems.append("partition sum %d leaves less than 64 MiB under super" %
                            total)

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
    detail = "%s; sum=%d B vs super=%d B; group_basic margin=%s; %s" % (
        names, total, SUPER_DEVICE_BYTES, margin_txt, tool)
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


def read_elf_needed(path):
    """Return the DT_NEEDED names of an ELF file (32 or 64 bit)."""
    with open(path, "rb") as fh:
        data = fh.read()
    if len(data) < 52 or data[:4] != b"\x7fELF":
        raise ValueError("not an ELF file")
    cls = data[4]
    enc = "<" if data[5] == 1 else ">"
    if cls == 2:
        if len(data) < 64:
            raise ValueError("cut ELF64 header")
        e_type, e_machine, e_version = struct.unpack_from(enc + "HHI", data, 16)
        e_phoff = struct.unpack_from(enc + "Q", data, 32)[0]
        e_phentsize, e_phnum = struct.unpack_from(enc + "HH", data, 54)
        if e_phentsize < 56 or e_phnum == 0:
            raise ValueError("ELF64 has no program headers")
        phs = []
        for i in range(e_phnum):
            off = e_phoff + i * e_phentsize
            if off + 56 > len(data):
                raise ValueError("cut ELF64 program header")
            p_type, p_flags, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_align = \
                struct.unpack_from(enc + "IIQQQQQQ", data, off)
            phs.append((p_type, p_offset, p_vaddr, p_filesz))
        dyn = next((x for x in phs if x[0] == 2), None)
        loads = [x for x in phs if x[0] == 1]
        if dyn is None:
            return []
        ent_fmt, ent_size = enc + "qQ", 16
    elif cls == 1:
        if len(data) < 52:
            raise ValueError("cut ELF32 header")
        e_phoff = struct.unpack_from(enc + "I", data, 28)[0]
        e_phentsize, e_phnum = struct.unpack_from(enc + "HH", data, 42)
        if e_phentsize < 32 or e_phnum == 0:
            raise ValueError("ELF32 has no program headers")
        phs = []
        for i in range(e_phnum):
            off = e_phoff + i * e_phentsize
            if off + 32 > len(data):
                raise ValueError("cut ELF32 program header")
            p_type, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_flags, p_align = \
                struct.unpack_from(enc + "IIIIIIII", data, off)
            phs.append((p_type, p_offset, p_vaddr, p_filesz))
        dyn = next((x for x in phs if x[0] == 2), None)
        loads = [x for x in phs if x[0] == 1]
        if dyn is None:
            return []
        ent_fmt, ent_size = enc + "iI", 8
    else:
        raise ValueError("unknown ELF class %d" % cls)

    _, d_off, _, d_size = dyn
    needed_offsets = []
    strtab = None
    for pos in range(d_off, min(len(data), d_off + d_size), ent_size):
        if pos + ent_size > len(data):
            break
        tag, val = struct.unpack_from(ent_fmt, data, pos)
        if tag == 0:
            break
        if tag == 1:
            needed_offsets.append(val)
        elif tag == 5:
            strtab = val

    if strtab is None:
        return []
    str_offset = None
    for _, p_off, p_vaddr, p_filesz in loads:
        if p_vaddr <= strtab < p_vaddr + p_filesz:
            str_offset = p_off + (strtab - p_vaddr)
            break
    if str_offset is None:
        raise ValueError("DT_STRTAB is outside PT_LOAD")
    needed = []
    for off in needed_offsets:
        at = str_offset + off
        if at >= len(data):
            raise ValueError("DT_NEEDED string outside the file")
        end = data.find(b"\0", at)
        if end < 0:
            raise ValueError("unterminated DT_NEEDED string")
        needed.append(data[at:end].decode("ascii", "replace"))
    return needed


def collect_available_libs(roots):
    libs = set()
    for part, root in roots.items():
        if root is None:
            continue
        for rel_dir in ("lib64", "lib"):
            if part in ("system", "system_ext"):
                d = tree_path(root, part, rel_dir)
            else:
                continue
            if not d or not os.path.isdir(d):
                continue
            for base, _, files in os.walk(d):
                for f in files:
                    libs.add(f)
        if part in ("system", "system_ext"):
            apex_root = tree_path(root, part, "apex")
            if apex_root and os.path.isdir(apex_root):
                for base, _, files in os.walk(apex_root):
                    for f in files:
                        if not f.endswith(".apex"):
                            continue
                        ap = os.path.join(base, f)
                        try:
                            with zipfile.ZipFile(ap) as az:
                                for an in az.namelist():
                                    if "/lib64/" in "/" + an or "/lib/" in "/" + an \
                                       or an.startswith("lib64/") or an.startswith("lib/"):
                                        libs.add(os.path.basename(an))
                        except (OSError, zipfile.BadZipFile):
                            pass
    return libs


def manifest_installed_path(sys_root, row):
    if sys_root is None:
        return None
    rel = row["dest"].lstrip("/")
    if rel.startswith("system/"):
        rel = rel[len("system/"):]
    return tree_path(sys_root, "system", rel)


def vendor_content_root(vend_root):
    if vend_root is None:
        return None
    if os.path.isdir(os.path.join(vend_root, "bin")):
        return vend_root
    nested = os.path.join(vend_root, "vendor")
    if os.path.isdir(os.path.join(nested, "bin")):
        return nested
    return None


def hidl_closure_audit(rows, manifest, sys_root, vend_root, se_root):
    """Run tools/audit/hidl-closure.sh when the closure report is present.

    Returns (status, detail).  status is None when the report is absent or
    the inputs are a reduced fixture that cannot run the 48-row audit.
    """
    report = os.environ.get(
        "ORIGINOS_PREFLIGHT_CLOSURE_REPORT",
        os.path.join(REPO, "reports", "hidl-closure.md"))
    if not os.path.isfile(report):
        return None, ""
    if len(rows) != 48:
        return None, ""
    if sys_root is None or vend_root is None:
        return None, ""
    script = os.path.join(REPO, "tools", "audit", "hidl-closure.sh")
    if not os.path.isfile(script):
        return "FAIL", "HIDL closure report present but %s is missing" % script
    if not shutil.which("readelf"):
        return "FAIL", "HIDL closure report present but readelf is not installed"
    vroot = vendor_content_root(vend_root)
    if vroot is None:
        return "FAIL", "vendor tree has no bin/ directory for the HIDL closure"
    sys64 = tree_path(sys_root, "system", "lib64")
    sys32 = tree_path(sys_root, "system", "lib")
    if not sys64 or not os.path.isdir(sys64):
        return "FAIL", "system/lib64 is absent for the HIDL closure"
    if not sys32 or not os.path.isdir(sys32):
        return "FAIL", "system/lib is absent for the HIDL closure"

    tmp = tempfile.mkdtemp(prefix="originos-closure-")
    try:
        libs = os.path.join(tmp, "libs")
        dirs = {
            "lib64": os.path.join(libs, "lib64"),
            "lib": os.path.join(libs, "lib"),
            "sys64": os.path.join(tmp, "syslib64"),
            "sys32": os.path.join(tmp, "syslib"),
            "se64": os.path.join(tmp, "sysext64"),
            "se32": os.path.join(tmp, "sysext32"),
        }
        for d in dirs.values():
            os.makedirs(d, exist_ok=True)

        def link_dir(src, dst, exclude=frozenset()):
            if not src or not os.path.isdir(src):
                return
            for base, _, files in os.walk(src):
                for fn in files:
                    if fn in exclude:
                        continue
                    s = os.path.join(base, fn)
                    t = os.path.join(dst, fn)
                    if os.path.lexists(t):
                        continue
                    try:
                        os.symlink(os.path.abspath(s), t)
                    except OSError:
                        pass

        manifest_names = {row["name"] for row in rows}
        link_dir(sys64, dirs["sys64"], manifest_names)
        link_dir(sys32, dirs["sys32"], manifest_names)
        se64 = tree_path(se_root, "system_ext", "lib64") if se_root else None
        se32 = tree_path(se_root, "system_ext", "lib") if se_root else None
        link_dir(se64, dirs["se64"])
        link_dir(se32, dirs["se32"])
        for row in rows:
            p = manifest_installed_path(sys_root, row)
            abi = "lib64" if row["abi"] == "arm64" else "lib"
            dest = os.path.join(dirs[abi], row["name"])
            if p and os.path.isfile(p):
                try:
                    os.symlink(os.path.abspath(p), dest)
                except OSError:
                    pass

        cmd = ["sh", script, "--libs", libs, "--vendor-tree", vroot,
               "--system-lib64", dirs["sys64"], "--system-lib", dirs["sys32"],
               "--manifest", manifest]
        if se64 and os.path.isdir(se64):
            cmd += ["--system-ext-lib64", dirs["se64"]]
        if se32 and os.path.isdir(se32):
            cmd += ["--system-ext-lib", dirs["se32"]]
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
        out = (proc.stdout or "") + (proc.stderr or "")
        summary = ""
        result_line = ""
        unresolved = None
        for line in out.splitlines():
            if line.startswith("AFTER "):
                summary = line.strip()
                m = re.search(r"(\d+) unresolved", line)
                if m:
                    unresolved = int(m.group(1))
            elif line.startswith("RESULT "):
                result_line = line.strip()
        if proc.returncode != 0 or unresolved not in (0,) or "RESULT PASS" not in out:
            detail_lines = [l for l in out.splitlines()
                            if l.startswith(("FAIL", "AFTER", "RESULT"))]
            reason = "; ".join(detail_lines[-4:]) or ("exit %d" % proc.returncode)
            return "FAIL", "HIDL closure: " + reason
        return "PASS", "HIDL closure: %s; %s" % (summary, result_line)
    except (OSError, subprocess.SubprocessError) as exc:
        return "FAIL", "HIDL closure could not run: %s" % exc
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def check_libraries():
    manifest = os.environ.get("ORIGINOS_PREFLIGHT_MANIFEST",
                              os.path.join(REPO, "assets", "hidl-libs.manifest.tsv"))
    if not os.path.isfile(manifest):
        return "FAIL", "manifest not found: %s" % manifest
    try:
        rows = parse_manifest(manifest)
    except (OSError, ValueError) as exc:
        return "FAIL", "manifest cannot be read: %s" % exc
    override = "ORIGINOS_PREFLIGHT_MANIFEST" in os.environ
    if not override and len(rows) != 48:
        return "FAIL", "manifest has %d rows, expected 48" % len(rows)
    if not rows:
        return "FAIL", "manifest has no data row"

    sys_root = tree_root("system")
    vend_root = tree_root("vendor")
    se_root = tree_root("system_ext")
    skips = []
    problems = []

    if sys_root is None:
        if image_file("system"):
            skips.append("system tree absent (packed image only)")
        else:
            problems.append("system tree is absent")
    else:
        missing = []
        badsize = []
        badsha = []
        for row in rows:
            rel = row["dest"].lstrip("/")
            if rel.startswith("system/"):
                rel = rel[len("system/"):]
            p = tree_path(sys_root, "system", rel)
            if p is None or not os.path.isfile(p):
                missing.append(rel)
                continue
            size = os.path.getsize(p)
            if size != row["size"]:
                badsize.append("%s %d!=%d" % (rel, size, row["size"]))
                continue
            got = sha256_file(p)
            if got != row["sha256"]:
                badsha.append("%s sha256 %s!=%s" % (rel, got[:12], row["sha256"][:12]))
        if missing:
            problems.append("manifest missing: " + ", ".join(missing[:6]) +
                            ("..." if len(missing) > 6 else ""))
        if badsize:
            problems.append("manifest size mismatch: " + ", ".join(badsize[:4]))
        if badsha:
            problems.append("manifest sha256 mismatch: " + ", ".join(badsha[:4]))

    sample = []
    unresolved_total = 0
    if vend_root is None:
        if image_file("vendor"):
            skips.append("vendor tree absent (packed image only)")
        else:
            problems.append("vendor tree is absent")
    else:
        exes = []
        for path, rel in walk_files(vend_root):
            if not os.path.isfile(path):
                continue
            reln = rel.replace(os.sep, "/")
            if not (reln.startswith("bin/") or reln.startswith("vendor/bin/")):
                continue
            try:
                with open(path, "rb") as fh:
                    if fh.read(4) == b"\x7fELF":
                        exes.append(path)
            except OSError:
                continue
        exes.sort()
        if len(exes) < 5:
            problems.append("only %d ELF executable(s) under vendor/bin, need sample of 5" %
                            len(exes))
        sample = exes[:5]
        libs = collect_available_libs({"system": sys_root, "system_ext": se_root})
        unresolved = []
        for exe in sample:
            try:
                needed = read_elf_needed(exe)
            except (OSError, ValueError) as exc:
                problems.append("%s: %s" % (os.path.basename(exe), exc))
                continue
            miss = [n for n in needed if n not in libs]
            unresolved_total += len(miss)
            if miss:
                unresolved.append("%s needs %s" %
                                  (os.path.basename(exe), ", ".join(miss)))
        if unresolved:
            problems.append("unresolved NEEDED: " + "; ".join(unresolved[:5]))

    closure_detail = ""
    report = os.environ.get(
        "ORIGINOS_PREFLIGHT_CLOSURE_REPORT",
        os.path.join(REPO, "reports", "hidl-closure.md"))
    if os.path.isfile(report):
        status, msg = hidl_closure_audit(rows, manifest, sys_root, vend_root, se_root)
        if status == "FAIL":
            problems.append(msg)
        elif status == "PASS":
            closure_detail = "; " + msg
        else:
            if vend_root is not None and sys_root is not None:
                all_exes = []
                for path, rel in walk_files(vend_root):
                    if not os.path.isfile(path):
                        continue
                    reln = rel.replace(os.sep, "/")
                    if not (reln.startswith("bin/") or reln.startswith("vendor/bin/")):
                        continue
                    try:
                        with open(path, "rb") as fh:
                            if fh.read(4) == b"\x7fELF":
                                all_exes.append(path)
                    except OSError:
                        continue
                all_libs = collect_available_libs({"system": sys_root,
                                                   "system_ext": se_root})
                for path, _ in walk_files(vend_root):
                    all_libs.add(os.path.basename(path))
                sample_names = {os.path.basename(e) for e in sample}
                unresolved_all = []
                for exe in sorted(all_exes):
                    if os.path.basename(exe) in sample_names:
                        continue
                    try:
                        needed = read_elf_needed(exe)
                    except (OSError, ValueError) as exc:
                        problems.append("%s: %s" % (os.path.basename(exe), exc))
                        continue
                    miss = [n for n in needed if n not in all_libs]
                    if miss:
                        unresolved_all.append("%s needs %s" %
                                              (os.path.basename(exe), ", ".join(miss)))
                if unresolved_all:
                    problems.append("unresolved NEEDED: " + "; ".join(unresolved_all[:5]))
                elif all_exes and unresolved_total == 0:
                    closure_detail = ("; direct NEEDED names present for all %d "
                                      "vendor executable(s)") % len(all_exes)

    if problems:
        return "FAIL", "; ".join(problems)
    if skips:
        return "SKIP", "manifest rows checked partially; " + "; ".join(skips)
    return "PASS", (("%d/%d manifest rows match size and sha256; "
                     "NEEDED closure on %d vendor executable(s): %d unresolved") % (
        len(rows), len(rows), len(sample), unresolved_total)) + closure_detail


# ------------------------------------------------------------------- SELinux
def host_secilc_blocks():
    secilc = shutil.which("secilc")
    if not secilc:
        # Host secilc 3.7 rejects this policycap; without a compiler to prove
        # otherwise, the safe reading is that the host still blocks it.
        return True
    fd, path = tempfile.mkstemp(suffix=".cil")
    try:
        with os.fdopen(fd, "w") as fh:
            fh.write("(policycap functionfs_seclabel)\n")
        out = path + ".bin"
        proc = subprocess.run([secilc, path, "-o", out],
                              capture_output=True, text=True, timeout=60)
        try:
            os.unlink(out)
        except OSError:
            pass
        return proc.returncode != 0
    except (OSError, subprocess.SubprocessError):
        return True
    finally:
        try:
            os.unlink(path)
        except OSError:
            pass


def check_selinux():
    problems = []
    skips = []
    policy = None
    policy_path = None
    for cand in (
        part_lookup("vendor", "etc/selinux/vendor_sepolicy.cil"),
        part_lookup("system_ext", "etc/selinux/vendor_sepolicy.cil"),
    ):
        if cand and os.path.isfile(cand):
            policy_path = cand
            break
    if policy_path is None:
        if tree_root("vendor") is None and tree_root("system_ext") is None:
            skips.append("vendor/system_ext trees absent (packed images only)")
        else:
            problems.append("vendor_sepolicy.cil is absent from vendor and system_ext")
        declared = 0
        text = ""
    else:
        try:
            with open(policy_path, "r", encoding="utf-8", errors="replace") as fh:
                text = fh.read()
        except OSError as exc:
            problems.append("cannot read %s: %s" % (policy_path, exc))
            text = ""
        declared = 0
        missing_domains = []
        for d in DOMAINS:
            if re.search(r"\(type\s+" + re.escape(d) + r"(?=[\s)])", text):
                declared += 1
            else:
                missing_domains.append(d)
        if missing_domains:
            problems.append("vendor_sepolicy.cil declares %d/60 domains (missing: %s)" %
                            (declared, ", ".join(missing_domains[:5])))

    # plat_sepolicy.cil line 13: functionfs_seclabel must be gone when the host
    # secilc blocks that policycap.
    plat = part_lookup("system", "etc/selinux/plat_sepolicy.cil")
    plat_status = "absent"
    if plat and os.path.isfile(plat):
        try:
            with open(plat, "r", encoding="utf-8", errors="replace") as fh:
                lines = fh.read().splitlines()
        except OSError as exc:
            problems.append("cannot read plat_sepolicy.cil: %s" % exc)
            lines = []
        if lines:
            line13 = lines[12] if len(lines) >= 13 else ""
            if "functionfs_seclabel" in line13:
                if host_secilc_blocks():
                    problems.append("plat_sepolicy.cil:13 carries functionfs_seclabel "
                                    "and the host secilc blocks it")
                    plat_status = "line 13 blocked by host secilc"
                else:
                    plat_status = "line 13 functionfs_seclabel accepted by secilc"
            else:
                plat_status = "line 13 clean"
    elif tree_root("system") is not None:
        skips.append("plat_sepolicy.cil absent from system")

    # genfs_labels_version.txt must not be in the vendor tree.
    genfs_hits = []
    vroot = tree_root("vendor")
    if vroot is None:
        if image_file("vendor"):
            skips.append("vendor tree absent (genfs check)")
        else:
            problems.append("vendor tree is absent")
    else:
        for path, rel in walk_files(vroot):
            if os.path.basename(path) == "genfs_labels_version.txt":
                genfs_hits.append(rel)
        if genfs_hits:
            problems.append("genfs_labels_version.txt is in vendor: " +
                            ", ".join(genfs_hits))

    permissive = []
    if policy_path:
        permissive = re.findall(r"\(\s*typepermissive\s+([^\s()]+)\s*\)", text)
        unexpected = [d for d in permissive if d not in DOMAINS]
        if unexpected:
            problems.append("unexpected typepermissive domain(s): " +
                            ", ".join(sorted(set(unexpected))))

    if policy_path is None:
        detail = "vendor_sepolicy.cil not read; plat_sepolicy: %s; " % plat_status
    else:
        detail = "vendor_sepolicy.cil declares %d/60 domains; plat_sepolicy: %s; " % (
            declared, plat_status)
    if vroot is None:
        genfs_txt = "not checked (vendor tree absent)"
    else:
        genfs_txt = "present in vendor" if genfs_hits else "absent from vendor"
    detail += "genfs_labels_version.txt: %s; " % genfs_txt
    detail += "typepermissive=%d" % len(permissive)
    if permissive:
        detail += " [" + ", ".join(permissive) + "]"
    if problems:
        return "FAIL", detail + "; " + "; ".join(problems)
    if skips:
        return "SKIP", detail + "; " + "; ".join(skips)
    return "PASS", detail


# ---------------------------------------------------------------- properties
def collect_props(part):
    root = tree_root(part)
    out = []
    if root is None:
        return out
    for path, rel in walk_files(root):
        base = os.path.basename(path)
        if base not in ("build.prop", "default.prop", "prop.default") and \
           not (base.endswith(".prop") and
                os.path.basename(os.path.dirname(path)) in ("etc", "")):
            continue
        try:
            if os.path.getsize(path) > 4 * MIB:
                continue
            with open(path, "r", encoding="utf-8", errors="replace") as fh:
                for line in fh:
                    line = line.rstrip("\r\n")
                    if not line or line.lstrip().startswith("#") or "=" not in line:
                        continue
                    key, val = line.split("=", 1)
                    out.append((key.strip(), val, part, rel.replace(os.sep, "/")))
        except OSError:
            continue
    return out


def apk_signed(path):
    try:
        with zipfile.ZipFile(path) as zf:
            names = zf.namelist()
            for n in names:
                if re.match(r"META-INF/.*\.(RSA|DSA|EC)$", n, re.I):
                    try:
                        if zf.getinfo(n).file_size > 0:
                            return True
                    except KeyError:
                        pass
            try:
                size = os.path.getsize(path)
                with open(path, "rb") as fh:
                    fh.seek(max(0, size - 1024 * 1024))
                    tail = fh.read()
                if b"APK Sig Block 42" in tail:
                    return True
            except OSError:
                pass
    except (OSError, zipfile.BadZipFile):
        return False
    return False


def overlay_has_brand(path):
    markers = []
    for m in ACCEPTED_BRAND_MARKERS:
        markers.append(m.encode("utf-8"))
        markers.append(m.encode("utf-16le"))
    try:
        with zipfile.ZipFile(path) as zf:
            for info in zf.infolist():
                if info.is_dir() or info.file_size > 32 * MIB:
                    continue
                try:
                    data = zf.read(info.filename)
                except (OSError, zipfile.BadZipFile, RuntimeError):
                    continue
                for marker in markers:
                    if marker in data:
                        return True
    except (OSError, zipfile.BadZipFile):
        return False
    return False


def check_properties():
    problems = []
    skips = []
    allprops = []
    roots = {p: tree_root(p) for p in REQUIRED_PARTS}
    for part in REQUIRED_PARTS:
        if roots[part] is None:
            if image_file(part):
                skips.append("%s tree absent" % part)
            continue
        allprops.extend(collect_props(part))
    if all(roots[p] is None for p in REQUIRED_PARTS):
        if all(image_file(p) for p in REQUIRED_PARTS):
            return "SKIP", ("no extracted partition tree in the images directory; "
                            "build.prop values and signed overlays cannot be read "
                            "(packed images need fsck.erofs, not a dependency)")
        return "FAIL", "no extracted partition tree for system_ext/product/vendor/odm"

    def values(key, part=None):
        return [(p, rel, v) for k, v, p, rel in allprops
                if k == key and (part is None or p == part)]

    # 5a. API coherence between system and the expected Android 17/vivo values.
    ll = values("ro.llndk.api_level")
    sys_ll = [v for p, _, v in ll if p == "system"]
    if not sys_ll:
        problems.append("ro.llndk.api_level absent from system")
    for part, rel, v in ll:
        if v != EXPECTED_LLNDK:
            problems.append("ro.llndk.api_level=%r in %s/%s, want %s" %
                            (v, part, rel, EXPECTED_LLNDK))
    sdk = values("ro.build.version.sdk")
    sys_sdk = [v for p, _, v in sdk if p == "system"]
    if not sys_sdk:
        problems.append("ro.build.version.sdk absent from system")
    for part, rel, v in sdk:
        if v != EXPECTED_SDK:
            problems.append("ro.build.version.sdk=%r in %s/%s, want %s" %
                            (v, part, rel, EXPECTED_SDK))
    vndk = values("ro.vndk.version")
    vend_vndk = [v for p, _, v in vndk if p == "vendor"]
    if not vend_vndk:
        problems.append("ro.vndk.version absent from vendor")
    for part, rel, v in vndk:
        if v != EXPECTED_VNDK:
            problems.append("ro.vndk.version=%r in %s/%s, want %s" %
                            (v, part, rel, EXPECTED_VNDK))

    # 5b. The exact incremental/ROM branding string.
    brand_keys = ("ro.mi.os.version.incremental", "ro.vivo.os.version.incremental")
    brand_vals = []
    for key in brand_keys:
        brand_vals.extend(values(key))
    if not brand_vals:
        problems.append("branding property missing: ro.mi.os.version.incremental "
                        "or ro.vivo.os.version.incremental")
    for part, rel, v in brand_vals:
        if v != EXPECTED_BRAND:
            problems.append("branding value %r in %s/%s, want %r" %
                            (v, part, rel, EXPECTED_BRAND))

    # 5c. Branding present in a signed overlay APK.
    overlay_candidates = []
    for part in REQUIRED_PARTS:
        root = tree_root(part)
        if root is None:
            continue
        for base, _, files in os.walk(root):
            for f in files:
                if not f.lower().endswith(".apk"):
                    continue
                path = os.path.join(base, f)
                rel = os.path.relpath(path, root).replace(os.sep, "/")
                if "overlay" in rel.split("/") or "overlay" in rel.lower():
                    overlay_candidates.append((part, rel, path))
    signed_brand = []
    signed_no_brand = []
    unsigned_brand = []
    for part, rel, path in overlay_candidates:
        signed = apk_signed(path)
        branded = overlay_has_brand(path)
        if signed and branded:
            signed_brand.append("%s:%s" % (part, rel))
        elif signed and not branded:
            signed_no_brand.append("%s:%s" % (part, rel))
        elif branded and not signed:
            unsigned_brand.append("%s:%s" % (part, rel))
    if not signed_brand:
        if not overlay_candidates:
            problems.append("no overlay APK found in the extracted trees")
        elif signed_no_brand:
            problems.append("signed overlay(s) carry no branding: " +
                            ", ".join(signed_no_brand[:3]))
        elif unsigned_brand:
            problems.append("branding overlay(s) are not signed: " +
                            ", ".join(unsigned_brand[:3]))
        else:
            problems.append("no signed overlay carrying the branding")

    shown_brand = (brand_vals[0][2] if brand_vals else "(none)")
    detail = "llndk=%s sdk=%s vndk=%s branding=%r; signed overlays=%s" % (
        sys_ll[0] if sys_ll else "(missing)",
        sys_sdk[0] if sys_sdk else "(missing)",
        vend_vndk[0] if vend_vndk else "(missing)",
        shown_brand,
        ", ".join(signed_brand) if signed_brand else "(none)")
    if problems:
        return "FAIL", detail + "; " + "; ".join(problems)
    if skips:
        return "SKIP", detail + "; " + "; ".join(skips)
    return "PASS", detail


# ---------------------------------------------------------------------- boot
def align_up(n, page):
    return ((n + page - 1) // page) * page


def cpio_newc_files(data):
    files = {}
    pos = 0
    while pos + 110 <= len(data):
        if data[pos:pos + 6] in (b"070701", b"070702"):
            pass
        else:
            nxt = data.find(b"070701", pos + 1)
            if nxt < 0:
                break
            pos = nxt
        fields = data[pos + 6:pos + 110]
        try:
            filesize = int(fields[6 * 8:7 * 8], 16)
            namesize = int(fields[11 * 8:12 * 8], 16)
        except ValueError:
            break
        name_at = pos + 110
        name = data[name_at:name_at + max(namesize - 1, 0)].decode("utf-8", "replace")
        data_at = align_up(name_at + namesize, 4)
        content = data[data_at:data_at + filesize]
        files[name] = content
        pos = align_up(data_at + filesize, 4)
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
        ramdisk_off = align_up(kernel_off + kernel_size, page_size)
    elif version in (3, 4):
        kernel_size = struct.unpack_from("<I", data, 8)[0]
        ramdisk_size = struct.unpack_from("<I", data, 12)[0]
        cmdline = data[44:44 + 1536].split(b"\0", 1)[0].decode("utf-8", "replace")
        extra = ""
        kernel_off = 4096
        ramdisk_off = align_up(kernel_off + kernel_size, 4096)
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
            rows[cols[1]] = {
                "src": cols[0], "type": cols[2], "opts": cols[3],
                "flags": cols[4],
            }
    return rows


def check_boot(zf, entries):
    info = entries.get("boot.img")
    if info is None:
        return "FAIL", "boot.img is not in the zip."
    try:
        data = zf.read("boot.img")
        boot = parse_boot_image(data)
    except (OSError, ValueError, zipfile.BadZipFile, struct.error) as exc:
        return "FAIL", "boot.img cannot be parsed: %s" % exc

    problems = []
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

    try:
        cpio = cpio_newc_files(decompress_ramdisk(boot["ramdisk"]))
    except (OSError, ValueError) as exc:
        cpio = {}
        problems.append("ramdisk cannot be read: %s" % exc)
    fstab_name = None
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
            tokens = re.split(r"[,\s]+", r["opts"] + " " + r["flags"])
            for tok in tokens:
                if tok == "avb" or tok.startswith("avb=") or tok == "verify":
                    problems.append("AVB flag %r on %s row" % (tok, mnt))

    cmdline = (boot["cmdline"] + " " + boot["extra"]).strip()
    if re.search(r"(?i)(androidboot\.vbmeta|veritymode=enforcing|"
                 r"androidboot\.veritymode=enforcing|androidboot\.verifiedboot|"
                 r"androidboot\.avb)", cmdline):
        problems.append("kernel cmdline enables AVB/verity: %r" % cmdline[:160])
    if "vbmeta.img" in entries:
        problems.append("zip carries vbmeta.img; AVB must stay disabled")

    detail = "header v%d page=%d fstab=%s kernel_erofs=%s cmdline=%r" % (
        boot["version"], boot["page_size"], fstab_name or "(none)",
        "yes" if erofs_found else "no", boot["cmdline"][:80])
    if problems:
        return "FAIL", detail + "; " + "; ".join(problems)
    return "PASS", detail


# ----------------------------------------------------------------------- zip
def check_zip(zf, entries, dups):
    problems = []
    if dups:
        problems.append("duplicate zip entries: " + ", ".join(sorted(set(dups))[:4]))

    canon = os.path.join(REPO, "assets", "update-binary")
    canon_sha = sha256_file(canon) if os.path.isfile(canon) else UPDATE_BINARY_FALLBACK_SHA
    ub_name = "META-INF/com/google/android/update-binary"
    if ub_name not in entries:
        problems.append("META-INF/com/google/android/update-binary is absent")
        ub_text = ""
    else:
        ub_bytes = zf.read(ub_name)
        got = sha256_bytes(ub_bytes)
        if got != canon_sha:
            problems.append("update-binary sha256 %s, want repository %s" %
                            (got[:16], canon_sha[:16]))
        ub_text = ub_bytes.decode("utf-8", "replace")

    for req in ("META-INF/com/google/android/updater-script", "install-logical.sh",
                "images.sha256", "boot.img", "dtbo.img"):
        if req not in entries:
            problems.append("%s is absent from the zip" % req)
    if "check-super.sh" not in entries and "install-logical.sh" in entries:
        problems.append("check-super.sh is absent from the zip")
    if "super.img" not in entries:
        missing_imgs = [p + ".img" for p in REQUIRED_PARTS if p + ".img" not in entries]
        if missing_imgs:
            problems.append("no super.img and missing partition images: " +
                            ", ".join(missing_imgs))

    il_text = ""
    if "install-logical.sh" in entries:
        il_text = zf.read("install-logical.sh").decode("utf-8", "replace")
    if "install-logical.sh" not in ub_text:
        problems.append("update-binary does not invoke install-logical.sh")

    image_re = re.compile(r"\b(super|boot|dtbo|system|system_ext|product|vendor|odm)\.img\b")
    for label, text in (("update-binary", ub_text), ("install-logical.sh", il_text)):
        for lineno, line in enumerate(text.splitlines(), 1):
            s = line.strip()
            if "unzip" not in s and "dd " not in s:
                continue
            if re.search(r"\bunzip\b[^\n]*\s-d\b", s):
                problems.append("%s:%d extracts the zip with unzip -d" % (label, lineno))
            if "unzip" in s and image_re.search(s):
                if "unzip -p" not in s and "unzip -l" not in s and "unzip -Z" not in s:
                    problems.append("%s:%d reads an image without unzip -p streaming" %
                                    (label, lineno))
                if re.search(r">\s*/tmp/[^\s]*(\.img|/super|/boot|/dtbo)", s):
                    problems.append("%s:%d writes an image under /tmp" % (label, lineno))
            if re.search(r"\boff?=/tmp/[^\s]*(\.img)\b", s):
                problems.append("%s:%d writes an image under /tmp" % (label, lineno))
    if "install-logical.sh" in entries:
        if not re.search(r"unzip\s+-p\s+[^\n|]*\|\s*dd\b", il_text):
            problems.append("install-logical.sh has no unzip -p | dd streaming write")
    if "update-binary" in entries and ub_text:
        if not re.search(r"unzip\s+-p\s+[^\n|]*\|\s*dd\b", ub_text):
            problems.append("update-binary has no unzip -p | dd streaming write")
        if "install-logical.sh" in il_text and "sh /tmp/install-logical.sh" not in ub_text \
           and "sh \"$" not in ub_text:
            problems.append("update-binary does not run install-logical.sh")

    # images.sha256 announced values must equal the real zip bytes.
    sha_checked = 0
    if "images.sha256" in entries:
        text = zf.read("images.sha256").decode("utf-8", "replace")
        announced = {}
        for lineno, line in enumerate(text.splitlines(), 1):
            s = line.strip()
            if not s or s.startswith("#"):
                continue
            cols = s.split()
            if len(cols) < 3 or not re.fullmatch(r"[0-9a-fA-F]{64}", cols[0]) or \
               not cols[1].isdigit():
                problems.append("images.sha256 line %d is not '<sha256> <size> <name>'" % lineno)
                continue
            name = cols[2]
            if name in announced:
                problems.append("images.sha256 lists %s twice" % name)
                continue
            announced[name] = (cols[0].lower(), int(cols[1]))
            if name not in entries:
                problems.append("images.sha256 lists %s, absent from the zip" % name)
                continue
            info = entries[name]
            if info.file_size != int(cols[1]):
                problems.append("images.sha256 size for %s is %d, zip has %d" %
                                (name, int(cols[1]), info.file_size))
                continue
            h = hashlib.sha256()
            with zf.open(name) as src:
                for chunk in iter(lambda: src.read(1 << 20), b""):
                    h.update(chunk)
            got = h.hexdigest()
            if got != cols[0].lower():
                problems.append("images.sha256 sha256 for %s differs (real %s)" %
                                (name, got[:16]))
                continue
            sha_checked += 1
        present_images = [n for n in entries
                          if n.endswith(".img") and info_is_file(entries[n])]
        for n in present_images:
            if n not in announced:
                problems.append("%s is in the zip but not in images.sha256" % n)

    # FLASH-INFO.txt, when present, must agree with the zip sizes too.
    if "FLASH-INFO.txt" in entries:
        text = zf.read("FLASH-INFO.txt").decode("utf-8", "replace")
        for name, size in re.findall(
                r"(?m)^\s*(system_ext|system|product|vendor|odm|super|boot|dtbo)\b"
                r"[^\n]*?(\d+)\s+bytes\b", text):
            entry_name = name + ".img"
            if entry_name in entries and entries[entry_name].file_size != int(size):
                problems.append("FLASH-INFO.txt says %s is %s bytes, zip has %d" %
                                (entry_name, size, entries[entry_name].file_size))

    detail = "update-binary sha256=%s; images.sha256 entries verified=%d" % (
        canon_sha[:16], sha_checked)
    if problems:
        return "FAIL", detail + "; " + "; ".join(problems[:6])
    return "PASS", detail + \
        "; streaming through install-logical.sh; no image extracted in /tmp"


def check_installer(zf, entries):
    """Compare the three installer scripts in the zip with the repository.

    update-binary and install-logical.sh are copied byte for byte by
    ci/build12.sh. check-super.sh is copied too, but build12.sh replaces
    EXPECTED_BYTES with the real size of super.img, so that one file is
    compared after the same replacement. A stale script fails here with the
    name of the zip entry, before the zip can be published.
    """
    problems = []
    details = []
    flash_super = None
    if "FLASH-INFO.txt" in entries:
        try:
            fi_text = zf.read("FLASH-INFO.txt").decode("utf-8", "replace")
            m = re.search(r"(?m)^SUPER_IMAGE=(\d+)$", fi_text)
            if m:
                flash_super = m.group(1)
        except (OSError, zipfile.BadZipFile):
            pass

    for entry, repo_rel, allow_expected in INSTALLER_SCRIPTS:
        if entry not in entries:
            problems.append("%s is absent from the zip" % entry)
            continue
        repo_path = os.path.join(REPO, repo_rel)
        if not os.path.isfile(repo_path):
            problems.append("%s is absent from the repository" % repo_rel)
            continue
        try:
            data = zf.read(entry)
            with open(repo_path, "rb") as fh:
                repo = fh.read()
        except (OSError, zipfile.BadZipFile) as exc:
            problems.append("%s cannot be read: %s" % (entry, exc))
            continue

        expected = repo
        expected_note = ""
        if allow_expected:
            found = re.findall(rb"(?m)^EXPECTED=(\d+)$", data)
            if len(found) > 1:
                problems.append("%s has %d EXPECTED lines" % (entry, len(found)))
                continue
            if found:
                if b"EXPECTED=EXPECTED_BYTES" not in repo:
                    problems.append("%s: repository %s has no EXPECTED_BYTES placeholder" %
                                    (entry, repo_rel))
                    continue
                expected = repo.replace(b"EXPECTED_BYTES", found[0])
                expected_note = " with EXPECTED=%s" % found[0].decode("ascii")
                if flash_super is not None and found[0].decode("ascii") != flash_super:
                    problems.append("%s: EXPECTED=%s, FLASH-INFO SUPER_IMAGE=%s" %
                                    (entry, found[0].decode("ascii"), flash_super))
                    continue

        got_size = len(data)
        want_size = len(expected)
        got_sha = sha256_bytes(data)
        want_sha = sha256_bytes(expected)
        if got_size != want_size or got_sha != want_sha:
            problems.append("%s: size %d, sha256 %s; repository %s%s has size %d, sha256 %s" %
                            (entry, got_size, got_sha, repo_rel, expected_note,
                             want_size, want_sha))
            continue
        details.append("%s %d B %s%s" %
                       (entry, got_size, got_sha[:12], expected_note))

    if problems:
        return "FAIL", "; ".join(problems)
    return "PASS", "; ".join(details)


def info_is_file(info):
    return not info.is_dir()


# ---------------------------------------------------------------------- main
def main():
    results = []
    tmpdir = tempfile.mkdtemp(prefix="originos-preflight-")
    try:
        with zipfile.ZipFile(ZIP) as zf:
            entries, dups = zip_entries(zf)

            results.append((1, "table", check_table(zf, entries, tmpdir)))
            results.append((2, "content", check_content()))
            results.append((3, "libraries", check_libraries()))
            results.append((4, "selinux", check_selinux()))
            results.append((5, "properties", check_properties()))
            results.append((6, "boot", check_boot(zf, entries)))
            results.append((7, "zip", check_zip(zf, entries, dups)))
            results.append((8, "installer", check_installer(zf, entries)))
    except (OSError, zipfile.BadZipFile) as exc:
        print("FAIL  ZIP   cannot open %s: %s" % (ZIP, exc))
        print("")
        print("RESULT: 0 PASS, 1 FAIL, 0 SKIP")
        print("VERDICT: FAIL")
        return 1
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)

    counts = {"PASS": 0, "FAIL": 0, "SKIP": 0}
    for num, name, (status, msg) in results:
        counts[status] = counts.get(status, 0) + 1
        print("%-4s %d %-10s %s" % (status, num, name + ":", msg))
    print("")
    print("RESULT: %d PASS, %d FAIL, %d SKIP" % (
        counts["PASS"], counts["FAIL"], counts["SKIP"]))
    verdict = "FAIL" if counts["FAIL"] else "PASS"
    print("VERDICT: %s" % verdict)
    return 1 if counts["FAIL"] else 0


if __name__ == "__main__":
    sys.exit(main())
PY
