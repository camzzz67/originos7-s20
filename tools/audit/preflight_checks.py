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


def manifest_rel(row):
    rel = row["dest"].lstrip("/")
    if rel.startswith("system/"):
        rel = rel[len("system/"):]
    return rel.rstrip("/") + "/" + row["name"] if rel else row["name"]


def manifest_installed_path(sys_root, row):
    if sys_root is None:
        return None
    return tree_path(sys_root, "system", manifest_rel(row))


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

    tmp = make_tmpdir("originos-closure-")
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

        def stage_real(src, dst):
            if os.path.lexists(dst):
                return
            try:
                if os.path.islink(src):
                    try:
                        os.link(src, dst, follow_symlinks=False)
                    except (OSError, NotImplementedError):
                        os.symlink(os.readlink(src), dst)
                else:
                    try:
                        os.link(src, dst)
                    except OSError:
                        shutil.copy2(src, dst)
            except OSError:
                pass

        def stage_dir(src, dst, exclude=frozenset()):
            if not src or not os.path.isdir(src):
                return
            for base, _, files in os.walk(src):
                for fn in files:
                    if fn in exclude:
                        continue
                    stage_real(os.path.join(base, fn), os.path.join(dst, fn))

        manifest_names = {row["name"] for row in rows}
        stage_dir(sys64, dirs["sys64"], manifest_names)
        stage_dir(sys32, dirs["sys32"], manifest_names)
        se64 = tree_path(se_root, "system_ext", "lib64") if se_root else None
        se32 = tree_path(se_root, "system_ext", "lib") if se_root else None
        stage_dir(se64, dirs["se64"])
        stage_dir(se32, dirs["se32"])
        for row in rows:
            p = manifest_installed_path(sys_root, row)
            abi = "lib64" if row["abi"] == "arm64" else "lib"
            dest = os.path.join(dirs[abi], row["name"])
            if p and os.path.isfile(p):
                stage_real(p, dest)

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
            rel = manifest_rel(row)
            p = manifest_installed_path(sys_root, row)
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


