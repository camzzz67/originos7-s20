#!/bin/sh
# fetch.sh - get android.hardware.biometrics.fingerprint@2.1.so (arm64-v8a).
#
# The factory vendor of x1s links its fingerprint service against this HIDL
# interface library:
#   /vendor/bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service
#   NEEDED android.hardware.biometrics.fingerprint@2.1.so
# The vivo system does not ship it (measured: /system/lib64 has no
# android.hardware.biometrics.fingerprint@*.so at all), so the service cannot
# link. This script fetches one copy and checks it.
#
# Source: the LineageOS 18.1 GSI (Android 11, arm64, A-only) built by AndyYan
# on 2024-01-21. It holds the library at
#   /system/lib64/android.hardware.biometrics.fingerprint@2.1.so
# A GSI is used because it is a public, downloadable, signed-off build of AOSP;
# the file is the AOSP interface library, not a vendor blob.
#
# Usage:
#   sh hw/fingerprint/fetch.sh out/              # fetch into out/, then check
#   sh hw/fingerprint/fetch.sh --out DIR         # where the .so is written
#   bash hw/fingerprint/fetch.sh --img PATH      # use a local img.xz, no download
#   bash hw/fingerprint/fetch.sh --keep-image    # keep the intermediate images
#
# Output: out/fp/lib64/android.hardware.biometrics.fingerprint@2.1.so
# Size and sha256 are in hw/fingerprint/lib64.sha256 and are checked here.
#
# Needs: curl, xz, debugfs (e2fsprogs), python3, sha256sum, stat.
# The .so is a binary: it is written under out/, which .gitignore drops. Never
# commit it.

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=${OUT:-$ROOT/out/fp/lib64}
WORK=${WORK:-$ROOT/work/fp-fetch}
IMG_XZ=""
KEEP=0

URL="https://sourceforge.net/projects/andyyan-gsi/files/lineage-18.x/lineage-18.1-20240121-UNOFFICIAL-arm64_bvS.img.xz/download"
XZ_NAME="lineage-18.1-20240121-UNOFFICIAL-arm64_bvS.img.xz"
XZ_SIZE=584139940
XZ_SHA="ee126763ee3a03518d829c9ae08204a535342c062936b3124bd0e93e623ff941"

LIB="android.hardware.biometrics.fingerprint@2.1.so"
LIB_IN_IMAGE="/system/lib64/$LIB"
LIB_SIZE=190984
LIB_SHA="f5be5187cf0bc821f2742cdde42d53975d2894f1c438c47745c85ba4ce3c4225"

while [ $# -gt 0 ]; do
    case "$1" in
        --out) OUT=${2:-}; shift 2 ;;
        --img) IMG_XZ=${2:-}; shift 2 ;;
        --keep-image) KEEP=1; shift ;;
        -h|--help) sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        -*) echo "unknown option: $1" >&2; exit 2 ;;
        # bare argument: the output directory, as in `sh fetch.sh out/`
        *) OUT=$1; shift ;;
    esac
done

die() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }

for t in curl xz debugfs python3 sha256sum; do
    command -v "$t" >/dev/null 2>&1 || die "$t is missing"
done

mkdir -p "$OUT" "$WORK" || die "cannot make $OUT or $WORK"

# ---------------------------------------------------------------- 1. download
if [ -n "$IMG_XZ" ]; then
    say "1. local image: $IMG_XZ"
    [ -f "$IMG_XZ" ] || die "no file at $IMG_XZ"
else
    IMG_XZ="$WORK/$XZ_NAME"
    say "1. source image"
    if [ -s "$IMG_XZ" ] && [ "$(stat -c%s "$IMG_XZ")" = "$XZ_SIZE" ] \
        && [ "$(sha256sum "$IMG_XZ" | cut -d' ' -f1)" = "$XZ_SHA" ]; then
        say "   already there, sha256 ok: $IMG_XZ"
    else
        say "   downloading $URL"
        curl -L --retry 3 -C - -o "$IMG_XZ" "$URL" || die "download failed"
    fi
fi

SZ=$(stat -c%s "$IMG_XZ")
SH=$(sha256sum "$IMG_XZ" | cut -d' ' -f1)
[ "$SZ" = "$XZ_SIZE" ] || die "$IMG_XZ is $SZ bytes, expected $XZ_SIZE"
[ "$SH" = "$XZ_SHA" ] || die "$IMG_XZ sha256 $SH, expected $XZ_SHA"
say "   ok $SZ bytes, sha256 $SH"

# --------------------------------------------------------- 2. sparse -> raw
SPARSE="$WORK/gsi.sparse"
RAW="$WORK/gsi.raw"
say "2. decompress and expand"
xz -d -c "$IMG_XZ" > "$SPARSE" || die "xz failed"
python3 - "$SPARSE" "$RAW" <<'PY' || die "sparse conversion failed"
import struct, sys

src = open(sys.argv[1], "rb")
dst = open(sys.argv[2], "wb")
magic, major, minor, fhs, chs, block, total_blocks, total_chunks, csum = \
    struct.unpack("<IHHHHIIII", src.read(28))
if magic != 0xED26FF3A:
    sys.exit("not an Android sparse image")

written = 0
for index in range(total_chunks):
    head = src.read(chs)
    if len(head) < 12:
        sys.exit("chunk %d is truncated" % index)
    ctype, _res, blocks, total = struct.unpack("<HHII", head[:12])
    if ctype == 0xCAC1:                      # raw: total counts the header
        length = total - chs
        if length != blocks * block:
            sys.exit("chunk %d: %d bytes for %d blocks" % (index, length, blocks))
        dst.write(src.read(length))
        written += length
    elif ctype == 0xCAC2:                    # fill: one 4-byte pattern
        pattern = src.read(4)
        data = pattern * (blocks * block // 4)
        dst.write(data)
        written += len(data)
    elif ctype == 0xCAC3:                    # don't care: zeros
        length = blocks * block
        dst.seek(length, 1)
        written += length
    elif ctype == 0xCAC4:                    # crc32, skip
        src.read(4)
    else:
        sys.exit("chunk %d: unknown type 0x%04x" % (index, ctype))
dst.truncate(written)
print("   raw image: %d bytes, %d blocks of %d" % (written, total_blocks, block))
PY

# --------------------------------------------------------------- 3. extract
say "3. extract $LIB_IN_IMAGE"
rm -f "$OUT/$LIB"
debugfs -R "dump $LIB_IN_IMAGE $OUT/$LIB" "$RAW" >/dev/null 2>&1 || true
[ -s "$OUT/$LIB" ] || die "debugfs could not write $OUT/$LIB"

# ------------------------------------------------------------------ 4. check
say "4. check"
SZ=$(stat -c%s "$OUT/$LIB")
SH=$(sha256sum "$OUT/$LIB" | cut -d' ' -f1)
[ "$SZ" = "$LIB_SIZE" ] || die "$LIB is $SZ bytes, expected $LIB_SIZE"
[ "$SH" = "$LIB_SHA" ] || die "$LIB sha256 $SH, expected $LIB_SHA"
say "   ok $LIB  $SZ bytes  sha256 $SH"

if command -v readelf >/dev/null 2>&1; then
    readelf -h "$OUT/$LIB" | grep -q 'AArch64' || die "not an AArch64 ELF"
    readelf -d "$OUT/$LIB" | grep -q "SONAME.*$LIB" || die "SONAME is not $LIB"
    readelf --dyn-syms -W "$OUT/$LIB" | grep -q 'IBiometricsFingerprint10getService' \
        || die "no IBiometricsFingerprint::getService symbol"
    say "   ok ELF64 AArch64, SONAME $LIB, getService present"
fi

[ "$KEEP" = "1" ] || { rm -f "$SPARSE" "$RAW"; }

say ""
say "LIB  $OUT/$LIB"
say "NEXT put it in the system image:"
say "  system/lib64/$LIB   0644 root:root   label system_file"
say "and check the service links on the phone:"
say "  adb logcat -b all | grep -iE 'fps_hal|fingerprint'"
