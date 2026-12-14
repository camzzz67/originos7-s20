#!/usr/bin/env python3
"""fix-vendor-matrix.py - make the blocking VINTF entries non-blocking.

A vendor compatibility matrix can declare a HAL as required. The system image
must then serve that HAL. When it does not, the pair fails the VINTF check.

This script reads the vendor matrix, finds the entries that the given system
manifests do not serve, and makes them non-blocking. It changes nothing else:
no version, no interface, no comment, no indentation.

  optional   adds optional="true" to the <hal> element. The entry stays
             documented, it is just no longer required. This is the safe edit.
  remove     deletes the whole <hal> block. Use it when the interface does not
             exist at all on the system side.

Actions (exactly one):
  --check    read only. Exit 0 when nothing blocks, 3 when a blocker remains.
             This is the default when no action is given.
  --apply    write the matrix, keep a copy in <file>.orig, write a state file
             <file>.gapfix.json, then read the result back and verify it.
  --revert   put <file>.orig back and verify its sha256.

A manifest can also be cleaned: a manifest entry cannot be optional, so
--manifest only supports --remove. It removes the entries that have no service
in the vendor tree (no init 'interface' line, no binary, no passthrough lib).

Examples
  python3 fix-vendor-matrix.py --matrix V/etc/vintf/compatibility_matrix.xml \\
      --framework-manifest S/etc/vintf/manifest.xml --check
  python3 fix-vendor-matrix.py ... --apply --mode optional
  python3 fix-vendor-matrix.py ... --revert

Exit codes: 0 nothing to do or done, 1 usage/file error, 2 verification failed,
3 blocking entries remain (--check).
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vintf_matrix as vm  # noqa: E402


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def blocks(lines, root_tag):
    """Yield (start, end, text) for each top-level <hal> block, 0-based, end inclusive."""
    open_tag = "<hal"
    close_tag = "</hal>"
    start = None
    depth = 0
    for i, line in enumerate(lines):
        opens = len(re.findall(r"<hal[\s>]", line))
        closes = line.count(close_tag)
        if start is None and opens:
            start = i
            depth = 0
        if start is not None:
            depth += opens - closes
            if depth <= 0:
                yield start, i, "".join(lines[start:i + 1])
                start = None


def block_entries(text, root_tag, kind):
    """Parse one <hal> block by wrapping it in a minimal valid root."""
    if kind == "device":
        head = '<compatibility-matrix version="1.0" type="device">'
        tail = "</compatibility-matrix>"
    else:
        head = '<manifest version="1.0" type="device">'
        tail = "</manifest>"
    tmp = head + text + tail
    import xml.etree.ElementTree as ET
    root = ET.fromstring(tmp)
    return vm._entries(root, "block", is_matrix=(kind == "matrix"))


def find_blocking(matrix_path, framework_manifests, device_level):
    """Return the entries of the matrix that the system does not serve."""
    matrix, kind, level, _sdk = vm.read_matrix(matrix_path)
    if device_level is None:
        device_level = int(level) if level else None
    offered, _files = vm.filter_manifest_levels(framework_manifests, device_level)
    required = [e for e in matrix if not e.optional]
    missing = vm.unsupplied(required, offered)
    return missing, kind, level, matrix


def same_key(a, b):
    return (a["name"], a["interface"], a["instance"]) == (b["name"], b["interface"], b["instance"])


def entries_of(path):
    matrix, kind, level, _sdk = vm.read_matrix(path)
    return [e.to_dict() for e in matrix], level


def do_check(args, quiet=False):
    missing, kind, level, matrix = find_blocking(
        args.matrix, args.framework_manifest, args.device_level)
    if kind != "device":
        print("ERROR: %s is a %s matrix, not a device matrix" % (args.matrix, kind))
        return 1
    print("matrix   %s (type=device, level=%s)" % (args.matrix, level))
    print("entries  %d, required %d" % (len(matrix), sum(1 for e in matrix if not e.optional)))
    if not missing:
        print("BLOCKING 0 - nothing to change")
        return 0
    print("BLOCKING %d" % len(missing))
    for e in missing:
        print("  %s" % e.label())
    return 3


def do_apply(args):
    missing, kind, level, matrix = find_blocking(
        args.matrix, args.framework_manifest, args.device_level)
    if kind != "device":
        print("ERROR: %s is a %s matrix, not a device matrix" % (args.matrix, kind))
        return 1
    if not missing:
        print("BLOCKING 0 - nothing to change, file untouched")
        return 0
    targets = [(e.name, e.interface, e.instance) for e in missing]

    with open(args.matrix, "r", encoding="utf-8") as fh:
        original = fh.read()
    lines = original.splitlines(True)

    actions = []            # (start, end, mode, labels)
    for start, end, text in blocks(lines, "compatibility-matrix"):
        entries = block_entries(text, "compatibility-matrix", "matrix")
        hit = [e for e in entries
               if (e.name, e.interface, e.instance) in targets and not e.optional]
        if not hit:
            continue
        if args.mode == "remove":
            actions.append((start, end, "remove", [e.label() for e in hit]))
        else:
            first = lines[start]
            if "optional=" in first:
                continue
            newline = re.sub(r"(\s*)/?>$", lambda m: ' optional="true"/>' if m.group(1) else ' optional="true">',
                             first.rstrip("\n"))
            lines[start] = newline + ("\n" if first.endswith("\n") else "")
            actions.append((start, end, "optional", [e.label() for e in hit]))

    if not actions:
        print("BLOCKING %d but no block matched - check the file by hand" % len(missing))
        return 2

    mode_of_targets = {tuple(t): None for t in targets}
    patched_entries = []
    out = []
    remove_lines = set()
    for start, end, mode, labels in actions:
        if mode == "remove":
            remove_lines.update(range(start, end + 1))
    for i, line in enumerate(lines):
        if i in remove_lines:
            continue
        out.append(line)
    patched = "".join(out)

    # --- verification 1: both files parse, and the entry count follows the mode.
    before, _lvl = entries_of(args.matrix)
    with open(args.matrix + ".tmp", "w", encoding="utf-8") as fh:
        fh.write(patched)
    try:
        after, _lvl2 = entries_of(args.matrix + ".tmp")
    except SystemExit as exc:
        print("VERIFY FAILED: patched file does not parse: %s" % exc)
        os.unlink(args.matrix + ".tmp")
        return 2

    changed = [a for a in actions]
    n_optional = sum(1 for a in actions if a[2] == "optional")
    n_removed = sum(1 for a in actions if a[2] == "remove")
    if len(after) != len(before) - n_removed:
        print("VERIFY FAILED: %d entries before, %d after, %d removed expected"
              % (len(before), len(after), n_removed))
        os.unlink(args.matrix + ".tmp")
        return 2

    # --- verification 2: the changed set is exactly the blocking set.
    changed_keys = {(e["name"], e["interface"], e["instance"]) for e in after
                    if e["optional"]} - {(e["name"], e["interface"], e["instance"])
                                         for e in before if e["optional"]}
    if args.mode == "optional":
        expected = {(e.name, e.interface, e.instance) for e in missing}
        if changed_keys != expected:
            print("VERIFY FAILED: entries made optional %s, expected %s"
                  % (sorted(changed_keys), sorted(expected)))
            os.unlink(args.matrix + ".tmp")
            return 2
    else:
        remaining = {(e["name"], e["interface"], e["instance"]) for e in after}
        gone = {(e.name, e.interface, e.instance) for e in missing} - remaining
        if gone != {(e.name, e.interface, e.instance) for e in missing}:
            print("VERIFY FAILED: %d of %d entries not removed"
                  % (len(missing) - len(gone), len(missing)))
            os.unlink(args.matrix + ".tmp")
            return 2

    # --- verification 3: every untouched entry is byte-identical in label and flags.
    def fingerprint(entries):
        # No file name here: the patched file is read from a .tmp path.
        return [(e["label"], e["optional"]) for e in entries]

    target_keys = {tuple(t) for t in targets}
    if args.mode == "optional":
        kept_before = [f for f, e in zip(fingerprint(before), before)
                       if (e["name"], e["interface"], e["instance"]) not in target_keys]
        kept_after = [f for f, e in zip(fingerprint(after), after)
                      if (e["name"], e["interface"], e["instance"]) not in target_keys]
        if kept_before != kept_after:
            print("VERIFY FAILED: an entry outside the blocking set changed")
            os.unlink(args.matrix + ".tmp")
            return 2

    if args.expect:
        expected = [x.strip() for x in args.expect.replace(";", ",").split(",") if x.strip()]
        actual = sorted({lab for a in actions for lab in a[3]})
        if sorted(expected) != actual:
            print("VERIFY FAILED: --expect does not match")
            print("  expected only: %s" % sorted(expected))
            print("  actually changed: %s" % actual)
            os.unlink(args.matrix + ".tmp")
            return 2

    # --- commit
    if not os.path.exists(args.matrix + ".orig"):
        shutil.copy2(args.matrix, args.matrix + ".orig")
    elif sha256(args.matrix + ".orig") != sha256(args.matrix):
        # A previous apply is still in place. Keep the oldest original.
        pass
    os.replace(args.matrix + ".tmp", args.matrix)

    labels = sorted({lab for a in actions for lab in a[3]})
    state = {
        "tool": "fix-vendor-matrix.py",
        "matrix": os.path.abspath(args.matrix),
        "mode": args.mode,
        "time_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "device_level": int(level) if level else None,
        "framework_manifest": args.framework_manifest,
        "sha256_original": sha256(args.matrix + ".orig"),
        "sha256_patched": sha256(args.matrix),
        "entries_before": len(before),
        "entries_after": len(after),
        "changed": labels,
    }
    with open(args.matrix + ".gapfix.json", "w", encoding="utf-8") as fh:
        json.dump(state, fh, indent=2, sort_keys=True)
        fh.write("\n")

    print("matrix   %s" % args.matrix)
    print("mode     %s" % args.mode)
    print("entries  %d -> %d" % (len(before), len(after)))
    print("changed  %d" % len(labels))
    for lab in labels:
        print("  %s" % lab)
    print("sha256   %s -> %s" % (state["sha256_original"][:16], state["sha256_patched"][:16]))
    print("state    %s.gapfix.json" % args.matrix)
    print("VERIFY OK")

    remaining, _k, _l, _m = find_blocking(
        args.matrix, args.framework_manifest, args.device_level)
    print("BLOCKING after: %d" % len(remaining))
    return 0 if not remaining else 2


def do_revert(args):
    backup = args.matrix + ".orig"
    if not os.path.exists(backup):
        print("ERROR: no backup at %s" % backup)
        return 1
    state_path = args.matrix + ".gapfix.json"
    want = None
    if os.path.exists(state_path):
        with open(state_path) as fh:
            want = json.load(fh).get("sha256_original")
    shutil.copy2(backup, args.matrix)
    got = sha256(args.matrix)
    print("reverted %s" % args.matrix)
    print("sha256   %s" % got)
    if want and got != want:
        print("VERIFY FAILED: sha256 differs from the recorded original")
        return 2
    entries, level = entries_of(args.matrix)
    print("entries  %d, level=%s" % (len(entries), level))
    print("VERIFY OK")
    return 0


def do_manifest(args):
    """Remove manifest entries that have no service in the vendor tree."""
    if args.mode != "remove":
        print("ERROR: --manifest only supports --mode remove "
              "(a manifest entry cannot be optional)")
        return 1
    entries, _files = vm.read_manifest_set([args.manifest])
    dead = [e for e in entries
            if e.interface is not None and not vm.implementation_evidence(args.vendor_root, e)]
    if not dead:
        print("no entry without a service")
        return 0
    keys = {(e.name, e.interface, e.instance) for e in dead}
    with open(args.manifest, "r", encoding="utf-8") as fh:
        lines = fh.read().splitlines(True)
    remove = set()
    hit = []
    for start, end, text in blocks(lines, "manifest"):
        for e in block_entries(text, "manifest", "manifest"):
            if (e.name, e.interface, e.instance) in keys:
                remove.update(range(start, end + 1))
                hit.append(e.label())
                break
    if not remove:
        print("no block matched")
        return 2
    patched = "".join(l for i, l in enumerate(lines) if i not in remove)
    with open(args.manifest + ".tmp", "w", encoding="utf-8") as fh:
        fh.write(patched)
    after, _f = vm.read_manifest_set([args.manifest + ".tmp"])
    if len(after) != len(entries) - len(set(hit)):
        print("VERIFY FAILED: %d -> %d entries, %d removed expected"
              % (len(entries), len(after), len(set(hit))))
        os.unlink(args.manifest + ".tmp")
        return 2
    if not os.path.exists(args.manifest + ".orig"):
        shutil.copy2(args.manifest, args.manifest + ".orig")
    os.replace(args.manifest + ".tmp", args.manifest)
    print("removed %d entries from %s" % (len(set(hit)), args.manifest))
    for lab in sorted(set(hit)):
        print("  %s" % lab)
    print("VERIFY OK")
    return 0


def main(argv=None):
    p = argparse.ArgumentParser(description="Make the blocking VINTF entries non-blocking.")
    src = p.add_mutually_exclusive_group(required=True)
    src.add_argument("--matrix", help="vendor compatibility_matrix.xml")
    src.add_argument("--manifest", help="vendor manifest.xml (remove only)")
    p.add_argument("--framework-manifest", action="append", default=[],
                   help="system manifest, or the vintf directory; repeatable")
    p.add_argument("--vendor-root", default="", help="vendor tree, for --manifest")
    p.add_argument("--device-level", type=int, default=None)
    p.add_argument("--device-manifest", default="",
                   help="vendor manifest.xml, to read target-level when --device-level is absent")
    p.add_argument("--mode", choices=["optional", "remove"], default="optional")
    act = p.add_mutually_exclusive_group()
    act.add_argument("--check", action="store_true")
    act.add_argument("--apply", action="store_true")
    act.add_argument("--revert", action="store_true")
    p.add_argument("--expect", default="", help="exact labels that must change, comma separated")
    args = p.parse_args(argv)

    if args.device_level is None and args.device_manifest and os.path.exists(args.device_manifest):
        import xml.etree.ElementTree as ET
        root = ET.parse(args.device_manifest).getroot()
        value = root.get("target-level")
        if value and value.isdigit():
            args.device_level = int(value)

    if args.revert:
        return do_revert(args)
    if args.manifest:
        if not args.vendor_root:
            print("ERROR: --manifest needs --vendor-root")
            return 1
        return do_manifest(args)
    if not args.framework_manifest:
        print("ERROR: --framework-manifest is required")
        return 1
    if args.apply:
        return do_apply(args)
    return do_check(args)


if __name__ == "__main__":
    sys.exit(main())
