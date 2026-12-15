#!/usr/bin/env bash
# root-image.sh - produce a rooted boot image with the project's own tool.
#
# Two roots work on the boot image and need no kernel change:
#   magisk  hw/magisk/magisk-image.sh: Magisk's boot_patch.sh, pinned APK.
#   apatch  kptools from KernelPatch, pinned: unpack, patch the kernel, repack.
#
# KernelSU-Next and ReSukiSU live inside the kernel: their boot image IS the
# kernel built by kernel/build-kernel.sh with their driver. This script refuses
# them and names that path, so a root can never be shipped by the wrong method.
#
# Usage:
#   bash hw/root/root-image.sh --root magisk --boot work/art/boot.img --out out/root
#   APATCH_SUPERKEY=MyKey123 bash hw/root/root-image.sh --root apatch --boot FILE --out DIR
#   bash hw/root/root-image.sh --check          (the pins only, nothing written)
#
# Exit: 0 image written and checked, 1 a check failed, 2 usage, 3 refused.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/root.conf"
ROOTKIT=$(cd "$HERE/.." && pwd)
APKCHECK="$ROOTKIT/camera/opencamera/apkcheck.py"

MODE=""
BOOT=""
OUT=""
DOWNLOAD=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) MODE=${2:-}; shift 2 ;;
    --boot) BOOT=${2:-}; shift 2 ;;
    --out) OUT=${2:-}; shift 2 ;;
    --download) DOWNLOAD=1; shift ;;
    --check) MODE=check; shift ;;
    -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
    *) echo "root-image.sh: unknown option: $1" >&2; exit 2 ;;
  esac
done

fail() { echo "root-image.sh: FAIL: $*" >&2; exit 1; }
say() { echo "root-image.sh: $*"; }
sha256() { sha256sum "$1" | cut -d' ' -f1; }

fetch() { # url sha out
  local url=$1 want=$2 out=$3
  [ -s "$out" ] && [ "$(sha256 "$out")" = "$want" ] && return 0
  mkdir -p "$(dirname "$out")"
  curl -fL --retry 3 -o "$out.part" "$url" || return 1
  mv "$out.part" "$out"
  [ "$(sha256 "$out")" = "$want" ] || { rm -f "$out"; return 1; }
}

check_pins() {
  command -v python3 >/dev/null 2>&1 || fail "python3 not found"
  [ -f "$APKCHECK" ] || fail "missing $APKCHECK"
  for pair in "magisk:$MAGISK_APK:$MAGISK_SHA:$MAGISK_SIZE:$MAGISK_PKG:$MAGISK_SIGNER"; do
    IFS=: read -r name apk sha size pkg signer <<<"$pair"
    say "$name: APK ${apk}, ${size} bytes, sha256 ${sha:0:12}…, package $pkg"
  done
  [ -n "${KPTOOLS_SHA:-}" ] && say "apatch: $KPTOOLS sha256 ${KPTOOLS_SHA:0:12}…, $KPIMG sha256 ${KPIMG_SHA:0:12}…"
  say "kernelsu, resukisu: kernel-side roots, no boot image to patch"
}

[ "$MODE" = check ] && { check_pins; exit 0; }

case "$MODE" in
  magisk)
    [ -n "$BOOT" ] && [ -s "$BOOT" ] || fail "--boot is required and must exist"
    [ -n "$OUT" ] || fail "--out is required"
    [ -f "$ROOTKIT/magisk/magisk-image.sh" ] || fail "missing hw/magisk/magisk-image.sh"
    mkdir -p "$OUT" || fail "cannot create $OUT"
    # The ROM packs our own kernel boot after the ramdisk edit; its bytes are
    # pinned in kernel/boot-pinned.txt. That pin is the expected hash here.
    # hw/magisk/boot.sha256 (the ArtisanROM stock boot) is the fallback when no
    # repository pin is there.
    XPIN=()
    BPIN="$(cd "$ROOTKIT/.." && pwd)/kernel/boot-pinned.txt"
    if [ -s "$BPIN" ]; then
      PSHA=$(awk '!/^[[:space:]]*#/ && NF >= 2 { print $2; exit }' "$BPIN")
      [ -n "$PSHA" ] && XPIN=(--expect-sha256 "$PSHA") && say "boot pin: $BPIN (sha256 ${PSHA:0:12}…)"
    fi
    bash "$ROOTKIT/magisk/magisk-image.sh" --apply --boot "$BOOT" --out "$OUT" \
      "${XPIN[@]}" || fail "magisk-image.sh refused $BOOT"
    IMG=$(ls -1t "$OUT"/boot-magisk-*.img 2>/dev/null | head -1)
    [ -s "${IMG:-}" ] || fail "magisk-image.sh wrote no image"
    say "image: $IMG ($(stat -c%s "$IMG") bytes, sha256 $(sha256 "$IMG"))"
    ;;
  apatch)
    [ -n "$BOOT" ] && [ -s "$BOOT" ] || fail "--boot is required and must exist"
    [ -n "$OUT" ] || fail "--out is required"
    KEY=${APATCH_SUPERKEY:-}
    [ ${#KEY} -ge 8 ] || fail "APATCH_SUPERKEY must be 8 to 63 letters and digits (got ${#KEY})"
    case "$KEY" in *[!A-Za-z0-9]*) fail "APATCH_SUPERKEY takes letters and digits only" ;; esac
    C="$HERE/cache"
    if [ ! -x "$C/$KPTOOLS" ] || [ "$(sha256 "$C/$KPTOOLS")" != "$KPTOOLS_SHA" ]; then
      [ "$DOWNLOAD" = 1 ] || [ -s "$C/$KPTOOLS" ] || fail "no $KPTOOLS in $C (use --download)"
      [ "$DOWNLOAD" = 1 ] && { fetch "$KPTOOLS_URL" "$KPTOOLS_SHA" "$C/$KPTOOLS" || fail "download $KPTOOLS"; }
      chmod +x "$C/$KPTOOLS" 2>/dev/null || true
    fi
    [ "$(sha256 "$C/$KPTOOLS")" = "$KPTOOLS_SHA" ] || fail "$KPTOOLS sha256 differs from the pin"
    [ -s "$C/$KPIMG" ] || [ "$DOWNLOAD" = 1 ] || fail "no $KPIMG in $C (use --download)"
    [ -s "$C/$KPIMG" ] || fetch "$KPIMG_URL" "$KPIMG_SHA" "$C/$KPIMG" || fail "download $KPIMG"
    [ "$(sha256 "$C/$KPIMG")" = "$KPIMG_SHA" ] || fail "$KPIMG sha256 differs from the pin"

    W=$(mktemp -d) || fail "mktemp failed"
    trap 'rm -rf "$W"' EXIT
    cp "$BOOT" "$W/boot.img" || fail "cannot copy $BOOT"
    ( cd "$W" && "$C/$KPTOOLS" unpack boot.img >/dev/null 2>&1 ) || fail "$KPTOOLS cannot unpack $BOOT"
    [ -s "$W/kernel" ] || fail "no kernel after unpack: $BOOT is not a boot image kptools reads"
    mv "$W/kernel" "$W/kernel-stock"
    ( cd "$W" && "$C/$KPTOOLS" -p --image kernel-stock --skey "$KEY" \
        --kpimg "$C/$KPIMG" --out kernel >/dev/null 2>&1 ) \
      || fail "KernelPatch refused this kernel (the tool prints the magic it wanted)"
    [ -s "$W/kernel" ] || fail "no patched kernel written"
    ( cd "$W" && "$C/$KPTOOLS" repack boot.img >/dev/null 2>&1 ) || fail "repack failed"
    [ -s "$W/new-boot.img" ] || fail "no new-boot.img"
    [ "$(head -c8 "$W/new-boot.img")" = "ANDROID!" ] || fail "the output lost the Android boot magic"
    SZ=$(stat -c%s "$W/new-boot.img")
    [ "$SZ" -le $((61865984)) ] || fail "the output is $SZ bytes, the boot partition is 61 865 984 (59 MiB)"
    [ "$(sha256 "$W/kernel")" != "$(sha256 "$W/kernel-stock")" ] || fail "the kernel did not change"
    mkdir -p "$OUT" || fail "cannot create $OUT"
    cp "$W/new-boot.img" "$OUT/boot-apatch.img" || fail "cannot write $OUT/boot-apatch.img"
    sha256 "$OUT/boot-apatch.img" > "$OUT/boot-apatch.img.sha256"
    {
      echo "root: apatch, KernelPatch 0.14.0 ($KPTOOLS_SHA)"
      echo "input:  $(sha256 "$BOOT") $(stat -c%s "$BOOT") bytes"
      echo "output: $(sha256 "$OUT/boot-apatch.img") $SZ bytes"
      echo "magic: ANDROID!"
      echo "superkey: set at build time from APATCH_SUPERKEY, never written here"
    } > "$OUT/boot-apatch.img.manifest"
    say "image: $OUT/boot-apatch.img ($SZ bytes, sha256 $(sha256 "$OUT/boot-apatch.img"))"
    ;;
  kernelsu|resukisu|ksunext)
    cat >&2 <<TXT
root-image.sh: REFUS: $MODE is a kernel-side root, so there is no boot image to
patch. Its boot image is the kernel that kernel/build-kernel.sh builds with the
driver inside:

  ROOT_DRIVER=ksunext  bash kernel/build-kernel.sh
  ROOT_DRIVER=resukisu bash kernel/build-kernel.sh

hw/root/ksu-check.sh then reads the built .config and refuses a kernel without
CONFIG_KSU, and for resukisu a kernel without the five manual hook sites.
Nothing was written.
TXT
    exit 3
    ;;
  *) fail "unknown root: ${MODE:-none} (magisk, apatch, kernelsu, resukisu)" ;;
esac
