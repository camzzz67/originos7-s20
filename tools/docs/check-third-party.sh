#!/usr/bin/env bash
# check-third-party.sh - the third-party inventory must match the files.
#
# Reads third_party/sources.tsv and checks, for every row with vendored=yes,
# that the file exists in third_party/ and that its size and SHA256 are the
# ones in the inventory. A row with sha256=unknown is a documented gap
# (THIRD-PARTY.md section 7), not a failure.
#
# Usage:
#   bash tools/docs/check-third-party.sh
#
# Exit 0 when every vendored file matches, 1 otherwise.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
cd "$ROOT" || exit 2

TSV=third_party/sources.tsv
[ -s "$TSV" ] || { echo "check-third-party: $TSV is missing"; exit 1; }

FAIL=0
bad() { FAIL=$((FAIL + 1)); printf '  [FAIL] %s\n' "$*"; }
ok()  { printf '  [ OK ] %s\n' "$*"; }

# Where a vendored component lives. One line per component; a vendored row
# without a path here is an error.
path_of() {
  case "$1" in
    sdat2img) echo "third_party/sdat2img/sdat2img.py" ;;
    fingerprint-2.1-hidl) echo "hw/fingerprint/prebuilt/system/lib64/android.hardware.biometrics.fingerprint@2.1.so" ;;
    *) echo "" ;;
  esac
}

echo
echo "1. Vendored files"
CHECKED=0
VENDORED=""
while IFS=$'\t' read -r id version license url sha size redist vendored used_by; do
  case "$id" in ''|'#'*) continue ;; esac
  [ "$vendored" = "yes" ] || continue
  VENDORED="$VENDORED $id"
  p=$(path_of "$id")
  if [ -z "$p" ]; then
    bad "$id is vendored but has no path in this script"
    continue
  fi
  if [ ! -f "$p" ]; then
    bad "$id: $p is missing"
    continue
  fi
  got_size=$(stat -c%s "$p")
  got_sha=$(sha256sum "$p" | cut -d' ' -f1)
  if [ "$got_size" != "$size" ]; then
    bad "$id: $p is $got_size bytes, the inventory says $size"
    continue
  fi
  if [ "$sha" = "unknown" ]; then
    bad "$id: vendored file with no hash in the inventory"
    continue
  fi
  if [ "$got_sha" != "$sha" ]; then
    bad "$id: $p has sha256 $got_sha, the inventory says $sha"
    continue
  fi
  ok "$id: $p, $got_size bytes, sha256 match"
  CHECKED=$((CHECKED + 1))
done < "$TSV"

echo
echo "2. No file in third_party/ is left out of the inventory"
for f in third_party/*/*; do
  [ -f "$f" ] || continue
  case "$f" in third_party/sources.tsv|third_party/README.md) continue ;; esac
  case "$f" in */LICENSE) continue ;; esac
  hit=0
  for id in $VENDORED; do
    [ "$(path_of "$id")" = "$f" ] && hit=1
  done
  if [ "$hit" = 0 ]; then
    bad "$f is in the repository but no inventory row names it"
  else
    ok "$f is in the inventory"
  fi
done

echo
echo "3. Rows with no licence upstream"
awk -F'\t' '!/^#/ && NF >= 3 && $3 == "none" { print "  [WARN] " $1 ": no licence upstream (" $4 ")" }' "$TSV"

echo
if [ "$FAIL" = 0 ]; then
  echo "THIRD-PARTY: OK - $CHECKED vendored file(s) match the inventory"
  exit 0
fi
echo "THIRD-PARTY: FAIL - $FAIL problem(s)"
exit 1
