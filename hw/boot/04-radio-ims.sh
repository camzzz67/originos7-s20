#!/usr/bin/env bash
# Wire the vivo framework to the Samsung radio, and (optionally) install a
# patched IMS APK.
#
# Usage:
#   ./04-radio-ims.sh --tree <extracted ROM> [--apply | --revert]
#                     [--ims-apk <file>] [--ims-permissions <file>]
#                     [--ims-package <package>] [--accept-patched-ims]
#
# What it does:
#   1. checks the Samsung radio files in vendor/ (read only);
#   2. relaxes the framework compatibility matrix with the existing tool
#      hw/ims/vintf/patch_fcm_radio.py, so the Android 17 matrix accepts the
#      Samsung HIDL radio instead of demanding AIDL;
#   3. with --ims-apk, copies a *patched* IMS APK and its native libs into
#      system/priv-app/imsservice/. The stock Samsung APK is refused: it needs
#      the Samsung platform signature and the Samsung telephony APIs.
#
# Binding the IMS package to the framework needs a resource change
# (config_ims_mmtel_package). This script does not do it: the exact target
# package is not known before the phone boots. See docs/BOOT-PATCHES.md.
#
# Default is a dry run. --revert restores the matrix and removes the APK.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
# shellcheck source=lib/boot-kit.sh
. "$HERE/lib/boot-kit.sh"

SCRIPT=04-radio-ims
TREE=""
APPLY=0
REVERT=0
IMS_APK=""
IMS_PERMS=""
IMS_PACKAGE=com.sec.imsservice
ACCEPT_IMS=0

usage() { sed -n '2,22p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --apply) APPLY=1; shift ;;
        --revert) REVERT=1; shift ;;
        --ims-apk) IMS_APK=${2:-}; shift 2 ;;
        --ims-permissions) IMS_PERMS=${2:-}; shift 2 ;;
        --ims-package) IMS_PACKAGE=${2:-}; shift 2 ;;
        --accept-patched-ims) ACCEPT_IMS=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) kit_die "unknown option: $1 (try --help)" ;;
    esac
done

[ -n "$TREE" ] || kit_die "--tree is required"
[ -d "$TREE" ] || kit_die "$TREE is not a directory"

if [ "$REVERT" = "1" ]; then
    kit_init "$TREE"
    say "revert $SCRIPT in $TREE"
    kit_revert "$TREE" "$SCRIPT"
    exit 0
fi

MATRIX="$TREE/system/etc/vintf/compatibility_matrix.xml"
VINTF_TOOL="$ROOT/hw/ims/vintf/patch_fcm_radio.py"

say "tree: $TREE"
say "mode: $([ "$APPLY" = 1 ] && echo apply || echo dry-run)"
say

# ------------------------------------------------------- 1. vendor files
say "[1] Samsung radio files in vendor/"
if [ ! -d "$TREE/vendor" ]; then
    warn "no vendor/ in this tree: radio file checks skipped."
else
    missing=0
    for f in \
        vendor/bin/hw/rild \
        vendor/lib64/libsec-ril.so \
        vendor/lib64/libril_sem.so \
        vendor/lib64/libsecril-client.so \
        vendor/etc/init/init.baseband.rc
    do
        if [ -e "$TREE/$f" ]; then
            say "  ok      $f"
        else
            say "  MISSING $f"
            missing=$((missing + 1))
        fi
    done
    if [ "$missing" != "0" ]; then
        warn "$missing radio file(s) missing. The vendor is not the ArtisanROM x1s vendor, or the check list is wrong."
    fi
fi
say

# ------------------------------------------------------------- 2. VINTF
say "[2] framework compatibility matrix"
if [ ! -f "$MATRIX" ]; then
    warn "$MATRIX not found: VINTF step skipped."
else
    [ -f "$VINTF_TOOL" ] || kit_die "missing tool: $VINTF_TOOL"

    if grep -q '<name>android.hardware.radio</name>' "$MATRIX"; then
        say "  HIDL radio entry already present, nothing to do."
    elif ! grep -q 'android.hardware.radio.data' "$MATRIX"; then
        say "  no AIDL radio requirement and no HIDL entry: nothing to do."
    elif [ "$APPLY" = "0" ]; then
        say "  would run: python3 hw/ims/vintf/patch_fcm_radio.py --matrix $MATRIX --apply"
    else
        BEFORE=$(kit_sha "$MATRIX")
        MODE_BITS=$(kit_mode "$MATRIX")
        BACKUP=$(kit_backup "$TREE" "system/etc/vintf/compatibility_matrix.xml")
        python3 "$VINTF_TOOL" --matrix "$MATRIX" --apply
        # The tool writes its own .orig. Our backup is the one revert uses.
        rm -f "$MATRIX.orig"
        kit_record "$TREE" "$SCRIPT" replace "system/etc/vintf/compatibility_matrix.xml" \
            "$BEFORE" "$(kit_sha "$MATRIX")" "$BACKUP" "$MODE_BITS" "vintf-radio"
        say "  patched."
    fi
fi
say

# ---------------------------------------------------------------- 3. IMS
say "[3] IMS APK"
if [ -z "$IMS_APK" ]; then
    say "  no --ims-apk: skipped."
    say "  The stock Samsung imsservice.apk cannot run on the vivo framework."
    say "  A patched APK is needed; see docs/BOOT-PATCHES.md section 4."
else
    [ -f "$IMS_APK" ] || kit_die "IMS APK not found: $IMS_APK"
    unzip -tq "$IMS_APK" >/dev/null 2>&1 || kit_die "$IMS_APK is not a valid APK (zip)"
    if ! grep -a -q 'android.telephony.ims.ImsService' "$IMS_APK"; then
        kit_die "$IMS_APK does not declare android.telephony.ims.ImsService. This is the stock Samsung APK: it cannot bind to the vivo framework."
    fi
    [ "$ACCEPT_IMS" = "1" ] || \
        kit_die "the APK looks patched. Pass --accept-patched-ims to confirm you accept a patched Samsung IMS on this ROM."

    DEST=system/priv-app/imsservice
    [ ! -e "$TREE/$DEST" ] || kit_die "$DEST already exists in the tree. Remove it or use another tree."

    if [ "$APPLY" = "0" ]; then
        say "  would copy $IMS_APK to $DEST/imsservice.apk"
        if [ -d "$(dirname "$IMS_APK")/lib/arm64" ]; then
            say "  would copy $(dirname "$IMS_APK")/lib/arm64 to $DEST/lib/arm64"
        fi
        [ -n "$IMS_PERMS" ] && say "  would copy $IMS_PERMS to system/etc/permissions/"
    else
        mkdir -p "$TREE/$DEST"
        cp -f "$IMS_APK" "$TREE/$DEST/imsservice.apk"
        if [ -d "$(dirname "$IMS_APK")/lib/arm64" ]; then
            mkdir -p "$TREE/$DEST/lib"
            cp -a "$(dirname "$IMS_APK")/lib/arm64" "$TREE/$DEST/lib/"
        fi
        chmod 0644 "$TREE/$DEST/imsservice.apk"
        kit_record "$TREE" "$SCRIPT" add "$DEST" "" "" "" "755" "$IMS_PACKAGE"

        if [ -n "$IMS_PERMS" ]; then
            [ -f "$IMS_PERMS" ] || kit_die "permissions file not found: $IMS_PERMS"
            PNAME=$(basename "$IMS_PERMS")
            PDEST="system/etc/permissions/$PNAME"
            if [ -e "$TREE/$PDEST" ]; then
                if cmp -s "$IMS_PERMS" "$TREE/$PDEST"; then
                    say "  permissions already present, identical."
                else
                    kit_die "$PDEST exists with other content. Resolve it by hand."
                fi
            else
                mkdir -p "$(dirname "$TREE/$PDEST")"
                cp -f "$IMS_PERMS" "$TREE/$PDEST"
                chmod 0644 "$TREE/$PDEST"
                kit_record "$TREE" "$SCRIPT" add "$PDEST" "" "" "" "644" "$IMS_PACKAGE"
            fi
        fi
        say "  installed."
    fi
fi
say

say "Not automated: binding the package to the framework."
say "  The framework binds an ImsService by config_ims_mmtel_package"
say "  (packages/services/Telephony). It lives in Telephony.apk on a vivo"
say "  build. The exact vivo package name must be read on the phone:"
say "    adb shell pm list packages | grep -i ims"
say "  Then build the RRO with that value. Until then, IMS stays unbound."
say
say "done."
