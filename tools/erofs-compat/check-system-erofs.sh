#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# Fail the build when the /system image cannot be mounted by the kernel that
# ships in the boot image.
#
#   check-system-erofs.sh <system-image> [kernel-config-or-boot.img]
#
# Exit status:
#   0  the image format matches the kernel config
#   1  the image will not mount on this kernel (build must stop)
#   2  the check cannot run (no image, no config, unknown format)
#
# The kernel config is taken from, in this order:
#   $2, $KERNEL_CONFIG, $OUT/obj/KERNEL_OBJ/.config,
#   out/target/product/*/obj/KERNEL_OBJ/.config,
#   boot.img + tools/extract-ikconfig or scripts/extract-ikconfig,
#   .config
# When $2 is a boot.img and no extract-ikconfig script exists (the ROM build
# has no kernel tree), the embedded gzip config is read directly, between the
# IKCFG_ST and IKCFG_ED markers that CONFIG_IKCONFIG writes.
# A config found in arch/arm64/configs/ is a defconfig, not the real build
# config: it is accepted only with EROFS_CHECK_ALLOW_DEFCONFIG=1.

set -u

IMAGE=${1:-}
ARG2=${2:-}
PY=$(dirname "$0")/erofs_check_419.py

die() { echo "EROFS-GUARD: $*" >&2; exit 2; }
fail() { echo "EROFS-GUARD: FAIL: $*" >&2; exit 1; }

[ -n "$IMAGE" ] || die "usage: $0 <system-image> [config|boot.img]"
[ -f "$IMAGE" ] || die "no such image: $IMAGE"
command -v python3 >/dev/null 2>&1 || die "python3 is required"

# ---- what is this image? ----------------------------------------------------
# EROFS: magic 0xE0F5E1E2 at offset 1024. ext4: magic 0xEF53 at offset 1080.
MAGIC=$(od -An -tx1 -j1024 -N4 "$IMAGE" 2>/dev/null | tr -d ' \n')
EXT4=$(od -An -tx1 -j1080 -N2 "$IMAGE" 2>/dev/null | tr -d ' \n')

find_extract_ikconfig() {
    for e in "$(dirname "$0")/../../tools/extract-ikconfig" \
             "${KERNEL_DIR:-}/scripts/extract-ikconfig" \
             scripts/extract-ikconfig \
             "$(command -v extract-ikconfig 2>/dev/null)"; do
        [ -n "$e" ] && [ -f "$e" ] && { echo "$e"; return 0; }
    done
    return 1
}

# extract_config <boot.img|config> <out-file>
# Writes the kernel config to <out-file>. Exit 0 on success.
extract_config() {
    _img=$1; _out=$2
    if [ -n "${_img##*.img}" ] && [ -f "$_img" ]; then
        case "$_img" in
            *.gz) zcat "$_img" > "$_out" 2>/dev/null && return 0 ;;
            *)    cp "$_img" "$_out" 2>/dev/null && return 0 ;;
        esac
        return 1
    fi
    _e=$(find_extract_ikconfig) || _e=""
    if [ -n "$_e" ]; then
        sh "$_e" "$_img" > "$_out" 2>/dev/null && return 0
    fi
    # No kernel tree here: read the IKCONFIG block of the boot image directly.
    python3 - "$_img" > "$_out" 2>/dev/null <<'PY'
import sys, zlib
d = open(sys.argv[1], 'rb').read()
s = d.find(b'IKCFG_ST')
if s < 0:
    sys.exit(1)
o = zlib.decompressobj(31)
try:
    t = o.decompress(d[s + 8:])
except zlib.error:
    sys.exit(1)
if not t.strip():
    sys.exit(1)
sys.stdout.write(t.decode('utf-8', 'replace'))
PY
}

find_config() {
    if [ -n "${ARG2:-}" ]; then
        if [ -f "$ARG2" ]; then echo "$ARG2"; return 0; fi
    fi
    if [ -n "${ARG2:-}" ]; then
        case "$ARG2" in
            *.img)
                _t=$(mktemp) || die "mktemp failed"
                if extract_config "$ARG2" "$_t"; then rm -f "$_t"; echo "$ARG2"; return 0; fi
                rm -f "$_t" ;;
        esac
    fi
    if [ -n "${KERNEL_CONFIG:-}" ] && [ -f "$KERNEL_CONFIG" ]; then
        echo "$KERNEL_CONFIG"; return 0
    fi
    for c in "${OUT:-}/obj/KERNEL_OBJ/.config" \
             out/target/product/*/obj/KERNEL_OBJ/.config; do
        [ -f "$c" ] && { echo "$c"; return 0; }
    done
    for b in "${OUT:-}/boot.img" out/target/product/*/boot.img boot.img; do
        [ -f "$b" ] || continue
        _t=$(mktemp) || die "mktemp failed"
        if extract_config "$b" "$_t"; then rm -f "$_t"; echo "$b"; return 0; fi
        rm -f "$_t"
    done
    [ -f .config ] && { echo .config; return 0; }
    for d in arch/arm64/configs/*x1s*_defconfig arch/arm64/configs/*_defconfig; do
        [ -f "$d" ] || continue
        if [ "${EROFS_CHECK_ALLOW_DEFCONFIG:-0}" = "1" ]; then
            echo "WARN: using defconfig $d, not the real kernel config" >&2
            echo "$d"; return 0
        fi
        echo "WARN: found $d, but a defconfig is not the built kernel config;" \
             "set EROFS_CHECK_ALLOW_DEFCONFIG=1 to use it anyway" >&2
    done
    return 1
}

CFG=$(find_config) || die "cannot find the kernel config; pass it as the second argument or set KERNEL_CONFIG"

# Always dump the config to a temporary file: a boot.img has to be converted,
# and a real config file is copied as it is.
TMP=$(mktemp) || die "mktemp failed"
extract_config "$CFG" "$TMP" || die "cannot read the kernel config from $CFG"
CFG=$TMP

cfg_get() {
    if [ "${CFG##*.}" = "gz" ]; then
        zcat "$CFG" | grep -E "^CONFIG_$1=" | tail -1 | cut -d= -f2-
    else
        grep -E "^CONFIG_$1=" "$CFG" | tail -1 | cut -d= -f2-
    fi
}

echo "EROFS-GUARD: image=$IMAGE config=$CFG"

# ---- ext4 ------------------------------------------------------------------
if [ "$EXT4" = "53ef" ] || [ "$EXT4" = "ef53" ]; then
    if [ "$(cfg_get EXT4_FS)" = "y" ]; then
        echo "EROFS-GUARD: $IMAGE is ext4 and CONFIG_EXT4_FS=y"
        if command -v dumpe2fs >/dev/null 2>&1; then
            BS=$(dumpe2fs -h "$IMAGE" 2>/dev/null | awk -F: '/Block size/ {gsub(/ /,"",$2); print $2}')
            [ -n "${BS:-}" ] && echo "EROFS-GUARD: ext4 block size $BS" && \
                [ "$BS" = "4096" ] || fail "ext4 block size is not 4096"
        fi
        [ "$(cfg_get EXT4_FS_SECURITY)" = "y" ] || \
            echo "EROFS-GUARD: WARN: CONFIG_EXT4_FS_SECURITY is not y, SELinux labels will not be enforced" >&2
        exit 0
    fi
    fail "$IMAGE is ext4 but the kernel has CONFIG_EXT4_FS=$(cfg_get EXT4_FS)"
fi

# ---- EROFS -----------------------------------------------------------------
if [ "$MAGIC" = "e2e1f5e0" ]; then
    python3 "$PY" --image "$IMAGE" --config "$CFG"
    rc=$?
    case $rc in
        0) echo "EROFS-GUARD: OK"; exit 0 ;;
        1) exit 1 ;;
        *) die "the EROFS checker could not run (rc=$rc)" ;;
    esac
fi

die "$IMAGE is neither EROFS (magic $MAGIC) nor ext4 (magic $EXT4): unknown format"
