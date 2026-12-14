#!/usr/bin/env bash
# install.sh - put GCam, its settings and its first-boot helper into a mounted
# product tree, ready for mkfs.erofs.
#
# The image is not rebuilt here. This script only writes files into a tree that
# the build already extracts, so the build chat keeps control of the image.
#
# Usage:
#   sudo bash hw/camera/gcam/install.sh --product /path/to/product
#   sudo bash hw/camera/gcam/install.sh --product /path/to/product --download
#   sudo bash hw/camera/gcam/install.sh --product /path/to/product --apk ./LMC8.4_R15_ruler.apk
#   sudo bash hw/camera/gcam/install.sh --product /path/to/product --dry-run
#
# --product   root of the mounted/extracted product image (must contain app/ and etc/)
# --apk       use this APK instead of cache/<name> from gcam.conf
# --download  fetch the APK from gcam.conf into cache/
# --config    use this settings XML instead of configs/LMC8.4_R15_S20.xml
# --dry-run   check everything, write nothing
# --allow-nonroot  write as the current user for a test; the real build must be root
# --label TYPE     also run chcon -t TYPE on the installed files
#
# It fails, with a named reason, when: the product tree is wrong, the APK is
# absent, the SHA256 or size differs, the package is not the expected one, a
# config key is absent from the APK, or a first-boot file is missing.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=gcam.conf
. "$HERE/gcam.conf"

PRODUCT=""
APK=""
CONFIG="$HERE/configs/$GCAM_CONFIG_NAME"
DOWNLOAD=0
DRY=0
ALLOW_NONROOT=0
LABEL=""

while [ $# -gt 0 ]; do
  case "$1" in
    --product) PRODUCT="${2:-}"; shift 2 ;;
    --apk) APK="${2:-}"; shift 2 ;;
    --config) CONFIG="${2:-}"; shift 2 ;;
    --download) DOWNLOAD=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --allow-nonroot) ALLOW_NONROOT=1; shift ;;
    --label) LABEL="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    *) echo "install.sh: unknown option: $1" >&2; exit 2 ;;
  esac
done

fail() { echo "install.sh: FAIL: $*" >&2; exit 1; }
info() { echo "install.sh: $*"; }
warn() { echo "install.sh: WARNING: $*" >&2; }

[ -n "$PRODUCT" ] || fail "--product is required (root of the product tree)"
[ -d "$PRODUCT" ] || fail "no such directory: $PRODUCT"
[ -d "$PRODUCT/app" ] || fail "$PRODUCT/app missing: is this the product tree root?"
[ -d "$PRODUCT/etc" ] || fail "$PRODUCT/etc missing: is this the product tree root?"

# A tree made by tools/verify carries FIXTURE-MARKER. Only the verification,
# in --dry-run, may read it: a real run must never write into a fake tree.
if [ -e "$PRODUCT/FIXTURE-MARKER" ]; then
  if [ "${ORIGINOS_FIXTURE:-0}" != "1" ] || [ "$DRY" -eq 0 ]; then
    fail "refus: $PRODUCT is a verification fixture (FIXTURE-MARKER). A real product tree has no such file."
  fi
fi

# --- privileges -----------------------------------------------------------
if [ "$DRY" -eq 0 ] && [ "$(id -u)" -ne 0 ] && [ "$ALLOW_NONROOT" -eq 0 ]; then
  fail "not root: the files must belong to 0:0. Run with sudo, or pass --allow-nonroot for a test."
fi

# --- tools ----------------------------------------------------------------
command -v python3 >/dev/null 2>&1 \
  || fail "python3 not found: it checks the APK manifest and the config keys"

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | cut -d' ' -f1
  else
    fail "neither sha256sum nor shasum found"
  fi
}

# --- APK ------------------------------------------------------------------
CACHE="$HERE/cache"
[ -n "$APK" ] || APK="$CACHE/$GCAM_APK_NAME"

if [ ! -f "$APK" ] && [ "$DOWNLOAD" -eq 1 ]; then
  command -v curl >/dev/null 2>&1 || fail "curl not found, cannot download the APK"
  info "download $GCAM_APK_URL"
  mkdir -p "$CACHE"
  curl -fL --retry 3 -o "$APK.part" "$GCAM_APK_URL" || fail "download failed"
  mv "$APK.part" "$APK"
fi

if [ "$DRY" -eq 0 ] || [ -f "$APK" ]; then
  [ -f "$APK" ] || fail "APK not found: $APK (use --apk or --download)"
fi

if [ -f "$APK" ]; then
  [ -s "$APK" ] || fail "APK is empty: $APK"
  GOT_SIZE=$(wc -c <"$APK" | tr -d ' ')
  [ "$GOT_SIZE" = "$GCAM_APK_SIZE" ] \
    || fail "APK size mismatch: expected $GCAM_APK_SIZE bytes, got $GOT_SIZE"
  [ -n "$GCAM_SHA256" ] || fail "GCAM_SHA256 is empty in gcam.conf: refusing an unverified APK"
  GOT_SHA=$(sha256 "$APK")
  [ "$GOT_SHA" = "$GCAM_SHA256" ] \
    || fail "APK sha256 mismatch: expected $GCAM_SHA256, got $GOT_SHA"
  info "checksum: $GOT_SHA"
  info "APK: $GOT_SIZE bytes, sha256 $GOT_SHA (matches gcam.conf)"

  python3 "$HERE/apkcheck.py" \
    --apk "$APK" --package "$GCAM_PACKAGE" --config "$CONFIG" \
    || fail "APK or config check failed (see the FAIL lines above)"
else
  [ "$DRY" -eq 1 ] || fail "APK not found: $APK"
  info "dry run: APK absent, checks that need it are skipped"
fi

# --- settings and first-boot files ---------------------------------------
[ -f "$CONFIG" ] || fail "settings file not found: $CONFIG"
[ -s "$CONFIG" ] || fail "settings file is empty: $CONFIG"
CONFIG_SHA=$(sha256 "$CONFIG")
info "settings: $CONFIG (sha256 $CONFIG_SHA)"

BOOT_SRC="$HERE/$GCAM_BOOT_SCRIPT_SRC"
RC_SRC="$HERE/$GCAM_INIT_RC_SRC"
TE_SRC="$HERE/$GCAM_SELINUX_TE"
[ -f "$BOOT_SRC" ] || fail "first-boot script missing: $BOOT_SRC"
[ -f "$RC_SRC" ] || fail "first-boot init rc missing: $RC_SRC"
[ -f "$TE_SRC" ] || fail "SELinux policy missing: $TE_SRC"
grep -q "/product/etc/gcam/$GCAM_CONFIG_NAME" "$BOOT_SRC" \
  || fail "$BOOT_SRC does not copy /product/etc/gcam/$GCAM_CONFIG_NAME"
grep -q "gcam-first-boot" "$RC_SRC" \
  || fail "$RC_SRC does not start the gcam-first-boot service"

# --- plan -----------------------------------------------------------------
DEST_DIR="$PRODUCT/$GCAM_TARGET_DIR"
DEST_APK="$DEST_DIR/$(basename "$APK")"
DEST_CONFIG_DIR="$PRODUCT/$GCAM_CONFIG_DIR"
DEST_CONFIG="$DEST_CONFIG_DIR/$GCAM_CONFIG_NAME"
DEST_BOOT="$PRODUCT/$GCAM_BOOT_BIN"
DEST_RC="$PRODUCT/$GCAM_INIT_RC"

info "package: $GCAM_PACKAGE"
info "version: $GCAM_VERSION"
info "APK target: $DEST_APK"
info "config target: $DEST_CONFIG"
info "boot target: $DEST_BOOT"
info "init rc target: $DEST_RC"

if [ -d "$DEST_DIR" ]; then
  OTHER=$(find "$DEST_DIR" -maxdepth 1 -type f -name '*.apk' ! -name "$(basename "$APK")" -print -quit)
  [ -z "$OTHER" ] \
    || fail "another APK is already in $DEST_DIR: $OTHER. Remove it on purpose, then run again."
fi

if [ "$DRY" -eq 1 ]; then
  info "dry run: nothing written"
  exit 0
fi

# --- copy -----------------------------------------------------------------
install -d -m 0755 "$DEST_DIR"
install -d -m 0755 "$DEST_CONFIG_DIR"
install -d -m 0755 "$(dirname "$DEST_BOOT")"
install -d -m 0755 "$(dirname "$DEST_RC")"

install -m 0644 "$APK" "$DEST_APK"
install -m 0644 "$CONFIG" "$DEST_CONFIG"
install -m 0755 "$BOOT_SRC" "$DEST_BOOT"
install -m 0644 "$RC_SRC" "$DEST_RC"

# --- ownership and label --------------------------------------------------
if [ "$(id -u)" -eq 0 ]; then
  chown 0:0 "$DEST_DIR" "$DEST_APK" "$DEST_CONFIG_DIR" "$DEST_CONFIG" \
    "$DEST_BOOT" "$DEST_RC"
else
  warn "not root (--allow-nonroot): ownership is $(id -un):$(id -gn), not 0:0"
fi

if [ -n "$LABEL" ]; then
  command -v chcon >/dev/null 2>&1 || fail "chcon not found, cannot apply label $LABEL"
  chcon -t "$LABEL" "$DEST_APK" "$DEST_CONFIG" "$DEST_BOOT" "$DEST_RC" \
    || fail "chcon -t $LABEL failed"
  info "label: $LABEL"
fi

# --- read back ------------------------------------------------------------
[ "$(sha256 "$DEST_APK")" = "$GCAM_SHA256" ] || fail "installed APK does not match gcam.conf"
[ "$(sha256 "$DEST_CONFIG")" = "$CONFIG_SHA" ] || fail "installed settings file does not match the source"

mode_of() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"; }
[ "$(mode_of "$DEST_APK")" = "644" ] || fail "wrong mode on $DEST_APK"
[ "$(mode_of "$DEST_CONFIG")" = "644" ] || fail "wrong mode on $DEST_CONFIG"
[ "$(mode_of "$DEST_BOOT")" = "755" ] || fail "wrong mode on $DEST_BOOT"
[ "$(mode_of "$DEST_RC")" = "644" ] || fail "wrong mode on $DEST_RC"

if [ "$(id -u)" -eq 0 ]; then
  [ "$(stat -c '%u:%g' "$DEST_APK")" = "0:0" ] || fail "wrong owner on $DEST_APK"
fi

info "read back: hashes and modes match"
info "done"

cat <<'TXT'

Next steps, in the build (ci/), not here:

1. Rebuild the product image with its contexts, paths unchanged:
     mkfs.erofs -zlz4hc --mount-point=/product --file-contexts=<tree>/etc/selinux/product_file_contexts out/product.img <tree>

2. Compile hw/camera/gcam/sepolicy/gcam_config.te into the vendor policy.
   Without it, init refuses the gcam-first-boot service. The init copy commands
   still run, and the config can also be pushed by verify-camera.py.

3. Check the files after a mount:
     mount -t erofs -o loop,ro out/product.img /mnt/prod
     ls -lZ /mnt/prod/app/GCam /mnt/prod/etc/gcam /mnt/prod/bin/gcam-first-boot.sh
   The owner must be 0:0. The label comes from the file contexts; if it is
   missing, fix the contexts, not the file.

After the first boot:

  adb shell getprop sys.boot_completed
  adb logcat -s GCamBoot
  adb shell ls -l /sdcard/LMC8.4/
  adb shell pm list packages | grep -i ruler

The config is in place but GCam does not apply it by itself. In the app,
double-tap the empty area beside the shutter, choose LMC8.4_R15_S20.xml, then
Import. See hw/camera/gcam/configs/README.md.

Then run the proof:
  python3 hw/camera/verify/verify-camera.py --capture all
TXT
