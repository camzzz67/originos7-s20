#!/usr/bin/env bash
# Build ArtisanKRNL for the Galaxy S20 (x1s) and repack boot.img.
#
# The steps below copy the ones in build.sh of the kernel tree, so the boot.img
# keeps the same header, the same ramdisk and the same DTB layout as the image
# the ROM already uses. Only the kernel binary and the base device tree change.
#
# Usage:
#   MODEL=x1s OC=3016 UV=2 bash kernel/build-kernel.sh
#
# Variables:
#   MODEL        x1s (SM-G980F, default) or x1slte (SM-G981B)
#   KERNEL_REPO  kernel source URL, default Android-Artisan/android_kernel_samsung_exynos990
#   KERNEL_REF   branch or tag, default bpf111
#   OC           none (default) | 2834 | 3016   big cluster cap in MHz
#   UV           0 (default) | 1 | 2 | 3        big cluster undervolt, percent
#   ROOT_DRIVER  none (default) | ksunext | resukisu
#                a root that lives in the kernel. none keeps the kernel as it
#                is: a boot image rooted later by hw/root/root-image.sh.
#   JOBS         parallel make jobs, default nproc
#   BOOT_MAX     size of the boot partition in bytes, default 61865984 (x1s,
#                59 MiB on the firmware of SW REV 23). The build stops when the
#                image is bigger: such an image is never written by dd.
#   SRC          kernel checkout, default <repo>/kernel/src
#   OUT          output directory, default <repo>/kernel/out
#
# Exit status is non-zero on any failed step. Nothing is flashed.

set -euo pipefail

MODEL="${MODEL:-x1s}"
KERNEL_REPO="${KERNEL_REPO:-https://github.com/Android-Artisan/android_kernel_samsung_exynos990}"
KERNEL_REF="${KERNEL_REF:-bpf111}"
OC="${OC:-none}"
UV="${UV:-0}"
JOBS="${JOBS:-$(nproc)}"
BOOT_MAX="${BOOT_MAX:-61865984}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="${SRC:-$HERE/src}"
OUT="${OUT:-$HERE/out}"
TOOLCHAIN="${TOOLCHAIN:-$HERE/.toolchain}"
CLANG_DIR="$TOOLCHAIN/clang-14"
STAMP="$(date +%Y%m%d-%H%M)"

case "$MODEL" in
x1s)    BOARD=SRPSI19A018KU ;;   # SM-G980F
x1slte) BOARD=SRPSJ28B018KU ;;   # SM-G981B
*) echo "error: MODEL must be x1s or x1slte, got '$MODEL'" >&2; exit 2 ;;
esac

case "$OC" in
none) OC_FREQ=2730000; OC_TAG="" ;;
2834) OC_FREQ=2834000; OC_TAG="-oc2834" ;;
3016) OC_FREQ=3016000; OC_TAG="-oc3016" ;;
*) echo "error: OC must be none, 2834 or 3016, got '$OC'" >&2; exit 2 ;;
esac

case "$UV" in
0|1|2|3) ;;
*) echo "error: UV must be 0, 1, 2 or 3 (percent), got '$UV'" >&2; exit 2 ;;
esac

UV_TAG=""
[ "$UV" != "0" ] && UV_TAG="-uv$UV"

ROOT_DRIVER="${ROOT_DRIVER:-none}"
case "$ROOT_DRIVER" in
none)     ROOT_TAG="" ;;
ksunext)  ROOT_TAG="-ksu" ;;
resukisu) ROOT_TAG="-rsu" ;;
*) echo "error: ROOT_DRIVER must be none, ksunext or resukisu, got '$ROOT_DRIVER'" >&2; exit 2 ;;
esac

TAG="stock${OC_TAG}${UV_TAG}${ROOT_TAG}"
LOCALVERSION="-ArtisanKRNL-v5.0.0-$TAG"

WORK="$OUT/$TAG"
mkdir -p "$OUT" "$TOOLCHAIN" "$WORK"

say() { printf '\n==> %s\n' "$*"; }

# Run a command in a directory, keep its full output in a log file, and print
# the last lines on failure. A bare pipe into tail hides the real error: it cut
# the kconfig message on the first CI run.
run_logged() {
    local log="$1" dir="$2"
    shift 2
    if ! ( cd "$dir" && "$@" ) > "$log" 2>&1; then
        echo "---- failed: $* ----"
        echo "---- last 80 lines of $log ----"
        tail -80 "$log"
        echo "---- end $log ----"
        return 1
    fi
    echo "    $(tail -1 "$log" 2>/dev/null)"
}

say "step 1/7  kernel source $KERNEL_REF"
# The tree needs its submodule: drivers/kernelsu is a symlink to
# KernelSU-Next/kernel and drivers/Kconfig sources it. Without the submodule
# the defconfig step stops with:
#   drivers/Kconfig:258: can't open file "drivers/kernelsu/Kconfig"
if [ ! -d "$SRC/.git" ]; then
    git clone --depth 1 --branch "$KERNEL_REF" --recurse-submodules \
        --shallow-submodules "$KERNEL_REPO" "$SRC"
else
    git -C "$SRC" fetch --depth 1 origin "$KERNEL_REF"
    git -C "$SRC" reset --hard FETCH_HEAD
    git -C "$SRC" submodule sync --recursive >/dev/null
    git -C "$SRC" submodule update --init --depth 1 --recursive
fi
KERNEL_SHA="$(git -C "$SRC" rev-parse HEAD)"
echo "    commit $KERNEL_SHA"

say "step 2/7  patches"
# Each patch is checked before it is applied, so a moved tree stops the build
# instead of shipping a kernel without the change.
apply_patch() {
    local p="$1"
    git -C "$SRC" apply --check "$p" || {
        echo "error: $p does not apply to $KERNEL_SHA" >&2
        exit 3
    }
    git -C "$SRC" apply "$p"
    echo "    applied $(basename "$p")"
}

if [ "$OC" = "2834" ]; then apply_patch "$HERE/patches/0001-oc-big-2834.patch"; fi
if [ "$OC" = "3016" ]; then apply_patch "$HERE/patches/0002-oc-big-3016.patch"; fi
if [ "$UV" != "0" ]; then apply_patch "$HERE/patches/0003-uv-big-margin.patch"; fi

say "step 2b/7  root driver: $ROOT_DRIVER"
ROOT_FRAG=""
case "$ROOT_DRIVER" in
none)
    echo "    no driver: the boot image can be rooted later (hw/root/root-image.sh)"
    ;;
ksunext)
    # The syscall-table hook mode needs no source edit: the driver writes
    # sys_call_table itself. The config fragment turns it on, and
    # hw/root/ksu-check.sh refuses a build that lost the line.
    ROOT_FRAG="$HERE/config/ksu.config"
    [ -f "$SRC/drivers/kernelsu/Kconfig" ] || {
        echo "error: $SRC/drivers/kernelsu/Kconfig is missing: the KernelSU-Next submodule was not fetched" >&2
        exit 6
    }
    ;;
resukisu)
    # The repository's submodule is KernelSU-Next. This root needs its own
    # driver tree, and it needs the five manual hook sites, which the driver's
    # Kbuild checks itself.
    ROOT_FRAG="$HERE/config/resukisu.config"
    if [ ! -d "$SRC/BakaSU/.git" ]; then
        git clone --depth 1 https://github.com/Baka-SU/BakaSU "$SRC/BakaSU" || {
            echo "error: cannot clone the ReSukiSU (BakaSU) driver tree" >&2
            exit 6
        }
    fi
    ln -sfn ../BakaSU/kernel "$SRC/drivers/kernelsu"
    grep -q 'drivers/kernelsu/Kconfig' "$SRC/drivers/Kconfig" || {
        echo "error: $SRC/drivers/Kconfig does not source drivers/kernelsu/Kconfig" >&2
        exit 6
    }
    ;;
esac

say "step 3/7  toolchain clang-r450784d"
# Same compiler as build.sh of the kernel tree: clang-r450784d with the LLVM
# binutils, no GCC in the toolchain (LLVM=1 LLVM_IAS=1).
if [ ! -x "$CLANG_DIR/bin/clang-14" ]; then
    rm -rf "$CLANG_DIR" && mkdir -p "$CLANG_DIR"
    curl -fsSL --retry 3 -o "$TOOLCHAIN/clang.tar.gz" \
        "https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/tags/android-13.0.0_r13/clang-r450784d.tar.gz"
    tar xf "$TOOLCHAIN/clang.tar.gz" -C "$CLANG_DIR"
    rm -f "$TOOLCHAIN/clang.tar.gz"
fi
export PATH="$CLANG_DIR/bin:$PATH"
export PLATFORM_VERSION=11 ANDROID_MAJOR_VERSION=r
echo "    $("$CLANG_DIR/bin/clang-14" --version | head -1)"

say "step 4/7  configure"
MAKE_ARGS=(O=out ARCH=arm64 LLVM=1 LLVM_IAS=1)
CFLAGS_EXTRA=""
if [ "$UV" != "0" ]; then
    # Patch 0003 reads EXYNOS_UV_BIG_PERCENT; its default is -2.
    CFLAGS_EXTRA="KCFLAGS=-DEXYNOS_UV_BIG_PERCENT=-$UV"
fi

rm -rf "$SRC/out"
echo "    source tree: $SRC"
echo "    defconfigs: $(ls "$SRC/arch/arm64/configs" | wc -l) files"
run_logged "$WORK/configure.log" "$SRC" make "${MAKE_ARGS[@]}" -j"$JOBS" \
      exynos9830_defconfig "$MODEL.config" || {
    echo "    out/: $(ls "$SRC/out" 2>/dev/null | tr '\n' ' ')"
    exit 4
}

# Add the options that the logging, the overclock path and EROFS need. Each
# fragment only turns on symbols the defconfig already knows, so nothing is
# rewritten: each line goes through scripts/config, then olddefconfig resolves
# it. config/erofs.config pins CONFIG_EROFS_FS=y and CONFIG_EROFS_FS_ZIP=y: an
# image of the system partition is EROFS, and a kernel without the driver
# mounts none of it.
for frag in "$HERE/config/oc.config" "$HERE/config/erofs.config" "$ROOT_FRAG"; do
    [ -f "$frag" ] || continue
    while IFS= read -r line; do
        case "$line" in
            CONFIG_*=y)
                sym="${line%%=*}"
                sym="${sym#CONFIG_}"
                ( cd "$SRC" && ./scripts/config --file out/.config --enable "$sym" )
                ;;
        esac
    done < "$frag"
done

( cd "$SRC" && ./scripts/config --file out/.config --set-str LOCALVERSION "$LOCALVERSION" )
run_logged "$WORK/olddefconfig.log" "$SRC" make "${MAKE_ARGS[@]}" olddefconfig
echo "    LOCALVERSION=$LOCALVERSION"
# A root that lives in the kernel is a fact of the resolved config, not of the
# fragment: olddefconfig drops a symbol the tree does not know. Read it here.
if [ "$ROOT_DRIVER" != "none" ]; then
    bash "$HERE/../hw/root/ksu-check.sh" --flavor "$ROOT_DRIVER" \
        --config "$SRC/out/.config" --src "$SRC" || exit 7
fi

say "step 5/7  build (Image, dtbs, modules)"
# shellcheck disable=SC2086
run_logged "$WORK/build.log" "$SRC" make "${MAKE_ARGS[@]}" $CFLAGS_EXTRA -j"$JOBS"

IMAGE="$SRC/out/arch/arm64/boot/Image"
DTB="$SRC/out/arch/arm64/boot/dts/exynos/exynos9830.dtb"
[ -s "$IMAGE" ] || { echo "error: no Image" >&2; exit 5; }
[ -s "$DTB" ]   || { echo "error: no exynos9830.dtb" >&2; exit 5; }

say "step 6/7  boot.img and dtbo.img"
cp "$IMAGE" "$WORK/Image"

# DTB container for boot.img, and the overlays of the dtbo partition. Both use
# the cfg files and the tool of the kernel tree.
"$SRC/toolchain/mkdtimg" cfg_create "$WORK/dtb.img" \
    "$SRC/build/dtconfigs/exynos9830.cfg" -d "$SRC/out/arch/arm64/boot/dts/exynos"
"$SRC/toolchain/mkdtimg" cfg_create "$WORK/dtbo.img" \
    "$SRC/build/dtconfigs/$MODEL.cfg" -d "$SRC/out/arch/arm64/boot/dts/samsung"

# Ramdisk: the one from the kernel tree, unchanged.
( cd "$SRC/build/ramdisk" && find . ! -name . | LC_ALL=C sort | \
  cpio -o -H newc -R root:root 2>/dev/null | gzip > "$WORK/ramdisk.cpio.gz" )

# Same parameters as build.sh. The S20 bootloader ignores the cmdline from the
# header; the real cmdline comes from the chosen node of the device tree.
"$SRC/toolchain/mkbootimg" \
    --base 0x10000000 --board "$BOARD" \
    --cmdline "androidboot.hardware=exynos990 loop.max_part=7" \
    --dtb "$WORK/dtb.img" --dtb_offset 0x00000000 \
    --hashtype sha1 --header_version 2 \
    --kernel "$WORK/Image" --kernel_offset 0x00008000 \
    --os_patch_level 2026-05 --os_version 16.0.0 \
    --pagesize 2048 \
    --ramdisk "$WORK/ramdisk.cpio.gz" --ramdisk_offset 0x01000000 \
    --second_offset 0xF0000000 --tags_offset 0x00000100 \
    -o "$WORK/boot.img"

say "step 6b/7  EROFS in the packed boot.img"
# The config of the file that ships, not the config of the tree: extract-ikconfig
# reads the gzip copy that IKCONFIG embeds in the kernel binary. A boot.img
# whose kernel has no EROFS mounts no system image, whatever out/.config says.
sh "$SRC/scripts/extract-ikconfig" "$WORK/boot.img" > "$WORK/ikconfig.txt" \
    || { echo "error: extract-ikconfig failed on $WORK/boot.img" >&2; exit 7; }
# XATTR and SECURITY carry the SELinux labels of the files. A kernel built
# without them mounts the image and ignores every security.selinux xattr, so a
# file that must be zygote_exec gets a generic label and init refuses it. That
# failure is silent at build time, which is why it is refused here.
for opt in EROFS_FS EROFS_FS_ZIP EROFS_FS_XATTR EROFS_FS_SECURITY; do
    grep -qx "CONFIG_$opt=y" "$WORK/ikconfig.txt" \
        || { echo "error: CONFIG_$opt is not y in boot.img" >&2; exit 7; }
done
# 4.19 has no LZMA for EROFS. A y here would mean a config from another tree.
if grep -qx "CONFIG_EROFS_FS_ZIP_LZMA=y" "$WORK/ikconfig.txt"; then
    echo "error: CONFIG_EROFS_FS_ZIP_LZMA=y in boot.img, but 4.19 has no such option" >&2
    exit 7
fi
grep -E '^CONFIG_EROFS' "$WORK/ikconfig.txt" | sed 's/^/    /'

say "step 7/7  verify and pack"
python3 "$HERE/verify-boot.py" --boot "$WORK/boot.img" --kernel "$WORK/Image" \
    --dtb-img "$WORK/dtb.img" --dtbo-img "$WORK/dtbo.img" \
    --dtc "$SRC/out/scripts/dtc/dtc" --source-dtb "$DTB" \
    --expect-freq "$OC_FREQ" --expect-uv "$UV" --kernel-sha "$KERNEL_SHA" \
    --max-boot-bytes "$BOOT_MAX" \
    | tee "$WORK/verify.txt"

# The zip below writes /dev/block/by-name/boot with one dd. Over the partition
# size, that dd writes nothing and the phone keeps its old kernel.
BOOT_SIZE=$(stat -c %s "$WORK/boot.img")
[ "$BOOT_SIZE" -le "$BOOT_MAX" ] || {
    echo "error: boot.img is $BOOT_SIZE bytes, the boot partition holds $BOOT_MAX" >&2
    exit 8
}

mkdir -p "$WORK/zip/files" "$WORK/zip/META-INF/com/google/android"
cp "$WORK/boot.img" "$WORK/zip/files/boot.img"
# updater-script: ours, not the one of the kernel tree. That one also writes
# files/dtbo.img to the dtbo partition, and this zip must write boot only.
cp "$SRC/build/update-binary" "$WORK/zip/META-INF/com/google/android/update-binary"
cp "$HERE/zip/updater-script" "$WORK/zip/META-INF/com/google/android/updater-script"
chmod 755 "$WORK/zip/META-INF/com/google/android/update-binary"

# Hard check on the rule for this zip: boot only.
if sed 's/#.*//' "$WORK/zip/META-INF/com/google/android/updater-script" | grep -vi "by-name/boot" | grep -qi "dtbo\|by-name/"; then
    echo "error: updater-script writes more than boot" >&2
    exit 6
fi
if [ "$(ls "$WORK/zip/files")" != "boot.img" ]; then
    echo "error: the zip holds more than boot.img: $(ls "$WORK/zip/files")" >&2
    exit 6
fi

ZIP="$OUT/ArtisanKRNL-$MODEL-$TAG-$STAMP.zip"
( cd "$WORK/zip" && zip -q -r9 -X "$ZIP" . )

cp "$WORK/dtbo.img" "$OUT/dtbo-$MODEL-$TAG-$STAMP.img"
( cd "$OUT" && sha256sum "$(basename "$ZIP")" > "$(basename "$ZIP").sha256" )

{
  echo "tag:        $TAG"
  echo "model:      $MODEL (board $BOARD)"
  echo "kernel:     $KERNEL_REPO $KERNEL_REF @ $KERNEL_SHA"
  echo "localver:   $LOCALVERSION"
  echo "oc cap:     $OC_FREQ kHz (cap in the base device tree)"
  echo "uv:         $UV percent (big cluster margin)"
  echo "erofs:      $(grep -E '^CONFIG_EROFS_FS(_ZIP)?=' "$WORK/ikconfig.txt" | tr '\n' ' ')"
  echo "Image:      $(stat -c %s "$WORK/Image") bytes"
  echo "boot.img:   $(stat -c %s "$WORK/boot.img") bytes"
  echo "boot limit: $BOOT_MAX bytes (partition boot, x1s)"
  echo "boot free:  $(( BOOT_MAX - BOOT_SIZE )) bytes"
  echo "dtb.img:    $(stat -c %s "$WORK/dtb.img") bytes"
  echo "dtbo.img:   $(stat -c %s "$WORK/dtbo.img") bytes"
  echo "zip:        $(basename "$ZIP") $(stat -c %s "$ZIP") bytes"
  echo "sha256:     $(cut -d' ' -f1 "$OUT/$(basename "$ZIP").sha256")"
} | tee "$WORK/report.txt"

say "done: $ZIP"
