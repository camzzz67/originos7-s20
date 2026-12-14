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
check_order TESTING.md         '`super`, then `boot`, then `dtbo`'
