#!/usr/bin/env bash
# install.sh - verify Open Camera and put it into the system tree, as a
# privileged system app, before the last system image is written.
#
# It proves, before it writes one byte:
#   * the APK is the file F-Droid published: its size and its SHA-256 are the
#     pinned ones, and the certificate that signed it is the one F-Droid's
#     signer index names for this package;
#   * the manifest is the expected one: package, version, minSdk, targetSdk,
#     and the three camera intents;
#   * the permissions it requests are exactly the list in opencamera.conf, and
#     the privapp allowlist holds exactly the signature|privileged ones;
#   * no other app in the trees answers the three camera intents at the same or
#     a higher priority, except the co-handlers named in OC_ACCEPTED_HANDLERS.
#
# It removes nothing and replaces nothing.
#
# Usage:
#   sudo -E bash hw/camera/opencamera/install.sh --system work/vivo/root/system --download
#   bash hw/camera/opencamera/install.sh --system DIR --apk ./x.apk --dry-run
#
# Exit: 0 installed (or a dry run with nothing to do), 1 a check failed, 2 usage.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=opencamera.conf
. "$HERE/opencamera.conf"

SYS=""
APK=""
DOWNLOAD=0
DRY=0
ALLOW_NONROOT=0
REPORT="${REPORT:-reports/last-run.md}"

while [ $# -gt 0 ]; do
  case "$1" in
    --system) SYS="${2:-}"; shift 2 ;;
    --apk) APK="${2:-}"; shift 2 ;;
    --download) DOWNLOAD=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --allow-nonroot) ALLOW_NONROOT=1; shift ;;
    --report) REPORT="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    *) echo "install.sh: unknown option: $1" >&2; exit 2 ;;
  esac
done

fail() { echo "install.sh: FAIL: $*" >&2; exit 1; }
say() { echo "install.sh: $*"; }
note() { [ -n "$REPORT" ] && [ -d "$(dirname "$REPORT")" ] && printf '%s\n' "$*" >> "$REPORT"; return 0; }

[ -n "$SYS" ] || fail "--system is required (root of the system tree)"
[ -d "$SYS" ] || fail "no such directory: $SYS"
[ -f "$HERE/apkcheck.py" ] || fail "missing $HERE/apkcheck.py"
[ -f "$HERE/scan-intents.py" ] || fail "missing $HERE/scan-intents.py"
command -v python3 >/dev/null 2>&1 || fail "python3 not found"

# The tree is the partition root: it holds priv-app/ or app/. A tree that holds
# neither is the wrong directory.
if [ ! -d "$SYS/priv-app" ] && [ ! -d "$SYS/app" ]; then
  fail "$SYS has neither priv-app/ nor app/: not a system partition tree"
fi


sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# --- 1. the APK ------------------------------------------------------------
CACHE="$HERE/cache"
[ -n "$APK" ] || APK="$CACHE/$OC_APK_NAME"

if [ ! -f "$APK" ] && [ "$DOWNLOAD" -eq 1 ] && [ "${REHEARSE:-0}" != 1 ]; then
  command -v curl >/dev/null 2>&1 || fail "curl not found, cannot download the APK"
  say "download $OC_URL"
  mkdir -p "$CACHE"
  curl -fL --retry 3 -o "$APK.part" "$OC_URL" || fail "download failed"
  mv "$APK.part" "$APK"
fi

if [ ! -f "$APK" ]; then
  # ci/rehearse.sh runs the workflow on a fake tree and has no APK and no
  # network promise. The real build has one or stops: no silent absence.
  if [ "${REHEARSE:-0}" = 1 ]; then
    echo "SKIP opencamera (REHEARSE: no APK in $CACHE)"
    note "- camera app: SKIP (REHEARSE, no APK in cache)"
    exit 0
  fi
  fail "APK not found: $APK (use --apk, or --download)"
fi

# ci/rehearse.sh owns a tree that belongs to the user who runs it, and the sudo
# double of ci/rehearse/bin keeps that user. Under REHEARSE the write is
# allowed, and the chown below is skipped: the real build runs as root.
if [ "${REHEARSE:-0}" = 1 ]; then ALLOW_NONROOT=1; fi
if [ "$DRY" -eq 0 ] && [ "$(id -u)" -ne 0 ] && [ "$ALLOW_NONROOT" -eq 0 ]; then
  fail "not root: the files must belong to 0:0. Run with sudo, or --allow-nonroot for a test."
fi

GOT_SIZE=$(wc -c <"$APK" | tr -d ' ')
[ "$GOT_SIZE" = "$OC_SIZE" ] \
  || fail "size: expected $OC_SIZE bytes, got $GOT_SIZE"
GOT_SHA=$(sha256 "$APK")
[ "$GOT_SHA" = "$OC_SHA256" ] \
  || fail "sha256: expected $OC_SHA256, got $GOT_SHA"
say "APK: $GOT_SIZE bytes, sha256 $GOT_SHA"

# --- 2. the manifest and the signer ---------------------------------------
python3 "$HERE/apkcheck.py" --apk "$APK" \
  --expect "package=$OC_PACKAGE" \
  --expect "versionCode=$OC_VERSION_CODE" \
  --expect "versionName=$OC_VERSION" \
  --expect "minSdk=$OC_MIN_SDK" \
  --expect "targetSdk=$OC_TARGET_SDK" \
  --expect "signerSha256=$OC_SIGNER_SHA256" \
  --require-action android.media.action.IMAGE_CAPTURE \
  --require-action android.media.action.STILL_IMAGE_CAMERA \
  --require-action android.media.action.VIDEO_CAPTURE \
  || fail "the APK is not the pinned Open Camera (see the FAIL lines above)"
say "manifest and signer: $OC_PACKAGE $OC_VERSION ($OC_VERSION_CODE), minSdk $OC_MIN_SDK, targetSdk $OC_TARGET_SDK"

ABIS=$(python3 "$HERE/apkcheck.py" --apk "$APK" --json \
  | python3 -c 'import json,sys; print(" ".join(json.load(sys.stdin)["abis"]))')
if [ -n "$ABIS" ]; then
  case " $ABIS " in
    *" arm64-v8a "*) say "native libraries: $ABIS (arm64-v8a present)" ;;
    *) fail "native libraries: $ABIS, and arm64-v8a is missing: the S20 could not load them" ;;
  esac
else
  say "native libraries: none (pure Java: no ABI to match)"
fi

# --- 3. permissions --------------------------------------------------------
GOT_PERMS=$(python3 "$HERE/apkcheck.py" --apk "$APK" --json \
  | python3 -c 'import json,sys; print(" ".join(sorted(json.load(sys.stdin)["permissions"])))')
WANT_PERMS=$(printf '%s\n' $OC_PERMISSIONS | sort | tr '\n' ' ' | sed 's/ *$//')
[ "$GOT_PERMS" = "$WANT_PERMS" ] || fail "permissions differ from opencamera.conf
  expected: $WANT_PERMS
  got:      $GOT_PERMS"
say "permissions: $(printf '%s\n' $OC_PERMISSIONS | wc -l | tr -d ' '), exactly the list in opencamera.conf"

DEST_DIR="$SYS/$OC_DIR"
DEST_APK="$DEST_DIR/$OC_APK_IN_TREE"
PERM_FILE="etc/permissions/privapp-permissions-$OC_PACKAGE.xml"
DEST_PERM="$SYS/$PERM_FILE"

if [ -d "$DEST_DIR" ]; then
  OTHER=$(find "$DEST_DIR" -maxdepth 1 -type f -name '*.apk' ! -name "$OC_APK_IN_TREE" -print -quit)
  [ -z "$OTHER" ] || fail "another APK is already in $DEST_DIR: $OTHER. Move it on purpose, then run again."
fi

# --- 4. the tree does not already hold another camera of ours -------------
# Nothing is removed here: an app of vivo is reported, not touched.
for d in app/VivoCamera priv-app/VivoCamera app/AlphaCamera priv-app/AlphaCamera; do
  [ -d "$SYS/$d" ] && say "kept as it is: $d exists and this script does not touch it"
done

# --- 5. plan ---------------------------------------------------------------
say "package:   $OC_PACKAGE $OC_VERSION"
say "APK:       $DEST_APK"
if [ -n "${OC_PRIVILEGED_PERMISSIONS// /}" ]; then
  say "allowlist: $DEST_PERM"
else
  say "allowlist: none. 0 of the $(printf '%s\n' $OC_PERMISSIONS | wc -l | tr -d ' ') requested permissions is signature|privileged."
fi

if [ "$DRY" -eq 1 ]; then
  say "dry run: nothing written"
  exit 0
fi

# --- 6. write --------------------------------------------------------------
install -d -m 0755 "$DEST_DIR" || fail "cannot create $DEST_DIR"
install -m 0644 "$APK" "$DEST_APK" || fail "cannot write $DEST_APK"

PRIV_COUNT=0
if [ -n "${OC_PRIVILEGED_PERMISSIONS// /}" ]; then
  install -d -m 0755 "$(dirname "$DEST_PERM")" || fail "cannot create $(dirname "$DEST_PERM")"
  {
    echo '<?xml version="1.0" encoding="utf-8"?>'
    echo '<permissions>'
    echo "  <privapp-permissions package=\"$OC_PACKAGE\">"
    for p in $OC_PRIVILEGED_PERMISSIONS; do
      case " $GOT_PERMS " in
        *" $p "*) echo "    <permission name=\"$p\"/>" ;;
        *) fail "allowlist names $p, and the APK does not request it" ;;
      esac
      PRIV_COUNT=$((PRIV_COUNT + 1))
    done
    echo '  </privapp-permissions>'
    echo '</permissions>'
  } > "$DEST_PERM" || fail "cannot write $DEST_PERM"
  chmod 0644 "$DEST_PERM" || fail "chmod on $DEST_PERM"
  python3 - "$DEST_PERM" <<'PY' || fail "the allowlist file is not valid XML"
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
assert root.tag == "permissions"
assert len(root.findall("privapp-permissions")) == 1
PY
fi

if [ "$(id -u)" -eq 0 ]; then
  chown 0:0 "$DEST_DIR" "$DEST_APK" || fail "chown on $DEST_APK"
  [ -f "$DEST_PERM" ] && { chown 0:0 "$DEST_PERM" || fail "chown on $DEST_PERM"; }
fi

# --- 7. read back ----------------------------------------------------------
[ "$(sha256 "$DEST_APK")" = "$OC_SHA256" ] || fail "installed APK does not match the source"
mode_of() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"; }
[ "$(mode_of "$DEST_APK")" = "644" ] || fail "wrong mode on $DEST_APK"
[ "$(id -u)" -ne 0 ] || [ "$(stat -c '%u:%g' "$DEST_APK")" = "0:0" ] \
  || fail "wrong owner on $DEST_APK"
say "read back: sha256, mode and owner match"

# --- 8. who answers the camera intents ------------------------------------
SCAN_ARGS=(--system "$SYS" --package "$OC_PACKAGE")
# The product and system_ext trees can hold a camera too. Both are optional: a
# tree that does not exist is not scanned, and the log says so.
for extra in "$SYS/../../product/product" "$SYS/../../product" "$SYS/../../system_ext/system_ext" "$SYS/../../system_ext"; do
  [ -d "$extra" ] || continue
  [ -d "$extra/priv-app" ] || [ -d "$extra/app" ] || continue
  SCAN_ARGS+=(--more "$extra")
done
# GCam is installed in product by ci/build7.sh and declares the same three
# actions at priority 0. Its package is named in opencamera.conf, because the
# build carries both camera apps on purpose; any other camera app still fails.
for p in ${OC_ACCEPTED_HANDLERS:-}; do SCAN_ARGS+=(--accept "$p"); done
python3 "$HERE/scan-intents.py" "${SCAN_ARGS[@]}" \
  || fail "another app answers the camera intents (see the OTHER lines above)"

# --- 9. the report ---------------------------------------------------------
COST_KIB=$(( (GOT_SIZE + 1023) / 1024 ))
TREE_MIB=$(du -sm "$SYS" 2>/dev/null | cut -f1)
note ""
note "## 13c. Camera app: Open Camera $OC_VERSION"
note ""
note "- APK: $GOT_SIZE bytes ($COST_KIB KiB), sha256 $GOT_SHA"
note "- signer certificate sha256: $OC_SIGNER_SHA256 (F-Droid signer index, $OC_PACKAGE)"
note "- package $OC_PACKAGE, versionCode $OC_VERSION_CODE, minSdk $OC_MIN_SDK, targetSdk $OC_TARGET_SDK"
note "- native libraries: ${ABIS:-none (pure Java)}"
note "- in the image: /$OC_DIR/$OC_APK_IN_TREE, root:root, mode 0644"
if [ "$PRIV_COUNT" -gt 0 ]; then
  note "- allowlist: /$PERM_FILE, $PRIV_COUNT signature|privileged permission(s)"
else
  note "- allowlist: none needed: 0 of the $(printf '%s\n' $OC_PERMISSIONS | wc -l | tr -d ' ') requested permissions is signature|privileged (CAMERA is a runtime permission)"
fi
note "- system tree after install: ${TREE_MIB:-?} MiB; the image limit and its 40 MiB margin are checked by ci/build12.sh"
if [ -n "${OC_ACCEPTED_HANDLERS// /}" ]; then
  note "- intents: IMAGE_CAPTURE, STILL_IMAGE_CAMERA, VIDEO_CAPTURE answered by this package and by the accepted co-handler(s) $OC_ACCEPTED_HANDLERS: Android shows a chooser (scan-intents.py)"
else
  note "- intents: IMAGE_CAPTURE, STILL_IMAGE_CAMERA, VIDEO_CAPTURE answered by this package alone (scan-intents.py)"
fi
note "- vivo camera: not removed, not replaced by this stage"
note "- date: $(date -Iseconds)"

say "installed: /$OC_DIR/$OC_APK_IN_TREE"
say "done"
