#!/bin/sh
# hidl-closure.sh - reproducible closure, ABI and symbol audit of the R1
# HIDL/AIDL libraries for the ColorOS 16.0.5 vendor on x1s.
#
# It checks 48 staged libraries against assets/hidl-libs.manifest.tsv
# (size + SHA-256), then closes the DT_NEEDED graph of every ELF executable
# under /vendor/bin in the ColorOS vendor tree, before and after placing the
# 48 files in /system/lib64 and /system/lib.  The search path is:
#   vendor/lib64 or vendor/lib
#   optional system_ext/lib64 or system_ext/lib
#   optional APEX lib directories
#   target system/lib64 or system/lib
#   injected /system/lib{64,} from --libs
# System and APEX providers are platform leaves: their names are resolved,
# but their own dependency graph is not traversed.  Bionic symlinks into
# /apex/com.android.runtime/... are recorded as runtime links, not as missing.
#
# Requirements: POSIX sh, python3, readelf (binutils), sha256sum is not needed
# (Python hashes the files), debugfs only for the optional vendor APEX scan,
# fsck.erofs only when --vendor-img is used (or set FSCK_EROFS).
#
# Usage:
#   sh tools/audit/hidl-closure.sh \
#     --libs work/hidl-closure/libs \
#     --vendor-tree work/hidl-closure/vendor-target \
#     --system-lib64 work/vivo/system-lib64 \
#     --system-lib work/vivo/system-lib \
#     [--manifest assets/hidl-libs.manifest.tsv] \
#     [--system-ext-lib64 DIR] [--system-ext-lib DIR] \
#     [--apex-lib64 DIR] [--apex-lib DIR] \
#     [--vendor-img IMG [--vendor-sha256 HEX]] \
#     [--json OUT.json]
#
#   --vendor-img can replace --vendor-tree: the image is checked against the
#   default ColorOS SHA-256 8a9d390b... and extracted to a temporary directory
#   with fsck.erofs; the temporary tree is removed on exit.  A directory named
#   by --vendor-sha256 empty disables the digest check.
#
# Exit codes: 0 all required checks pass; 1 one or more checks fail;
#             2 bad usage, missing tool or unreadable input.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
MANIFEST="$ROOT/assets/hidl-libs.manifest.tsv"
LIBS=""
VENDOR_TREE=""
VENDOR_IMG=""
VENDOR_SHA256="8a9d390bc4550cab45fafe32d6710c6eca81240683da4a9394c59f2e5c5d7849"
SYSTEM_LIB64="$ROOT/work/vivo/system-lib64"
SYSTEM_LIB="$ROOT/work/vivo/system-lib"
SYSEXT_LIB64=""
SYSEXT_LIB=""
APEX_LIB64=""
APEX_LIB=""
JSON_OUT=""
TMP=""

cleanup() {
    if [ -n "$TMP" ] && [ -d "$TMP" ]; then rm -rf "$TMP"; fi
}
trap cleanup EXIT HUP INT TERM

usage() {
    sed -n '2,48p' "$0" | sed 's/^# \{0,1\}//'
}

need_arg() {
    if [ "$#" -lt 2 ]; then
        echo "hidl-closure: option $1 needs an argument" >&2
        exit 2
    fi
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --manifest) need_arg "$@"; MANIFEST=$2; shift 2 ;;
        --libs) need_arg "$@"; LIBS=$2; shift 2 ;;
        --vendor-tree) need_arg "$@"; VENDOR_TREE=$2; shift 2 ;;
        --vendor-img) need_arg "$@"; VENDOR_IMG=$2; shift 2 ;;
        --vendor-sha256) need_arg "$@"; VENDOR_SHA256=$2; shift 2 ;;
        --system-lib64) need_arg "$@"; SYSTEM_LIB64=$2; shift 2 ;;
        --system-lib) need_arg "$@"; SYSTEM_LIB=$2; shift 2 ;;
        --system-ext-lib64) need_arg "$@"; SYSEXT_LIB64=$2; shift 2 ;;
        --system-ext-lib) need_arg "$@"; SYSEXT_LIB=$2; shift 2 ;;
        --apex-lib64) need_arg "$@"; APEX_LIB64=$2; shift 2 ;;
        --apex-lib) need_arg "$@"; APEX_LIB=$2; shift 2 ;;
        --json) need_arg "$@"; JSON_OUT=$2; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "hidl-closure: unknown argument: $1" >&2; usage >&2; exit 2 ;;
    esac
done

command -v python3 >/dev/null 2>&1 || { echo "hidl-closure: python3 is required" >&2; exit 2; }
command -v readelf >/dev/null 2>&1 || { echo "hidl-closure: readelf is required" >&2; exit 2; }
[ -n "$LIBS" ] || { echo "hidl-closure: --libs DIR is required" >&2; exit 2; }
[ -d "$LIBS" ] || { echo "hidl-closure: libs directory not found: $LIBS" >&2; exit 2; }
[ -f "$MANIFEST" ] || { echo "hidl-closure: manifest not found: $MANIFEST" >&2; exit 2; }
if [ -n "$VENDOR_IMG" ]; then
    [ -z "$VENDOR_TREE" ] || { echo "hidl-closure: use either --vendor-tree or --vendor-img" >&2; exit 2; }
    [ -f "$VENDOR_IMG" ] || { echo "hidl-closure: vendor image not found: $VENDOR_IMG" >&2; exit 2; }
    if command -v sha256sum >/dev/null 2>&1 && [ -n "$VENDOR_SHA256" ]; then
        GOT=$(sha256sum "$VENDOR_IMG" | awk '{print $1}')
        if [ "$GOT" != "$VENDOR_SHA256" ]; then
            echo "hidl-closure: vendor image SHA-256 mismatch: $GOT != $VENDOR_SHA256" >&2
            exit 1
        fi
    fi
    if [ -n "${FSCK_EROFS:-}" ]; then FS=$FSCK_EROFS; else FS=$(command -v fsck.erofs || true); fi
    [ -n "$FS" ] && [ -x "$FS" ] || { echo "hidl-closure: fsck.erofs is required for --vendor-img (or set FSCK_EROFS)" >&2; exit 2; }
    TMP=$(mktemp -d "${TMPDIR:-/tmp}/hidl-closure.XXXXXX")
    VENDOR_TREE="$TMP/vendor"
    mkdir -p "$VENDOR_TREE"
    "$FS" --extract="$VENDOR_TREE" "$VENDOR_IMG" >/dev/null 2>&1 || {
        echo "hidl-closure: fsck.erofs could not extract $VENDOR_IMG" >&2; exit 2; }
fi
[ -n "$VENDOR_TREE" ] || { echo "hidl-closure: --vendor-tree DIR or --vendor-img IMG is required" >&2; exit 2; }
[ -d "$VENDOR_TREE" ] || { echo "hidl-closure: vendor tree not found: $VENDOR_TREE" >&2; exit 2; }
[ -d "$SYSTEM_LIB64" ] || { echo "hidl-closure: system lib64 directory not found: $SYSTEM_LIB64" >&2; exit 2; }
[ -d "$SYSTEM_LIB" ] || { echo "hidl-closure: system lib directory not found: $SYSTEM_LIB" >&2; exit 2; }

export HIDL_ROOT="$ROOT" HIDL_MANIFEST="$MANIFEST" HIDL_LIBS="$LIBS"
export HIDL_VENDOR="$VENDOR_TREE" HIDL_SYS64="$SYSTEM_LIB64" HIDL_SYS32="$SYSTEM_LIB"
export HIDL_SYSEXT64="$SYSEXT_LIB64" HIDL_SYSEXT32="$SYSEXT_LIB"
export HIDL_APEX64="$APEX_LIB64" HIDL_APEX32="$APEX_LIB"
export HIDL_JSON="$JSON_OUT"

python3 "$ROOT/tools/audit/hidl-closure.py"
exit $?
