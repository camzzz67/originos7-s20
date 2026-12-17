#!/usr/bin/env python3
"""health_fix.py - check and prepare the two halves of the health HAL path.

Android 17 BatteryService tries an AIDL IHealth first, then a HIDL IHealth
through HealthServiceWrapperHidl. If neither answers, BatteryService throws
and system_server restarts in a loop (docs/BOOT-DIAG.md section 17.3).

This tool checks, on a build tree or a mounted system/vendor pair:
  system   /system/framework/*health*.jar (the HIDL Java client)
  vendor   health@2.1 service binary, its rc, its VINTF declaration

Modes:
  --check   read only, default. Exit 0 if both halves are present, 3 if a
            fix is needed or the vendor binary is absent.
  --apply   write the missing vendor rc/VINTF fragment from templates, and
            install --health-jar as /system/framework/android.hardware.health-
            V2.0-java.jar when no *health*.jar exists. Keeps a state file so
            --revert removes only what this tool created.
  --revert  remove the files listed in the state file, if their bytes match.

Usage:
  python3 hw/health/health_fix.py --tree work/rebuild --check
  python3 hw/health/health_fix.py --tree work/rebuild --apply \
      --health-jar /path/to/android.hardware.health-V2.0-java.jar
  python3 hw/health/health_fix.py --system work/rebuild/system \
      --vendor work/rebuild/vendor --check
  python3 hw/health/health_fix.py --tree work/rebuild --revert

Exit codes: 0 OK / done, 2 usage, missing input or unverifiable jar,
3 a change is still needed (--check/--apply), 4 state/revert problem.
"""

import argparse
import glob
import hashlib
import json
import os
import stat
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
TEMPLATE_RC = os.path.join(
    HERE, "templates", "vendor", "etc", "init",
    "android.hardware.health@2.1-service-samsung.rc")
TEMPLATE_MANIFEST = os.path.join(
    HERE, "templates", "vendor", "etc", "vintf", "manifest",
    "android.hardware.health@2.1-samsung.xml")
RC_REL = os.path.join("etc", "init", "android.hardware.health@2.1-service-samsung.rc")
FRAGMENT_REL = os.path.join("etc", "vintf", "manifest",
                            "android.hardware.health@2.1-samsung.xml")
JAR_NAME = "android.hardware.health-V2.0-java.jar"


def die(msg, code=2):
    print("ERROR: %s" % msg, file=sys.stderr)
    sys.exit(code)


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def sha256_bytes(data):
    return hashlib.sha256(data).hexdigest()


def resolve_system(tree):
    if os.path.isdir(os.path.join(tree, "system", "framework")):
        return os.path.join(tree, "system")
    if os.path.isdir(os.path.join(tree, "framework")):
        return tree
    return None


def resolve_vendor(tree):
    if os.path.isdir(os.path.join(tree, "vendor", "etc", "vintf")):
        return os.path.join(tree, "vendor")
    if os.path.isdir(os.path.join(tree, "etc", "vintf")):
        return tree
    return None


def service_jar_refs(framework):
    """Return which health-related strings exist in services.jar dex files."""
    path = os.path.join(framework, "services.jar")
    refs = {}
    if not os.path.isfile(path):
        return None
    needles = [
        "HealthServiceWrapperHidl",
        "HealthServiceWrapperAidl",
        "android/hardware/health/V2_0/IHealth",
        "android/hardware/health/V2_1/IHealth",
    ]
    try:
        with zipfile.ZipFile(path) as zf:
            dex_names = [n for n in zf.namelist() if n.startswith("classes") and n.endswith(".dex")]
            found = {n: False for n in needles}
            for name in dex_names:
                data = zf.read(name)
                for needle in needles:
                    if needle.encode("utf-8") in data:
                        found[needle] = True
            for needle in needles:
                refs[needle] = found[needle]
    except (OSError, zipfile.BadZipFile) as exc:
        return {"error": str(exc)}
    return refs


def inspect(system, vendor):
    framework = os.path.join(system, "framework")
    info = {
        "system": system,
        "vendor": vendor,
        "health_jars": [],
        "base_hidl_jar": os.path.isfile(os.path.join(framework, "android.hidl.base-V1.0-java.jar")),
        "services_refs": service_jar_refs(framework),
        "health_bins": [],
        "rc": os.path.isfile(os.path.join(vendor, RC_REL)),
        "rc_any_health": sorted(
            os.path.relpath(p, vendor)
            for p in glob.glob(os.path.join(vendor, "etc", "init", "*health*.rc"))),
        "manifest_files": [],
    }
    for path in sorted(glob.glob(os.path.join(framework, "*health*.jar"))):
        info["health_jars"].append({
            "name": os.path.basename(path),
            "bytes": os.path.getsize(path),
            "sha256": sha256_file(path),
        })
    for path in sorted(glob.glob(os.path.join(vendor, "bin", "hw",
                                              "android.hardware.health@2.1-service*"))):
        if os.path.isfile(path):
            info["health_bins"].append({
                "name": os.path.relpath(path, vendor),
                "bytes": os.path.getsize(path),
                "sha256": sha256_file(path),
            })
    vintf = os.path.join(vendor, "etc", "vintf")
    candidates = [os.path.join(vintf, "manifest.xml")]
    candidates += sorted(glob.glob(os.path.join(vintf, "manifest", "*.xml")))
    for path in candidates:
        if not os.path.isfile(path):
            continue
        try:
            with open(path, "r", encoding="utf-8", errors="replace") as fh:
                text = fh.read()
        except OSError:
            continue
        if "android.hardware.health" in text and "IHealth" in text:
            info["manifest_files"].append(os.path.relpath(path, vendor))
    return info


def missing_parts(info):
    missing = []
    if not info["health_bins"]:
        missing.append("vendor_binary")
    if info["health_bins"] and not info["rc"] and not info["rc_any_health"]:
        missing.append("vendor_rc")
    if info["health_bins"] and not info["manifest_files"]:
        missing.append("vendor_vintf")
    if not info["health_jars"]:
        missing.append("system_health_jar")
    return missing


def print_report(info):
    print("system   : %s" % info["system"])
    print("vendor   : %s" % info["vendor"])
    print("")
    print("SYSTEM")
    if info["health_jars"]:
        for row in info["health_jars"]:
            print("  present  %s  %d B  sha256 %s"
                  % (row["name"], row["bytes"], row["sha256"]))
    else:
        print("  ABSENT   /system/framework/*health*.jar (HIDL health client)")
    refs = info["services_refs"]
    if refs is None:
        print("  services.jar: absent")
    elif "error" in refs:
        print("  services.jar: unreadable (%s)" % refs["error"])
    else:
        for key in ("HealthServiceWrapperHidl", "HealthServiceWrapperAidl",
                    "android/hardware/health/V2_0/IHealth",
                    "android/hardware/health/V2_1/IHealth"):
            print("  services.jar: %-41s %s"
                  % (key, "present" if refs.get(key) else "ABSENT"))
    print("  %s /system/framework/android.hidl.base-V1.0-java.jar"
          % ("present" if info["base_hidl_jar"] else "ABSENT"))
    print("")
    print("VENDOR")
    if info["health_bins"]:
        for row in info["health_bins"]:
            print("  present  %s  %d B  sha256 %s"
                  % (row["name"], row["bytes"], row["sha256"]))
    else:
        print("  ABSENT   bin/hw/android.hardware.health@2.1-service*")
    print("  %s %s" % ("present" if info["rc"] else "ABSENT", RC_REL))
    if info["rc_any_health"]:
        print("  other health rc: %s" % ", ".join(info["rc_any_health"]))
    if info["manifest_files"]:
        print("  VINTF health declaration: %s" % ", ".join(info["manifest_files"]))
    else:
        print("  ABSENT   VINTF health declaration (android.hardware.health/IHealth)")
    print("")


def verdict_lines(info, missing):
    lines = []
    if "vendor_binary" in missing:
        lines.append("BLOCKED: the vendor health service binary is absent; "
                     "copy a vendor that has it (vendor image rebuild required).")
    if "vendor_rc" in missing:
        lines.append("NEED: vendor rc %s" % RC_REL)
    if "vendor_vintf" in missing:
        lines.append("NEED: vendor VINTF fragment %s" % FRAGMENT_REL)
    if "system_health_jar" in missing:
        lines.append("NEED: system HIDL client jar /system/framework/%s "
                     "(or any *health*.jar)" % JAR_NAME)
        refs = info["services_refs"]
        if isinstance(refs, dict) and "error" not in refs and not refs.get("HealthServiceWrapperHidl"):
            lines.append("NOTE: services.jar does not name HealthServiceWrapperHidl; "
                         "verify the vivo HIDL fallback before relying on the jar.")
    if not missing:
        lines.append("OK: vendor health binary + rc + VINTF and system HIDL client "
                     "jar are present. Runtime start is still phone-only.")
    if not info["base_hidl_jar"]:
        lines.append("WARN: android.hidl.base-V1.0-java.jar is not in "
                     "/system/framework; check the boot classpath of the HIDL jar.")
    return lines


def validate_health_jar(path):
    if not os.path.isfile(path):
        die("--health-jar not found: %s" % path)
    if os.path.getsize(path) == 0:
        die("--health-jar is empty: %s" % path)
    needles = [b"android/hardware/health/V2_0/IHealth",
               b"android/hardware/health/V2_1/IHealth"]
    found = []
    try:
        with zipfile.ZipFile(path) as zf:
            for name in zf.namelist():
                if not (name.startswith("classes") and name.endswith(".dex")):
                    continue
                data = zf.read(name)
                for needle in needles:
                    if needle in data:
                        found.append((name, needle.decode("utf-8")))
    except (OSError, zipfile.BadZipFile) as exc:
        die("--health-jar is not a readable jar: %s" % exc)
    if not found:
        die("--health-jar has no classes*.dex naming android/hardware/health/V2_0 "
            "or V2_1 IHealth")
    print("health jar verified: %d dex match(es), e.g. %s in %s"
          % (len(found), found[0][1], found[0][0]))


def load_state(state_dir):
    path = os.path.join(state_dir, "state.json")
    if not os.path.isfile(path):
        return []
    try:
        with open(path, "r", encoding="utf-8") as fh:
            data = json.load(fh)
        return data.get("created", [])
    except (OSError, ValueError) as exc:
        die("state file unreadable: %s" % exc, 4)


def save_state(state_dir, created):
    os.makedirs(state_dir, exist_ok=True)
    path = os.path.join(state_dir, "state.json")
    with open(path, "w", encoding="utf-8") as fh:
        json.dump({"created": created}, fh, indent=2)
        fh.write("\n")


def record_created(created, path):
    for row in created:
        if row["path"] == path:
            return
    created.append({"path": path, "bytes": os.path.getsize(path),
                    "sha256": sha256_file(path)})


def main():
    ap = argparse.ArgumentParser(
        description="Check or prepare the health HAL halves on a build tree.")
    ap.add_argument("--tree", help="build root with system/ and vendor/, or a "
                                   "partition directory (use --system/--vendor for separate trees)")
    ap.add_argument("--system", help="extracted system tree")
    ap.add_argument("--vendor", help="extracted vendor tree")
    ap.add_argument("--health-jar", help="HIDL Java health client jar to add when missing")
    ap.add_argument("--state", help="state directory (default: ./work/health-fix)")
    ap.add_argument("--check", action="store_true", help="read only (default)")
    ap.add_argument("--apply", action="store_true", help="write missing pieces")
    ap.add_argument("--revert", action="store_true", help="remove files created by --apply")
    args = ap.parse_args()

    modes = sum(bool(x) for x in (args.check, args.apply, args.revert))
    if modes > 1:
        die("choose one of --check, --apply, --revert")
    mode = "check" if args.check or modes == 0 else ("apply" if args.apply else "revert")
    state_dir = args.state or os.path.join(os.getcwd(), "work", "health-fix")

    if mode == "revert":
        if not args.state and args.tree:
            candidate = os.path.join(args.tree, ".health-fix")
            if os.path.isdir(candidate):
                state_dir = candidate
        created = load_state(state_dir)
        if not created:
            print("nothing to revert (no state in %s)" % state_dir)
            return 0
        restored = 0
        for row in reversed(created):
            path = row["path"]
            if not os.path.exists(path):
                print("already gone: %s" % path)
                continue
            if sha256_file(path) != row["sha256"]:
                print("SKIP changed file, not removed: %s" % path)
                continue
            os.remove(path)
            print("removed: %s" % path)
            restored += 1
        os.remove(os.path.join(state_dir, "state.json"))
        print("revert done, %d file(s) removed." % restored)
        return 0

    if args.tree and (args.system or args.vendor):
        die("use --tree alone or --system/--vendor, not both")
    if not args.tree and not (args.system and args.vendor):
        die("give --tree, or both --system and --vendor")
    if args.tree:
        system = resolve_system(args.tree)
        vendor = resolve_vendor(args.tree)
        if not system or not vendor:
            die("--tree %s must hold system/framework and vendor/etc/vintf "
                "(or be a single partition with --system/--vendor)" % args.tree)
        if not args.state:
            state_dir = os.path.join(args.tree, ".health-fix")
    else:
        system = resolve_system(args.system)
        vendor = resolve_vendor(args.vendor)
        if not system:
            die("--system %s has no framework directory" % args.system)
        if not vendor:
            die("--vendor %s has no etc/vintf directory" % args.vendor)

    if not os.path.isdir(os.path.join(system, "framework")):
        die("system framework directory missing: %s" % system)
    if not os.path.isdir(os.path.join(vendor, "etc", "vintf")):
        die("vendor etc/vintf directory missing: %s" % vendor)

    info = inspect(system, vendor)
    missing = missing_parts(info)
    print_report(info)
    for line in verdict_lines(info, missing):
        print(line)

    if mode == "check":
        return 0 if not missing else 3

    # apply: validate everything before writing anything
    if "vendor_binary" in missing:
        die("cannot apply: the vendor health binary is absent from %s" % vendor)
    for tpl in (TEMPLATE_RC, TEMPLATE_MANIFEST):
        if not os.path.isfile(tpl):
            die("template missing: %s" % tpl)
    jar_source = None
    if "system_health_jar" in missing:
        if not args.health_jar:
            die("no *health*.jar in %s; pass --health-jar <android.hardware.health-"
                "V2.0-java.jar> to install one" % os.path.join(system, "framework"))
        validate_health_jar(args.health_jar)
        jar_source = args.health_jar

    created = load_state(state_dir)
    writes = []
    if "vendor_rc" in missing:
        dst = os.path.join(vendor, RC_REL)
        if os.path.exists(dst):
            die("refusing to overwrite existing %s" % dst)
        writes.append((TEMPLATE_RC, dst, 0o644))
    if "vendor_vintf" in missing:
        dst = os.path.join(vendor, FRAGMENT_REL)
        if os.path.exists(dst):
            die("refusing to overwrite existing %s" % dst)
        writes.append((TEMPLATE_MANIFEST, dst, 0o644))
    if jar_source:
        dst = os.path.join(system, "framework", JAR_NAME)
        if os.path.exists(dst):
            die("refusing to overwrite existing %s" % dst)
        writes.append((jar_source, dst, 0o644))

    for src, dst, mode_bits in writes:
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        with open(src, "rb") as fi, open(dst, "wb") as fo:
            fo.write(fi.read())
        os.chmod(dst, mode_bits)
        record_created(created, dst)
        print("wrote: %s" % dst)
    save_state(state_dir, created)
    print("state: %s" % os.path.join(state_dir, "state.json"))
    print("")

    info = inspect(system, vendor)
    missing = missing_parts(info)
    for line in verdict_lines(info, missing):
        print(line)
    return 0 if not missing else 3


if __name__ == "__main__":
    sys.exit(main())
