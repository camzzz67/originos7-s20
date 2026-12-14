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
  case "$n" in rehearse.sh|wiring-check.sh) continue ;; esac
  grep -q "ci/$n" "$T/order" || bad "ci/$n exists and no workflow calls it"
done
say ""

# --- 3. the same file written by two stages ------------------------------
say "== files more than one stage writes"
for pair in "out/system.img:build4.sh build6.sh build9.sh" \
            "out/product.img:build7.sh" \
            "out/super.img:make-super.sh" \
            "out/system_ext.img:build12.sh" \
            "out/vendor.img:build15.sh" \
            "out/odm.img:build15.sh" \
            "system/build.prop:brand.sh portprops.sh"; do
  f=${pair%%:*}; who=${pair#*:}; n=$(echo $who | wc -w)
  [ "$n" -gt 1 ] || continue
  last=""; for s in $who; do grep -q "ci/$s" "$T/order" && last=$s; done
  say "   $f <- $who (last one in the workflow: ${last:-none})"
  # The pack must read the last writer, not an earlier one.
  case "$f" in
    out/system.img)
      case "$(grep -n 'ci/'"${last}" "$T/order" | cut -d: -f1)" in
        "") bad "out/system.img: no writer is called" ;;
      esac
      # ci/build12.sh packs out/system.img, so it must come after the last mkfs.
      a=$(grep -n 'ci/'$last "$T/order" | cut -d: -f1)
      b=$(grep -n 'ci/build12.sh' "$T/order" | cut -d: -f1)
      [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] || bad "out/system.img: $last is not before ci/build12.sh"
      ;;
    out/vendor.img|out/odm.img)
      a=$(grep -n 'ci/build15.sh' "$T/order" | cut -d: -f1)
      b=$(grep -n 'ci/build12.sh' "$T/order" | cut -d: -f1)
      if [ -n "$a" ] && [ -n "$b" ] && [ "$a" -gt "$b" ]; then
        bad "$f: build15 runs after build12, the pack would carry another vendor"
      fi
      ;;
    out/super.img)
      # One writer only, and it is gated. ci/build12.sh carries the file and
      # refuses a table that does not match the images; ci/make-super.sh writes
      # it and refuses one that does not fit the super partition.
      grep -q '^bash ci/make-super.sh || exit 1' "$T/order" \
        || bad "$f: ci/make-super.sh is not gated, a refusal there ships a zip"
      ;;
    out/system_ext.img)
      # One writer only, and it is gated. A second writer of super.img was the
      # build10/build12 pair: two numbers in the report, the first thrown away.
      grep -q '^bash ci/build12.sh || exit 1' "$T/order" \
        || bad "$f: ci/build12.sh is not gated, a refusal there ships a zip"
      ;;
  esac
done
say ""

# --- 4. a reader before its writer --------------------------------------
say "== order of the gates"
line() { grep -n "ci/$1" "$T/order" | head -1 | cut -d: -f1; }
before() { # reader writer what
  local a b; a=$(line "$1"); b=$(line "$2")
  [ -n "$a" ] && [ -n "$b" ] || { bad "$3: $1 or $2 is not called"; return; }
  [ "$b" -lt "$a" ] && say "   ok: $2 before $1 ($3)" || bad "$3: $1 runs before $2"
}
before build9.sh mapping.sh "the mapping must be in the tree before the image is packed"
before build9.sh portprops.sh "the matrix and the properties must be in the tree before the image"
before build9.sh fit.sh "the cuts must be in the tree before the last image"
before build16.sh mapping.sh "build16 refuses a tree without the mapping"
before build12.sh build16.sh "build12 packs work/art/boot.img, which build16 puts there"
before build12.sh make-super.sh "build12 packs the super image make-super wrote"
before build12.sh build15.sh "build12 packs the factory vendor and odm"
before build12.sh build9.sh "build12 packs the last system.img"
before build13.sh build12.sh "build13 checks the images the zip carries"
before images-check.sh build12.sh "images-check reads the packed boot.img"
say ""

# --- 5. gates that are not wired ---------------------------------------
say "== stages the workflow does not stop on"
for c in $(sed -n 's/^bash \(ci\/[a-z0-9-]*\.sh\).*/\1/p' "$T/order"); do
  grep -q "^bash $c || exit 1" "$T/order" || say "   $c: no \`|| exit 1\`"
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
    || bad "kernel/boot-pinned.txt has no '<bytes> <64 hex sha256>' line"
else
  bad "no kernel/boot-pinned.txt: the kernel of the pack is not pinned"
fi
grep -q 'kernel/out/\*/boot.img' .github/workflows/kernel.yml \
  || bad "kernel.yml does not upload kernel/out/*/boot.img: ci/kernel-boot.sh cannot find it"
grep -q 'KERNEL_BOOT' ci/build12.sh || bad "ci/build12.sh does not read KERNEL_BOOT"
grep -q 'KERNEL_BOOT' ci/images-check.sh || bad "ci/images-check.sh does not read KERNEL_BOOT: it would check another boot.img than the zip carries"
# The assignment is a plain line, not a `bash ...` line, so read the file.
grep -q 'BOOTIMG="${KERNEL_BOOT:-' "$WF" || bad "the workflow does not pass KERNEL_BOOT to the ramdisk edit (BOOTIMG=...)"
grep -q -- '--boot "$BOOTIMG"' "$WF" || bad "the ramdisk edit does not run on \$BOOTIMG"
say ""

# --- 7. no size and no hash written by hand in the guides --------------
say "== build numbers in the guides"
for f in docs/INSTALL.md docs/TESTING.md; do
  if grep -qE '^-[^|]*[0-9][0-9] [0-9]{3} [0-9]{3}' "$f"; then
    bad "$f quotes a byte size: the build writes it in docs/ZIP.txt"
  fi
  if grep -qE '\b[0-9a-f]{64}\b' "$f"; then
    bad "$f quotes a sha256: the build writes it in docs/ZIP.txt"
  fi
done
grep -q '^size: ' docs/ZIP.txt 2>/dev/null \
  && note "docs/ZIP.txt records a build: docs/DOWNLOAD.md shows the same numbers" \
  || note "docs/ZIP.txt has no size yet: a build writes it (tools/release/update-docs.sh)"
say ""

# --- 8. no claim about a boot, in any page the user reads --------------
say "== forbidden claims about booting"
# The rule, for every page a user reads: never affirm that the system boots,
# and never write that it has not booted or has not been tested. Say what the
# build does and what the installer checks. Nothing more.
# reports/ is generated data, ci/rehearse/ holds test fixtures, tools/audit/ is
# internal, and docs/PROMPTS.md is the verbatim log of the requests.
# A procedure named "if it does not boot" is allowed: it is the way back. A
# claim that the system did not start, or was not tested, is not.
BAN='pas encore démarr|jamais démarr|jamais été (démarr|flash)|non test|jamais test|[^a-z]pas test|aucun test|untested|not tested|boot-tested|not yet booted|never booted|has not booted|never been tested|not been tested|no s20 has|aucun s20 n|aucun téléphone n.a (pas |encore )?(démarr|flash|exécut|vu|vue|tourné)|sin probar|no se ha probado|no ha arrancado|nunca ha arrancado'
BANFILES=$(git ls-files '*.md' '*.html' '*.txt' \
  | grep -vE '^(reports/|ci/rehearse/|tools/audit/|kernel/out/|docs/PROMPTS\.md$|docs/BUILD-LOG\.md$)' || true)
BANNED=0
for f in $BANFILES; do
  hits=$(grep -niE "$BAN" "$f" 2>/dev/null | head -3)
  [ -n "$hits" ] || continue
  while IFS= read -r h; do
    bad "$f:$h"
    BANNED=$((BANNED+1))
  done <<< "$hits"
done
[ "$BANNED" = 0 ] && note "$(( $(echo "$BANFILES" | wc -l) )) pages read: no claim about a boot"
say ""

if [ "$FAIL" = 0 ]; then echo "WIRING: PASS"; exit 0; fi
echo "WIRING: FAIL ($FAIL fault(s))"
exit 1
