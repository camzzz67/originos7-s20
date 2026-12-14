#!/usr/bin/env bash
# check-route.sh - fail when a document describes a flash route the installers
# do not take.
#
# The real route, read from the scripts:
#   originos7-S20.zip      writes super in full (assets/install-logical.sh:108),
#                          then boot, then dtbo (assets/update-binary:98-101).
#   restore zip            writes super only (tools/restore/update-binary:67).
#
# This control has two parts:
#   1. each install guide carries one exact sentence, in its language, that gives
#      the order: `super`, then `boot`, then `dtbo`;
#   2. no tracked document carries a sentence of the old route ("the installer
#      never rewrites super", "writes the five images in place"…).
#
# Usage:
#   bash tools/docs/check-route.sh            # scan every tracked document
#   bash tools/docs/check-route.sh --list     # print the files it scans
#
# Exit 0 when every document agrees with the installers, 1 otherwise.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
cd "$ROOT" || exit 2

FAIL=0
bad() { FAIL=$((FAIL + 1)); printf '  [ECHEC] %s\n' "$*"; }
ok()  { printf '  [ OK ]  %s\n' "$*"; }

# ---------------------------------------------------------------- 1. the order
# One sentence per language, copied as it is. A guide that rewrites this text
# must keep the sentence, or the control fails: that is the point.
check_order() {
  f=$1
  want=$2
  if [ ! -f "$f" ]; then
    bad "$f is missing"
    return
  fi
  if grep -qF -- "$want" "$f"; then
    ok "$f gives the order: $want"
  else
    bad "$f does not give the order the installers take: expected the sentence $want"
  fi
  if grep -qF -- "OriginOS7-restore-super-x1s.zip" "$f"; then
    ok "$f gives the way back: OriginOS7-restore-super-x1s.zip"
  else
    bad "$f has no way back: it never names OriginOS7-restore-super-x1s.zip"
  fi
}

echo
echo "1. The order in the install guides"
check_order docs/INSTALL.md    '`super`, then `boot`, then `dtbo`'
check_order docs/INSTALL-FR.md '`super`, puis `boot`, puis `dtbo`'
check_order docs/INSTALL-ES.md '`super`, luego `boot`, luego `dtbo`'
check_order TESTING.md         '`super`, puis `boot`, puis `dtbo`'

# --------------------------------------------------------- 2. the old route
# Sentences that the scripts contradict. Each one is a fixed string, so a
# rewrite that says the same thing with other words passes: the control looks
# for claims, not for prose.
OLD=(
  'never rewrites'
  "never touches \`super\`"
  'never opens `super`'
  'in place into the `super` table'
  'into the `super` table that is already there'
  'one image per existing partition'
  "n'est jamais réécrit"
  "n'est jamais réécrite"
  "n'ouvre jamais \`super\`"
  "ne touche jamais \`super\`"
  "écrites dans la table \`super\` existante"
  "dans la table \`super\` existante"
  "no se reescribe"
  "nunca reescribe"
  "no abre nunca \`super\`"
  "en la tabla \`super\` existente"
  "escritas en la tabla \`super\` existente"
)

# Tracked documents. A copy without a .git directory (a tarball, an export) is
# scanned with find, so the control also runs on the tree it is given.
FILES=$(git ls-files '*.md' '*.txt' 2>/dev/null)
if [ -z "$FILES" ]; then
  FILES=$(find . -name .git -prune -o -type f \( -name '*.md' -o -name '*.txt' \) -print 2>/dev/null | sed 's|^\./||')
fi
# Other projects' documents, and machine reports, are out of this control: they
# describe the S20+ port and the runs of this repository, not the install guide.
SKIP='^(docs/REFERENCE-PORT-S20PLUS\.md|hw/ref/|reports/|docs/BRANCHES\.md)'

if [ "${1:-}" = "--list" ]; then
  printf '%s\n' "$FILES"
  exit 0
fi

echo
echo "2. No document claims the old route"
SCANNED=0
for f in $FILES; do
  printf '%s\n' "$f" | grep -Eq "$SKIP" && continue
  [ -f "$f" ] || continue
  SCANNED=$((SCANNED + 1))
  n=0
  for s in "${OLD[@]}"; do
    hit=$(grep -inF -- "$s" "$f" | head -3)
    if [ -n "$hit" ]; then
      bad "$f still claims the old route: \"$s\""
      printf '            %s\n' "$hit"
      n=$((n + 1))
    fi
  done
  [ "$n" = 0 ] || true
done
[ "$SCANNED" -gt 0 ] || bad "no document was scanned"
echo "  $SCANNED document(s) scanned"

# ------------------------------------------------ 3. the zip that ships now
# FLASH-INFO.txt is written by ci/build12.sh and travels in the zip. When the
# zip is on disk, read the text it really carries.
ZIP=out/OriginOS7-S20.zip
echo
echo "3. FLASH-INFO.txt in $ZIP"
if [ -f "$ZIP" ]; then
  T=$(unzip -p "$ZIP" FLASH-INFO.txt 2>/dev/null)
  if [ -z "$T" ]; then
    bad "FLASH-INFO.txt cannot be read from $ZIP"
  else
    n=0
    for s in "${OLD[@]}"; do
      if printf '%s\n' "$T" | grep -qiF -- "$s"; then
        bad "FLASH-INFO.txt in the zip claims the old route: \"$s\""
        n=$((n + 1))
      fi
    done
    if printf '%s\n' "$T" | grep -qEi 'in one (pass|file|write)|whole super partition in one'; then
      ok "FLASH-INFO.txt says super is written in one piece"
    else
      bad "FLASH-INFO.txt does not say super is written in one piece"
    fi
  fi
else
  echo "  no zip at $ZIP: nothing to read (this is not a failure)"
fi

echo
if [ "$FAIL" = 0 ]; then
  echo "ROUTE: OK - every document gives the order the installers take"
  exit 0
fi
echo "ROUTE: ECHEC - $FAIL problem(s). A document still describes another route."
exit 1
