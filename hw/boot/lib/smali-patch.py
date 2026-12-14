#!/usr/bin/env python3
"""Edit one method in one smali file.

Used by hw/boot/03-framework-smali.sh. It does not decode or encode DEX:
baksmali writes the file, this program edits the text, smali writes the DEX.

Subcommands:
    list  FILE
        print "name(params)return" for every method

    patch FILE --name NAME --mode void|zero [--return TYPE] [--signature SIG]
        void: insert "return-void" at the top of the method
        zero: add one local, then "const/16 vN, 0x0" and "return vN"
              (the method must return I)

    check FILE --name NAME --mode void|zero
        exit 0 and print PRESENT when the patch is there

Exit codes:
    0  done, or already patched (prints ALREADY)
    3  more than one method matches
    4  no method matches
    5  cannot patch (wrong return type, .registers, bad arguments)
"""

import argparse
import re
import sys

METHOD_RE = re.compile(r"^\.method\s+(.*?)([^\s(]+)\(([^)]*)\)(\S+)\s*$")
LOCALS_RE = re.compile(r"^(\s*)\.locals\s+(\d+)\s*$")
REGISTERS_RE = re.compile(r"^(\s*)\.registers\s+(\d+)\s*$")
DIRECTIVE_PREFIXES = (
    ".locals", ".registers", ".prologue", ".param", ".line", ".local",
    ".end local", ".restart local", ".annotation", ".end annotation", ".source",
)


def parse_methods(lines):
    out = []
    i = 0
    while i < len(lines):
        m = METHOD_RE.match(lines[i])
        if not m:
            i += 1
            continue
        start = i
        end = start + 1
        while end < len(lines) and not lines[end].startswith(".end method"):
            end += 1
        out.append({
            "start": start,
            "end": end,
            "name": m.group(2),
            "params": m.group(3),
            "ret": m.group(4),
            "signature": "(%s)%s" % (m.group(3), m.group(4)),
        })
        i = end + 1
    return out


def select(methods, name, ret, signature):
    found = [m for m in methods if m["name"] == name]
    if signature:
        found = [m for m in found if m["signature"] == signature]
    if ret:
        found = [m for m in found if m["ret"] == ret]
    return found


def first_instruction(lines, method):
    i = method["start"] + 1
    while i < method["end"]:
        s = lines[i].strip()
        if not s or s.startswith("#"):
            i += 1
            continue
        if s.startswith(DIRECTIVE_PREFIXES):
            i += 1
            continue
        return i
    return -1


def is_patched(lines, method, mode):
    i = first_instruction(lines, method)
    if i < 0:
        return False
    if mode == "void":
        return lines[i].strip() == "return-void"
    # zero: the assembler may shorten const/16 to const/4 for the value 0,
    # and baksmali puts blank lines between instructions.
    a = lines[i].strip()
    j = i + 1
    while j < method["end"] and (not lines[j].strip() or lines[j].strip().startswith("#")):
        j += 1
    b = lines[j].strip() if j < method["end"] else ""
    m = re.match(r"^const/(?:4|16)\s+(v\d+),\s*0x0$", a)
    return bool(m) and b == "return " + m.group(1)


def patch(path, name, ret, signature, mode):
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    lines = text.splitlines()

    methods = select(parse_methods(lines), name, ret, signature)
    if not methods:
        print("no method %s(%s)%s in %s" % (name, "*", ret or "*", path), file=sys.stderr)
        return 4
    if len(methods) > 1:
        print("more than one method matches; use --signature:", file=sys.stderr)
        for m in methods:
            print("  %s%s" % (m["name"], m["signature"]), file=sys.stderr)
        return 3

    method = methods[0]

    if mode == "void" and method["ret"] != "V":
        print("%s%s does not return void" % (name, method["signature"]), file=sys.stderr)
        return 5
    if mode == "zero" and method["ret"] != "I":
        print("%s%s does not return int" % (name, method["signature"]), file=sys.stderr)
        return 5

    if is_patched(lines, method, mode):
        print("ALREADY %s%s" % (name, method["signature"]))
        return 0

    # baksmali writes .locals or .registers depending on its options.
    # For .locals N the locals are v0..v(N-1), so the free register is vN.
    # For .registers N the parameter area starts at the end; a new total N+1
    # still leaves vN free and p0 aliases the new position automatically.
    decl_i = -1
    decl_re = None
    for i in range(method["start"] + 1, method["end"]):
        if LOCALS_RE.match(lines[i]):
            decl_i, decl_re = i, LOCALS_RE
        elif REGISTERS_RE.match(lines[i]):
            decl_i, decl_re = i, REGISTERS_RE

    if mode == "zero":
        if decl_i < 0:
            print("no .locals directive in %s%s"
                  % (name, method["signature"]), file=sys.stderr)
            return 5
        if decl_re is not LOCALS_RE:
            print("%s%s uses .registers; decode with baksmali --use-locals"
                  % (name, method["signature"]), file=sys.stderr)
            return 5

    indent = "    "
    insert_at = method["start"] + 1
    if decl_i >= 0:
        m = decl_re.match(lines[decl_i])
        indent = m.group(1) + "    "
        insert_at = decl_i + 1
    if insert_at < method["end"] and lines[insert_at].strip() == ".prologue":
        insert_at += 1

    if mode == "void":
        lines.insert(insert_at, indent + "return-void")
    else:
        m = decl_re.match(lines[decl_i])
        n = int(m.group(2))
        if n > 255:
            print("register count %d is too large for const/16" % n, file=sys.stderr)
            return 5
        lines[decl_i] = "%s.locals %d" % (m.group(1), n + 1)
        lines.insert(insert_at, indent + "const/16 v%d, 0x0" % n)
        lines.insert(insert_at + 1, indent + "return v%d" % n)

    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")
    print("PATCHED %s%s" % (name, method["signature"]))
    return 0


def check(path, name, mode):
    with open(path, encoding="utf-8") as fh:
        lines = fh.read().splitlines()
    methods = select(parse_methods(lines), name, None, None)
    if not methods:
        print("ABSENT no method %s" % name)
        return 1
    ok = any(is_patched(lines, m, mode) for m in methods)
    print("PRESENT %s" % name if ok else "ABSENT %s" % name)
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_list = sub.add_parser("list")
    p_list.add_argument("file")

    p_patch = sub.add_parser("patch")
    p_patch.add_argument("file")
    p_patch.add_argument("--name", required=True)
    p_patch.add_argument("--mode", choices=("void", "zero"), required=True)
    p_patch.add_argument("--return", dest="ret", default=None)
    p_patch.add_argument("--signature", default=None)

    p_check = sub.add_parser("check")
    p_check.add_argument("file")
    p_check.add_argument("--name", required=True)
    p_check.add_argument("--mode", choices=("void", "zero"), required=True)

    args = ap.parse_args()

    if args.cmd == "list":
        with open(args.file, encoding="utf-8") as fh:
            lines = fh.read().splitlines()
        for m in parse_methods(lines):
            print("%s%s" % (m["name"], m["signature"]))
        return 0
    if args.cmd == "patch":
        return patch(args.file, args.name, args.ret, args.signature, args.mode)
    return check(args.file, args.name, args.mode)


if __name__ == "__main__":
    sys.exit(main())
