#!/usr/bin/env python3
"""04-gen-allow.py - turn collected refusals into candidate allow rules.

The input is the output of 03-collect-denials.sh (or any file that holds
`avc: denied` lines). The output is a .te file that compiles nothing yet and
says, for each refusal, which rule would silence it, how often it happened, and
what is doubtful about it.

An allow rule is not a repair. A broad rule hides the real fault: a service that
wants the wrong file keeps working, and the next fault appears further on. So
this tool never writes a rule you did not ask for: it groups by
(source, target, class), unions the permissions it saw, and marks the rules that
deserve a second look before they are pasted into a policy.

  python3 hw/sepolicy/04-gen-allow.py --input reps/denials.raw --out reps/rules
  python3 hw/sepolicy/04-gen-allow.py --input reps/denials.raw --min-count 3
  python3 hw/sepolicy/04-gen-allow.py --input reps/denials.raw \
      --policy-text work/x/lvend/etc/selinux/vendor_sepolicy.cil

Exit codes: 0 rules written, 1 usage or no input, 2 every line was unreadable.
"""

import argparse
import collections
import json
import os
import re
import sys

AVC = re.compile(r"avc:\s+(denied|granted)\s+\{([^}]*)\}\s+for\b")

# domains that run before the user interface: a rule here moves the failure, it
# does not remove it.
EARLY = {
    "init", "vendor_init", "kernel", "ueventd", "vold", "logd", "servicemanager",
    "hwservicemanager", "healthd", "installd", "system_server", "zygote",
}

# targets that are too wide to be a real answer.
BROAD = {
    "system_file", "vendor_file", "vendor_configs_file", "vendor_data_file",
    "data_file", "rootfs", "tmpfs", "proc", "sysfs", "device", "unlabeled",
    "shell_data_file", "media_rw_data_file", "persist_file",
}

# classes where an allow rule changes the security of the phone, not just access.
SENSITIVE = {"security", "property_service", "process", "capability", "binder"}


def field(line, name):
    m = re.search(r"\b%s=(\S+)" % name, line)
    return m.group(1) if m else "-"


def ctx_type(ctx):
    """u:r:hal_audio_default:s0 -> hal_audio_default"""
    if ctx == "-":
        return "-"
    parts = ctx.split(":")
    return parts[2] if len(parts) >= 3 else ctx


def parse(paths):
    rules = collections.OrderedDict()
    bad = 0
    total = 0
    for path in paths:
        try:
            fh = open(path, "r", errors="replace")
        except OSError as exc:
            print("cannot read %s: %s" % (path, exc), file=sys.stderr)
            bad += 1
            continue
        with fh:
            for line in fh:
                if "avc:" not in line:
                    continue
                total += 1
                m = AVC.search(line)
                if not m:
                    bad += 1
                    continue
                decision, perms = m.group(1), m.group(2).split()
                # permissive=1 is the real marker: the access happened.
                permissive = field(line, "permissive") == "1"
                s = ctx_type(field(line, "scontext"))
                t = ctx_type(field(line, "tcontext"))
                c = field(line, "tclass")
                if s == "-" or t == "-" or c == "-":
                    bad += 1
                    continue
                key = (s, t, c)
                r = rules.setdefault(key, {
                    "count": 0, "perms": set(), "denied": 0, "permissive": 0,
                    "granted": 0, "sample": line.strip(),
                })
                r["count"] += 1
                r["perms"].update(perms)
                if decision == "granted":
                    r["granted"] += 1
                elif permissive:
                    r["permissive"] += 1
                else:
                    r["denied"] += 1
    return rules, total, bad


def warnings_for(rule, policy_text):
    s, t, c = rule["key"]
    out = []
    perms = rule["perms"]
    if s in EARLY:
        out.append("`%s` is part of the boot chain: this rule makes the access "
                   "work, it does not fix the reason" % s)
    if t in BROAD:
        out.append("target `%s` is a whole class of files: narrow it with a "
                   "dedicated type" % t)
    if c in SENSITIVE:
        out.append("class `%s` changes what the domain can do on the phone, "
                   "not only which file it reads" % c)
    if len(perms) >= 10:
        out.append("%d permissions at once: check that all of them are really "
                   "needed" % len(perms))
    if {"write", "append"} & perms and t in BROAD:
        out.append("granted write on a shared type: the domain can now change "
                   "files that are not its own")
    if rule["permissive"]:
        out.append("%d of the %d lines say `permissive=1`: the access was "
                   "allowed because the domain already runs permissive, only the "
                   "trace is missing"
                   % (rule["permissive"], rule["count"]))
    if policy_text:
        wide = re.compile(r"allow\s+%s\s+%s\s*:\s*%s\b.*\b(create|write|append)"
                          % (re.escape(s), re.escape(t), re.escape(c)))
        for text in policy_text:
            try:
                with open(text, "r", errors="replace") as fh:
                    blob = fh.read()
            except OSError:
                continue
            if wide.search(blob):
                out.append("a similar allow may already be in %s"
                           % os.path.basename(text))
                break
    return out


def main():
    ap = argparse.ArgumentParser(
        description="candidate allow rules from collected AVC denials")
    ap.add_argument("--input", "-i", nargs="+", required=True,
                    help="files that hold avc: lines")
    ap.add_argument("--out", "-o", default="rules",
                    help="output directory (default: rules)")
    ap.add_argument("--min-count", type=int, default=1,
                    help="ignore rules seen fewer than N times")
    ap.add_argument("--include-granted", action="store_true",
                    help="also turn `avc: granted` lines into rules")
    ap.add_argument("--policy-text", action="append", default=[],
                    help="policy text to compare against (CIL, .te)")
    ap.add_argument("--json", default="",
                    help="also write the aggregation as JSON")
    args = ap.parse_args()

    rules, total, bad = parse(args.input)
    if total == 0:
        print("no avc: line in the input", file=sys.stderr)
        return 1
    if not rules:
        print("%d avc: lines, none readable as a refusal" % total, file=sys.stderr)
        return 2

    items = []
    for key, r in rules.items():
        if r["count"] < args.min_count:
            continue
        if not args.include_granted and r["denied"] == 0 and r["permissive"] == 0:
            continue
        rr = dict(r)
        rr["key"] = key
        rr["warnings"] = warnings_for(rr, args.policy_text)
        items.append(rr)
    items.sort(key=lambda x: (-x["count"], x["key"]))

    os.makedirs(args.out, exist_ok=True)
    te_path = os.path.join(args.out, "candidate.te")
    with open(te_path, "w") as fh:
        fh.write("# Candidate allow rules - NOT a policy yet.\n#\n")
        fh.write("# Generated by hw/sepolicy/04-gen-allow.py from %d AVC line(s).\n"
                 % total)
        fh.write("# Each rule below silences one refusal. Read the warning first:\n")
        fh.write("# an allow rule makes a broken service work again and hides why it\n")
        fh.write("# was broken. Add one rule, boot, look again. Do not paste the block.\n")
        fh.write("#\n# Owner: the vendor policy. A .te file in an image does nothing:\n")
        fh.write("# it must be compiled. See docs/SEPOLICY.md section 6.\n")
        for r in items:
            s, t, c = r["key"]
            perms = " ".join(sorted(r["perms"]))
            fh.write("\n# %d hit(s), %d denied, %d permissive=1\n"
                     % (r["count"], r["denied"], r["permissive"]))
            for w in r["warnings"]:
                fh.write("# WARNING: %s\n" % w)
            fh.write("allow %s %s:%s { %s };\n" % (s, t, c, perms))

    md_path = os.path.join(args.out, "REPORT.md")
    with open(md_path, "w") as fh:
        fh.write("# Candidate rules from the refusals\n\n")
        fh.write("%d AVC line(s) read, %d distinct rule(s), %d unreadable.\n\n"
                 % (total, len(items), bad))
        fh.write("| count | rule | warning |\n|---:|---|---|\n")
        for r in items:
            s, t, c = r["key"]
            perms = " ".join(sorted(r["perms"]))
            w = r["warnings"][0] if r["warnings"] else ""
            fh.write("| %d | `allow %s %s:%s { %s }` | %s |\n"
                     % (r["count"], s, t, c, perms, w))
        fh.write("\n## How to use one rule\n\n")
        fh.write("1. add that one line to the vendor policy text;\n")
        fh.write("2. rebuild the vendor image (`mkfs.erofs`, see "
                 "docs/SEPOLICY.md section 6);\n")
        fh.write("3. boot and run 03-collect-denials.sh again;\n")
        fh.write("4. a rule that no longer appears is done; a rule that still "
                 "appears was not the cause.\n")

    if args.json:
        with open(args.json, "w") as fh:
            json.dump([{"source": k[0], "target": k[1], "class": k[2],
                        "count": r["count"], "denied": r["denied"],
                        "permissive": r["permissive"], "granted": r["granted"],
                        "permissions": sorted(r["perms"]),
                        "warnings": r["warnings"]} for k, r in rules.items()],
                      fh, indent=2)

    print("read      : %d AVC line(s), %d unreadable" % (total, bad))
    print("rules     : %d (min-count %d)" % (len(items), args.min_count))
    print("warnings  : %d" % sum(1 for r in items if r["warnings"]))
    print("wrote     : %s" % te_path)
    print("            %s" % md_path)
    print("next      : add ONE rule, rebuild the vendor policy, boot, collect again")
    return 0


if __name__ == "__main__":
    sys.exit(main())
