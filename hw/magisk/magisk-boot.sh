#!/usr/bin/env bash
# magisk-boot.sh - patch an input boot.img with Magisk on the build machine and
# package the result as a zip that writes only the boot partition.
#
# The patch runs Magisk's own boot_patch.sh, taken from the Magisk APK, with the
# host magiskboot and the device arm64 binaries. It is the same patch the Magisk
# app does on the phone ("Select and Patch a File").
#
# Usage:
#   bash hw/magisk/magisk-boot.sh --boot work/art/boot.img --out out
#
# Options:
#   --boot FILE          input boot.img (default: work/art/boot.img, then
#                        work/dl/artisan/boot.img)
#   --expect-sha256 H    expected SHA256 of the input (default: first hash in
#                        hw/magisk/boot.sha256). Required: a wrong boot.img
#                        means a kernel that does not match the ROM.
#   --out DIR            output directory (default: out)
#   --zip-name NAME      output zip name (default: magisk-boot-v31.1.zip)
#   --magisk-apk FILE    use this Magisk APK (default: hw/magisk/cache/Magisk-v31.1.apk,
#                        downloaded when missing)
#   --keep-verity        keep dm-verity (default: false, the port has it off)
#   --keep-force-encrypt keep forceencrypt (default: false)
#   --no-download        never use the network
#   --force              overwrite an existing zip
#   --dry-run            check the input and the hash, write nothing
#
# The zip contains boot.img and META-INF only. It never writes dtbo, vbmeta,
# system or any dynamic partition. Flash it in TWRP, after the first successful
# boot, and only when the ROM is already working.
#
# Exit codes: 0 ok, 2 usage, 3 boot hash, 4 tool or download, 6 validation.

set -euo pipefail
export LC_ALL=C

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)

MAGISK_VERSION="v31.1"
MAGISK_APK_URL="https://github.com/topjohnwu/Magisk/releases/download/${MAGISK_VERSION}/Magisk-${MAGISK_VERSION}.apk"
MAGISK_APK_SHA="89cefac0a318afa39fb3880c45c87b036c05bc1ebf02a7a715b7f8d7c26ac6e7"

BOOT=""
EXPECT=""
OUT="$ROOT/out"
ZIP_NAME=""
APK="$HERE/cache/Magisk-${MAGISK_VERSION}.apk"
NO_DOWNLOAD=0
FORCE=0
KEEPVERITY=false
KEEPFORCEENCRYPT=false
DRY=0

LOG=$(mktemp)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP" "$LOG"' EXIT

say()  { printf '%s\n' "$*" | tee -a "$LOG"; }
warn() { printf 'WARN: %s\n' "$*" | tee -a "$LOG" >&2; }
die()  { local code=${2:-1}; printf 'magisk-boot: %s\n' "$1" | tee -a "$LOG" >&2; exit "$code"; }

usage() { sed -n '2,40p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --boot) BOOT=${2:?}; shift 2 ;;
        --expect-sha256) EXPECT=${2:?}; shift 2 ;;
        --out) OUT=${2:?}; shift 2 ;;
        --zip-name) ZIP_NAME=${2:?}; shift 2 ;;
        --magisk-apk) APK=${2:?}; shift 2 ;;
        --keep-verity) KEEPVERITY=true; shift ;;
        --keep-force-encrypt) KEEPFORCEENCRYPT=true; shift ;;
        --no-download) NO_DOWNLOAD=1; shift ;;
        --force) FORCE=1; shift ;;
        --dry-run) DRY=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1" 2 ;;
    esac
done

for t in unzip zip sha256sum curl awk stat; do
    command -v "$t" >/dev/null || die "missing tool: $t" 4
done

# ------------------------------------------------------------ 1. input boot

if [ -z "$BOOT" ]; then
    for f in "$ROOT/work/art/boot.img" "$ROOT/work/dl/artisan/boot.img" "$ROOT/out/boot.img"; do
        [ -s "$f" ] && BOOT="$f" && break
    done
fi
[ -n "$BOOT" ] || die "no boot.img: pass --boot FILE" 2
[ -s "$BOOT" ] || die "no such boot.img: $BOOT" 2
case "$(basename "$BOOT")" in
    *.img) ;;
    *) warn "$BOOT does not end in .img; continuing" ;;
esac

if [ -z "$EXPECT" ] && [ -s "$HERE/boot.sha256" ]; then
    EXPECT=$(awk '!/^[[:space:]]*#/ && NF {print $1; exit}' "$HERE/boot.sha256")
fi
[ -n "$EXPECT" ] || die "no expected SHA256. Pass --expect-sha256, or write the hash of the boot.img in hw/magisk/boot.sha256." 3
EXPECT=$(printf '%s' "$EXPECT" | tr 'A-F' 'a-f')
case "$EXPECT" in *[!0-9a-f]*|'') die "bad SHA256: $EXPECT" 3 ;; esac

BOOT_SHA=$(sha256sum "$BOOT" | awk '{print $1}')
BOOT_SIZE=$(stat -c%s "$BOOT")
say "boot      : $BOOT"
say "size      : $BOOT_SIZE bytes"
say "sha256    : $BOOT_SHA"
if [ "$BOOT_SHA" != "$EXPECT" ]; then
    say "expected  : $EXPECT"
    die "the input boot.img is not the one this package was made for. Wrong kernel = no boot. Nothing was written." 3
fi
say "expected  : match"

if [ "$DRY" = 1 ]; then
    say ""
    say "dry run: input checked, nothing written."
    say "would extract Magisk ${MAGISK_VERSION}, patch, and write $OUT/${ZIP_NAME:-magisk-boot-${MAGISK_VERSION}.zip}"
    [ -n "${REPORT:-}" ] && cp "$LOG" "$REPORT"
    exit 0
fi

# --------------------------------------------------------------- 2. Magisk APK

if [ ! -s "$APK" ]; then
    if [ "$NO_DOWNLOAD" = 1 ]; then
        die "Magisk APK missing and --no-download is set: $APK" 4
    fi
    say ""
    say "download  : $MAGISK_APK_URL"
    mkdir -p "$(dirname "$APK")"
    curl -fL --retry 3 -o "$APK.part" "$MAGISK_APK_URL" || die "Magisk download failed" 4
    mv "$APK.part" "$APK"
fi
APK_SHA=$(sha256sum "$APK" | awk '{print $1}')
[ "$APK_SHA" = "$MAGISK_APK_SHA" ] || die "Magisk APK SHA256 mismatch. expected $MAGISK_APK_SHA, got $APK_SHA" 4
say "Magisk    : $MAGISK_VERSION (APK sha256 ok)"

# ------------------------------------------------------- 3. build the workdir

W="$TMP/magisk"
mkdir -p "$W"
unzip -p "$APK" assets/boot_patch.sh > "$W/boot_patch.sh"
unzip -p "$APK" assets/util_functions.sh > "$W/util_functions.sh"
[ -s "$W/boot_patch.sh" ] || die "assets/boot_patch.sh missing from the APK" 6

case "$(uname -m)" in
    x86_64|amd64) HOST_LIB="lib/x86_64" ;;
    aarch64|arm64) HOST_LIB="lib/arm64-v8a" ;;
    *) die "unsupported build host: $(uname -m)" 4 ;;
esac

# magiskboot runs on the build host; the other three are the device binaries
# copied into the ramdisk of the arm64 boot image.
unzip -p "$APK" "$HOST_LIB/libmagiskboot.so" > "$W/magiskboot"
unzip -p "$APK" "lib/arm64-v8a/libmagisk.so" > "$W/magisk"
unzip -p "$APK" "lib/arm64-v8a/libmagiskinit.so" > "$W/magiskinit"
unzip -p "$APK" "lib/arm64-v8a/libinit-ld.so" > "$W/init-ld"
chmod 0755 "$W/magiskboot" "$W/magisk" "$W/magiskinit" "$W/init-ld"
MAGISKBOOT_HELP=$("$W/magiskboot" --help 2>&1 || true)
printf '%s' "$MAGISKBOOT_HELP" | grep -q 'MagiskBoot - Boot Image Modification Tool' || die "magiskboot does not run on this host" 4

# ------------------------------------------------------------ 4. run the patch

say ""
say "patching  : $BOOT"
(
    cd "$W"
    BOOTMODE=false \
    KEEPVERITY="$KEEPVERITY" \
    KEEPFORCEENCRYPT="$KEEPFORCEENCRYPT" \
    PATCHVBMETAFLAG=false \
    RECOVERYMODE=false \
    LEGACYSAR=false \
    OUTFD=1 bash ./boot_patch.sh "$BOOT"
) 2>&1 | tee -a "$LOG" || die "Magisk patch failed (see the log above). The input boot.img was not changed." 6

NEW="$W/new-boot.img"
[ -s "$NEW" ] || die "boot_patch.sh did not produce new-boot.img (see the log above)" 6

# ------------------------------------------------------------- 5. verification

head -c 8 "$NEW" | grep -q 'ANDROID!' || die "patched image has no ANDROID! header" 6
NEW_SIZE=$(stat -c%s "$NEW")
[ "$NEW_SIZE" -gt 4096 ] || die "patched image is too small: $NEW_SIZE bytes" 6

say ""
say "verify    :"
mkdir -p "$TMP/in" "$TMP/out"
( cd "$TMP/in" && "$W/magiskboot" unpack "$BOOT" >/dev/null 2>&1 ) || die "cannot unpack the input image" 6
( cd "$TMP/out" && "$W/magiskboot" unpack "$NEW" >/dev/null 2>&1 ) || die "cannot unpack the patched image" 6

[ -f "$TMP/out/ramdisk.cpio" ] || die "patched image has no ramdisk" 6
CPIO="$TMP/out/ramdisk.cpio"
"$W/magiskboot" cpio "$CPIO" "exists overlay.d/sbin/magisk.xz" >/dev/null 2>&1 || die "magisk.xz missing from the ramdisk" 6
"$W/magiskboot" cpio "$CPIO" "exists overlay.d/sbin/init-ld.xz" >/dev/null 2>&1 || die "init-ld.xz missing from the ramdisk" 6
"$W/magiskboot" cpio "$CPIO" "exists .backup/.magisk" >/dev/null 2>&1 || die ".backup/.magisk missing: the image cannot be restored" 6
"$W/magiskboot" cpio "$CPIO" "extract init $TMP/init" >/dev/null 2>&1 || die "cannot read init from the patched ramdisk" 6
[ "$(sha256sum "$TMP/init" | awk '{print $1}')" = "$(sha256sum "$W/magiskinit" | awk '{print $1}')" ] \
    || die "init in the ramdisk is not magiskinit" 6
say "  ramdisk : init is magiskinit, overlay.d and .backup present"

if [ -f "$TMP/in/kernel" ] && [ -f "$TMP/out/kernel" ]; then
    KS_IN=$(stat -c%s "$TMP/in/kernel")
    KS_OUT=$(stat -c%s "$TMP/out/kernel")
    [ "$KS_IN" = "$KS_OUT" ] || die "kernel size changed ($KS_IN -> $KS_OUT): repack went wrong" 6
    if sha256sum "$TMP/in/kernel" "$TMP/out/kernel" | awk '{print $1}' | uniq | wc -l | grep -q '^1$'; then
        say "  kernel  : unchanged"
    else
        say "  kernel  : patched in place (Samsung RKP/defex), size unchanged"
    fi
fi
say "  size    : $BOOT_SIZE -> $NEW_SIZE bytes"
if [ "$NEW_SIZE" -gt $(( BOOT_SIZE + 16777216 )) ]; then
    die "patched image grew by more than 16 MiB: wrong input or broken repack" 6
fi

# ------------------------------------------------------------------ 6. the zip

ZIP_NAME=${ZIP_NAME:-magisk-boot-${MAGISK_VERSION}.zip}
ZIP="$OUT/$ZIP_NAME"
mkdir -p "$OUT"
if [ -e "$ZIP" ] && [ "$FORCE" = 0 ]; then
    die "$ZIP exists. Use --force to overwrite it." 6
fi

STAGE="$TMP/pkg"
mkdir -p "$STAGE/META-INF/com/google/android"
cp -f "$NEW" "$STAGE/boot.img"
cp -f "$HERE/zip/update-binary" "$STAGE/META-INF/com/google/android/update-binary"
cp -f "$HERE/zip/updater-script" "$STAGE/META-INF/com/google/android/updater-script"
chmod 0755 "$STAGE/META-INF/com/google/android/update-binary"
printf '%s  boot.img\n' "$(sha256sum "$NEW" | awk '{print $1}')" > "$STAGE/boot.sha256"

rm -f "$ZIP"
( cd "$STAGE" && zip -r9 -q "$ZIP" . )

# The zip must hold boot and META-INF only: no dtbo, no vbmeta, no system.
unzip -Z1 "$ZIP" | grep -v '/$' | sort > "$TMP/members.got"
cat > "$TMP/members.want" <<'EOF'
META-INF/com/google/android/update-binary
META-INF/com/google/android/updater-script
boot.img
boot.sha256
EOF
sort -o "$TMP/members.want" "$TMP/members.want"
if ! diff -u "$TMP/members.want" "$TMP/members.got" > "$TMP/members.diff"; then
    cat "$TMP/members.diff" >&2 || true
    die "the zip contains files it must not contain" 6
fi
say ""
say "zip       : $ZIP"
say "zip sha256: $(sha256sum "$ZIP" | awk '{print $1}')"
say "contents  : boot.img, boot.sha256, META-INF (nothing else)"
sha256sum "$ZIP" | awk '{print $1"  '"$ZIP_NAME"'"}' > "$ZIP.sha256"
say "hash file : $ZIP.sha256"

say ""
say "flash it AFTER the first successful boot: TWRP > Install > $ZIP_NAME."
say "The zip backs up the current boot to /sdcard/OriginOS7-backup/boot-before-magisk.img"
say "and writes the boot partition only."
[ -n "${REPORT:-}" ] && cp "$LOG" "$REPORT"
exit 0
