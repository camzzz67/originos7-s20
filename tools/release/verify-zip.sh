#!/usr/bin/env bash
# verify-zip.sh - refuse a zip that does not match what the documentation says.
#
# It reads the zip and the two docs. It never writes to a device, and it writes
# only the file given by --env-out.
#
# Usage:
#   tools/release/verify-zip.sh out/OriginOS7-S20.zip
#   tools/release/verify-zip.sh out/OriginOS7-S20.zip --announced-size 7607892514
#   tools/release/verify-zip.sh out/OriginOS7-S20.zip --announced-sha256 <hex>
#   bash tools/release/verify-zip.sh --streaming [ZIP_OR_URL]
#
# The announcement is --announced-size / --announced-sha256 when given, else
# the numbers in docs/ZIP.txt, the file the build writes. The zip must match
# them exactly. No recorded number means no publication: pass the two options
# for a fresh build.
#
# Streaming mode: add --streaming [ZIP_OR_URL] to check the zip over HTTP Range
# or a local file with no fsck.erofs, using tools/audit/stream-verify.py. The
# announcement comes from --announced-size/--announced-sha256, else docs/ZIP.txt;
# when no zip is given, the url: line of docs/ZIP.txt is used. It writes nothing
# to disk and exits 3 PARTIAL (EROFS trees, check_content, check_libraries and
# check_properties are skipped).
#
# Exit code: 0 PASS, 1 REFUS, 2 bad usage, 3 PARTIAL (streaming mode).

set -uo pipefail

ZIP=""
ASIZE=""
ASHA=""
AMDS=""
STREAM=0
ENV_OUT="out/verify.env"
ROOT=$(cd "$(dirname "$0")/../.." && pwd)

usage() { sed -n '2,26p' "$0"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --announced-size)   ASIZE=${2:-}; shift 2 ;;
    --announced-sha256) ASHA=${2:-}; shift 2 ;;
    --announced-md5)    AMDS=${2:-}; shift 2 ;;
    --env-out)          ENV_OUT=${2:-}; shift 2 ;;
    --root)             ROOT=${2:-}; shift 2 ;;
    --streaming)        STREAM=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) if [ -z "$ZIP" ]; then ZIP=$1; shift; else
         echo "verify-zip.sh: unexpected argument: $1"; usage; exit 2
       fi ;;
  esac
done

if [ "$STREAM" = 1 ]; then
  DOC_SIZE="" DOC_SHA="" DOC_MD5="" DOC_URL=""
  DOC_OVERRIDE=0
  [ -n "$ASIZE" ] || [ -n "$ASHA" ] && DOC_OVERRIDE=1
  ZIPTXT=$ROOT/docs/ZIP.txt
  if [ -f "$ZIPTXT" ]; then
    DOC_SIZE=$(awk '/^size:[[:space:]]*[0-9]+$/ {print $2; exit}' "$ZIPTXT")
    DOC_SHA=$(awk '/^sha256:[[:space:]]*[0-9a-f]+$/ {print $2; exit}' "$ZIPTXT")
    DOC_MD5=$(awk '/^md5:[[:space:]]*[0-9a-f]+$/ {print $2; exit}' "$ZIPTXT")
    DOC_URL=$(awk '/^url:[[:space:]]*http/ {print $2; exit}' "$ZIPTXT")
  fi
  [ -n "$ASIZE" ] || ASIZE=$DOC_SIZE
  [ -n "$ASHA" ] || ASHA=$DOC_SHA
  [ -n "$AMDS" ] || [ "$DOC_OVERRIDE" = 1 ] || AMDS=$DOC_MD5
  [ -z "$ZIP" ] && ZIP=$DOC_URL
  if [ -z "$ZIP" ]; then
    echo "verify-zip.sh: streaming mode needs a zip, a URL, or a url: line in docs/ZIP.txt" >&2
    exit 2
  fi
  ARGS=("$ZIP" --device "${STREAM_DEVICE:-S20}"
        --conf "${STREAM_CONF:-$ROOT/tools/audit/devices.conf}" --repo-dir "$ROOT")
  [ -n "$ASIZE" ] && ARGS+=(--size "$ASIZE")
  [ -n "$ASHA" ] && ARGS+=(--sha256 "$ASHA")
  [ -n "$AMDS" ] && ARGS+=(--md5 "$AMDS")
  python3 "$ROOT/tools/audit/stream-verify.py" "${ARGS[@]}"
  exit $?
fi

[ -n "$ZIP" ] || { usage; exit 2; }
[ -f "$ZIP" ] || { echo "verify-zip.sh: no such file: $ZIP"; exit 2; }
command -v unzip >/dev/null 2>&1 || { echo "verify-zip.sh: unzip is required"; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "verify-zip.sh: sha256sum is required"; exit 2; }
INSTALL=$ROOT/docs/INSTALL.md
TESTING=$ROOT/docs/TESTING.md
[ -f "$INSTALL" ] || { echo "verify-zip.sh: no file: $INSTALL"; exit 2; }
[ -f "$TESTING" ] || { echo "verify-zip.sh: no file: $TESTING"; exit 2; }

TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT

SUMMARY=${GITHUB_STEP_SUMMARY:-}
note() { [ -n "$SUMMARY" ] && printf '%s\n' "$*" >> "$SUMMARY"; }
ok()   { printf '  [ OK ]  %s\n' "$*"; }
warn() { printf '  [WARN]  %s\n' "$*"; }
bad()  { FAIL=$((FAIL + 1)); printf '  [REFUS] %s\n' "$*"; }
FAIL=0

zsize() {
  unzip -l "$ZIP" 2>/dev/null | awk -v n="$1" '
    $1 ~ /^[0-9]+$/ && $NF == n { print $1; exit }'
}
zcount() {
  unzip -l "$ZIP" 2>/dev/null | awk -v n="$1" '
    $1 ~ /^[0-9]+$/ && $NF == n { c++ } END { print c + 0 }'
}

echo
echo "VERIFY OF $ZIP"
echo

# ------------------------------------------------------------- 1. metadata
echo "1. Metadata that must be in the zip"
# Two ROM installers exist: the old one copies super.img in one piece, the new
# one runs install-logical.sh over the five partition images. The list follows
# the script that ships.
LOGICAL=0
if unzip -p "$ZIP" META-INF/com/google/android/updater-script 2>/dev/null \
   | grep -q 'install-logical.sh' && [ "$(zcount super.img)" = 0 ]; then
  LOGICAL=1
fi
if [ "$LOGICAL" = 1 ]; then
  NEED="images.sha256 FLASH-INFO.txt install-logical.sh system.img system_ext.img product.img vendor.img odm.img boot.img dtbo.img META-INF/com/google/android/updater-script META-INF/com/google/android/update-binary"
  PARTS="system system_ext product vendor odm boot dtbo"
else
  # A package whose update-binary writes only super (the restore package) is
  # not refused for a boot or a dtbo it never writes: the list follows the
  # writes the script really contains.
  UBTXT=$TMP/update-binary.txt
  unzip -p "$ZIP" META-INF/com/google/android/update-binary > "$UBTXT" 2>/dev/null || : > "$UBTXT"
  NEED="images.sha256 FLASH-INFO.txt check-super.sh super.img META-INF/com/google/android/updater-script META-INF/com/google/android/update-binary"
  PARTS="super"
  if grep -q 'of=/dev/block/by-name/boot' "$UBTXT" 2>/dev/null; then
    NEED="$NEED boot.img"; PARTS="$PARTS boot"
  fi
  if grep -q 'of=/dev/block/by-name/dtbo' "$UBTXT" 2>/dev/null; then
    NEED="$NEED dtbo.img"; PARTS="$PARTS dtbo"
  fi
fi
if [ "$LOGICAL" = 1 ] && [ "$(zcount super.img)" != 0 ]; then
  bad "super.img is in the zip: this installer writes no super"
fi
for f in $NEED; do
  c=$(zcount "$f")
  if [ "$c" = 0 ]; then
    bad "missing $f"
    continue
  fi
  [ "$c" -gt 1 ] && bad "$f appears $c times in the zip"
  if [ -n "$(zsize "$f")" ]; then
    ok "$f present ($(zsize "$f") bytes)"
  else
    bad "$f is empty"
  fi
done

# The installer of the zip must be our shell script (assets/update-binary),
# never the edify installer of another ROM: the v4 zip carried the ArtisanROM
# one and failed on the phone in /tmp (docs/DEFECT-V4-INSTALLER.md).
UBTXT=$TMP/update-binary.txt
unzip -p "$ZIP" META-INF/com/google/android/update-binary > "$UBTXT" 2>/dev/null || : > "$UBTXT"
UB_SZ=$(stat -c%s "$UBTXT" 2>/dev/null || echo 0)
UB_LINE=$(head -n 1 "$UBTXT" 2>/dev/null)
if [ ! -s "$UBTXT" ]; then
  bad "META-INF/com/google/android/update-binary is missing or empty"
else
  if [ "$UB_LINE" = '#!/sbin/sh' ]; then
    ok "update-binary starts with #!/sbin/sh"
  else
    bad "update-binary starts with '$UB_LINE', not '#!/sbin/sh': it is not our shell installer"
  fi
  if grep -qF 'install-logical.sh' "$UBTXT"; then
    ok "update-binary calls install-logical.sh"
  else
    bad "update-binary does not call install-logical.sh: it is not our installer"
  fi
  if [ "$UB_SZ" -lt 10000 ]; then
    ok "update-binary is $UB_SZ bytes, under 10 000"
  else
    bad "update-binary is $UB_SZ bytes, 10 000 or more: it is not our shell installer"
  fi
fi
US=$TMP/updater-script.txt
unzip -p "$ZIP" META-INF/com/google/android/updater-script > "$US" 2>/dev/null || : > "$US"
if grep -Eq 'package_extract_file[[:space:]]*\([^)]*super\.img' "$US"; then
  bad "updater-script has package_extract_file for super.img: TWRP would extract it in /tmp"
else
  ok "updater-script has no package_extract_file for super.img"
fi

# ------------------------------------------- 2. sizes and hashes in images.sha256
echo
echo "2. images.sha256 against the files in the zip"
SUM=$TMP/images.sha256
if unzip -p "$ZIP" images.sha256 > "$SUM" 2>/dev/null && [ -s "$SUM" ]; then
  n_lines=0
  while read -r sha sz name; do
    [ -n "${name:-}" ] || continue
    zs=$(zsize "$name")
    if [ -z "$zs" ]; then
      warn "images.sha256 lists $name, the zip holds no such file (audit-zip.sh warns too)"
      continue
    fi
    n_lines=$((n_lines + 1))
    if [ "$sz" != "$zs" ]; then
      bad "images.sha256 says $name is $sz bytes, the zip holds $zs bytes"
    fi
    real=$(unzip -p "$ZIP" "$name" | sha256sum | cut -d' ' -f1)
    if [ "$real" = "$sha" ]; then
      ok "sha256 of $name matches images.sha256"
    else
      bad "sha256 of $name is $real, images.sha256 says $sha"
    fi
  done < "$SUM"
  [ "$n_lines" -gt 0 ] || bad "images.sha256 names no file that is in the zip"
else
  bad "cannot read images.sha256"
fi

# ------------------------------------------------------- 3. FLASH-INFO.txt
echo
echo "3. FLASH-INFO.txt against the files in the zip"
FI=$TMP/flash-info.txt
if unzip -p "$ZIP" FLASH-INFO.txt > "$FI" 2>/dev/null && [ -s "$FI" ]; then
  seen=0
  want=0
  for n in $PARTS; do
    s=$(awk -v n="$n" '$1 == n && $NF == "bytes" { print $(NF - 1); exit }' "$FI")
    if [ -z "$s" ]; then
      bad "FLASH-INFO.txt has no size line for $n"
      continue
    fi
    seen=$((seen + 1))
    want=$((want + 1))
    zs=$(zsize "$n.img")
    if [ "$s" = "$zs" ]; then
      ok "FLASH-INFO.txt: $n is $s bytes, as in the zip"
    else
      bad "FLASH-INFO.txt says $n is $s bytes, the zip holds $zs bytes"
    fi
  done
  [ "$seen" = "$want" ] && [ "$seen" -gt 0 ] \
    || bad "FLASH-INFO.txt does not describe every partition image ($want expected, $seen seen)"
else
  bad "cannot read FLASH-INFO.txt"
fi

# ------------------------------------------- 4. the recorded numbers of the build
echo
echo "4. Numbers recorded by the build (docs/ZIP.txt)"
# One record, written by tools/release/update-docs.sh. The guides carry no
# size and no hash: four copies of one number go stale in three places.
ZIPTXT=$ROOT/docs/ZIP.txt
doc_size=""; doc_sha=""
if [ -f "$ZIPTXT" ]; then
  doc_size=$(sed -n 's/^size: *\([0-9]\{1,\}\)$/\1/p' "$ZIPTXT" | head -1)
  doc_sha=$(sed -n 's/^sha256: *\([0-9a-f]\{64\}\)$/\1/p' "$ZIPTXT" | head -1)
fi
if [ -n "$doc_size" ]; then
  ok "docs/ZIP.txt records $doc_size bytes"
else
  warn "docs/ZIP.txt records no size: no build has run in this copy"
fi
if [ -n "$doc_sha" ]; then
  ok "docs/ZIP.txt records sha256 $doc_sha"
else
  warn "docs/ZIP.txt records no sha256: no build has run in this copy"
fi

SIZE=$(stat -c%s "$ZIP" 2>/dev/null || echo 0)
SHA=$(sha256sum "$ZIP" | cut -d' ' -f1)
printf '  zip %s bytes, sha256 %s\n' "$SIZE" "$SHA"

if [ -n "$ASIZE" ]; then SRC_SIZE="--announced-size"; WANT_SIZE=$ASIZE; else SRC_SIZE="docs/ZIP.txt"; WANT_SIZE=$doc_size; fi
if [ -n "$ASHA" ]; then SRC_SHA="--announced-sha256"; WANT_SHA=$ASHA; else SRC_SHA="docs/ZIP.txt"; WANT_SHA=$doc_sha; fi

case "$WANT_SIZE" in
  ''|*[!0-9]*) bad "no announced size to compare with"; WANT_SIZE="" ;;
esac
case "$WANT_SHA" in
  ''|*[!0-9a-f]*) bad "no announced SHA256 to compare with"; WANT_SHA="" ;;
  *) [ ${#WANT_SHA} = 64 ] || { bad "the announced SHA256 is not 64 hex characters"; WANT_SHA=""; } ;;
esac

echo
echo "5. The zip against the announcement"
if [ -n "$WANT_SIZE" ]; then
  if [ "$SIZE" = "$WANT_SIZE" ]; then
    ok "size: $SIZE bytes, as announced by $SRC_SIZE"
  else
    if [ "$SIZE" -gt "$WANT_SIZE" ]; then d=$((SIZE - WANT_SIZE)); else d=$((WANT_SIZE - SIZE)); fi
    bad "size: $SRC_SIZE announces $WANT_SIZE bytes, the zip is $SIZE bytes ($d bytes differ)"
    note ""
    note "**REFUS - the announcement does not match the zip**"
    note ""
    note "- announced by \`$SRC_SIZE\`: **$WANT_SIZE bytes**"
    note "- real file: **$SIZE bytes**"
    note "- difference: **$d bytes**"
    note ""
    note "Nothing is published. If this zip is the right build, read"
    note "\`reports/last-run.md\`, then run the workflow again with"
    note "\`announced_size=$SIZE\` and \`announced_sha256=$SHA\`."
  fi
fi
if [ -n "$WANT_SHA" ]; then
  if [ "$SHA" = "$WANT_SHA" ]; then
    ok "sha256: $SHA, as announced by $SRC_SHA"
  else
    bad "sha256: $SRC_SHA announces $WANT_SHA, the file is $SHA"
    note ""
    note "**REFUS - the announced SHA256 does not match the file**"
    note ""
    note "- announced: \`$WANT_SHA\`"
    note "- real file: \`$SHA\`"
  fi
fi

echo
if [ "$FAIL" -gt 0 ]; then
  echo "VERIFY: REFUS - $FAIL blocking problem(s). Do not publish this zip."
  note ""
  note "VERIFY: REFUS - $FAIL blocking problem(s). Nothing is published."
  exit 1
fi
echo "VERIFY: PASS - the zip, its metadata and the announcement agree"
note ""
note "VERIFY: PASS - metadata, size and SHA256 agree with the announcement."
mkdir -p "$(dirname "$ENV_OUT")"
printf 'SIZE=%s\nSHA256=%s\n' "$SIZE" "$SHA" > "$ENV_OUT"
exit 0
