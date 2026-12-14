#!/usr/bin/env bash
# managers.sh - fetch the manager APK of each root and refuse anything but the
# pinned file.
#
# A rooted boot image is useless without its app: Magisk manages Magisk, the
# KernelSU and ReSukiSU apps manage their kernel driver, APatch manages APatch.
# This script puts the four APKs, verified, in one folder for the release.
#
# Usage:
#   bash hw/root/managers.sh --out out/root/managers --download
#   bash hw/root/managers.sh --out DIR --only ksunext
#
# Exit: 0 every requested APK is there and matches, 1 a check failed, 2 usage.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/root.conf"
APKCHECK=$(cd "$HERE/.." && pwd)/camera/opencamera/apkcheck.py

OUT=""
ONLY=""
DOWNLOAD=0
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT=${2:-}; shift 2 ;;
    --only) ONLY=${2:-}; shift 2 ;;
    --download) DOWNLOAD=1; shift ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "managers.sh: unknown option: $1" >&2; exit 2 ;;
  esac
done
[ -n "$OUT" ] || { echo "managers.sh: --out is required" >&2; exit 2; }
[ -f "$APKCHECK" ] || { echo "managers.sh: missing $APKCHECK" >&2; exit 1; }

sha256() { sha256sum "$1" | cut -d' ' -f1; }
say() { echo "managers.sh: $*"; }
CACHE="$HERE/cache"
mkdir -p "$OUT" "$CACHE" || { echo "managers.sh: cannot create $OUT" >&2; exit 1; }

one() { # name apk url size sha pkg signer
  local name=$1 apk=$2 url=$3 size=$4 sha=$5 pkg=$6 signer=$7
  local f="$CACHE/$apk"
  if [ ! -s "$f" ] || [ "$(sha256 "$f")" != "$sha" ]; then
    if [ "$DOWNLOAD" = 1 ]; then
      say "$name: download $url"
      curl -fL --retry 3 -o "$f.part" "$url" || { say "$name: download failed"; return 1; }
      mv "$f.part" "$f"
    fi
  fi
  [ -s "$f" ] || { say "$name: no file and no --download ($f)"; return 1; }
  [ "$(wc -c <"$f" | tr -d ' ')" = "$size" ] || { say "$name: size differs from the pin"; return 1; }
  [ "$(sha256 "$f")" = "$sha" ] || { say "$name: sha256 differs from the pin"; return 1; }
  python3 "$APKCHECK" --apk "$f" --expect "package=$pkg" --expect "signerSha256=$signer" \
    >/dev/null 2>&1 || { say "$name: package or signer differs from the pin"; return 1; }
  cp -f "$f" "$OUT/$apk" || { say "$name: cannot copy to $OUT"; return 1; }
  say "$name: $apk, $size bytes, sha256 ${sha:0:12}…, package $pkg"
  return 0
}

FAIL=0
TOTAL=0
do_one() { # name ...
  [ -n "$ONLY" ] && [ "$ONLY" != "$1" ] && return 0
  TOTAL=$((TOTAL + 1))
  one "$@" || FAIL=$((FAIL + 1))
}
do_one magisk "$MAGISK_APK" "$MAGISK_URL" "$MAGISK_SIZE" "$MAGISK_SHA" "$MAGISK_PKG" "$MAGISK_SIGNER"
do_one ksunext "$KSU_APK" "$KSU_URL" "$KSU_SIZE" "$KSU_SHA" "$KSU_PKG" "$KSU_SIGNER"
do_one resukisu "$RSU_APK" "$RSU_URL" "$RSU_SIZE" "$RSU_SHA" "$RSU_PKG" "$RSU_SIGNER"
do_one apatch "$AP_APK" "$AP_URL" "$AP_SIZE" "$AP_SHA" "$AP_PKG" "$AP_SIGNER"

[ "$TOTAL" -gt 0 ] || { echo "managers.sh: --only $ONLY names no root" >&2; exit 2; }
[ "$FAIL" = 0 ] || { echo "MANAGERS FAIL ($FAIL of $TOTAL)"; exit 1; }
echo "MANAGERS PASS ($TOTAL verified)"
