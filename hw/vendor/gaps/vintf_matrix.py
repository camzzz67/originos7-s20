#!/usr/bin/env python3
"""vintf_matrix.py - read VINTF files and compare them, entry by entry.

It reads four kinds of file:

  device manifest          vendor/etc/vintf/manifest.xml        (+ manifest/*.xml)
  device matrix            vendor/etc/vintf/compatibility_matrix.xml
  framework manifest       system/etc/vintf/manifest.xml        (+ manifest/*.xml)
  framework matrix         system/etc/vintf/compatibility_matrix.<level>.xml

and it reports four directions:

  1. device matrix  -> framework manifest   required HALs the system must serve
  2. framework matrix -> device manifest    HALs the system requires from vendor
  3. framework manifest -> device matrix    HALs the vendor does not ask for
  4. device manifest -> implementation      HALs declared with no service

Direction 1 and 2 are blocking when the boot enforces the check. Direction 3 is
informative. Direction 4 is a warning unless the HAL is needed by the system.

Match rules follow AOSP, source.android.com/docs/core/architecture/vintf/
match-rules: a HIDL HAL with the same name, the same major version, a minor
version greater or equal, the same interface and the same instance matches.
AIDL matches on name, interface, instance and version greater or equal.

No third-party module is needed. Python 3.8 or newer.

    python3 vintf_matrix.py --device-matrix V/xml --device-manifest V/xml.v \
        --framework-manifest S/xml --framework-matrix S/matrix.7.xml
    python3 vintf_matrix.py ... --json report.json
    python3 vintf_matrix.py ... --check          # exit 1 when a blocker is found
"""

import argparse
import glob
import json
import os
import re
import sys
import xml.etree.ElementTree as ET

HIDL = "hidl"
AIDL = "aidl"
NATIVE = "native"


class Entry:
    """One HAL requirement or one HAL offer."""

    __slots__ = ("format", "name", "versions", "interface", "instance", "source", "raw",
                 "optional", "regex")

    def __init__(self, fmt, name, versions, interface, instance, source="", raw="", optional=False,
                 regex=None):
        self.regex = regex
        self.format = fmt
        self.name = name
        self.versions = versions          # list of (major, minor_min, minor_max) for hidl,
                                          # list of (major,) for aidl, list of (major, minor) for native
        self.interface = interface        # None means "any interface of this name"
        self.instance = instance
        self.source = source
        self.raw = raw
        self.optional = optional

    def key(self):
        return (self.format, self.name, self.interface, self.instance, self.regex)

    def label(self):
        if self.format == HIDL:
            vers = ",".join(
                "%d.%d" % (v[0], v[1]) if v[1] == v[2] else "%d.%d-%d" % v
                for v in self.versions
            )
            if self.interface is None:
                return "%s@%s (any interface)" % (self.name, vers)
            inst = self.instance if self.regex is None else "regex:%s" % self.regex
            return "%s@%s::%s/%s" % (self.name, vers, self.interface, inst)
        if self.format == AIDL:
            vers = ",".join(
                str(v[0]) if len(v) < 2 or v[1] == AIDL_ANY_MINOR else "%d-%d" % (v[0], v[1])
                for v in self.versions
            )
            if self.interface is None:
                return "%s v%s (any interface)" % (self.name, vers)
            inst = self.instance if self.regex is None else "regex:%s" % self.regex
            return "%s.%s/%s v%s" % (self.name, self.interface, inst, vers)
        return "%s %s" % (self.name, ",".join("%d.%d" % v for v in self.versions))

    def to_dict(self):
        return {
            "format": self.format,
            "name": self.name,
            "versions": [list(v) for v in self.versions],
            "interface": self.interface,
            "instance": self.instance,
            "regex": self.regex,
            "optional": self.optional,
            "source": self.source,
            "label": self.label(),
        }


# ---------------------------------------------------------------- version parse

def _hidl_version(text):
    """'7.1' -> (7,1,1); '7.0-1' -> (7,0,1). Raises ValueError when unreadable."""
    text = text.strip()
    m = re.fullmatch(r"(\d+)\.(\d+)(?:-(\d+))?", text)
    if not m:
        raise ValueError("bad HIDL version %r" % text)
    major = int(m.group(1))
    lo = int(m.group(2))
    hi = int(m.group(3)) if m.group(3) is not None else lo
    return (major, lo, hi)


AIDL_ANY_MINOR = 2 ** 31


def _aidl_version(text):
    """'1' -> (1, ANY); '1-2' -> (1, 2). A plain AIDL version means 'this one
    or newer', a range means 'between these two'."""
    text = text.strip()
    m = re.fullmatch(r"(?:v)?(\d+)(?:-(\d+))?", text)
    if not m:
        raise ValueError("bad AIDL version %r" % text)
    lo = int(m.group(1))
    hi = int(m.group(2)) if m.group(2) is not None else AIDL_ANY_MINOR
    return (lo, hi)


def _native_version(text):
    text = text.strip()
    m = re.fullmatch(r"(\d+)\.(\d+)", text)
    if not m:
        return (0, 0)
    return (int(m.group(1)), int(m.group(2)))


def _parse_fqname(fmt, fqname):
    """'@7.1::IDevicesFactory/default' -> (version, interface, instance).

    AIDL uses 'ISensorManager/default' and keeps version 1 when the manifest
    gives none.
    """
    text = fqname.strip()
    if fmt == HIDL:
        # The instance may contain '/', as in @2.4::ICameraProvider/internal/0
        m = re.fullmatch(r"@(\d+\.\d+(?:-\d+)?)::(\w+)/([\w.\-/]+)", text)
        if not m:
            return None
        return (_hidl_version(m.group(1)), m.group(2), m.group(3))
    if fmt == AIDL:
        m = re.fullmatch(r"(?:v(\d+)::)?([\w.]+)/([\w.\-/]+)", text)
        if not m:
            return None
        ver = int(m.group(1)) if m.group(1) else 1
        iface = m.group(2).split(".")[-1]
        return ((ver, ver), iface, m.group(3))
    return None


# ---------------------------------------------------------------- file reading

def _root(path):
    try:
        return ET.parse(path).getroot()
    except (ET.ParseError, OSError) as exc:
        raise SystemExit("cannot read %s: %s" % (path, exc))


def read_manifest(path, origin=None):
    """Read one manifest file into a list of Entry. origin names it in reports."""
    origin = origin or os.path.basename(path)
    root = _root(path)
    tag = root.tag
    if tag not in ("manifest", "compatibility-matrix"):
        raise SystemExit("%s is not a VINTF file (root <%s>)" % (path, tag))
    return _entries(root, origin, is_matrix=(tag == "compatibility-matrix"))


def _entries(root, origin, is_matrix, device_level=None):
    out = []
    for hal in root.findall("hal"):
        if device_level is not None:
            maxl = hal.get("max-level") or hal.get("maxLevel")
            minl = hal.get("min-level") or hal.get("minLevel")
            if maxl and int(maxl) < device_level:
                continue
            if minl and int(minl) > device_level:
                continue
        fmt = hal.get("format", HIDL)
        name = (hal.findtext("name") or "").strip()
        if not name:
            continue
        optional = hal.get("optional") == "true"
        versions = []
        for v in hal.findall("version"):
            text = (v.text or "").strip()
            if not text:
                continue
            if fmt == HIDL:
                versions.append(_hidl_version(text))
            elif fmt == AIDL:
                versions.append(_aidl_version(text))
            else:
                versions.append(_native_version(text))
        fqnames = [f.text.strip() for f in hal.findall("fqname") if f.text]

        # A manifest usually names each instance in <fqname>, and the version is
        # inside the fqname. A matrix uses <version> plus <interface>. Build one
        # entry per fqname so each instance keeps its own version.
        if fqnames:
            for fq in fqnames:
                parsed = _parse_fqname(fmt, fq)
                if not parsed:
                    continue
                ver, iname, inst = parsed
                if fmt == HIDL:
                    # HIDL carries the version inside the fqname.
                    one_version = [ver]
                elif fmt == AIDL:
                    # AIDL carries it in <version>; the fqname only names the
                    # interface and the instance. No <version> means version 1.
                    one_version = versions or [ver]
                else:
                    one_version = versions or [(0, 0)]
                out.append(Entry(fmt, name, one_version, iname, inst, origin,
                                 _raw_label(fmt, name, one_version, iname, inst), optional))
            continue

        # A matrix may name instances one by one (<instance>) or with a pattern
        # (<regex-instance>). AIDL with no <version> means version 1.
        if not versions:
            versions = [(1, AIDL_ANY_MINOR)] if fmt == AIDL else [(0, 0, 0)]
        pairs = []
        for iface in hal.findall("interface"):
            iname = (iface.findtext("name") or "").strip()
            instances = [(i.text or "").strip() for i in iface.findall("instance")]
            patterns = [(r.text or "").strip() for r in iface.findall("regex-instance")]
            if not instances and not patterns:
                instances = [""]
            for inst in instances:
                pairs.append((iname, inst, None))
            for pat in patterns:
                pairs.append((iname, "", pat))
        if not pairs:
            out.append(Entry(fmt, name, versions, None, None, origin,
                             _raw_label(fmt, name, versions, None, None), optional))
            continue
        for iname, inst, pat in pairs:
            inst_label = inst if pat is None else "regex:%s" % pat
            out.append(Entry(fmt, name, versions, iname, inst, origin,
                             _raw_label(fmt, name, versions, iname, inst_label), optional,
                             regex=pat))
    return out


def _raw_label(fmt, name, versions, interface, instance):
    if fmt == AIDL:
        vers = ",".join(
            str(v[0]) if len(v) < 2 or v[1] == AIDL_ANY_MINOR else "%d-%d" % (v[0], v[1])
            for v in versions
        ) or "?"
    else:
        vers = ",".join(
            ("%d.%d" % (v[0], v[1])) if len(v) == 3 and v[1] == v[2] else
            ("%d.%d-%d" % v) if len(v) == 3 else str(v[0])
            for v in versions
        ) or "?"
    if interface is None:
        return "%s@%s" % (name, vers)
    if fmt == HIDL:
        return "%s@%s::%s/%s" % (name, vers, interface, instance)
    return "%s.%s/%s v%s" % (name, interface, instance, vers)


def expand_paths(path):
    """A path can be a file, a directory of .xml, or a glob."""
    if os.path.isdir(path):
        found = sorted(glob.glob(os.path.join(path, "*.xml")))
    elif any(ch in path for ch in "*?["):
        found = sorted(glob.glob(path))
    else:
        found = [path] if os.path.exists(path) else []
    return found


def read_manifest_set(paths):
    """Read a manifest plus its fragments.

    For each path: the file itself, plus <dir>/manifest/*.xml when the file
    lives in a vintf directory.
    """
    entries = []
    seen_files = []
    for path in paths:
        for one in expand_paths(path):
            entries.extend(read_manifest(one))
            seen_files.append(one)
            fragdir = os.path.join(os.path.dirname(one), "manifest")
            if os.path.isdir(fragdir):
                for frag in sorted(glob.glob(os.path.join(fragdir, "*.xml"))):
                    if frag in seen_files:
                        continue
                    entries.extend(read_manifest(frag))
                    seen_files.append(frag)
    return entries, seen_files


def read_matrix(path):
    root = _root(path)
    if root.tag != "compatibility-matrix":
        raise SystemExit("%s is not a compatibility-matrix" % path)
    kind = root.get("type", "?")
    level = root.get("level")
    entries = _entries(root, os.path.basename(path), is_matrix=True)
    system_sdk = [int((v.text or "0").strip()) for v in root.findall("system-sdk/version")
                  if (v.text or "").strip().isdigit()]
    return entries, kind, level, system_sdk


# ---------------------------------------------------------------- match rules

def satisfies(requirement, offer):
    """True when one offered HAL entry covers one required entry."""
    if requirement.format != offer.format or requirement.name != offer.name:
        return False
    if requirement.interface is not None:
        if offer.interface is None:
            return False
        if requirement.interface != offer.interface:
            return False
        if requirement.regex is not None:
            if not re.fullmatch(requirement.regex, offer.instance or ""):
                return False
        elif requirement.instance != offer.instance:
            return False
    if requirement.format == HIDL:
        for req in requirement.versions:
            for off in offer.versions:
                if len(off) < 3 or len(req) < 3:
                    continue
                if off[0] != req[0]:
                    continue
                if req[1] <= off[1] <= req[2]:
                    return True
        return False
    if requirement.format == AIDL:
        req = requirement.versions[0] if requirement.versions else (1, AIDL_ANY_MINOR)
        off = offer.versions[0] if offer.versions else (1, 1)
        return req[0] <= off[0] <= req[1]
    req = requirement.versions[0] if requirement.versions else (0, 0)
    off = offer.versions[0] if offer.versions else (0, 0)
    return off[0] == req[0] and off[1] >= req[1]


def unsupplied(required, offered):
    """Return the required entries that no offered entry covers."""
    missing = []
    for req in required:
        if not any(satisfies(req, off) for off in offered):
            missing.append(req)
    return missing


# ---------------------------------------------------------------- level filter

def filter_manifest_levels(paths, device_level):
    """Read manifests and fragments, dropping each <hal> outside the device level.

    Same rule as VintfObject::filterHalsByDeviceManifestLevel: a <hal> with
    max-level below the device level, or min-level above it, is not served to
    that device.
    """
    entries = []
    files = []
    for path in paths:
        for one in expand_paths(path):
            root = _root(one)
            files.append(one)
            entries.extend(_entries(root, os.path.basename(one), is_matrix=False,
                                    device_level=device_level))
            fragdir = os.path.join(os.path.dirname(one), "manifest")
            if os.path.isdir(fragdir):
                for frag in sorted(glob.glob(os.path.join(fragdir, "*.xml"))):
                    froot = _root(frag)
                    files.append(frag)
                    entries.extend(_entries(froot, os.path.basename(frag), is_matrix=False,
                                            device_level=device_level))
    return entries, files


# ---------------------------------------------------------------- implementation

def _listing(directory):
    try:
        return sorted(os.listdir(directory))
    except OSError:
        return []


def implementation_evidence(vendor_root, entry):
    """Look for proof that a declared HAL has an implementation in the vendor tree.

    Four proofs, in order:
      - an init .rc line 'interface <fqname> <instance>' (HIDL) or
        'interface aidl <package>.<Interface>/<instance>' (AIDL);
      - a service binary named after the package, in bin/hw or bin;
      - a passthrough library named after the package, in lib*/hw or lib*.
    Returns a short string that says what was found, or '' when nothing was.
    """
    if not vendor_root or not os.path.isdir(vendor_root):
        return ""
    if entry.interface is None:
        return ""
    rc_dir = os.path.join(vendor_root, "etc", "init")
    needle_aidl = "%s.%s/%s" % (entry.name, entry.interface, entry.instance)
    for rc in sorted(glob.glob(os.path.join(rc_dir, "**", "*.rc"), recursive=True)):
        try:
            text = open(rc, "r", errors="replace").read()
        except OSError:
            continue
        if entry.format == HIDL:
            # Any version of the package registered counts as a service.
            if "interface %s@" % entry.name in text:
                return "init: %s" % os.path.basename(rc)
        elif needle_aidl in text:
            return "init: %s" % os.path.basename(rc)

    # The binary name always starts with the package name, sometimes with a
    # version or a suffix: android.hardware.graphics.composer@2.4-service.slsi
    for sub in ("bin/hw", "bin"):
        for name in _listing(os.path.join(vendor_root, sub)):
            if name.startswith(entry.name + "@") or name.startswith(entry.name + ".") \
                    or name == entry.name or name.startswith(entry.name + "-service"):
                return "%s/%s" % (sub, name)
    for sub in ("lib64/hw", "lib/hw", "lib64", "lib"):
        for name in _listing(os.path.join(vendor_root, sub)):
            if not name.endswith(".so"):
                continue
            if name.startswith(entry.name + "@") or name.startswith(entry.name + "-impl"):
                return "%s/%s" % (sub, name)
    return ""


# ---------------------------------------------------------------- report

def build_report(args):
    device_level = args.device_level
    device_matrix, dm_kind, dm_level, dm_sdk = read_matrix(args.device_matrix)
    device_manifest, dm_files = filter_manifest_levels([args.device_manifest], None)
    framework_manifest, fm_files = filter_manifest_levels([args.framework_manifest], device_level)
    framework_matrix, _, fmx_level, _ = read_matrix(args.framework_matrix)

    device_level = device_level if device_level is not None else int(dm_level or 0)

    # Direction 1: device matrix requires, framework manifest must serve.
    d1 = unsupplied([e for e in device_matrix if not e.optional], framework_manifest)
    # Direction 2: framework matrix requires, device manifest must declare.
    d2 = unsupplied([e for e in framework_matrix if not e.optional], device_manifest)
    # Direction 3: framework manifest offers, device matrix does not ask.
    listed = {(e.name, e.interface, e.instance) for e in device_matrix}
    d3 = [e for e in framework_manifest
          if not e.optional and (e.name, e.interface, e.instance) not in listed]
    d3 = [e for e in d3 if not any(satisfies(r, e) for r in device_matrix)]
    # Direction 4: declared in the device manifest, with no service file found.
    # --alias covers the real cases where one binary serves a whole package:
    # --alias android.hardware.radio=rild
    aliases = []
    for item in getattr(args, "alias", []) or []:
        if "=" not in item:
            continue
        pkg, binary = item.split("=", 1)
        for sub in ("bin/hw", "bin"):
            if binary in _listing(os.path.join(args.vendor_root, sub)):
                aliases.append((pkg.strip(), "%s/%s" % (sub, binary)))
                break

    d4 = []
    for e in device_manifest:
        if e.interface is None:
            continue
        if implementation_evidence(args.vendor_root, e):
            continue
        if any(e.name == pkg or e.name.startswith(pkg + ".") for pkg, _b in aliases):
            continue
        d4.append(e)

    sdk_ok = True
    if dm_sdk and framework_manifest:
        offered_sdk = set()
        for path in expand_paths(args.framework_manifest):
            root = _root(path)
            offered_sdk.update(int((v.text or "0").strip())
                               for v in root.findall("system-sdk/version")
                               if (v.text or "").strip().isdigit())
        if offered_sdk:
            sdk_ok = all(v in offered_sdk for v in dm_sdk)

    report = {
        "device_level": device_level,
        "files": {
            "device_matrix": args.device_matrix,
            "device_matrix_type": dm_kind,
            "device_matrix_level": dm_level,
            "device_manifest": dm_files,
            "framework_manifest": fm_files,
            "framework_matrix": args.framework_matrix,
            "framework_matrix_level": fmx_level,
        },
        "counts": {
            "device_matrix_entries": len(device_matrix),
            "device_matrix_required": sum(1 for e in device_matrix if not e.optional),
            "device_manifest_entries": len(device_manifest),
            "framework_manifest_entries": len(framework_manifest),
            "framework_matrix_entries": len(framework_matrix),
            "framework_matrix_required": sum(1 for e in framework_matrix if not e.optional),
        },
        "direction_1_device_matrix_to_framework_manifest": [e.to_dict() for e in d1],
        "direction_2_framework_matrix_to_device_manifest": [e.to_dict() for e in d2],
        "direction_3_framework_manifest_not_requested": [e.to_dict() for e in d3],
        "direction_4_declared_without_implementation": [e.to_dict() for e in d4],
        "system_sdk_required": dm_sdk,
        "system_sdk_satisfied": sdk_ok,
    }
    return report


def print_report(report):
    c = report["counts"]
    print("VINTF comparison, device FCM level %s" % report["device_level"])
    print("  device matrix   %s entries, %s required"
          % (c["device_matrix_entries"], c["device_matrix_required"]))
    print("  framework matrix %s entries, %s required (level %s)"
          % (c["framework_matrix_entries"], c["framework_matrix_required"],
             report["files"]["framework_matrix_level"]))
    print("  device manifest   %s entries" % c["device_manifest_entries"])
    print("  framework manifest %s entries (after level filter)"
          % c["framework_manifest_entries"])
    print()

    d1 = report["direction_1_device_matrix_to_framework_manifest"]
    print("1. required by the device matrix, not served by the system: %d" % len(d1))
    for e in d1:
        print("   BLOCKING  %s   (%s)" % (e["label"], e["source"]))
    if not d1:
        print("   none")
    print()

    d2 = report["direction_2_framework_matrix_to_device_manifest"]
    print("2. required by the framework matrix, not declared by the vendor: %d" % len(d2))
    for e in d2:
        print("   BLOCKING  %s" % e["label"])
    if not d2:
        print("   none")
    print()

    d3 = report["direction_3_framework_manifest_not_requested"]
    print("3. served by the system, not requested by the vendor: %d (warning only)" % len(d3))
    for e in d3:
        print("   WARNING   %s" % e["label"])
    print()

    d4 = report["direction_4_declared_without_implementation"]
    print("4. declared by the vendor, no service found: %d" % len(d4))
    for e in d4:
        print("   WARNING   %s   (%s)" % (e["label"], e["source"]))
    print()

    if report["system_sdk_required"]:
        print("system-sdk required %s, satisfied: %s"
              % (report["system_sdk_required"], report["system_sdk_satisfied"]))
    print("SUMMARY blocking=%d warnings=%d no_service=%d"
          % (len(d1) + len(d2), len(d3), len(d4)))


def main(argv=None):
    p = argparse.ArgumentParser(description="Compare VINTF files, four directions.")
    p.add_argument("--device-matrix", required=True)
    p.add_argument("--device-manifest", required=True)
    p.add_argument("--framework-manifest", required=True)
    p.add_argument("--framework-matrix", required=True)
    p.add_argument("--vendor-root", default="", help="vendor tree, for direction 4")
    p.add_argument("--alias", action="append", default=[],
                   help="PACKAGE=BINARY: one binary serves a whole package, repeatable")
    p.add_argument("--device-level", type=int, default=None,
                   help="FCM level of the device (default: the device matrix level)")
    p.add_argument("--json", default="", help="write the report to this file")
    p.add_argument("--check", action="store_true", help="exit 1 when a blocker is found")
    args = p.parse_args(argv)

    report = build_report(args)
    print_report(report)
    if args.json:
        with open(args.json, "w") as fh:
            json.dump(report, fh, indent=2, sort_keys=True)
            fh.write("\n")
        print("report written to %s" % args.json)
    if args.check:
        n = (len(report["direction_1_device_matrix_to_framework_manifest"]) +
             len(report["direction_2_framework_matrix_to_device_manifest"]))
        return 1 if n else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
