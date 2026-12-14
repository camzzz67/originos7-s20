#!/usr/bin/env python3
"""Vivo service neutraliser - comment the init blocks of one vendor.

Reads every .rc file of the given partition roots, finds `service <name>
<path>` blocks, and decides for each one:

  * keep it, when its name, its executable or its .rc file name has no vivo
    marker (vivo, iqoo, bbk, jovi). A stock AOSP or Samsung service has no
    marker. This is the mechanical rule: no hand-written list.
  * keep it, when one of those markers matches a pattern of the allowlist.
  * keep it, when another service that stays declares `wants <name>` or
    `requires <name>`.
  * otherwise comment the whole block: the `service` line, every option of it,
    and the `start`/`exec_start`/`stop`/`restart` lines of the action blocks
    that name it. An action block that loses every command has its `on` line
    commented too, so no empty block is left.

An .rc file of AOSP is never opened for writing: init.rc, init.*.rc,
ueventd*.rc, init.environ.rc.

Every written file is parsed again: a `service` line without a path, an option
line outside a block, or an empty `on` block is an error, and the file is
restored.

Exit status: 0 all good, 1 a vivo service is still active outside the
allowlist, 2 the tree or the arguments cannot be used.
"""

import argparse
import fnmatch
import os
import shutil
import sys

MARKERS = ("vivo", "iqoo", "bbk", "jovi")
AOSP_EXACT = {"init.rc", "init.environ.rc", "ueventd.rc"}
AOSP_GLOBS = ("init.*.rc", "ueventd.*.rc", "init.rc", "ueventd.rc")
TOP = ("service", "on", "import")
START_WORDS = ("start", "exec_start", "stop", "restart", "exec", "enable")
DEP_WORDS = ("wants", "requires")


def is_aosp(path):
    base = os.path.basename(path)
    if base in AOSP_EXACT:
        return True
    return any(fnmatch.fnmatch(base, g) for g in AOSP_GLOBS)


def is_vivo(name, exec_path):
    """The rule: the service name or the path of its executable names one.

    The name of the .rc file is not used: one vivo file can hold a service of
    AOSP (powerclient next to vendor.vivo.power), and that service is not ours
    to touch.
    """
    blob = " ".join((name or "", exec_path or "")).lower()
    return any(m in blob for m in MARKERS)


def allowed(name, exec_path, patterns):
    for pat in patterns:
        if fnmatch.fnmatch(name, pat) or fnmatch.fnmatch(os.path.basename(exec_path or ""), pat):
            return pat
    return None


class Block:
    __slots__ = ("kind", "start", "end", "name", "exec_path", "deps")

    def __init__(self, kind, start):
        self.kind = kind
        self.start = start
        self.end = start + 1
        self.name = ""
        self.exec_path = ""
        self.deps = []


def parse(lines):
    """Top-level blocks, in order. An `import` line is a block of one line."""
    blocks, cur = [], None
    for i, line in enumerate(lines):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        head = s.split()[0]
        if head in TOP:
            if cur is not None:
                cur.end = i
                blocks.append(cur)
            if head == "import":
                b = Block("import", i)
                b.end = i + 1
                blocks.append(b)
                cur = None
                continue
            cur = Block(head, i)
            parts = s.split()
            if head == "service":
                b = cur
                b.name = parts[1] if len(parts) > 1 else ""
                b.exec_path = parts[2] if len(parts) > 2 else ""
            continue
        if cur is not None:
            parts = s.split()
            if cur.kind == "service" and parts[0] in DEP_WORDS and len(parts) > 1:
                cur.deps.extend(parts[1:])
    if cur is not None:
        cur.end = len(lines)
        blocks.append(cur)
    return blocks


def validate(lines):
    """Init syntax rules this stage can break: orphans, no path, empty block."""
    errs, cur, cur_kind, body = [], None, None, 0
    for i, line in enumerate(lines, 1):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        parts = s.split()
        head = parts[0]
        if head in TOP:
            if cur_kind == "on" and body == 0:
                errs.append("line %d: the 'on' block at line %d has no command" % (i, cur))
            cur, cur_kind, body = i, head, 0
            if head == "service" and len(parts) < 3:
                errs.append("line %d: 'service' without a path" % i)
            continue
        if cur_kind is None:
            errs.append("line %d: option '%s' outside any block" % (i, head))
            continue
        body += 1
    if cur_kind == "on" and body == 0:
        errs.append("line %d: the 'on' block at the end has no command" % (cur or 0))
    return errs


def rewrite(path, lines, targets, indent_report):
    """Comment the target blocks and the action lines that name them."""
    blocks = parse(lines)
    out = list(lines)

    def comment(idx):
        s = out[idx]
        if s.strip() and not s.lstrip().startswith("#"):
            body = s.rstrip("\n")
            lead = body[:len(body) - len(body.lstrip())]
            out[idx] = lead + "# " + body.lstrip() + "\n"

    for b in blocks:
        if b.kind == "service" and b.name in targets:
            for i in range(b.start, b.end):
                comment(i)
    for b in blocks:
        if b.kind != "on":
            continue
        cmd = 0
        kept = 0
        for i in range(b.start + 1, b.end):
            s = out[i].strip()
            if not s or s.startswith("#"):
                continue
            cmd += 1
            parts = s.split()
            if parts[0] in START_WORDS and len(parts) > 1 and parts[1] in targets:
                comment(i)
                indent_report.append((path, i, s))
            else:
                kept += 1
        if cmd and kept == 0:
            comment(b.start)
    return out


def scan(root):
    out = []
    for part in ("system", "system_ext", "product", "vendor"):
        d = os.path.join(root, part)
        if not os.path.isdir(d):
            continue
        if os.path.isdir(os.path.join(d, part)):
            d = os.path.join(d, part)
        for dirpath, dirnames, filenames in os.walk(d):
            dirnames[:] = [x for x in dirnames if x not in ("oat", "lost+found")]
            for f in sorted(filenames):
                if f.endswith(".rc"):
                    out.append(os.path.join(dirpath, f))
    return out


def load_patterns(path):
    """One glob per line. The words after it are the reason, not part of it."""
    pats = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            s = line.strip()
            if not s or s.startswith("#"):
                continue
            pats.append(s.split()[0])
    return pats


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--tree-root", required=True, help="folder that holds system/, vendor/, ...")
    ap.add_argument("--allowlist", required=True)
    ap.add_argument("--apply", action="store_true", help="write the files (default: dry run)")
    args = ap.parse_args()

    root = args.tree_root.rstrip("/")
    if not os.path.isdir(root):
        print("ERREUR: %s is not a directory" % root, file=sys.stderr)
        return 2
    if not os.path.isfile(args.allowlist):
        print("ERREUR: no allowlist at %s" % args.allowlist, file=sys.stderr)
        return 2
    patterns = load_patterns(args.allowlist)
    files = scan(root)
    if not files:
        print("ERREUR: no .rc file under %s (system, system_ext, product, vendor)" % root, file=sys.stderr)
        return 2

    # 1. Every service, everywhere, and the dependency edges.
    services = {}   # name -> (path, rc file, exec)
    edges = {}      # name -> [names it wants/requires]
    skipped = []
    for path in files:
        if is_aosp(path):
            skipped.append(path)
            continue
        lines = open(path, encoding="utf-8", errors="surrogateescape").readlines()
        for b in parse(lines):
            if b.kind != "service" or not b.name:
                continue
            services[b.name] = (path, b.exec_path)
            edges[b.name] = list(b.deps)

    # 2. Decide.
    targets, why_kept = {}, {"allowlist": [], "dependency": [], "no marker": []}
    for name, (path, exec_path) in sorted(services.items()):
        if not is_vivo(name, exec_path):
            why_kept["no marker"].append((name, path))
            continue
        pat = allowed(name, exec_path, patterns)
        if pat:
            why_kept["allowlist"].append((name, pat))
            continue
        targets[name] = (path, exec_path)

    # A service that stays and asks for a target keeps it.
    for name in list(targets):
        for other, deps in edges.items():
            if other == name or other in targets:
                continue
            if name in deps:
                why_kept["dependency"].append((name, other))
                del targets[name]
                break

    # 3. Rewrite each file that holds a target.
    by_file = {}
    for name, (path, _e) in targets.items():
        by_file.setdefault(path, set()).add(name)
    changed, action_lines, errors, after_lines = [], [], [], {}
    write_failed = []
    for path, names in sorted(by_file.items()):
        if is_aosp(path):
            errors.append("%s is an AOSP file and holds a service to neutralise: %s"
                          % (path, ", ".join(sorted(names))))
            continue
        before = open(path, encoding="utf-8", errors="surrogateescape").readlines()
        after = rewrite(path, before, names, action_lines)
        bad = validate(after)
        if bad:
            errors.extend("%s: %s" % (path, e) for e in bad)
            continue
        after_lines[path] = after
        if after != before:
            changed.append((path, len(before), len(after)))
            if args.apply:
                try:
                    shutil.copy2(path, path + ".vivo-neutralize.orig")
                    with open(path, "w", encoding="utf-8", errors="surrogateescape") as fh:
                        fh.writelines(after)
                except OSError as exc:
                    # The file keeps its active service: the gate below reports
                    # it and the build stops with exit 1.
                    write_failed.append("%s: %s" % (path, exc.strerror))
                    after_lines[path] = before

    # 4. The gate: what is still active, not allowed, not kept for a dependency?
    kept_dep = {name for name, _other in why_kept["dependency"]}
    left, conflict = [], []
    for path in files:
        if is_aosp(path):
            # Never rewritten. A vivo service here is a conflict: the build
            # stops with exit 2 and names the file, it is not touched.
            for b in parse(open(path, encoding="utf-8", errors="surrogateescape").readlines()):
                if (b.kind == "service" and b.name and is_vivo(b.name, b.exec_path)
                        and not allowed(b.name, b.exec_path, patterns)):
                    conflict.append((b.name, path))
            continue
        lines = after_lines.get(path)
        if lines is None:
            lines = open(path, encoding="utf-8", errors="surrogateescape").readlines()
        for b in parse(lines):
            if b.kind != "service" or not b.name or not is_vivo(b.name, b.exec_path):
                continue
            if allowed(b.name, b.exec_path, patterns) or b.name in kept_dep:
                continue
            left.append((b.name, path))

    mode = "apply" if args.apply else "dry run"
    print("- mode: %s" % mode)
    print("- .rc files read: %d, AOSP files never touched: %d" % (len(files), len(skipped)))
    print("- services seen: %d, neutralised: %d" % (len(services), len(targets)))
    for path, a, b in changed:
        print("- rewritten: %s (%d -> %d lines, %d block(s))"
              % (path, a, b, len(by_file[path])))
    for name in sorted(targets):
        print("- neutralised: %s (%s)" % (name, targets[name][0]))
    for path, idx, text in action_lines:
        print("- action line commented: %s:%d: %s" % (path, idx + 1, text))
    print("- kept by allowlist: %d" % len(why_kept["allowlist"]))
    for name, pat in why_kept["allowlist"]:
        print("  %s (%s)" % (name, pat))
    print("- kept by dependency: %d" % len(why_kept["dependency"]))
    for name, other in why_kept["dependency"]:
        print("  %s (asked by %s)" % (name, other))
    for msg in write_failed:
        print("- could not write: %s" % msg)
    for name, path in conflict:
        print("- CONFLICT: %s is defined in %s, an AOSP file this stage never rewrites"
              % (name, path))
    for e in errors:
        print("ERREUR: %s" % e, file=sys.stderr)
    if errors or conflict:
        return 2
    if left:
        print("- STILL ACTIVE and not allowed: %d" % len(left))
        for name, path in left:
            print("  %s  %s" % (name, path))
        return 1
    print("- still active and not allowed: 0")
    return 0



if __name__ == "__main__":
    sys.exit(main())
