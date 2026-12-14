#!/usr/bin/env bash
# Extract framework-res.apk and services.jar from a system image, without a phone.
#
# Input: a system image file. Accepted: raw ext4 or erofs image, a sparse image,
# or a zip that holds one of those (or holds framework-res.apk directly).
# Output: <out>/framework-res.apk, <out>/services.jar, <out>/extract.txt
#
# Usage: ./extract-framework-res.sh --input payload.bin.zip --out out/fp
#
# Needs: python3, unzip, and per format: debugfs (e2fsprogs) for ext4,
# fsck.erofs (erofs-utils) or mount for erofs, simg2img for sparse.
# A partition inside super.img is not handled on purpose: dump it first with
# payload-dumper-go or lpmake, then pass the system image.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
INPUT=""
OUT=""
WORK=""

usage() { sed -n '2,16p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --input) INPUT=$2; shift 2 ;;
        --out) OUT=$2; shift 2 ;;
        --work) WORK=$2; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

[ -n "$INPUT" ] || { echo "error: --input is required" >&2; exit 2; }
[ -f "$INPUT" ] || { echo "error: $INPUT not found" >&2; exit 2; }
[ -n "$OUT" ] || OUT="$HERE/out"
[ -n "$WORK" ] || WORK="$OUT/work"
mkdir -p "$OUT" "$WORK"

say() { printf '%s\n' "$*"; }
die() { printf 'EXTRACT FAIL: %s\n' "$*" >&2; exit 1; }

magic_at() {  # magic_at <file> <offset> -> hex u32, empty on error
    python3 - "$1" "$2" <<'PY'
import struct, sys
try:
    with open(sys.argv[1], "rb") as fh:
        fh.seek(int(sys.argv[2]))
        data = fh.read(4)
    print("%08x" % struct.unpack("<I", data)[0] if len(data) == 4 else "")
except OSError:
    print("")
PY
}

magic16_at() {  # magic16_at <file> <offset> -> hex u16, empty on error
    python3 - "$1" "$2" <<'PY'
import struct, sys
try:
    with open(sys.argv[1], "rb") as fh:
        fh.seek(int(sys.argv[2]))
        data = fh.read(2)
    print("%04x" % struct.unpack("<H", data)[0] if len(data) == 2 else "")
except OSError:
    print("")
PY
}

IMAGE="$INPUT"

# --------------------------------------------------------------- 0. a zip?
if [ "$(magic16_at "$INPUT" 0)" = "4b50" ]; then   # "PK"
    say "input: zip"
    rm -rf "$WORK/unzip"
    mkdir -p "$WORK/unzip"
    unzip -o -q "$INPUT" -d "$WORK/unzip" || die "unzip failed on $INPUT"

    direct=$(find "$WORK/unzip" -name 'framework-res.apk' -type f | head -1)
    if [ -n "$direct" ]; then
        say "framework-res.apk found in the zip, no image to read"
        cp -f "$direct" "$OUT/framework-res.apk"
        svc=$(find "$WORK/unzip" -name 'services.jar' -type f | head -1)
        if [ -n "$svc" ]; then cp -f "$svc" "$OUT/services.jar"; fi
        : > "$OUT/extract.txt"
        say "out: $OUT/framework-res.apk"
        exit 0
    fi

    IMAGE=$(find "$WORK/unzip" -type f \( -name 'system*.img' -o -name '*.img' \) | head -1)
    [ -n "$IMAGE" ] || die "the zip has no *.img and no framework-res.apk"
    say "image in zip: $IMAGE"
fi

# ------------------------------------------------------------ 1. sparse?
if [ "$(magic_at "$IMAGE" 0)" = "ed26ff3a" ]; then
    command -v simg2img >/dev/null 2>&1 \
        || die "sparse image and simg2img is missing. Install android-sdk-libsparse-utils, or run: simg2img $IMAGE raw.img"
    say "sparse image, converting"
    simg2img "$IMAGE" "$WORK/raw.img" || die "simg2img failed on $IMAGE"
    IMAGE="$WORK/raw.img"
fi

# --------------------------------------------------------------- 2. format
EXT_MAGIC=$(magic16_at "$IMAGE" 1080)  # 0x438, u16 0xEF53
EROFS_MAGIC=$(magic_at "$IMAGE" 1024)  # 0x400, u32 0xE0F5E1E2
F2FS_MAGIC=$(magic_at "$IMAGE" 1024)   # 0x400, u32 0xF2F52010

FSTYPE=""
case "$EXT_MAGIC" in ef53) FSTYPE=ext4 ;; esac
if [ -z "$FSTYPE" ] && [ "$EROFS_MAGIC" = "e0f5e1e2" ]; then FSTYPE=erofs; fi
if [ -z "$FSTYPE" ] && [ "$F2FS_MAGIC" = "f2f52010" ]; then FSTYPE=f2fs; fi
say "format: ${FSTYPE:-unknown} (ext4 magic $EXT_MAGIC, erofs magic $EROFS_MAGIC)"
if [ "$FSTYPE" = f2fs ]; then
    say "warning: f2fs is not read directly; mount it with sudo or convert it first"
fi

PATHS="/framework/framework-res.apk /system/framework/framework-res.apk"
SERVICE_PATHS="/framework/services.jar /system/framework/services.jar"

FOUND_FR=""
FOUND_SVC=""

try_debugfs() {  # try_debugfs <rel path> <dest>
    [ -n "$FSTYPE" ] && [ "$FSTYPE" = ext4 ] || return 1
    command -v debugfs >/dev/null 2>&1 || return 1
    rm -f "$2"
    debugfs -R "dump $1 $2" "$IMAGE" >/dev/null 2>&1 || true
    [ -s "$2" ]
}

try_mount() {
    command -v mount >/dev/null 2>&1 || return 1
    local mnt
    mnt="$WORK/mnt"
    mkdir -p "$mnt"
    if sudo -n true 2>/dev/null; then
        sudo mount -o loop,ro "$IMAGE" "$mnt" 2>/dev/null || return 1
    else
        return 1
    fi
    local rel dest
    for rel in $PATHS; do
        if [ -f "$mnt$rel" ]; then cp -f "$mnt$rel" "$OUT/framework-res.apk"; FOUND_FR=$rel; fi
    done
    for rel in $SERVICE_PATHS; do
        if [ -f "$mnt$rel" ]; then cp -f "$mnt$rel" "$OUT/services.jar"; FOUND_SVC=$rel; fi
    done
    sudo umount "$mnt" 2>/dev/null || true
    [ -n "$FOUND_FR" ]
}

try_erofs_extract() {
    [ "$FSTYPE" = erofs ] || return 1
    command -v fsck.erofs >/dev/null 2>&1 || return 1
    local dir="$WORK/erofs"
    rm -rf "$dir"; mkdir -p "$dir"
    fsck.erofs --extract="$dir" "$IMAGE" >/dev/null 2>&1 || return 1
    local rel
    for rel in $PATHS; do
        if [ -f "$dir$rel" ]; then cp -f "$dir$rel" "$OUT/framework-res.apk"; FOUND_FR=$rel; fi
    done
    for rel in $SERVICE_PATHS; do
        if [ -f "$dir$rel" ]; then cp -f "$dir$rel" "$OUT/services.jar"; FOUND_SVC=$rel; fi
    done
    [ -n "$FOUND_FR" ]
}

if try_mount; then
    say "read by mount"
else
    for rel in $PATHS; do
        if try_debugfs "$rel" "$OUT/framework-res.apk"; then FOUND_FR=$rel; break; fi
    done
    if [ -z "$FOUND_FR" ] && try_erofs_extract; then
        say "read by fsck.erofs"
    fi
    for rel in $SERVICE_PATHS; do
        if try_debugfs "$rel" "$OUT/services.jar"; then FOUND_SVC=$rel; break; fi
    done
fi

[ -n "$FOUND_FR" ] || die "framework-res.apk not found in $IMAGE.
Tried: $PATHS by mount, debugfs and fsck.erofs.
If this is a super.img, dump the system partition first:
  payload-dumper-go -p system -o out <payload.bin>
Then pass out/system.img here."
[ -n "$FOUND_SVC" ] || say "warning: services.jar not found; the HIDL contract check will be skipped"

{
    echo "input=$INPUT"
    echo "format=${FSTYPE:-unknown}"
    echo "framework_res=$FOUND_FR"
    echo "services=${FOUND_SVC:-none}"
} > "$OUT/extract.txt"

say "out: $OUT/framework-res.apk"
[ -n "$FOUND_SVC" ] && say "out: $OUT/services.jar"
