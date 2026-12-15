#!/usr/bin/env bash
# Put the fingerprint files into an extracted ROM tree.
#
# This does NOT build the zip. It writes into a tree that the build chat already
# extracted, for example out/ with system/, system_ext/, product/, vendor/.
#
# Usage:
#   ./inject.sh --tree <dir> [--overlay <apk>] [--bridge <jar>] [--apply]
#
# Default is a dry run. Nothing is written without --apply.
#
# What it can do:
#   1. copy the RRO overlay to system_ext/overlay/
#   2. copy the bridge jar over the vivo HAL jar in system/framework/
#   2b. copy the HIDL 2.1 interface library to system/lib64/ (--lib64)
#   3. add the HIDL 2.1 entry to system/etc/vintf/compatibility_matrix.xml
#   4. append the properties to vendor/build.prop
#   5. stage the SELinux files and print where they must be compiled
#
# Every step is idempotent and prints what it changed.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
TREE=""
OVERLAY=""
BRIDGE=""
LIB64=""
APPLY=0

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=$2; shift 2 ;;
        --overlay) OVERLAY=$2; shift 2 ;;
        --bridge) BRIDGE=$2; shift 2 ;;
        --lib64) LIB64=$2; shift 2 ;;
        --apply) APPLY=1; shift ;;
        -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

if [ -z "$TREE" ]; then
    echo "error: --tree is required" >&2
    exit 2
fi
if [ ! -d "$TREE" ]; then
    echo "error: $TREE is not a directory" >&2
    exit 2
fi

say() { printf '%s\n' "$*"; }
do_it() {
    if [ "$APPLY" = "1" ]; then
        "$@"
    else
        printf '   would run: %s\n' "$*"
    fi
}

say "tree: $TREE"
say "mode: $([ "$APPLY" = 1 ] && echo apply || echo dry-run)"
say

# ---------------------------------------------------------------- 1. overlay
if [ -n "$OVERLAY" ]; then
    say "[1] overlay"
    if [ ! -f "$OVERLAY" ]; then
        echo "    error: $OVERLAY not found" >&2
        exit 1
    fi
    DEST="$TREE/system_ext/overlay"
    say "    target: $DEST/$(basename "$OVERLAY")"
    do_it mkdir -p "$DEST"
    do_it cp -f "$OVERLAY" "$DEST/"
    do_it chmod 0644 "$DEST/$(basename "$OVERLAY")"
    say "    label: system_ext_file (default for that path, no rule needed)"
    say
else
    say "[1] overlay: skipped (no --overlay)"
fi

# ----------------------------------------------------------------- 2. bridge
if [ -n "$BRIDGE" ]; then
    say "[2] bridge jar"
    if [ ! -f "$BRIDGE" ]; then
        echo "    error: $BRIDGE not found" >&2
        exit 1
    fi
    TARGET=$(find "$TREE/system/framework" -maxdepth 1 \
        -name 'vendor.vivo.hardware.biometrics.fingerprint-*-java.jar' 2>/dev/null | head -1)
    if [ -z "$TARGET" ]; then
        say "    error: the vivo HAL jar is not in system/framework."
        say "    Read the real name with:"
        say "      ls $TREE/system/framework | grep -i biometrics"
        exit 1
    fi
    say "    replace: $TARGET"
    say "    backup:  $TARGET.orig"
    do_it cp -f "$TARGET" "$TARGET.orig"
    do_it cp -f "$BRIDGE" "$TARGET"
    do_it chmod 0644 "$TARGET"
    say "    label: system_file (default, no rule needed)"
    say
else
    say "[2] bridge jar: skipped (no --bridge)"
fi

# ------------------------------------------------------------ 2b. HIDL lib
# The factory vendor service needs the AOSP HIDL interface library:
#   NEEDED android.hardware.biometrics.fingerprint@2.1.so
# The vivo system does not have it. hw/fingerprint/fetch.sh fetches one copy.
if [ -n "$LIB64" ]; then
    say "[2b] HIDL interface library"
    if [ ! -f "$LIB64" ]; then
        echo "    error: $LIB64 not found (run hw/fingerprint/fetch.sh)" >&2
        exit 1
    fi
    LIBNAME=$(basename "$LIB64")
    DESTLIB="$TREE/system/lib64"
    say "    target: $DESTLIB/$LIBNAME"
    say "    mode 0644, root:root, label system_file (default for /system)"
    do_it mkdir -p "$DESTLIB"
    do_it cp -f "$LIB64" "$DESTLIB/"
    do_it chmod 0644 "$DESTLIB/$LIBNAME"
    say
else
    say "[2b] HIDL interface library: skipped (no --lib64)"
fi

# ------------------------------------------------------------------ 3. VINTF
say "[3] VINTF framework matrix"
MATRIX="$TREE/system/etc/vintf/compatibility_matrix.xml"
if [ ! -f "$MATRIX" ]; then
    say "    error: $MATRIX not found"
else
    # An AIDL entry (IFingerprint) does not satisfy a HIDL HAL. Check for the
    # HIDL interface name, not for the package name.
    #
    # The version matters. The factory vendor of x1s declares HIDL 2.1, and the
    # AOSP framework asks for 2.1 (HidlToAidlSensorAdapter imports
    # android.hardware.biometrics.fingerprint.V2_1). A matrix that requires 2.3
    # does not match a device manifest that offers 2.1: the VINTF check fails.
    if grep -q 'IBiometricsFingerprint' "$MATRIX"; then
        HAVE=$(python3 - "$MATRIX" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"<name>\s*android\.hardware\.biometrics\.fingerprint\s*</name>"
              r"(.{0,400}?)(<version>\s*([^<]+?)\s*</version>)", text, re.S)
print(m.group(3) if m else "unknown")
PY
)
        say "    already has a HIDL fingerprint entry, version $HAVE"
        case "$HAVE" in
            2.1|2.0|2.0-2.1) say "    matches the vendor (2.1), nothing to do" ;;
            *) say "    WARNING: the matrix asks $HAVE but the vendor serves 2.1."
               say "    Change that entry to <version>2.1</version> (or 2.0-2.3)."
               say "    Do it by hand, and keep a copy: the matrix is read at boot." ;;
        esac
    else
        say "    add HIDL 2.1 IBiometricsFingerprint/default"
        if [ "$APPLY" = "1" ]; then
            python3 - "$MATRIX" <<'PY'
import sys
import xml.dom.minidom

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
block = """    <hal format="hidl">
        <name>android.hardware.biometrics.fingerprint</name>
        <version>2.1</version>
        <interface>
            <name>IBiometricsFingerprint</name>
            <instance>default</instance>
        </interface>
    </hal>
"""
if "</compatibility-matrix>" not in text:
    sys.exit("no </compatibility-matrix> in " + path)
text = text.replace("</compatibility-matrix>", block + "</compatibility-matrix>", 1)
# Parse before writing: a broken matrix can stop the boot.
try:
    xml.dom.minidom.parseString(text.encode("utf-8"))
except Exception as e:
    sys.exit("the new matrix does not parse, nothing written: %s" % e)
open(path, "w", encoding="utf-8").write(text)
xml.dom.minidom.parse(path)   # parse the file as written
print("    written and well-formed")
PY
        else
            say "   would insert the 2.1 block before </compatibility-matrix>"
        fi
    fi
fi
say

# ------------------------------------------------------------------- 4. props
say "[4] properties"
PROP="$TREE/vendor/build.prop"
if [ ! -f "$PROP" ]; then
    say "    error: $PROP not found"
else
    if grep -q '^# originos7-fingerprint' "$PROP"; then
        say "    already present"
    elif ! grep -qvE '^\s*(#|$)' "$ROOT/props/fingerprint.prop"; then
        say "    no active property in props/fingerprint.prop yet"
        say "    nothing appended. Set a value after the probe shows it is read."
    else
        say "    append the active lines of props/fingerprint.prop"
        if [ "$APPLY" = "1" ]; then
            {
                echo ""
                echo "# originos7-fingerprint"
                grep -vE '^\s*(#|$)' "$ROOT/props/fingerprint.prop" || true
            } >> "$PROP"
            say "    written"
        else
            say "   would append the active lines of props/fingerprint.prop"
        fi
    fi
fi
say

# ----------------------------------------------------------------- 5. SELinux
say "[5] SELinux"
say "    These files are source, not images. Give them to the build that"
say "    compiles vendor policy:"
say "      $ROOT/sepolicy/fingerprint_vendor.te"
say "      $ROOT/sepolicy/fingerprint_file_contexts"
say "    Do not copy them into the tree: a .te file in an image does nothing."
say

say "done"
if [ "$APPLY" = "0" ]; then
    say "Nothing was written. Add --apply to write."
fi
