#!/usr/bin/env bash
# magisk-image.sh - turn a boot.img from the build into a Magisk-rooted boot image.
#
# It does exactly what the Magisk app does with "Install > Select and Patch a
# File": it takes boot_patch.sh, util_functions.sh and the binaries out of the
# official Magisk APK, patches the image, and checks the result. The output is a
# plain boot image, not a zip: TWRP flashes it with Install > Install Image >
# Boot.
#
# Usage:
#   bash hw/magisk/magisk-image.sh --check  --boot work/art/boot.img
#   bash hw/magisk/magisk-image.sh --apply  --boot work/art/boot.img --out out
#   bash hw/magisk/magisk-image.sh --check  --image out/boot-magisk-v31.1.img
#   bash hw/magisk/magisk-image.sh --revert --image out/boot-magisk-v31.1.img
#
# Options:
#   --boot FILE          input boot.img (the one the ROM zip writes)
#   --image FILE         a rooted image this tool made (for --check/--revert)
#   --out DIR            output directory (default: out)
#   --name NAME          output image name (default: boot-magisk-<magiskver>.img)
#   --stock NAME         stock copy name (default: boot-stock.img)
#   --expect-sha256 H    expected SHA256 of --boot (default: hw/magisk/boot.sha256)
#   --expect-kernel V    kernel major.minor the header must show (default: 4.19)
#   --allow-header LIST  allowed boot header versions (default: 0,1,2)
#   --magisk-apk FILE    Magisk APK (default: hw/magisk/cache/Magisk-v31.1.apk)
#   --no-download        never use the network
#   --no-save-stock      do not copy the input image next to the output
#   --force              overwrite an existing output
#   --report FILE        write the log to FILE
#
# Files written by --apply, all in --out:
#   boot-magisk-v31.1.img            the rooted image to flash on Boot
#   boot-magisk-v31.1.img.sha256     its SHA256, TWRP format
#   boot-magisk-v31.1.img.manifest   input hash, output hash, header facts
#   boot-stock.img                   byte copy of the input (unless --no-save-stock)
#   boot-stock.img.sha256            its SHA256
#
# Exit codes: 0 ok, 2 usage, 3 input hash, 4 tool or download, 5 header refused,
# 6 output check, 7 revert refused.
#
# Nothing here proves the phone boots. The patch runs on a build host; a real
# boot has to be tested on the device.

set -euo pipefail
export LC_ALL=C

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
BOOTIMG="$HERE/bootimg.py"

# x1s boot partition size: the stock boot.img fills it exactly (64 MiB, see
# docs/BASE.md). A larger image cannot be written by TWRP.
BOOT_PARTITION_BYTES=67108864

MAGISK_VERSION="v31.1"
MAGISK_APK_URL="https://github.com/topjohnwu/Magisk/releases/download/${MAGISK_VERSION}/Magisk-${MAGISK_VERSION}.apk"
MAGISK_APK_SHA="89cefac0a318afa39fb3880c45c87b036c05bc1ebf02a7a715b7f8d7c26ac6e7"

MODE=""
BOOT=""
IMAGE=""
OUT="$ROOT/out"
NAME=""
STOCK_NAME="boot-stock.img"
EXPECT=""
EXPECT_KERNEL="4.19"
ALLOW_HEADER="0,1,2"
APK="$HERE/cache/Magisk-${MAGISK_VERSION}.apk"
NO_DOWNLOAD=0
SAVE_STOCK=1
FORCE=0
REPORT=""

LOG=$(mktemp)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP" "$LOG"' EXIT

say()  { printf '%s\n' "$*" | tee -a "$LOG"; }
warn() { printf 'WARN: %s\n' "$*" | tee -a "$LOG" >&2; }
die()  {
    local code=${2:-1}
    printf 'magisk-image: %s\n' "$1" | tee -a "$LOG" >&2
    [ -n "$REPORT" ] && cp "$LOG" "$REPORT" 2>/dev/null || true
    exit "$code"
}

usage() { sed -n '2,45p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --check) MODE=check; shift ;;
        --apply) MODE=apply; shift ;;
        --revert) MODE=revert; shift ;;
        --boot) BOOT=${2:?}; shift 2 ;;
        --image) IMAGE=${2:?}; shift 2 ;;
        --out) OUT=${2:?}; shift 2 ;;
        --name) NAME=${2:?}; shift 2 ;;
        --stock) STOCK_NAME=${2:?}; shift 2 ;;
        --expect-sha256) EXPECT=${2:?}; shift 2 ;;
        --expect-kernel) EXPECT_KERNEL=${2:?}; shift 2 ;;
        --allow-header) ALLOW_HEADER=${2:?}; shift 2 ;;
        --magisk-apk) APK=${2:?}; shift 2 ;;
        --no-download) NO_DOWNLOAD=1; shift ;;
        --no-save-stock) SAVE_STOCK=0; shift ;;
        --force) FORCE=1; shift ;;
        --report) REPORT=${2:?}; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1" 2 ;;
    esac
done

[ -n "$MODE" ] || die "choose --check, --apply or --revert" 2
NAME=${NAME:-boot-magisk-${MAGISK_VERSION}.img}

# Every path becomes absolute here, before any cd. The patch runs in a scratch
# directory and magiskboot takes paths as they are given: a relative --boot or
# --image path would point inside the scratch directory and the patch would
# fail on an image that exists. The Magisk app has the same rule: it patches a
# copy at an absolute path.
abs_path() {  # $1 path
    case "$1" in
        /*) printf '%s' "$1" ;;
        *)  printf '%s/%s' "$PWD" "$1" ;;
    esac
}
[ -n "$BOOT" ] && BOOT=$(abs_path "$BOOT")
[ -n "$IMAGE" ] && IMAGE=$(abs_path "$IMAGE")
APK=$(abs_path "$APK")
OUT=$(abs_path "$OUT")
[ -n "$REPORT" ] && REPORT=$(abs_path "$REPORT")

for t in python3 unzip zip sha256sum curl awk stat cmp; do
    command -v "$t" >/dev/null || die "missing tool: $t" 4
done
[ -f "$BOOTIMG" ] || die "bootimg.py is missing next to this script" 4

kv_get() { awk -v k="$2" 'index($0,k"=")==1 {sub(/^[^=]*=/,""); print; exit}' "$1"; }

# --------------------------------------------------------------- 1. the image

verify_image() {  # $1 image, $2 output kv file
    set +e
    python3 "$BOOTIMG" verify "$1" --expect-kernel "$EXPECT_KERNEL" \
        --allow-header "$ALLOW_HEADER" > "$2" 2>>"$LOG"
    local rc=$?
    set -e
    return "$rc"
}

show_image() {  # $1 kv file
    say "image     : $(kv_get "$1" path)"
    say "size      : $(kv_get "$1" size) bytes"
    say "sha256    : $(kv_get "$1" sha256)"
    say "header    : boot v$(kv_get "$1" header_version), page $(kv_get "$1" page_size)"
    say "kernel    : $(kv_get "$1" kernel_version) ($(kv_get "$1" kernel_version_source))"
    say "kernel sz : $(kv_get "$1" kernel_size) bytes"
    say "ramdisk   : $(kv_get "$1" ramdisk_size) bytes"
    local want
    want=$(kv_get "$1" warnings)
    if [ -n "$want" ]; then say "warning   : $want"; fi
    return 0
}

refuse_header() {  # $1 kv file, $2 input hash
    local err
    err=$(kv_get "$1" errors)
    say "header    : REFUSED"
    say "reason    : $err"
    say ""
    say "This image is not the x1s boot image this tool expects. Nothing was written."
    say "A patch on the wrong header gives a phone that does not boot."
    die "header refused (exit 5): $err" 5
}

check_input_hash() {  # $1 image, $2 kv file
    local got want
    got=$(kv_get "$2" sha256)
    want=${EXPECT:-}
    if [ -z "$want" ] && [ -s "$HERE/boot.sha256" ]; then
        want=$(awk '!/^[[:space:]]*#/ && NF {print $1; exit}' "$HERE/boot.sha256")
    fi
    [ -n "$want" ] || die "no expected SHA256. Pass --expect-sha256, or write the hash of the boot.img in hw/magisk/boot.sha256." 3
    want=$(printf '%s' "$want" | tr 'A-F' 'a-f')
    case "$want" in *[!0-9a-f]*|'') die "bad SHA256: $want" 3 ;; esac
    say "expected  : $want"
    if [ "$got" != "$want" ]; then
        die "input SHA256 mismatch: got $got. This is not the boot.img of this ROM build. Nothing was written." 3
    fi
    say "expected  : match"
}

# --------------------------------------------------------------- 2. Magisk APK

prepare_apk() {
    if [ ! -s "$APK" ]; then
        [ "$NO_DOWNLOAD" = 1 ] && die "Magisk APK missing and --no-download is set: $APK" 4
        say "download  : $MAGISK_APK_URL"
        mkdir -p "$(dirname "$APK")"
        curl -fL --retry 3 -o "$APK.part" "$MAGISK_APK_URL" || die "Magisk APK download failed" 4
        mv "$APK.part" "$APK"
    fi
    local got
    got=$(sha256sum "$APK" | awk '{print $1}')
    [ "$got" = "$MAGISK_APK_SHA" ] || die "Magisk APK SHA256 mismatch: expected $MAGISK_APK_SHA, got $got. Refusing a different APK." 4
    local listing
    listing=$(unzip -l "$APK" 2>/dev/null || true)
    case "$listing" in
        *assets/boot_patch.sh*) ;;
        *) die "the APK has no assets/boot_patch.sh: not a Magisk APK" 4 ;;
    esac
    say "Magisk    : $MAGISK_VERSION (APK SHA256 match)"
}

extract_tools() {  # $1 workdir
    local w=$1
    mkdir -p "$w"
    unzip -p "$APK" assets/boot_patch.sh > "$w/boot_patch.sh" || die "cannot read assets/boot_patch.sh" 4
    unzip -p "$APK" assets/util_functions.sh > "$w/util_functions.sh" || die "cannot read assets/util_functions.sh" 4
    case "$(uname -m)" in
        x86_64|amd64) HOST_LIB="lib/x86_64" ;;
        aarch64|arm64) HOST_LIB="lib/arm64-v8a" ;;
        *) die "unsupported build host: $(uname -m)" 4 ;;
    esac
    unzip -p "$APK" "$HOST_LIB/libmagiskboot.so" > "$w/magiskboot" || die "cannot read host magiskboot" 4
    unzip -p "$APK" lib/arm64-v8a/libmagisk.so > "$w/magisk" || die "cannot read libmagisk.so" 4
    unzip -p "$APK" lib/arm64-v8a/libmagiskinit.so > "$w/magiskinit" || die "cannot read libmagiskinit.so" 4
    unzip -p "$APK" lib/arm64-v8a/libinit-ld.so > "$w/init-ld" || die "cannot read libinit-ld.so" 4
    chmod 0755 "$w/magiskboot" "$w/magisk" "$w/magiskinit" "$w/init-ld"
    local help
    help=$("$w/magiskboot" 2>&1 || true)
    case "$help" in
        *"MagiskBoot - Boot Image Modification Tool"*) ;;
        *) die "magiskboot from the APK does not run on this host" 4 ;;
    esac
    [ -s "$w/boot_patch.sh" ] || die "boot_patch.sh is empty" 4
}

# ------------------------------------------------------- 3. checks on the result

magisk_markers() {  # $1 image, $2 tools dir, $3 scratch dir
    local img=$1 w=$2 t=$3
    rm -rf "$t"; mkdir -p "$t"
    ( cd "$t" && "$w/magiskboot" unpack "$img" >/dev/null 2>&1 ) \
        || die "cannot unpack the patched image" 6
    [ -f "$t/ramdisk.cpio" ] || die "patched image has no ramdisk" 6
    local c="$t/ramdisk.cpio"
    set +e
    "$w/magiskboot" cpio "$c" test >/dev/null 2>&1
    local status=$?
    set -e
    [ "$status" = 1 ] || die "ramdisk status is $status, expected 1 (Magisk patched)" 6
    "$w/magiskboot" cpio "$c" "exists overlay.d/sbin/magisk.xz" >/dev/null 2>&1 \
        || die "overlay.d/sbin/magisk.xz is missing from the ramdisk" 6
    "$w/magiskboot" cpio "$c" "exists overlay.d/sbin/init-ld.xz" >/dev/null 2>&1 \
        || die "overlay.d/sbin/init-ld.xz is missing from the ramdisk" 6
    "$w/magiskboot" cpio "$c" "exists .backup/.magisk" >/dev/null 2>&1 \
        || die ".backup/.magisk is missing: the image could not be restored" 6
    "$w/magiskboot" cpio "$c" "extract init $t/init" >/dev/null 2>&1 \
        || die "cannot extract init from the patched ramdisk" 6
    [ "$(sha256sum "$t/init" | awk '{print $1}')" = "$(sha256sum "$w/magiskinit" | awk '{print $1}')" ] \
        || die "init in the ramdisk is not magiskinit" 6
    say "  ramdisk : init is magiskinit, overlay.d and .backup present"
}

check_output() {  # $1 output image, $2 input kv, $3 output kv, $4 tools dir
    local out=$1 inkv=$2 outkv=$3 w=$4
    show_image "$outkv"
    if [ "$(kv_get "$inkv" header_version)" != "$(kv_get "$outkv" header_version)" ]; then
        die "output header version changed" 6
    fi
    if [ "$(kv_get "$inkv" page_size)" != "$(kv_get "$outkv" page_size)" ]; then
        die "output page size changed" 6
    fi
    if [ "$(kv_get "$inkv" kernel_size)" != "$(kv_get "$outkv" kernel_size)" ]; then
        die "kernel size changed: repack went wrong" 6
    fi
    local grew=$(( $(kv_get "$outkv" size) - $(kv_get "$inkv" size) ))
    if [ "$grew" -gt 16777216 ]; then
        die "output grew by $grew bytes (limit 16 MiB): wrong input or broken repack" 6
    fi
    if [ "$(kv_get "$outkv" size)" -gt "$BOOT_PARTITION_BYTES" ]; then
        die "output is $(kv_get "$outkv" size) bytes, larger than the $BOOT_PARTITION_BYTES-byte boot partition: TWRP cannot write it" 6
    fi
    say "  growth  : $grew bytes"
    magisk_markers "$out" "$w" "$TMP/verify-out" | tee -a "$LOG"
    if [ -f "$TMP/verify-in/kernel" ] && [ -f "$TMP/verify-out/kernel" ]; then
        if cmp -s "$TMP/verify-in/kernel" "$TMP/verify-out/kernel"; then
            say "  kernel  : unchanged"
        else
            say "  kernel  : patched in place by Magisk (Samsung RKP/defex), size unchanged"
        fi
    fi
}

make_manifest() {  # $1 file, $2 out kv, $3 in kv, $4 stock path
    {
        printf 'tool=magisk-image.sh\n'
        printf 'magisk=%s\n' "$MAGISK_VERSION"
        printf 'apk_sha256=%s\n' "$MAGISK_APK_SHA"
        printf 'created=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        printf 'input_path=%s\n' "$(kv_get "$3" path)"
        printf 'input_sha256=%s\n' "$(kv_get "$3" sha256)"
        printf 'input_size=%s\n' "$(kv_get "$3" size)"
        printf 'output_sha256=%s\n' "$(kv_get "$2" sha256)"
        printf 'output_size=%s\n' "$(kv_get "$2" size)"
        printf 'header_version=%s\n' "$(kv_get "$2" header_version)"
        printf 'page_size=%s\n' "$(kv_get "$2" page_size)"
        printf 'kernel_version=%s\n' "$(kv_get "$2" kernel_version)"
        printf 'kernel_size=%s\n' "$(kv_get "$2" kernel_size)"
        printf 'ramdisk_size=%s\n' "$(kv_get "$2" ramdisk_size)"
        printf 'stock_file=%s\n' "$4"
        printf 'flash=boot\n'
        printf 'note=flash this image on Boot in TWRP; keep the stock image on the phone for a bootloop\n'
    } > "$1"
}

# --------------------------------------------------------------- modes

do_check_input() {
    [ -n "$BOOT" ] || die "--check needs --boot FILE" 2
    [ -s "$BOOT" ] || die "no such file: $BOOT" 2
    say "check     : input boot image"
    verify_image "$BOOT" "$TMP/in.kv" || refuse_header "$TMP/in.kv" "$BOOT"
    show_image "$TMP/in.kv"
    check_input_hash "$BOOT" "$TMP/in.kv"
    prepare_apk
    extract_tools "$TMP/tools" || exit $?
    say "tools     : boot_patch.sh, magiskboot, magiskinit, magisk, init-ld"
    say ""
    say "OK: this image can be patched. Nothing was written."
    say "Next: bash hw/magisk/magisk-image.sh --apply --boot $BOOT --out $OUT"
}

do_check_output() {
    [ -n "$IMAGE" ] || die "--check needs --boot or --image" 2
    [ -s "$IMAGE" ] || die "no such file: $IMAGE" 2
    local man="$IMAGE.manifest"
    [ -s "$man" ] || die "no manifest next to the image: $man. Was this image made by this tool?" 7
    say "check     : rooted image"
    say "manifest  : $man"
    local want
    want=$(kv_get "$man" output_sha256)
    [ -n "$want" ] || die "manifest has no output_sha256" 7
    local got
    got=$(sha256sum "$IMAGE" | awk '{print $1}')
    say "sha256    : $got"
    [ "$got" = "$want" ] || die "image SHA256 does not match its manifest. Refusing: this is not the image the manifest describes." 7
    say "manifest  : match"
    verify_image "$IMAGE" "$TMP/out.kv" || refuse_header "$TMP/out.kv" "$IMAGE"
    show_image "$TMP/out.kv"
    if [ -s "$APK" ] && [ "$(sha256sum "$APK" | awk '{print $1}')" = "$MAGISK_APK_SHA" ]; then
        extract_tools "$TMP/tools"
        magisk_markers "$IMAGE" "$TMP/tools" "$TMP/verify-out" | tee -a "$LOG"
    else
        warn "Magisk APK absent or different: the ramdisk markers were not checked"
    fi
    say ""
    say "OK: rooted image and manifest agree."
}

do_apply() {
    [ -n "$BOOT" ] || die "--apply needs --boot FILE" 2
    [ -s "$BOOT" ] || die "no such file: $BOOT" 2
    local out="$OUT/$NAME"
    if [ -e "$out" ] && [ "$FORCE" = 0 ]; then
        die "$out exists. Use --force to overwrite it." 6
    fi
    say "apply     : patch $BOOT"
    verify_image "$BOOT" "$TMP/in.kv" || refuse_header "$TMP/in.kv" "$BOOT"
    show_image "$TMP/in.kv"
    check_input_hash "$BOOT" "$TMP/in.kv"
    prepare_apk
    extract_tools "$TMP/tools"

    say ""
    say "patching  : this takes a few seconds"
    (
        cd "$TMP/tools"
        BOOTMODE=false KEEPVERITY=false KEEPFORCEENCRYPT=false \
        PATCHVBMETAFLAG=false RECOVERYMODE=false LEGACYSAR=false \
        OUTFD=1 bash ./boot_patch.sh "$BOOT"
    ) 2>&1 | tee -a "$LOG" || die "Magisk patch failed (see the log). The input image was not changed." 6

    local new="$TMP/tools/new-boot.img"
    [ -s "$new" ] || die "boot_patch.sh produced no new-boot.img" 6
    verify_image "$new" "$TMP/out.kv" || refuse_header "$TMP/out.kv" "$new"

    # unpack both, so the kernel comparison in check_output has data
    mkdir -p "$TMP/verify-in" "$TMP/verify-out"
    ( cd "$TMP/verify-in" && "$TMP/tools/magiskboot" unpack "$BOOT" >/dev/null 2>&1 ) \
        || warn "cannot unpack the input image for comparison"
    check_output "$new" "$TMP/in.kv" "$TMP/out.kv" "$TMP/tools"

    mkdir -p "$OUT"
    say ""
    say "write     : $out"
    cp -f "$new" "$out"
    local got
    got=$(sha256sum "$out" | awk '{print $1}')
    [ "$got" = "$(kv_get "$TMP/out.kv" sha256)" ] \
        || die "the image on disk does not have the hash of the patched image" 6
    printf '%s  %s\n' "$got" "$NAME" > "$out.sha256"
    say "sha256    : $got (match)"
    say "hash file : $out.sha256"

    local stock=""
    if [ "$SAVE_STOCK" = 1 ]; then
        stock="$OUT/$STOCK_NAME"
        cp -f "$BOOT" "$stock"
        local sh
        sh=$(sha256sum "$stock" | awk '{print $1}')
        [ "$sh" = "$(kv_get "$TMP/in.kv" sha256)" ] || die "the stock copy does not match the input image" 6
        printf '%s  %s\n' "$sh" "$STOCK_NAME" > "$stock.sha256"
        say "stock     : $stock (unchanged copy, for a rollback without a PC)"
        say "stock hash: $sh"
    else
        warn "no stock copy written: you will not be able to undo the root on the phone"
    fi

    make_manifest "$out.manifest" "$TMP/out.kv" "$TMP/in.kv" "$STOCK_NAME"
    say "manifest  : $out.manifest"
    say ""
    say "Done. Flash $NAME on the Boot partition in TWRP, after the ROM has"
    say "booted once. To go back, flash $STOCK_NAME on Boot."
    if [ -n "$REPORT" ]; then cp "$LOG" "$REPORT"; fi
    return 0
}

do_revert() {
    [ -n "$IMAGE" ] || die "--revert needs --image FILE" 2
    [ -s "$IMAGE" ] || die "no such file: $IMAGE" 2
    local man="$IMAGE.manifest"
    local dir
    dir=$(cd "$(dirname "$IMAGE")" && pwd)
    local stock="$dir/$STOCK_NAME"
    local want_in="" want_out=""
    if [ -s "$man" ]; then
        want_out=$(kv_get "$man" output_sha256)
        want_in=$(kv_get "$man" input_sha256)
        say "manifest  : $man"
    else
        warn "no manifest next to $IMAGE: checking the pair by hashes only"
        [ -n "${EXPECT:-}" ] || die "no manifest and no --expect-sha256: cannot prove which stock image belongs here" 7
        want_in=$(printf '%s' "$EXPECT" | tr 'A-F' 'a-f')
    fi
    [ -n "$want_out" ] && {
        local got
        got=$(sha256sum "$IMAGE" | awk '{print $1}')
        [ "$got" = "$want_out" ] || die "the rooted image does not match the manifest output hash. Refusing." 7
        say "rooted    : hash matches the manifest"
    }
    [ -s "$stock" ] || die "no stock image found at $stock. Keep boot-stock.img next to the rooted image, or take boot.img from the ROM zip. Nothing was written." 7
    [ -n "$want_in" ] || die "no expected hash for the stock image" 7
    local got_in
    got_in=$(sha256sum "$stock" | awk '{print $1}')
    [ "$got_in" = "$want_in" ] || die "the stock image is not the one this root was made from (got $got_in). Refusing to write it." 7
    mkdir -p "$OUT"
    local dest="$OUT/$STOCK_NAME"
    if [ -e "$dest" ] && [ "$FORCE" = 0 ]; then
        die "$dest exists. Use --force to overwrite it." 7
    fi
    cp -f "$stock" "$dest"
    [ "$(sha256sum "$dest" | awk '{print $1}')" = "$want_in" ] || die "copy failed its hash check" 7
    printf '%s  %s\n' "$want_in" "$STOCK_NAME" > "$dest.sha256"
    say "revert    : $dest"
    say "sha256    : $want_in (match)"
    say ""
    say "Flash $STOCK_NAME on Boot in TWRP, then Reboot > System."
    say "This removes Magisk. Nothing else on the phone changes."
    if [ -n "$REPORT" ]; then cp "$LOG" "$REPORT"; fi
    return 0
}

case "$MODE" in
    check)
        if [ -n "$IMAGE" ] && [ -z "$BOOT" ]; then do_check_output
        elif [ -n "$BOOT" ]; then do_check_input
        else die "--check needs --boot or --image" 2
        fi
        ;;
    apply) do_apply ;;
    revert) do_revert ;;
esac
