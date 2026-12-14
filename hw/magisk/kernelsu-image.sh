#!/usr/bin/env bash
# kernelsu-image.sh - check whether KernelSU can go on this boot image.
#
# KernelSU is not a ramdisk patch on a non-GKI kernel: the driver has to be
# built into the kernel, or loaded as an LKM on a GKI 5.10+ image. The S20 ROM
# runs a 4.19 non-GKI Samsung kernel, so this tool is a checker, not a patcher.
# It says why, with numbers from the image header, and it refuses to write.
#
# Usage:
#   bash hw/magisk/kernelsu-image.sh --check  --boot work/art/boot.img
#   bash hw/magisk/kernelsu-image.sh --apply  --boot work/art/boot.img
#   bash hw/magisk/kernelsu-image.sh --revert --image out/boot-magisk-v31.1.img
#
# --check   reads the header, prints the factors and a verdict. Exit 0 when the
#           image is a GKI 5.10+ layout, 5 when KernelSU cannot target it.
# --apply   always refuses on this ROM (exit 5). It names what would be needed.
# --revert  restores the stock boot image through the Magisk tool's manifest.
#
# Exit codes: 0 ok, 2 usage, 4 tool, 5 refused.
#
# Keep Magisk only. Two roots on one boot image fight over SELinux and modules,
# and the phone does not boot.

set -euo pipefail
export LC_ALL=C

HERE=$(cd "$(dirname "$0")" && pwd)
BOOTIMG="$HERE/bootimg.py"
MAGISK_TOOL="$HERE/magisk-image.sh"

MODE=""
BOOT=""
EXPECT_KERNEL="4.19"
EXTRA=()

die() { printf 'kernelsu-image: %s\n' "$1" >&2; exit "${2:-1}"; }
usage() { sed -n '2,30p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --check) MODE=check; shift ;;
        --apply) MODE=apply; shift ;;
        --revert) MODE=revert; shift ;;
        --boot) BOOT=${2:?}; shift 2 ;;
        --image) EXTRA+=(--image "${2:?}"); shift 2 ;;
        --out) EXTRA+=(--out "${2:?}"); shift 2 ;;
        --stock) EXTRA+=(--stock "${2:?}"); shift 2 ;;
        --expect-sha256) EXTRA+=(--expect-sha256 "${2:?}"); shift 2 ;;
        --force) EXTRA+=(--force); shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1" 2 ;;
    esac
done

[ -n "$MODE" ] || die "choose --check, --apply or --revert" 2
[ -f "$BOOTIMG" ] || die "bootimg.py is missing next to this script" 4

if [ "$MODE" = revert ]; then
    [ -f "$MAGISK_TOOL" ] || die "magisk-image.sh is missing" 4
    exec bash "$MAGISK_TOOL" --revert "${EXTRA[@]}"
fi

[ -n "$BOOT" ] || die "--$MODE needs --boot FILE" 2
[ -s "$BOOT" ] || die "no such file: $BOOT" 2

set +e
python3 "$BOOTIMG" ksu "$BOOT" > /tmp/ksu-verdict.$$
rc=$?
set -e
kv() { awk -v k="$1" 'index($0,k"=")==1 {sub(/^[^=]*=/,""); print; exit}' /tmp/ksu-verdict.$$; }

echo "KernelSU check"
echo "image     : $BOOT"
echo "sha256    : $(kv sha256)"
echo "size      : $(kv size) bytes"
echo "layout    : $(kv layout) v$(kv header_version), page $(kv page_size)"
echo "kernel    : $(kv kernel_version)"
echo "GKI       : $(kv gki)"
echo "verdict   : $([ "$rc" = 0 ] && echo POSSIBLE || echo NOT-POSSIBLE)"
if [ "$(kv can_patch)" = "yes" ]; then
    echo "next      : this is a GKI 5.10+ image. KernelSU LKM installs through the"
    echo "            official KernelSU manager and its kernelsu.zip, which adds"
    echo "            kernelsu.ko to the ramdisk. This tool does not patch GKI"
    echo "            images: there is no x1s image to test it on."
else
    echo "reason    : $(kv reasons)"
fi
rm -f /tmp/ksu-verdict.$$

if [ "$MODE" = apply ]; then
    if [ "$rc" = 0 ]; then
        die "KernelSU on a GKI image is installed by the official KernelSU manager (LKM), not by this tool. Nothing was written." 5
    fi
    cat >&2 <<'EOF'

KernelSU cannot go on this boot image, and no file was written.

Why, for this ROM:
  - the kernel is 4.19 and not GKI. KernelSU LKM needs GKI 5.10 or newer.
  - a non-GKI kernel needs the KernelSU driver compiled in, with the kernel
    source and the Samsung toolchain. Patching bytes in a finished boot image
    cannot add that driver.
  - Samsung Knox and RKP block loading an unsigned kernel module on this phone,
    which is what the LKM mode does.

What this means for the owner:
  - Magisk is the only root on OriginOS 7 for the S20.
  - KernelSU stays on the old system if it is needed. It does not move here.
  - Never flash both: two roots on one boot image do not boot.

The official APK is still useful: the KernelSU manager shows the kernel state
of the phone. It cannot grant root on this kernel.
EOF
    exit 5
fi

[ "$rc" = 0 ] && exit 0 || exit 5
