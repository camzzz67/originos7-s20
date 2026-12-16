#!/bin/sh
# apply-sk-dup-shim.sh - add the libsk_dup_compat.so shim to a vendor tree.
#
# ColorOS 16 vendor has no libcrypto.so/libssl.so; wpa_supplicant needs the
# legacy OpenSSL sk_dup symbol while the system libcrypto.so (OpenSSL 3) only
# exports OPENSSL_sk_dup.  This script installs the small AArch64 shim and adds
# it as a DIRECT DT_NEEDED of bin/hw/wpa_supplicant, so the binary's own
# undefined sk_dup resolves from its direct dependency and never depends on
# the scope of a transitive library.  libucsengine.so and all other vendor
# libraries stay untouched.
#
# Usage:
#   sh hw/vendor/sk-dup-shim/apply-sk-dup-shim.sh --tree VENDOR_TREE
#   sh hw/vendor/sk-dup-shim/apply-sk-dup-shim.sh --tree VENDOR_TREE --check
# Env: PATCHELF=/path/to/patchelf (default: patchelf in PATH)

set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SHIM="$HERE/libsk_dup_compat.so"
SHIM_NAME=libsk_dup_compat.so
SHIM_SHA=53fa8ff33ff6546879be0b02ce51a966b8561234f46b66e133b42ea46b9283e2
UCS_ORIG_SHA=b9cc1c308003621520cd085057ecb8fd54cdc91601c0f2217fd2b7649de93dc5
WPA_ORIG_SHA=d6cb6c9d2e070fabc1801dd94d7876e7b2271e5c2a00db8700650223156b26ab
WPA_PATCHED_SHA=6678615802bea91b4baaf5a183df0fa0916d0de326c1cc42f072709f92020d39
TREE=""
MODE=apply
while [ "$#" -gt 0 ]; do
  case "$1" in
    --tree) TREE=${2:-}; shift 2 ;;
    --check) MODE=check; shift ;;
    --patchelf) PATCHELF=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "apply-sk-dup-shim: unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$TREE" ] || { echo "apply-sk-dup-shim: --tree DIR is required" >&2; exit 2; }
[ -d "$TREE/lib64" ] || { echo "apply-sk-dup-shim: no lib64 in $TREE" >&2; exit 2; }
[ -f "$TREE/bin/hw/wpa_supplicant" ] || { echo "apply-sk-dup-shim: no wpa_supplicant in $TREE" >&2; exit 2; }
PATCHELF=${PATCHELF:-patchelf}

check_tree() {
  SHIM_DEST="$TREE/lib64/$SHIM_NAME"
  UCS="$TREE/lib64/libucsengine.so"
  WPA="$TREE/bin/hw/wpa_supplicant"
  [ -f "$SHIM_DEST" ] || { echo "FAIL: $SHIM_DEST missing" >&2; return 1; }
  got=$(sha256sum "$SHIM_DEST" | awk '{print $1}')
  [ "$got" = "$SHIM_SHA" ] || { echo "FAIL: shim sha256 $got != $SHIM_SHA" >&2; return 1; }
  readelf -W -h "$SHIM_DEST" | grep -q 'Machine:.*AArch64' || { echo "FAIL: shim is not AArch64" >&2; return 1; }
  readelf -W -d "$SHIM_DEST" | grep -q 'Shared library: \[libcrypto.so\]' || { echo "FAIL: shim lacks NEEDED libcrypto.so" >&2; return 1; }
  readelf -W -d "$SHIM_DEST" | grep -q 'Library soname: \[libsk_dup_compat.so\]' || { echo "FAIL: shim SONAME wrong" >&2; return 1; }
  readelf -W --dyn-syms "$SHIM_DEST" | grep -Eq ' FUNC +GLOBAL +DEFAULT +[0-9]+ sk_dup$' || { echo "FAIL: shim does not export sk_dup" >&2; return 1; }
  readelf -W --dyn-syms "$SHIM_DEST" | grep -Eq ' UND OPENSSL_sk_dup$' || { echo "FAIL: shim does not import OPENSSL_sk_dup" >&2; return 1; }
  [ -f "$UCS" ] || { echo "FAIL: $UCS missing" >&2; return 1; }
  got=$(sha256sum "$UCS" | awk '{print $1}')
  [ "$got" = "$UCS_ORIG_SHA" ] || { echo "FAIL: libucsengine.so was modified (sha256 $got != original $UCS_ORIG_SHA)" >&2; return 1; }
  if readelf -W -d "$UCS" | grep -q 'Shared library: \[libsk_dup_compat.so\]'; then
    echo "FAIL: libucsengine.so still has NEEDED libsk_dup_compat.so" >&2; return 1
  fi
  [ -x "$WPA" ] || { echo "FAIL: wpa_supplicant is not executable" >&2; return 1; }
  readelf -W -h "$WPA" | grep -q 'Machine:.*AArch64' || { echo "FAIL: wpa_supplicant is not AArch64" >&2; return 1; }
  got=$(sha256sum "$WPA" | awk '{print $1}')
  [ "$got" = "$WPA_PATCHED_SHA" ] || { echo "FAIL: wpa_supplicant sha256 $got != patched $WPA_PATCHED_SHA" >&2; return 1; }
  readelf -W -d "$WPA" | grep -q "Shared library: \[$SHIM_NAME\]" || { echo "FAIL: wpa_supplicant lacks direct NEEDED $SHIM_NAME" >&2; return 1; }
  readelf -W -d "$WPA" | grep -q 'Shared library: \[libucsengine.so\]' || { echo "FAIL: wpa_supplicant no longer needs libucsengine.so" >&2; return 1; }
  readelf -W --dyn-syms "$WPA" | grep -Eq ' FUNC +GLOBAL +DEFAULT +UND +sk_dup$' || { echo "FAIL: wpa_supplicant lost its undefined sk_dup" >&2; return 1; }
  echo "OK: $SHIM_DEST ($SHIM_SHA)"
  echo "OK: $WPA direct NEEDED $SHIM_NAME ($WPA_PATCHED_SHA)"
  echo "OK: $UCS unchanged ($UCS_ORIG_SHA)"
}

if [ "$MODE" = check ]; then
  check_tree
  exit $?
fi

SHIM_DEST="$TREE/lib64/$SHIM_NAME"
if [ ! -f "$SHIM_DEST" ] || [ "$(sha256sum "$SHIM_DEST" | awk '{print $1}')" != "$SHIM_SHA" ]; then
  cp "$SHIM" "$SHIM_DEST"
fi
chmod 0644 "$SHIM_DEST"
UCS="$TREE/lib64/libucsengine.so"
if [ -f "$UCS" ] && [ "$(sha256sum "$UCS" | awk '{print $1}')" != "$UCS_ORIG_SHA" ]; then
  echo "apply-sk-dup-shim: unexpected libucsengine.so sha256; restore the original first" >&2
  exit 1
fi
WPA="$TREE/bin/hw/wpa_supplicant"
if ! readelf -W -d "$WPA" | grep -q "Shared library: \[$SHIM_NAME\]"; then
  got=$(sha256sum "$WPA" | awk '{print $1}')
  if [ "$got" != "$WPA_ORIG_SHA" ]; then
    echo "apply-sk-dup-shim: unexpected wpa_supplicant sha256 $got (want original $WPA_ORIG_SHA)" >&2
    exit 1
  fi
  command -v "$PATCHELF" >/dev/null 2>&1 || [ -x "$PATCHELF" ] || {
    echo "apply-sk-dup-shim: patchelf is required to add DT_NEEDED (set PATCHELF=/path/to/patchelf)" >&2; exit 2; }
  "$PATCHELF" --add-needed "$SHIM_NAME" "$WPA"
  chmod 0755 "$WPA"
  got=$(sha256sum "$WPA" | awk '{print $1}')
  if [ "$got" != "$WPA_PATCHED_SHA" ]; then
    echo "apply-sk-dup-shim: patched wpa_supplicant sha256 $got != expected $WPA_PATCHED_SHA" >&2
    exit 1
  fi
fi
check_tree
echo "patched vendor tree: $TREE"
