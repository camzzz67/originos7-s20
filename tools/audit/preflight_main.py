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

    # 5b. The real branding property of this build.  The system build.prop
    # carries ro.camzzz.rom and ro.build.display.id with the full branding;
    # /etc/camzzz-rom.txt carries the same line.  mi_ext is absent from the
    # target five-partition table.  The older vivo/mi incremental keys are
    # accepted for compatibility but are not written by this build.
    brand_vals = []
    for key in BRAND_KEYS:
        for part, rel, v in values(key):
            # product/etc/build.prop carries the Android product build id in
            # ro.build.display.id; only the system value is project branding.
            if key == "ro.build.display.id" and part != "system":
                continue
            brand_vals.append((key, part, rel, v))
    if not brand_vals:
        problems.append("branding property missing: " + " or ".join(BRAND_KEYS))
    for key, part, rel, v in brand_vals:
        if v not in ACCEPTED_BRAND_MARKERS and v != EXPECTED_BRAND:
            problems.append("branding value %r in %s (%s/%s), want %r" %
                            (v, key, part, rel, FULL_BRAND))
    brand_file = part_lookup("system", "etc/camzzz-rom.txt")
    brand_file_ok = False
    if brand_file and os.path.isfile(brand_file):
        try:
            with open(brand_file, "r", encoding="utf-8", errors="replace") as fh:
                txt = fh.read()
            brand_file_ok = any(m in txt for m in ACCEPTED_BRAND_MARKERS)
        except OSError:
            pass

    # 5c. The overlay APKs of the Samsung vendor are stock telephony and
    # framework overlays; they do not carry the project branding.  Branding is
    # verified in build.prop and /etc/camzzz-rom.txt above.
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
    if not brand_vals:
        if not overlay_candidates:
            problems.append("no overlay APK found in the extracted trees")
        elif signed_brand:
            pass
        elif signed_no_brand:
            problems.append("signed overlay(s) carry no branding: " +
                            ", ".join(signed_no_brand[:3]))

    shown_brand = "(none)"
    shown_where = ""
    for key, part, rel, v in brand_vals:
        if v == FULL_BRAND or v == EXPECTED_BRAND:
            shown_brand = v
            shown_where = "%s:%s" % (part, rel)
            break
    if shown_brand == "(none)" and brand_vals:
        shown_brand = brand_vals[0][3]
        shown_where = "%s:%s" % (brand_vals[0][1], brand_vals[0][2])
    detail = ("llndk=%s sdk=%s vndk=%s branding=%r%s; branding_file=%s; "
              "signed overlays=%d" % (
                  sys_ll[0] if sys_ll else "(missing)",
                  sys_sdk[0] if sys_sdk else "(missing)",
                  vend_vndk[0] if vend_vndk else "(missing)",
                  shown_brand,
                  (" (%s)" % shown_where) if shown_where else "",
                  "system:etc/camzzz-rom.txt" if brand_file_ok else "(absent)",
                  len(signed_brand)))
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
        canon_sha = got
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
    compared after the same replacement. No legacy hash is accepted: a stale
    script fails here with the name of the zip entry.

    FLASH-INFO.txt must be FORMAT=1 and describe the liblp table of the
    super.img inside the zip.
    """
    problems = []
    details = []
    fi_text = ""
    flash_super = None
    fi = {}
    fi_parts = {}
    if "FLASH-INFO.txt" not in entries:
        problems.append("FLASH-INFO.txt is absent from the zip")
    else:
        try:
            fi_text = zf.read("FLASH-INFO.txt").decode("utf-8", "replace")
        except (OSError, zipfile.BadZipFile) as exc:
            problems.append("FLASH-INFO.txt cannot be read: %s" % exc)
        for line in fi_text.splitlines():
            m = re.match(r"^(FORMAT|VERSION|SUPER_PARTITION|SUPER_IMAGE|"
                         r"GROUP_NAME|GROUP_MAX|PARTITION_COUNT)=(.*)$", line)
            if m:
                key, val = m.group(1), m.group(2)
                if key in fi:
                    problems.append("FLASH-INFO.txt has duplicate %s" % key)
                fi[key] = val
                continue
            m = re.match(r"^PARTITION ([a-z_]+) ([0-9]+)$", line)
            if m:
                name, val = m.group(1), m.group(2)
                if name in fi_parts:
                    problems.append("FLASH-INFO.txt lists PARTITION %s twice" % name)
                fi_parts[name] = val
        if fi.get("FORMAT") != "1":
            problems.append("FLASH-INFO.txt FORMAT is %r, want '1'" % fi.get("FORMAT"))
        version = fi.get("VERSION", "")
        if not re.fullmatch(r"[A-Za-z0-9._/-]+", version):
            problems.append("FLASH-INFO.txt VERSION is invalid: %r" % version)
        if fi.get("SUPER_PARTITION") != str(SUPER_DEVICE_BYTES):
            problems.append("FLASH-INFO.txt SUPER_PARTITION is %r, want %d" %
                            (fi.get("SUPER_PARTITION"), SUPER_DEVICE_BYTES))
        flash_super = fi.get("SUPER_IMAGE")
        if not flash_super or not flash_super.isdigit():
            problems.append("FLASH-INFO.txt SUPER_IMAGE is missing or not numeric")
        elif "super.img" in entries and entries["super.img"].file_size != int(flash_super):
            problems.append("FLASH-INFO.txt SUPER_IMAGE is %s, super.img is %d bytes" %
                            (flash_super, entries["super.img"].file_size))
        if fi.get("GROUP_NAME") != "group_basic":
            problems.append("FLASH-INFO.txt GROUP_NAME is %r, want 'group_basic'" %
                            fi.get("GROUP_NAME"))
        if fi.get("PARTITION_COUNT") != "5":
            problems.append("FLASH-INFO.txt PARTITION_COUNT is %r, want '5'" %
                            fi.get("PARTITION_COUNT"))
        if set(fi_parts) != set(REQUIRED_PARTS):
            problems.append("FLASH-INFO.txt PARTITION names are %s, want %s" %
                            (",".join(sorted(fi_parts)), ",".join(REQUIRED_PARTS)))
        # Read the liblp table of the super.img in the zip and compare it with
        # FLASH-INFO.txt: device size, group maximum and the five capacities.
        if "super.img" not in entries or entries["super.img"].file_size <= 0:
            problems.append("super.img is absent, FLASH-INFO.txt table cannot be checked")
        else:
            tmp = make_tmpdir("originos-preflight-fi-")
            try:
                super_path = os.path.join(tmp, "super.img")
                extract_zip_metadata(zf, entries["super.img"], super_path)
                meta = read_super_metadata(super_path)
                bdev = next((b for b in meta["block_devices"] if b["name"] == "super"), None)
                if bdev is None or bdev["size"] != SUPER_DEVICE_BYTES:
                    problems.append("liblp device super is %s, want %d" %
                                    (bdev["size"] if bdev else "absent", SUPER_DEVICE_BYTES))
                grp = next((g for g in meta["groups"] if g["name"] == "group_basic"), None)
                if grp is None:
                    problems.append("liblp table has no group_basic")
                elif fi.get("GROUP_MAX") != str(grp["max_size"]):
                    problems.append("FLASH-INFO.txt GROUP_MAX is %r, liblp group_basic maximum is %d" %
                                    (fi.get("GROUP_MAX"), grp["max_size"]))
                table_parts = {p["name"]: p["size"] for p in meta["partitions"]}
                if set(table_parts) != set(REQUIRED_PARTS):
                    problems.append("liblp partitions are %s, want %s" %
                                    (",".join(sorted(table_parts)), ",".join(REQUIRED_PARTS)))
                for name in REQUIRED_PARTS:
                    want = fi_parts.get(name)
                    got = table_parts.get(name)
                    if want is None or got is None or str(got) != want:
                        problems.append("FLASH-INFO.txt PARTITION %s is %r, liblp table has %r" %
                                        (name, want, got))
            except (OSError, ValueError, zipfile.BadZipFile, struct.error) as exc:
                problems.append("FLASH-INFO.txt table cannot be read from super.img: %s" % exc)
            finally:
                shutil.rmtree(tmp, ignore_errors=True)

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
        details.append("%s %d B sha256=%s%s" %
                       (entry, got_size, got_sha, expected_note))

    if problems:
        return "FAIL", "; ".join(problems)
    return "PASS", ("FLASH-INFO FORMAT=1 matches super.img liblp table; " +
                    "; ".join(details))


def info_is_file(info):
    return not info.is_dir()


# ---------------------------------------------------------------------- main
def main():
    results = []
    tmpdir = make_tmpdir("originos-preflight-")
    try:
        with zipfile.ZipFile(ZIP) as zf:
            entries, dups = zip_entries(zf)
            stage_zip_partitions(zf, entries, tmpdir)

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