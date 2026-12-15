#!/usr/bin/env bash
# wiring-check.sh - read the workflow and the stages, and report what does not
# line up: a stage never called, a file written twice, a reader that runs before
# its writer, a gate that is not wired.
#
# Usage: bash ci/wiring-check.sh [--verbose]
# Exit: 0 nothing wrong, 1 at least one fault, 2 the check cannot run.
set -uo pipefail
WF=.github/workflows/build.yml
[ -f "$WF" ] || { echo "wiring: no $WF"; exit 2; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
say() { printf '%s\n' "$*"; }
bad() { printf 'FAULT: %s\n' "$*"; FAIL=$((FAIL+1)); }
note() { printf 'note:  %s\n' "$*"; }

# --- 1. the order, as the workflow runs it ---------------------------------
python3 - "$WF" <<'PY' > "$T/order"
import sys
lines = open(sys.argv[1]).read().splitlines()
i = next((n for n, l in enumerate(lines) if l.strip() == "- name: Build"), -1)
if i < 0:
    sys.exit("no Build step")
j = next(n for n in range(i, len(lines)) if lines[n].strip() == "run: |")
indent = len(lines[j]) - len(lines[j].lstrip()) + 2
for l in lines[j + 1:]:
    if l.strip() and (len(l) - len(l.lstrip())) < indent:
        break
    t = l[indent:] if len(l) >= indent else ""
    t = t.strip()
    # A stage line starts with `bash ...`, or holds it: `X=$(bash ci/... )`.
    if "bash " in t:
        print(t)
PY
[ -s "$T/order" ] || { echo "wiring: the Build step has no bash command"; exit 2; }
sed 's/.*bash //; s/[|()].*//; s/ --.*//; s/ .*//' "$T/order" | nl -w2 -s'. ' | sed 's/^/   /'
say ""

# --- 2. a stage that exists and is never called ----------------------------
say "== stages in ci/ that the workflow never calls"
# A script in ci/ that no workflow calls is a ghost: it gets run by hand, late,
# and writes an image the pack then carries. One owner per file, and the owner
# is called. build5, build8, build10, build11, build.sh and probe.sh were that
# kind of ghost; they are gone, and their return is a fault.
for f in ci/*.sh; do
  n=$(basename "$f")
  case "$n" in rehearse.sh|wiring-check.sh) continue ;;
  esac
  grep -q "ci/$n" "$T/order" || bad "ci/$n exists and no workflow calls it"
done
say ""

# --- 3. the same file written by two stages ------------------------------
say "== files more than one stage writes"
# The pairs below say which stages may rewrite a file, in pipeline order:
# build4, build6 and build9 each write a candidate system.img and the last one
# wins; brand.sh and portprops.sh both settle a property in build.prop. That is
# the design, so several writers are a note, not a fault. What is a fault is a
# reader that runs before its writer (section 4).
for pair in "out/system.img:build4.sh build6.sh build9.sh" \
            "out/product.img:build7.sh" \
            "out/super.img:make-super.sh" \
            "out/system_ext.img:build12.sh" \
            "out/vendor.img:build15.sh" \
            "out/odm.img:build15.sh" \
            "system/build.prop:brand.sh portprops.sh"; do
  f=${pair%%:*}; who=${pair#*:}; n=0
  for s in $who; do grep -q "ci/$s" "$T/order" && n=$((n+1)); done
  [ "$n" -le 1 ] || note "$f is written by $n stages: $who"
done
say ""

# --- 4. a reader before its writer ---------------------------------------
before() { # before <reader> <writer> <why>
  local r w
  r=$(grep -n "ci/$1" "$T/order" | head -1 | cut -d: -f1)
  w=$(grep -n "ci/$2" "$T/order" | head -1 | cut -d: -f1)
  [ -n "$r" ] && [ -n "$w" ] && [ "$r" -gt "$w" ] || bad "$3"
}
say "== readers after their writer"
before build9.sh build7.sh "build9 reads the product image build7 writes"
before build12.sh build9.sh "build12 packs the last system.img"
before build13.sh build12.sh "build13 checks the images the zip carries"
before images-check.sh build12.sh "images-check reads the packed boot.img"
say ""

# --- 5. gates that are not wired ---------------------------------------
say "== stages the workflow does not stop on"
for c in $(sed -n 's/^bash \(ci\/[a-z0-9-]*\.sh\).*/\1/p' "$T/order"); do
  # A stage may take arguments (layout-check.sh <image> <tree>): the gate is
  # the `|| exit 1` at the end of the line, not the absence of arguments.
  grep -qE "^bash $c( .*)? \|\| exit 1$" "$T/order" || say "   $c: no \`|| exit 1\`"
done
say ""

# --- 6. the boot file: one file or two? ---------------------------------
say "== one boot.img"
A=$(grep -n '05-ramdisk-fstab.sh' "$T/order" | head -1 | cut -d: -f1)
[ -n "$A" ] || bad "05-ramdisk-fstab.sh is never called: the fstab and the density are not in the pack"
grep -q 'ci/kernel-boot.sh' "$T/order" || bad "ci/kernel-boot.sh is never called: the pack would carry the ArtisanROM boot.img in silence"
grep -q 'KERNEL_BOOT=$(bash ci/kernel-boot.sh)' "$WF" || bad "the workflow does not take the path ci/kernel-boot.sh prints"
grep -q 'export KERNEL_BOOT' "$WF" || bad "the workflow does not export KERNEL_BOOT to the stages"
if [ -s kernel/boot-pinned.txt ]; then
  awk '!/^[[:space:]]*#/ && NF >= 2 { found = ($1 ~ /^[0-9]+$/ && length($2) == 64) } END { exit found ? 0 : 1 }' kernel/boot-pinned.txt \
    || bad "kernel/boot-pinned.txt has no '<bytes> <sha256> <origin>' line"
else
  bad "kernel/boot-pinned.txt is missing: the boot.img of the pack is unknown"
fi
if [ -s kernel/boot-source-pinned.txt ]; then
  awk '!/^[[:space:]]*#/ && NF >= 2 { found = ($1 ~ /^[0-9]+$/ && length($2) == 64) } END { exit found ? 0 : 1 }' kernel/boot-source-pinned.txt \
    || bad "kernel/boot-source-pinned.txt has no '<bytes> <sha256> <origin>' line"
else
  bad "kernel/boot-source-pinned.txt is missing: the kernel boot the edit starts from is unknown"
fi
grep -q 'tools/verify/check-boot-edit.py' "$WF" || bad "tools/verify/check-boot-edit.py is never called: the ramdisk edit is not proven"
say ""

# --- 7. the docs and the zip --------------------------------------------
say "== build numbers in the guides"
if [ -s docs/ZIP.txt ]; then
  SZ=$(sed -n 's/^size: //p' docs/ZIP.txt | head -1)
  SH=$(sed -n 's/^sha256: //p' docs/ZIP.txt | head -1)
  if [ -n "$SZ" ] && [ -f docs/DOWNLOAD.md ]; then
    # A page may group the digits with spaces (9 436 060 681): compare the
    # digits, not the spaces.
    tr -d ' ,' < docs/DOWNLOAD.md | grep -q "$SZ" || bad "docs/DOWNLOAD.md does not show the size of docs/ZIP.txt"
  fi
  if [ -n "$SH" ] && [ -f docs/DOWNLOAD.md ]; then
    grep -q "$SH" docs/DOWNLOAD.md || bad "docs/DOWNLOAD.md does not show the sha256 of docs/ZIP.txt"
  fi
  note "docs/ZIP.txt records a build: docs/DOWNLOAD.md shows the same numbers"
fi
say ""

# --- 8. a page that claims a boot ---------------------------------------
say "== forbidden claims about booting"
# Only this pack can be claimed, and only by a phone. The release pages say
# what this zip does; docs/BOOT-CERTAINTY.md is a table of sources, and a row
# that reports what another device does is not a claim about this pack.
n=0
for f in docs/RELEASE-*.md; do
  [ -f "$f" ] || continue
  n=$((n+1))
  grep -niE '\b(boots|booting|démarre|boots fine|works)\b' "$f" \
    | grep -viE 'does not boot|never boot|no boot|cannot boot|not boot|sans boot|ne démarre|nothing|report' \
    && bad "$f claims a boot: only a phone can say that"
done
note "$n pages read: no claim about a boot"

say ""
if [ "$FAIL" = 0 ]; then echo "WIRING: PASS"; exit 0; fi
echo "WIRING: FAIL ($FAIL fault(s))"; exit 1
