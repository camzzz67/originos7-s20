#!/usr/bin/env bash
# build-provider.sh - build the three 64-bit camera provider HIDL libraries.
#
# Why this script exists: the Samsung camera service is ELF64 and links
# android.hardware.camera.provider@2.4.so, @2.5.so and @2.6.so. No image we hold
# carries the 64-bit copies: the AOSP 11 GSI, the Pixel 5 factory system, the
# LineageOS 24 system and the vivo systems all ship only the 32-bit copies.
# AOSP builds the interface library for 32-bit by default; the three modules
# need `compile_multilib: "both"` to produce the 64-bit file.
#
# Usage:
#   bash hw/camera/prebuilt/build-provider.sh --aosp /path/to/aosp
#   bash hw/camera/prebuilt/build-provider.sh --aosp /path/to/aosp --out DIR
#
# Options:
#   --aosp DIR   an AOSP tree with build/envsetup.sh and
#                hardware/interfaces/camera/provider/2.4/Android.bp. Required.
#   --out DIR    where vendor/lib64/ is written. Default: this folder.
#   --tag TAG    the AOSP tag to report. Default: android-11.0.0_r1.
#   --commit SHA the hardware/interfaces commit to report.
#                Default: 2b81b64520696466acf1c2085172ed17c10c59f6.
#
# What it does:
#   1. checks the tree and the three Android.bp files;
#   2. adds `compile_multilib: "both",` to the three hidl_interface modules
#      when it is absent (a .orig copy is kept);
#   3. runs `m android.hardware.camera.provider@2.4 ...@2.5 ...@2.6`;
#   4. copies the three files from out/target/product/*/system/lib64/;
#   5. checks ELF64, AArch64, the SONAME and the ICameraProvider descriptor;
#   6. prints the three lines to add to SHA256SUMS.
#
# What it does not do: it does not download AOSP, it does not install the
# toolchain, and it does not touch the phone. A full AOSP 11 tree and its
# prebuilt toolchain are needed (`repo init -u ... -b android-11.0.0_r1`,
# `repo sync -c -j8`, `source build/envsetup.sh`, `lunch aosp_arm64-userdebug`).
#
# Licence: the three libraries are built from AOSP source, Apache-2.0.
#
# Exit codes: 0 built; 2 bad usage; 3 a tool is missing; 10 the AOSP tree is
#             incomplete; 11 the build failed; 12 an output file is not 64-bit
#             AArch64; 13 the output does not export its descriptor.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd) || exit 2
AOSP=""
OUT="$HERE"
TAG=android-11.0.0_r1
COMMIT=2b81b64520696466acf1c2085172ed17c10c59f6
MODULES="android.hardware.camera.provider@2.4 android.hardware.camera.provider@2.5 android.hardware.camera.provider@2.6"

say() { printf '%s\n' "$*"; }
ok()  { printf 'OK    %s\n' "$*"; }
die() { printf 'ERROR %s\n' "$1" >&2; exit "${2:-1}"; }

usage() { sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
  case "$1" in
    --aosp) AOSP=${2:-}; shift 2 ;;
    --out) OUT=${2:-}; shift 2 ;;
    --tag) TAG=${2:-}; shift 2 ;;
    --commit) COMMIT=${2:-}; shift 2 ;;
    -h|--help) usage ;;
    *) die "unknown option: $1 (try --help)" 2 ;;
  esac
done

[ -n "$AOSP" ] || die "--aosp is required (try --help)" 2
[ -d "$AOSP" ] || die "no AOSP tree at $AOSP" 10
[ -s "$AOSP/build/envsetup.sh" ] || die "$AOSP/build/envsetup.sh is missing" 10
for v in 2.4 2.5 2.6; do
  [ -s "$AOSP/hardware/interfaces/camera/provider/$v/Android.bp" ] \
    || die "$AOSP/hardware/interfaces/camera/provider/$v/Android.bp is missing" 10
done
for t in python3 readelf nm sha256sum stat; do
  command -v "$t" >/dev/null 2>&1 || die "$t is missing" 3
done

say "1. tree"
if git -C "$AOSP/hardware/interfaces" rev-parse --git-dir >/dev/null 2>&1; then
  GOT=$(git -C "$AOSP/hardware/interfaces" rev-parse HEAD 2>/dev/null || true)
  say "   hardware/interfaces HEAD $GOT"
  [ "$GOT" = "$COMMIT" ] || say "   WARN: expected $COMMIT ($TAG); the build uses the tree as it is"
else
  say "   WARN: $AOSP/hardware/interfaces is not a git checkout; cannot check the commit"
fi
ok "AOSP tree at $AOSP"

say
say "2. 64-bit interface libraries"
for v in 2.4 2.5 2.6; do
  BP="$AOSP/hardware/interfaces/camera/provider/$v/Android.bp"
  if grep -q 'compile_multilib: "both"' "$BP"; then
    ok "provider/$v already sets compile_multilib: \"both\""
    continue
  fi
  cp "$BP" "$BP.orig" || die "cannot save $BP.orig" 11
  python3 - "$BP" <<'PY' || die "cannot patch $BP" 11
import re, sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
if 'compile_multilib' in s:
    s = re.sub(r'compile_multilib:\s*"[^"]*"', 'compile_multilib: "both"', s, count=1)
else:
    s = s.replace('hidl_interface {\n', 'hidl_interface {\n    compile_multilib: "both",\n', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
  ok "provider/$v: compile_multilib: \"both\" set (backup .orig)"
done

say
say "3. build"
say "   lunch aosp_arm64-userdebug; m $MODULES"
( cd "$AOSP" && . build/envsetup.sh >/dev/null 2>&1 && lunch aosp_arm64-userdebug >/dev/null 2>&1 && m $MODULES ) \
  || die "the AOSP build failed (see the output above)" 11
ok "m returned 0"

say
say "4. output"
LIBDIR=$(ls -d "$AOSP"/out/target/product/*/system/lib64 2>/dev/null | head -1)
[ -n "$LIBDIR" ] || die "no out/target/product/*/system/lib64" 11
DEST="$OUT/vendor/lib64"
mkdir -p "$DEST" || die "cannot create $DEST" 11
for v in 2.4 2.5 2.6; do
  N="android.hardware.camera.provider@$v.so"
  [ -s "$LIBDIR/$N" ] || die "$LIBDIR/$N is missing: the build did not produce the 64-bit library" 11
  cp -f "$LIBDIR/$N" "$DEST/$N" || die "cannot copy $N" 11
  CLASS=$(readelf -h "$DEST/$N" | awk '/Class:/{print $2}')
  MACH=$(readelf -h "$DEST/$N" | awk '/Machine:/{print $2}')
  [ "$CLASS" = "ELF64" ] && [ "$MACH" = "AArch64" ] \
    || die "$N is $CLASS/$MACH, not ELF64/AArch64" 12
  SONAME=$(readelf -d "$DEST/$N" | awk -F'[][]' '/SONAME/{print $2}')
  [ "$SONAME" = "$N" ] || die "$N has SONAME ${SONAME:-none}" 12
  strings "$DEST/$N" | grep -q "android.hardware.camera.provider@$v::ICameraProvider" \
    || die "$N does not export android.hardware.camera.provider@$v::ICameraProvider" 13
  ok "$N  $(stat -c%s "$DEST/$N") bytes"
done

say
say "5. lines for SHA256SUMS"
for v in 2.4 2.5 2.6; do
  N="android.hardware.camera.provider@$v.so"
  printf '%s  %s  %s\n' "$(sha256sum "$DEST/$N" | cut -d' ' -f1)" "$(stat -c%s "$DEST/$N")" "$N"
done

say
say "DONE"
say "  files $DEST"
say "  next  add the three lines above to hw/camera/prebuilt/SHA256SUMS"
say "  then  bash hw/camera/install-vendor.sh"
exit 0
