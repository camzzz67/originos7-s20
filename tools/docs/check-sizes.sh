#!/bin/sh
# check-sizes.sh - one partition size, one image size, everywhere.
#   9 437 184 000  the super partition of the S20 (SM-G981B, x1s)
#    61 865 984  the boot partition of the same phone (59 MiB)
#   9 437 184 000  super.img in the zip: lpmake writes the whole super device
# Fails when the old value 9 432 989 696 is given as the super partition, when a
# code constant disagrees, when a document gives the old image size as the
# partition size, or when check-super.sh carries a written size outside
# EXPECTED. reports/ holds dated logs and is not read. 9 432 989 696 is the
# maximum of the logical group, not a partition: it may appear only in
# docs/PARTITIONS.md, hw/partitions/device-layout.tsv, docs/STATE.md,
# tools/audit/devices.conf, docs/REBASE-BUILD.md and
# docs/REBASE-BUILD-RECIPE.md, and only on a line that names it as the group.
# Usage: sh tools/docs/check-sizes.sh [OriginOS7-S20.zip]
set -u
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO=$(CDPATH= cd -- "$HERE/../.." && pwd)
cd "$REPO" || exit 2
ZIP=${1:-}
P=9437184000
I=9437184000
M=0
OLD=9432989696
B=61865984
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  [ OK ]  %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  [FAIL]  %s\n' "$*"; }

printf '\n1. The two values\n'
[ "$(( P - I ))" = "$M" ] && ok "partition $P = image $I + $M" \
  || bad "partition $P minus image $I is $(( P - I )), margin is $M"
G="9 ?432 ?989 ?696"
h=$(git ls-files | grep -v '^reports/' | grep -v '^tools/docs/check-sizes.sh$' \
    | grep -vE '^(docs/PARTITIONS\.md|hw/partitions/device-layout\.tsv|docs/STATE\.md|tools/audit/devices\.conf|docs/REBASE-BUILD\.md|docs/REBASE-BUILD-RECIPE\.md)$' \
    | xargs grep -n -E "$G|$OLD" 2>/dev/null)
[ -z "$h" ] && ok "no file outside reports/ gives the group size as a partition" \
  || { printf '%s\n' "$h" | head -5; bad "the old value $OLD is back"; }
# The group size may be named in these pages, and only on a line that says it
# is the group. Everywhere else it is the partition, which it is not.
for f in docs/PARTITIONS.md hw/partitions/device-layout.tsv docs/STATE.md tools/audit/devices.conf docs/REBASE-BUILD.md docs/REBASE-BUILD-RECIPE.md; do
  grep -qE "$G" "$f" && ok "$f gives the group size" || bad "$f does not give $OLD"
  g=$(grep -nE "$G" "$f" | grep -viE 'groupe|group|budget|maximum')
  [ -z "$g" ] && ok "$f names it as the group" \
    || { printf '%s\n' "$g" | head -3; bad "$f gives $OLD without saying it is the group"; }
done

printf '\n2. The code constants\n'
c() { # file sed-expr label want
  v=$(sed -n "$2" "$1" 2>/dev/null | grep . | head -1)
  [ "$v" = "$4" ] && ok "$3 = $4 ($1)" || bad "$3 is '${v:-nothing}' in $1, want $4"
}
c ci/build12.sh 's/^BUDGET=\([0-9]*\)$/\1/p' BUDGET "$P"
c ci/build12.sh 's/^MARGIN=\$(( \([0-9]*\) \* 1024 \* 1024 ))$/\1/p' "MARGIN MiB" 0
c ci/make-super.sh 's/^DEVICE="\${SUPER_DEVICE:-\([0-9]*\)}"$/\1/p' DEVICE "$P"
c ci/make-super.sh 's/^MARGIN="\${SUPER_MARGIN:-\$(( \([0-9]*\) \* 1024 \* 1024 ))}"$/\1/p' "margin MiB" 0
c ci/measure.sh 's/^GROUP=\([0-9]*\).*$/\1/p' GROUP "$P"
c ci/build2.sh 's/^SUPER_GROUP=\([0-9]*\)$/\1/p' SUPER_GROUP "$P"
c ci/images-fit.sh 's/^DEVICE=\([0-9]*\)$/\1/p' DEVICE "$P"
c tools/release/pack-coherence.sh 's/^BUDGET=\([0-9]*\)$/\1/p' BUDGET "$P"
c tools/install-test/check-release-zip.sh 's/^LIMIT=\([0-9]*\)$/\1/p' LIMIT "$P"
c tools/restore/build-restore-zip.sh 's/^DEVICE=\([0-9]*\)$/\1/p' DEVICE "$P"
c tools/restore/make-empty-super.py 's/.*"--device", type=int, default=\([0-9]*\)).*/\1/p' device "$P"
c tools/restore/make-stock-super.py 's/.*"--device", type=int, default=\([0-9]*\)).*/\1/p' device "$P"
for f in tools/boot-diag/diag-avant-flash.sh tools/boot-diag/diag-apres-flash.sh tools/boot-diag/analyze-diag.sh; do
  c "$f" 's/^SUPER_BUDGET=\([0-9]*\)$/\1/p' SUPER_BUDGET "$P"
done
c tools/audit/devices.conf 's/.*super=\([0-9]*\).*/\1/p' super "$P"
c tools/audit/devices.conf 's/.*boot=\([0-9]*\).*/\1/p' boot "$B"
c tools/audit/devices.conf 's/.*min_free=\([0-9]*\).*/\1/p' min_free "$M"
# boot is a physical partition, not part of super: one size, four places.
for f in ci/build12.sh ci/kernel-boot.sh kernel/build-kernel.sh; do
  c "$f" 's/^BOOT_MAX="\${BOOT_MAX:-\([0-9]*\)}"$/\1/p' BOOT_MAX "$B"
done
c hw/base/check-base.sh 's/^EXPECTED_BOOT=\([0-9]*\)$/\1/p' EXPECTED_BOOT "$B"
c hw/root/root-image.sh 's/.*-le \$((\([0-9]*\))).*$/\1/p' "root-image limit" "$B"

printf '\n3. The image the build cuts\n'
grep -q '^TARGET=\$(( BUDGET - MARGIN ))$' ci/build12.sh && ok "TARGET = BUDGET - MARGIN" \
  || bad "ci/build12.sh has no TARGET=\$(( BUDGET - MARGIN ))"
[ "$(( P - M ))" = "$I" ] && ok "BUDGET - MARGIN = $I, the image size" \
  || bad "BUDGET - MARGIN = $(( P - M )), not $I"
grep -q '^LIMIT=\$(( DEVICE - MARGIN ))$' ci/make-super.sh && ok "make-super: LIMIT = DEVICE - MARGIN" \
  || bad "ci/make-super.sh has no LIMIT=\$(( DEVICE - MARGIN ))"
grep -q 'holds \$BUDGET octets; the image holds \$SSZ octets' ci/build12.sh \
  && ok "FLASH-INFO.txt takes both sizes from the build" \
  || bad "FLASH-INFO.txt no longer writes BUDGET and SSZ"

printf '\n4. The documents\n'
p=$(git ls-files '*.md' | grep -v '^reports/' | xargs grep -nE 'partition[^0-9]{0,3}9 ?382 ?658 ?048' 2>/dev/null)
[ -z "$p" ] && ok "no document gives the image size as the partition size" \
  || { printf '%s\n' "$p" | head -5; bad "a line gives $I as the partition size"; }
for f in docs/IMAGES.md TESTING.md RELEASE.md RECOVERY.md docs/INSTALL-FR.md; do
  grep -qE "9 ?437 ?184 ?000" "$f" && ok "$f gives the partition size" \
    || bad "$f does not give the partition size $P"
# docs/INSTALL.md must not repeat the number by hand: a page that quotes a size
# goes stale on the next build. It has to send the reader to the file that does
# carry it, FLASH-INFO.txt inside the zip, which section 6 of this script checks.
if grep -qE "9 ?437 ?184 ?000" docs/INSTALL.md; then
  ok "docs/INSTALL.md gives the partition size"
elif grep -q 'FLASH-INFO.txt' docs/INSTALL.md && grep -q 'holds <partition bytes> octets' docs/INSTALL.md; then
  ok "docs/INSTALL.md points to FLASH-INFO.txt for the partition size"
else
  bad "docs/INSTALL.md gives no size and no pointer to FLASH-INFO.txt"
fi
done
grep -qi 'taille de la partition' docs/IMAGES.md && grep -qi "taille de l'image" docs/IMAGES.md \
  && ok "docs/IMAGES.md names both sizes" || bad "docs/IMAGES.md does not name both sizes"

printf '\n5. assets/check-super.sh\n'
grep -q '^EXPECTED=EXPECTED_BYTES$' assets/check-super.sh && ok "EXPECTED is a placeholder" \
  || bad "no EXPECTED=EXPECTED_BYTES placeholder"
grep -qE '(^|[^0-9])[0-9]{9,}([^0-9]|$)' assets/check-super.sh && bad "it carries a written number" \
  || ok "no written size in it"
grep -q 'blockdev --getsize64' assets/check-super.sh && ok "reads the real size (blockdev)" \
  || bad "does not read the partition size"
grep -q '/sys/class/block' assets/check-super.sh && ok "falls back to /sys/class/block" \
  || bad "no /sys/class/block fallback"
if grep -Fq 'num_lt "$REAL" "$EXPECTED"' assets/check-super.sh || \
   grep -q '"\$REAL" -lt "\$EXPECTED"' assets/check-super.sh; then
  ok "refuses partition < image (awk 64-bit)"
else
  bad "does not compare the partition with the image"
fi

printf '\n6. The zip\n'
if [ -z "$ZIP" ]; then
  printf '  [skip]  no zip: sh tools/docs/check-sizes.sh OriginOS7-S20.zip\n'
elif [ ! -f "$ZIP" ]; then bad "no file at $ZIP"
else
  F=$(unzip -p "$ZIP" FLASH-INFO.txt 2>/dev/null)
  [ -z "$F" ] && bad "no FLASH-INFO.txt in $ZIP"
  if [ -n "$F" ]; then
    printf '%s' "$F" | grep -qE "super \(one image, table inside\)[[:space:]]+$P bytes" \
      && ok "FLASH-INFO: partition $P" \
      || bad "FLASH-INFO does not give the partition size $P"
    printf '%s' "$F" | grep -qE "super \(one image, table inside\)[[:space:]]+$I bytes" \
      && ok "FLASH-INFO: image $I" \
      || bad "FLASH-INFO does not give the image size $I"
    OTHEROLD=$(printf '%s\n' "$F" | grep "$OLD" \
      | grep -v "^GROUP_MAX=$OLD\$" \
      | grep -v "^The group maximum is $OLD bytes")
    [ -z "$OTHEROLD" ] && ok "FLASH-INFO gives $OLD only as the group maximum" \
      || bad "FLASH-INFO still says $OLD as a partition size"
  fi
  S=$(unzip -p "$ZIP" check-super.sh 2>/dev/null)
  E=$(printf '%s\n' "$S" | sed -n 's/^EXPECTED=\([0-9][0-9]*\)$/\1/p' | head -1)
  [ "$E" = "$I" ] && ok "check-super.sh in the zip expects $I" \
    || bad "check-super.sh in the zip expects '${E:-nothing}', want $I"
  OTHER=$(printf '%s\n' "$S" | grep -v '^[[:space:]]*#' \
    | grep -v '^EXPECTED=[0-9][0-9]*$' | grep "$P" 2>/dev/null)
  [ -z "$OTHER" ] && ok "check-super.sh in the zip has no other written size" \
    || bad "check-super.sh in the zip writes a partition size outside EXPECTED"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
