#!/usr/bin/env bash
# Defect 3: the screen cutout and the status bar.
#
# The vivo framework is built for the punch hole of a vivo phone: the hole is in
# another place, so the clock and the icons are drawn under the physical hole.
# The S20 has a centred hole at the top of a 1440x3200 panel.
#
# The fix is a static resource overlay (RRO) on the framework. The values are
# the ones the LineageOS device tree for this exact model (x1s, Android 17)
# publishes, not an estimate:
#   cutout     M 0,0 H -12 V 35 H 12 V 0 H 0 Z @dp
#              24 dp wide, 35 dp tall, origin at the centre of the top edge
#   source     android_device_samsung_x1s, branch lineage-24.0,
#              rro_overlays/FrameworkResOverlayDevice/res/values/config.xml
#
# Usage:
#   bash 03-cutout.sh [--tree <extracted ROM>] [--apply | --revert]
#                     [--dest product|system_ext] [--apk FILE]
#                     [--sdk <build-tools dir>] [--show-values]
#                     [--build-only] [--out <dir>]
#
# Default is a dry run. --apply builds the APK, then copies it into
# <tree>/<dest>/overlay/. --revert removes the copy it made.
#
# --build-only builds and signs the APK, prints its path, and stops. It needs
# no tree. That is the mode the CI workflow uses, so the builder that ships
# here is the builder that is proved.
#
# Needs aapt2, zipalign, apksigner and keytool, unless --apk supplies a build.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/polish-kit.sh
. "$HERE/lib/polish-kit.sh"

SCRIPT=03-cutout
SRC="$HERE/overlay/cutout"
APK_NAME=OriginOS7CutoutOverlay.apk
OUT="$HERE/out"

TREE=""
APPLY=0
REVERT=0
DEST=product
APK_OPT=""
SDK=${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}
SHOW=0
BUILD_ONLY=0

# ---------------------------------------------------------------- values
CUTOUT_PATH='M 0,0 H -12 V 35 H 12 V 0 H 0 Z @dp'
CUTOUT_SOURCE='android_device_samsung_x1s lineage-24.0 rro_overlays/FrameworkResOverlayDevice/res/values/config.xml'

usage() { sed -n '2,27p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --apply) APPLY=1; shift ;;
        --revert) REVERT=1; shift ;;
        --dest) DEST=${2:-}; shift 2 ;;
        --apk) APK_OPT=${2:-}; shift 2 ;;
        --sdk) SDK=${2:-}; shift 2 ;;
        --show-values) SHOW=1; shift ;;
        --build-only) BUILD_ONLY=1; shift ;;
        --out) OUT=${2:-}; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) pdie "unknown option: $1 (try --help)" ;;
    esac
done

if [ "$SHOW" = "1" ]; then
    say "panel:      1440x3200, punch hole centred at the top"
    say "cutout:     $CUTOUT_PATH"
    say "meaning:    24 dp wide, 35 dp tall, origin at the centre of the top edge"
    say "fill:       false (the hole is physical; do not paint it)"
    say "source:     $CUTOUT_SOURCE"
    say
    say "At 560 dpi: 12 dp = 42 px, 35 dp = 122.5 px. The hole is 84 px wide,"
    say "about 3.8 mm. At 640 dpi: 96 px, about 4.3 mm."
    exit 0
fi

case "$DEST" in product|system_ext) ;; *) pdie "--dest must be product or system_ext" ;; esac

# ---------------------------------------------------------------- revert
if [ "$REVERT" = "1" ]; then
    [ -n "$TREE" ] || pdie "--tree is required"
    p_init "$TREE"
    say "revert $SCRIPT in $TREE"
    rows=$(p_rows "$TREE" "$SCRIPT")
    if [ -z "$rows" ]; then
        say "  no record for this script: nothing to revert."
        exit 0
    fi
    removed=0
    while IFS=$'\t' read -r _ action rel _before after _backup _mode _detail; do
        [ -n "$rel" ] || continue
        [ "$action" = "add" ] || continue
        if [ ! -e "$TREE/$rel" ]; then
            say "  already gone: $rel"
            continue
        fi
        now=$(p_sha "$TREE/$rel")
        if [ "$now" != "$after" ]; then
            warn "$rel changed since it was installed; not deleting it"
            continue
        fi
        rm -f "$TREE/$rel" || pdie "cannot delete $rel"
        say "  deleted $rel (hash matched the record)"
        removed=$((removed + 1))
    done <<< "$rows"
    p_drop_rows "$TREE" "$SCRIPT"
    say "  $removed deleted; records removed. Rebuild the image in ci/."
    exit 0
fi

# ----------------------------------------------------------------- build
find_tool() {
    local name=$1 hit
    if command -v "$name" >/dev/null 2>&1; then command -v "$name"; return; fi
    if [ -n "$SDK" ] && [ -d "$SDK" ]; then
        hit=$(find "$SDK/build-tools" -maxdepth 2 -name "$name" -type f 2>/dev/null | sort -V | tail -1)
        [ -n "$hit" ] || hit=$(find "$SDK" -maxdepth 3 -name "$name" -type f 2>/dev/null | sort -V | tail -1)
        if [ -n "$hit" ]; then printf '%s' "$hit"; return; fi
    fi
    printf ''
}

build_apk() {
    local aapt2 zipalign apksigner ajar platform
    aapt2=$(find_tool aapt2)
    zipalign=$(find_tool zipalign)
    apksigner=$(find_tool apksigner)
    for t in "$aapt2" "$zipalign" "$apksigner"; do
        [ -n "$t" ] || pdie "aapt2, zipalign and apksigner are needed (Android build-tools).
  Install build-tools or pass --sdk, or pass a ready APK with --apk."
    done
    command -v keytool >/dev/null 2>&1 || pdie "keytool is needed (a JDK)"

    rm -rf "$OUT"
    mkdir -p "$OUT/compiled"
    say "compile: resources"
    "$aapt2" compile --dir "$SRC/res" -o "$OUT/compiled/res.zip"

    say "link:    manifest"
    ajar=""
    if [ -n "$SDK" ] && [ -d "$SDK/platforms" ]; then
        platform=$(ls "$SDK/platforms" 2>/dev/null | sort -V | tail -1)
        [ -n "$platform" ] && [ -f "$SDK/platforms/$platform/android.jar" ] \
            && ajar="$SDK/platforms/$platform/android.jar"
    fi
    if [ -n "$ajar" ]; then
        "$aapt2" link -o "$OUT/unsigned.apk" -I "$ajar" \
            --manifest "$SRC/AndroidManifest.xml" \
            --min-sdk-version 34 --target-sdk-version 36 "$OUT/compiled/res.zip"
    else
        say "         no android.jar found; linking without it"
        "$aapt2" link -o "$OUT/unsigned.apk" \
            --manifest "$SRC/AndroidManifest.xml" \
            --min-sdk-version 34 --target-sdk-version 36 "$OUT/compiled/res.zip"
    fi

    say "align:   zipalign"
    "$zipalign" -f -p 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"

    say "sign:    throw-away key (a static overlay is not checked against the platform key)"
    if [ ! -f "$OUT/overlay.keystore" ]; then
        keytool -genkeypair -keystore "$OUT/overlay.keystore" -storepass android \
            -keypass android -alias overlay -keyalg RSA -keysize 2048 \
            -validity 10000 -dname "CN=OriginOS7 cutout overlay" >/dev/null 2>&1
    fi
    "$apksigner" sign --ks "$OUT/overlay.keystore" --ks-pass pass:android \
        --key-pass pass:android --out "$OUT/$APK_NAME" "$OUT/aligned.apk"

    say "check:   badging"
    "$aapt2" dump badging "$OUT/$APK_NAME" | grep -E '^package' || true
    printf '%s' "$OUT/$APK_NAME"
}

say "tree:   ${TREE:-(none)}"
say "dest:   ${TREE:+/$DEST/overlay}"
say "apk:    ${APK_OPT:-(built by this script)}"
say "mode:   $([ "$APPLY" = "1" ] && echo apply || echo dry-run)"
say

if [ "$BUILD_ONLY" = "1" ]; then
    if [ -n "$APK_OPT" ]; then
        [ -f "$APK_OPT" ] || pdie "APK not found: $APK_OPT"
        say "use the given APK: $(cd "$(dirname "$APK_OPT")" && pwd)/$(basename "$APK_OPT")"
        exit 0
    fi
    APK=$(build_apk)
    say
    say "built: $APK"
    say "sha256: $(p_sha "$APK")"
    exit 0
fi

if [ "$APPLY" = "0" ]; then
    say "[1] build the static overlay $APK_NAME"
    say "    cutout: $CUTOUT_PATH"
    say "    source: $CUTOUT_SOURCE"
    if [ -n "$APK_OPT" ]; then
        say "    skipped: --apk was given"
    else
        say "    needs aapt2, zipalign, apksigner, keytool"
    fi
    say
    say "[2] copy it to <tree>/$DEST/overlay/$APK_NAME, mode 0644, root:root"
    say "    the image build in ci/ must label it ${DEST}_file"
    say
    say "Nothing was written. Add --apply to build and write."
    exit 0
fi

[ -n "$TREE" ] || pdie "--tree is required with --apply"
[ -d "$TREE" ] || pdie "$TREE is not a directory"
p_init "$TREE"

APK=""
if [ -n "$APK_OPT" ]; then
    [ -f "$APK_OPT" ] || pdie "APK not found: $APK_OPT"
    APK=$APK_OPT
    say "use the given APK: $APK"
else
    APK=$(build_apk)
    say "built: $APK"
fi

rel="$DEST/overlay/$APK_NAME"
destfile="$TREE/$rel"

if [ -f "$destfile" ]; then
    before=$(p_sha "$destfile")
    if [ -n "$(p_last "$TREE" "$SCRIPT" "$rel")" ]; then
        say "already installed by this script; replacing it"
    else
        say "warning: $rel already exists and this kit did not put it there"
        say "         the original is backed up before the copy"
    fi
    backup="$POLISH_DIR/backup/$rel"
    mkdir -p "$(dirname "$TREE/$backup")"
    mv "$destfile" "$TREE/$backup"
else
    before=""
    backup=""
fi

mkdir -p "$(dirname "$destfile")" || pdie "cannot create $(dirname "$rel")"
cp -f "$APK" "$destfile" || pdie "cannot copy the APK"
chmod 0644 "$destfile"
if [ "$(id -u)" -eq 0 ]; then
    chown 0:0 "$destfile"
    say "owner: root:root"
else
    warn "not root: ownership left as is; the image build must use 0:0"
fi
after=$(p_sha "$destfile")
p_record "$TREE" "$SCRIPT" add "$rel" "$before" "$after" "${backup:--}" "644" "$DEST"

say "installed $rel"
say "  sha256: $after"
say
say "Next: rebuild the image in ci/ (this folder does not build), then flash."
say "Check on the phone (no write):"
say "  bash hw/polish/check/check-device.sh cutout"
say "Revert:"
say "  bash hw/polish/03-cutout.sh --tree $TREE --revert"
