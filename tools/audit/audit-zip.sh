#!/usr/bin/env bash
# audit-zip.sh - judge one TWRP flash zip before it goes on a phone.
#
# It never touches a device. It reads the zip, compares every image with the
# expected size of the S20 partitions, checks the liblp metadata of super.img,
# reads the install script line by line, and refuses any file that can write
# somewhere other than super, boot or dtbo.
#
# Two kinds of zip are read: an edify zip (updater-script with
# package_extract_file) and a shell zip (update-binary is a /sbin/sh script,
# like hw/magisk/zip). The rules are the same for both.
#
# Streaming mode: add --streaming to read a local zip or an HTTP/GoFile URL
# with no local zip and no fsck.erofs. It delegates to
# tools/audit/stream-verify.py and exits 3 PARTIAL when the streaming checks
# pass (EROFS trees/check_content/check_libraries/check_properties skipped).
#
# Exit code: 0 PASS, 1 REFUS, 2 bad usage or unreadable zip, 3 PARTIAL.
#
# Usage:
#   tools/audit/audit-zip.sh OriginOS7-S20.zip
#   tools/audit/audit-zip.sh OriginOS7-S20.zip --deep
#   tools/audit/audit-zip.sh test.zip --device TEST --conf tools/audit/devices.conf
#
# --deep streams super.img once to get its sha256 and the size of its zero
# tail. It reads 9 GiB: keep it for the final check of a release.

set -uo pipefail

DIR=$(cd "$(dirname "$0")" && pwd)
CONF=$DIR/devices.conf
DEVICE=S20
DEEP=0
STREAM=0
ZIP=""

usage() {
  echo "usage: $(basename "$0") <zip-or-url> [--device NAME] [--conf FILE] [--deep] [--streaming]"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --device) DEVICE=${2:-}; shift 2 ;;
    --conf)   CONF=${2:-};   shift 2 ;;
    --deep)   DEEP=1; shift ;;
    --streaming) STREAM=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) if [ -z "$ZIP" ]; then ZIP=$1; shift; else
         echo "audit-zip.sh: unexpected argument: $1"; usage; exit 2
       fi ;;
  esac
done

[ -n "$ZIP" ] || { usage; exit 2; }
[ -f "$CONF" ] || { echo "audit-zip.sh: no device file: $CONF"; exit 2; }
if [ "$STREAM" = 1 ]; then
    python3 "$DIR/stream-verify.py" "$ZIP" --device "$DEVICE" --conf "$CONF" \
        --repo-dir "$(cd "$DIR/../.." && pwd)"
    exit $?
fi
[ -f "$ZIP" ] || { echo "audit-zip.sh: no such file: $ZIP"; exit 2; }
command -v unzip >/dev/null 2>&1 || { echo "audit-zip.sh: unzip is required"; exit 2; }

TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT

getval() {
  awk -v d="$DEVICE" -v k="$1" '
    $1 == d { for (i = 2; i <= NF; i++) {
                split($i, p, "="); if (p[1] == k) { print p[2]; exit } } }
  ' "$CONF"
}

SUPER_MAX=$(getval super)
BOOT_MAX=$(getval boot)
DTBO_MAX=$(getval dtbo)
MINFREE=$(getval min_free)
case "${SUPER_MAX}${BOOT_MAX}${DTBO_MAX}${MINFREE}" in
  ''|*[!0-9]*) echo "audit-zip.sh: device $DEVICE is incomplete in $CONF"; exit 2 ;;
esac

OK=0
WARN=0
FAIL=0
ok()   { OK=$((OK + 1));    printf '  [ OK ]  %s\n' "$*"; }
warn() { WARN=$((WARN + 1)); printf '  [WARN]  %s\n' "$*"; }
bad()  { FAIL=$((FAIL + 1)); printf '  [REFUS] %s\n' "$*"; }

# Size in bytes of one entry of the zip. Empty when the entry is missing.
zsize() {
  unzip -l "$ZIP" 2>/dev/null | awk -v n="$1" '
    $1 ~ /^[0-9]+$/ && $NF == n { print $1; exit }'
}
zcount() {
  unzip -l "$ZIP" 2>/dev/null | awk -v n="$1" '
    $1 ~ /^[0-9]+$/ && $NF == n { c++ } END { print c + 0 }'
}

SUPER_SZ=$(zsize super.img)
BOOT_SZ=$(zsize boot.img)
DTBO_SZ=$(zsize dtbo.img)

echo
echo "AUDIT OF $ZIP"
echo "device $DEVICE: super $SUPER_MAX, boot $BOOT_MAX, dtbo $DTBO_MAX, min free $MINFREE"
echo "zip: $(stat -c%s "$ZIP" 2>/dev/null || echo '?') bytes"

# Two kinds of zip. An edify zip runs updater-script through the updater
# binary. A shell zip runs update-binary directly, like hw/magisk/zip: the
# updater-script is only a stub. The rules below are the same for both: only
# super, boot and dtbo may be written, every write must check its result, the
# size check runs first, and the model is checked.
#
# A base zip (hw/base) is a shell zip that carries vendor.img or odm.img. It
# writes the ArtisanROM hardware layer: boot, dtbo, vendor, odm. It must not
# carry super.img at all: writing the super table is the job of the restore
# zip, not of the base zip.
MODE=edify
UB=$TMP/update-binary
US=$TMP/updater-script
unzip -p "$ZIP" META-INF/com/google/android/update-binary > "$UB" 2>/dev/null || true
unzip -p "$ZIP" META-INF/com/google/android/updater-script > "$US" 2>/dev/null || true
if [ -s "$UB" ] && head -n 1 "$UB" | grep -q '^#!.*sh' \
   && ! grep -q 'package_extract_file' "$US" 2>/dev/null; then
  MODE=shell
fi
# Two kinds of package carry vendor.img: the base package (hw/base) carries
# boot and dtbo too, the vendor package (hw/vendor) carries vendor and,sometimes,
# odm only. The rules differ, so the kind is read from the contents.
BASE=0
VENDOR=0
if [ "$MODE" = shell ] && { [ -n "$(zsize vendor.img)" ] || [ -n "$(zsize odm.img)" ]; }; then
  if [ -n "$(zsize boot.img)" ] || [ -n "$(zsize dtbo.img)" ]; then
    BASE=1
  else
    VENDOR=1
  fi
fi
# Two ROM installers exist: the old one writes super.img in one piece, the new
# one runs install-logical.sh and never opens super. The rules follow the
# installer that ships.
# Two layouts share the installer script: a zip with super.img (the table is
# replaced in one write) and a zip with the five images and no super.img (each
# image is written into the table the phone has). super.img decides which one
# this is, because it is the file the write reads.
LOGICAL=0
if [ "$MODE" = edify ] && grep -q 'install-logical.sh' "$US" 2>/dev/null \
   && [ -z "$(zsize super.img)" ]; then
  LOGICAL=1
fi
if [ "$BASE" = 1 ]; then
  echo "kind: $MODE zip, base package (boot, dtbo, vendor, odm)"
elif [ "$VENDOR" = 1 ]; then
  echo "kind: $MODE zip, vendor package (vendor, odm optional)"
else
  echo "kind: $MODE zip"
fi
echo

# ----------------------------------------------------------------- 1. contents
echo "1. Contents"
if [ "$BASE" = 1 ]; then
  # A base zip carries four images and its own size check. It must not carry
  # super.img: it writes no partition table.
  REQ="boot.img dtbo.img vendor.img odm.img META-INF/com/google/android/updater-script META-INF/com/google/android/update-binary check-base.sh images.sha256 FLASH-INFO.txt"
  if [ -n "$(zsize super.img)" ]; then
    bad "super.img is in the zip: a base package must not write the super table"
  elif [ -n "$(zsize check-super.sh)" ]; then
    bad "check-super.sh is in the zip: a base package uses check-base.sh"
  else
    ok "no super.img and no check-super.sh: this package writes no super table"
  fi
elif [ "$VENDOR" = 1 ]; then
  # A vendor package replaces the hardware layer only. boot, dtbo and super
  # belong to the base package and the ROM zip; it must not carry them.
  REQ="vendor.img META-INF/com/google/android/updater-script META-INF/com/google/android/update-binary check-vendor.sh images.sha256 FLASH-INFO.txt"
  for f in super.img boot.img dtbo.img check-base.sh check-super.sh; do
    [ -n "$(zsize "$f")" ] && bad "$f is in the zip: a vendor package writes vendor and odm only"
  done
  if [ -n "$(zsize odm.img)" ]; then
    ok "odm.img present: the odm partition is replaced too"
  else
    ok "no odm.img: the odm partition is left as it is"
  fi
elif [ "$LOGICAL" = 1 ]; then
  # A ROM zip without super.img writes the five logical partitions through
  # /dev/block/mapper, plus boot and dtbo, and must not carry super.img.
  REQ="system.img system_ext.img product.img vendor.img odm.img install-logical.sh META-INF/com/google/android/updater-script META-INF/com/google/android/update-binary images.sha256 FLASH-INFO.txt"
  [ "$MODE" = edify ] && REQ="$REQ boot.img dtbo.img"
  if [ -n "$(zsize super.img)" ]; then
    bad "super.img is in the zip: this installer writes no super"
  else
    ok "no super.img: the installer writes the five logical partitions in place"
  fi
else
  REQ="super.img META-INF/com/google/android/updater-script META-INF/com/google/android/update-binary check-super.sh images.sha256 FLASH-INFO.txt"
  [ "$MODE" = edify ] && REQ="super.img boot.img dtbo.img $REQ"
fi
for f in $REQ; do
  c=$(zcount "$f")
  if [ "$c" = 0 ]; then
    case "$f" in
      images.sha256|FLASH-INFO.txt) warn "missing $f" ;;
      *) bad "missing $f" ;;
    esac
    continue
  fi
  [ "$c" -gt 1 ] && bad "$f appears $c times in the zip"
  ok "$f present ($(zsize "$f") bytes)"
done

# A shell zip must ship every image its script writes, and only those.
if [ "$MODE" = shell ]; then
  for f in boot.img dtbo.img; do
    part=${f%.img}
    if grep -q "of=/dev/block/by-name/$part" "$UB" 2>/dev/null; then
      [ -n "$(zsize "$f")" ] || bad "$f is written by update-binary but missing from the zip"
    fi
  done
  if [ "$VENDOR" = 1 ]; then
    # vendor is required. odm is optional: the script keeps a write path for
    # it, so only a carried odm.img with no write path is a problem.
    if grep -qE 'of=/dev/block/(by-name|mapper)/vendor' "$UB" 2>/dev/null; then
      [ -n "$(zsize vendor.img)" ] || bad "vendor.img is written by update-binary but missing from the zip"
    else
      bad "update-binary never writes vendor"
    fi
    if [ -n "$(zsize odm.img)" ] \
       && ! grep -qE 'of=/dev/block/(by-name|mapper)/odm' "$UB" 2>/dev/null; then
      bad "odm.img is in the zip but update-binary never writes odm"
    fi
  fi
fi

# A file from the old mechanism means the old writes may come back.
for f in dynamic_partitions_op_list unsparse_super_empty.img super_empty.img; do
  [ -n "$(zsize "$f")" ] && warn "$f is in the zip: the old partition table step may come back"
done

# -------------------------------------------------------------------- 2. sizes
echo
echo "2. Sizes against the $DEVICE partitions"
check_size() { # file max label keep_margin
  local n=$1 max=$2 label=$3 margin=$4 sz
  sz=$(zsize "$n")
  [ -n "$sz" ] || return 0
  if [ "$sz" -gt "$max" ]; then
    bad "$n is $sz bytes, $label is $max: the write goes past the end of the partition"
  elif [ "$sz" -eq "$max" ]; then
    if [ "$margin" = 1 ]; then
      warn "$n is exactly $label ($max): 0 byte free, the build policy keeps $MINFREE"
    else
      ok "$n fills $label exactly ($max), which is normal for this partition"
    fi
  else
    local free=$((max - sz))
    ok "$n is $sz bytes, fits in $label ($max), $((free / 1048576)) MiB free"
    if [ "$margin" = 1 ] && [ "$free" -lt "$MINFREE" ]; then
      warn "$n leaves $((free / 1048576)) MiB free, the build policy is $((MINFREE / 1048576)) MiB"
    fi
  fi
}
check_size super.img "$SUPER_MAX" "the super partition" 1
check_size boot.img  "$BOOT_MAX"  "the boot partition"  0
check_size dtbo.img  "$DTBO_MAX"  "the dtbo partition"  0

if [ "$LOGICAL" = 1 ]; then
  SUM=0; nimg=0
  for part in system system_ext product vendor odm; do
    sz=$(zsize "$part.img")
    if [ -z "$sz" ]; then
      bad "no $part.img: the installer writes all five logical partitions"
      continue
    fi
    nimg=$((nimg + 1))
    SUM=$(( SUM + (sz + 4095) / 4096 * 4096 ))
  done
  if [ "$nimg" = 5 ]; then
    LIMIT=$(( SUPER_MAX - MINFREE ))
    if [ "$SUM" -gt "$LIMIT" ]; then
      bad "the five images need $SUM bytes; super holds $SUPER_MAX with $MINFREE bytes kept free"
    else
      ok "the five images need $SUM bytes, $(( (SUPER_MAX - SUM) / 1048576 )) MiB free in the super partition"
    fi
  fi
fi

if [ "$BASE" = 1 ] || [ "$VENDOR" = 1 ]; then
  # vendor and odm are dynamic partitions inside super. The size is the one of
  # the table the ROM writes; a phone with another table is refused on the
  # device by check-base.sh or check-vendor.sh, which reads the real size.
  for part in vendor odm; do
    max=$(getval "$part")
    if [ -z "$max" ]; then
      warn "$part.img is written but devices.conf declares no size for $part"
    else
      check_size "$part.img" "$max" "the $part partition" 0
    fi
  done
fi

# ------------------------------------------------------- 3. super.img is raw
echo
if [ "$BASE" = 1 ]; then
  echo "3. Shape of super.img - not checked: a base package carries no super.img"
elif [ "$VENDOR" = 1 ]; then
  echo "3. Shape of super.img - not checked: a vendor package carries no super.img"
else
  echo "3. Shape of super.img"
fi
if [ -n "$SUPER_SZ" ]; then
  unzip -p "$ZIP" super.img 2>/dev/null | head -c 262144 > "$TMP/super.head" || true
  HSZ=$(stat -c%s "$TMP/super.head" 2>/dev/null || echo 0)
  if [ "$HSZ" -lt 8192 ]; then
    bad "cannot read the first 8192 bytes of super.img"
  else
    FIRST=$(od -An -tx1 -v -N 4 "$TMP/super.head" | tr -d ' \n')
    MAGIC=$(od -An -tx1 -v -j 4096 -N 4 "$TMP/super.head" | tr -d ' \n')
    if [ "$FIRST" = 3aff26ed ]; then
      bad "super.img is a sparse image: it cannot be copied straight to a block device"
    else
      ok "super.img is raw (first bytes $FIRST, no sparse header)"
    fi
    if [ "$MAGIC" = 67446c61 ]; then
      ok "liblp geometry magic gDla at offset 4096"
    else
      bad "no liblp geometry at offset 4096 (found '$MAGIC', want 67446c61)"
    fi
    WINDOW=$(od -An -tx1 -v -j 4096 -N 131072 "$TMP/super.head" | tr -d ' \n')
    case "$WINDOW" in
      *30504c41*) ok "liblp metadata header magic found in the metadata area" ;;
      *) warn "no liblp metadata header magic near offset 4096" ;;
    esac
  fi
fi

# ------------------------------------------------------- 4. install script
echo
WDEST=(); WIMG=(); WLINE=()
CK=check-super.sh
if [ "$BASE" = 1 ]; then
  CK=check-base.sh
elif [ "$VENDOR" = 1 ]; then
  CK=check-vendor.sh
fi

if [ "$MODE" = shell ]; then
  echo "4. Install script (shell update-binary)"
  if [ -s "$UB" ]; then
    sed 's/#.*$//' "$UB" > "$TMP/ub.clean"
    CLEAN=$TMP/ub.clean

    for fn in update_dynamic_partitions block_image_update map_partition \
              write_raw_image package_extract_dir erase format mount unmount sideload; do
      ln=$(grep -n -m1 -E "(^|[^A-Za-z0-9_])${fn}[[:space:]]*\(" "$CLEAN" | cut -d: -f1)
      if [ -n "$ln" ]; then
        bad "line $ln calls ${fn}(): this command is refused by the audit"
      fi
    done

    if grep -q 'ro.boot.em.model' "$CLEAN" && grep -q 'ro.product.device' "$CLEAN" \
       && grep -q 'abort' "$CLEAN"; then
      ok "the script checks the model and aborts on another model"
    else
      bad "no model check (ro.boot.em.model and ro.product.device with abort)"
    fi

    first_write=""
    while IFS= read -r line; do
      ln=${line%%:*}
      text=${line#*:}
      of=$(printf '%s\n' "$text" | sed -n "s/.*of=\([^ \"']*\).*/\1/p")
      [ -n "$of" ] || continue
      img=$(printf '%s\n' "$text" | sed -n "s/.*if=\([^ \"']*\).*/\1/p")
      case "$of" in
        /dev/block/by-name/super|/dev/block/by-name/boot|/dev/block/by-name/dtbo)
          if [ "$VENDOR" = 1 ]; then WDEST_KIND=forbidden; else WDEST_KIND=allowed; fi ;;
        /dev/block/by-name/vendor|/dev/block/by-name/odm|/dev/block/mapper/vendor|/dev/block/mapper/odm)
          if [ "$BASE" = 1 ] || [ "$VENDOR" = 1 ]; then WDEST_KIND=allowed; else WDEST_KIND=forbidden; fi ;;
        /dev/block/*)
          WDEST_KIND=forbidden ;;
        /sdcard/*|/external_sd/*|/usb-otg/*|/tmp/*)
          WDEST_KIND=file ;;
        *)
          WDEST_KIND=other ;;
      esac
      case "$WDEST_KIND" in
        allowed)
          [ -z "$first_write" ] && first_write=$ln
          if printf '%s' "$text" | grep -Eq '\|\|[[:space:]]*(abort|exit)'; then
            ok "line $ln writes ${img:-?} to $of, and stops on error"
          else
            bad "line $ln writes ${img:-?} to $of without checking the result"
          fi
          WDEST+=("$of"); WIMG+=("$img"); WLINE+=("$ln")
          ;;
        forbidden)
          if [ "$BASE" = 1 ]; then
            bad "line $ln writes to $of: only boot, dtbo, vendor and odm are allowed in a base package"
          elif [ "$VENDOR" = 1 ]; then
            bad "line $ln writes to $of: only vendor and odm are allowed in a vendor package"
          else
            bad "line $ln writes to $of: only super, boot and dtbo are allowed"
          fi
          WDEST+=("$of"); WIMG+=("$img"); WLINE+=("$ln")
          ;;
        file)
          ok "line $ln writes to $of (backup file, not a device)" ;;
        *)
          warn "line $ln writes to $of (unexpected path)" ;;
      esac
    done < <(grep -n 'of=' "$CLEAN")

    if [ -n "$first_write" ]; then
      if [ "$VENDOR" = 1 ]; then
        bk=$(grep -nE 'if=/dev/block/(mapper|by-name)/vendor' "$CLEAN" | grep 'of=/sdcard/' | head -1 | cut -d: -f1)
        if [ -n "$bk" ] && [ "$bk" -lt "$first_write" ]; then
          ok "vendor backup (line $bk) runs before the first write (line $first_write)"
        else
          warn "no vendor backup before the first write"
        fi
      else
        bk=$(grep -n 'if=/dev/block/by-name/boot' "$CLEAN" | head -1 | cut -d: -f1)
        if [ -n "$bk" ] && [ "$bk" -lt "$first_write" ]; then
          ok "boot backup (line $bk) runs before the first write (line $first_write)"
        else
          warn "no boot backup before the first write"
        fi
      fi
      ck=$(grep -n "$CK" "$CLEAN" | head -1 | cut -d: -f1)
      if [ -n "$ck" ] && [ "$ck" -lt "$first_write" ]; then
        ok "partition size check $CK (line $ck) runs before the first write (line $first_write)"
        grep -q 'E1002' "$CLEAN" && ok "a failed size check aborts the install"
      elif [ -n "$ck" ]; then
        bad "the partition size check (line $ck) runs after the first write (line $first_write)"
      else
        bad "no $CK call: the writes have no size check"
      fi
      rb=$(grep -n 'sha256sum' "$CLEAN" | awk -F: -v w="$first_write" '$1 > w { print $1; exit }')
      if [ -n "$rb" ]; then
        ok "read-back (line $rb) runs after the first write"
      else
        bad "no read-back after the write: a bad write would go unnoticed"
      fi
    else
      bad "the script writes no partition at all"
    fi
  else
    bad "cannot read META-INF/com/google/android/update-binary"
  fi
else
echo "4. Install script"
if unzip -p "$ZIP" META-INF/com/google/android/updater-script > "$US" 2>/dev/null \
   && [ -s "$US" ]; then
  sed 's/#.*$//' "$US" > "$TMP/us.clean"
  CLEAN=$TMP/us.clean

  for fn in update_dynamic_partitions block_image_update map_partition \
            write_raw_image package_extract_dir erase format mount unmount sideload; do
    ln=$(grep -n -m1 -E "(^|[^A-Za-z0-9_])${fn}[[:space:]]*\(" "$CLEAN" | cut -d: -f1)
    if [ -n "$ln" ]; then
      bad "line $ln calls ${fn}(): this command is refused by the audit"
    fi
  done

  first_write=""
  while IFS= read -r line; do
    ln=${line%%:*}
    text=${line#*:}
    dest=$(printf '%s\n' "$text" |
      sed -n 's/.*package_extract_file("[^"]*"[[:space:]]*,[[:space:]]*"\([^"]*\)".*/\1/p')
    [ -n "$dest" ] || continue
    case "$dest" in
      /dev/block/*) [ -z "$first_write" ] && first_write=$ln ;;
    esac
    img=$(printf '%s\n' "$text" | sed -n 's/.*package_extract_file("\([^"]*\)".*/\1/p')
    case "$dest" in
      /dev/block/by-name/boot|/dev/block/by-name/dtbo)
        if printf '%s' "$text" | grep -Eq 'assert[[:space:]]*\(|package_extract_file.*\|\|[[:space:]]*abort'; then
          ok "line $ln writes ${img:-?} to $dest at offset 0, and stops on error"
        else
          bad "line $ln writes ${img:-?} to $dest without checking the result"
        fi
        WDEST+=("$dest"); WIMG+=("$img"); WLINE+=("$ln")
        ;;
      /dev/block/by-name/super)
        if [ "$LOGICAL" = 1 ]; then
          bad "line $ln writes ${img:-?} to super: this installer never writes the table"
        else
          ok "line $ln writes ${img:-?} to $dest at offset 0 (old installer)"
        fi
        WDEST+=("$dest"); WIMG+=("$img"); WLINE+=("$ln")
        ;;
      /tmp/*|/sdcard/*|/external_sd/*|/usb-otg/*)
        ok "line $ln extracts ${img:-?} to $dest (a file, not a device)"
        ;;
      *)
        bad "line $ln writes to $dest: only boot and dtbo may be written directly"
        WDEST+=("$dest"); WIMG+=("$img"); WLINE+=("$ln")
        ;;
    esac
  done < <(grep -n 'package_extract_file' "$CLEAN")

  # The logical installer: the audit reads the script that ships in the zip.
  IL=$TMP/install-logical.sh
  IL_LINE=""
  if [ "$LOGICAL" != 1 ]; then
    :
  elif unzip -p "$ZIP" install-logical.sh > "$IL" 2>/dev/null && [ -s "$IL" ]; then
    ln=$(grep -n 'install-logical.sh' "$CLEAN" | head -1 | cut -d: -f1)
    if grep -qE 'run_program\("/sbin/sh",[[:space:]]*"/tmp/install-logical.sh"\)' "$CLEAN" \
       && grep -q 'E1100' "$CLEAN"; then
      ok "line ${ln:-?} runs install-logical.sh and aborts when it refuses"
      IL_LINE=$ln
    else
      bad "install-logical.sh ships but the script never runs it with an abort"
    fi
    if grep -q '/dev/block/mapper/' "$IL"; then
      ok "install-logical.sh writes through /dev/block/mapper"
    else
      bad "install-logical.sh never names /dev/block/mapper"
    fi
    missing=""
    for part in system system_ext product vendor odm; do
      grep -q "\b$part\b" "$IL" || missing="$missing $part"
    done
    [ -z "$missing" ] && ok "install-logical.sh covers system, system_ext, product, vendor and odm" \
      || bad "install-logical.sh does not name:$missing"
    # Comments explain what the script refuses: they are not code.
    sed 's/#.*$//' "$IL" > "$TMP/il.clean"
    for pat in 'by-name/super' 'lpmake' 'vbmeta' 'by-name/metadata' 'by-name/userdata'; do
      grep -q "$pat" "$TMP/il.clean" && bad "install-logical.sh names $pat: that is outside its job"
    done
    if grep -q 'isz.*-le.*dsz' "$IL" || grep -Fq 'num_le "$isz" "$dsz"' "$IL" || grep -q '\[ "\$isz" -le "\$dsz" \]' "$IL"; then
      ok "install-logical.sh compares every image with its partition before writing"
    else
      bad "install-logical.sh does not compare image size with partition size"
    fi
    grep -q 'die 40' "$IL" && grep -q 'die 41' "$IL" \
      && ok "install-logical.sh refuses a missing zip (40) and a missing fingerprint (41)" \
      || bad "install-logical.sh has no refusal for a missing zip or fingerprint"
    grep -q 'die 37' "$IL" && grep -q 'sha256sum' "$IL" \
      && ok "install-logical.sh reads every partition back (code 37)" \
      || bad "install-logical.sh has no read-back"
    grep -q 'oflag=seek_bytes' "$IL" \
      && ok "install-logical.sh zeroes the vendor and odm tail only" \
      || warn "install-logical.sh does not zero the tail of vendor and odm"
  else
    bad "no install-logical.sh in the zip: the logical partitions have no installer"
  fi

  while IFS= read -r line; do
    ln=${line%%:*}
    text=${line#*:}
    of=$(printf '%s\n' "$text" | sed -n 's/.*of=\([^ ")]*\).*/\1/p')
    [ -n "$of" ] || continue
    case "$of" in
      /dev/block/by-name/super|/dev/block/by-name/boot|/dev/block/by-name/dtbo)
        ok "line $ln runs dd to $of (allowed target)" ;;
      /dev/block/*)
        bad "line $ln runs dd to $of: only super, boot and dtbo are allowed" ;;
      /sdcard/*|/external_sd/*|/usb-otg/*|/tmp/*)
        ok "line $ln runs dd to $of (backup file, not a device)" ;;
      *)
        warn "line $ln runs dd to $of (unexpected path)" ;;
    esac
  done < <(grep -n 'of=' "$CLEAN")

  if printf '%s' "$(cat "$CLEAN")" | grep -Eq '\/dev\/block\/([0-9]|sd[a-z]|mmcblk|nvme|disk|ublk)'; then
    warn "the script names a whole disk (/dev/block/<disk>): a write there can leave the partition"
  fi

  bk=$(grep -n 'if=/dev/block/by-name/boot' "$CLEAN" | head -1 | cut -d: -f1)
  if [ -n "$first_write" ]; then
    if [ -n "$bk" ] && [ "$bk" -lt "$first_write" ]; then
      ok "boot backup (line $bk) runs before the first write (line $first_write)"
    else
      warn "no boot backup before the first write"
    fi
    if [ "$LOGICAL" = 1 ] && [ -n "${IL_LINE:-}" ] && [ -n "$first_write" ]; then
      if [ "$IL_LINE" -lt "$first_write" ]; then
        ok "the logical install (line $IL_LINE) runs before the direct writes (line $first_write)"
      else
        bad "the logical install (line $IL_LINE) runs after the direct writes (line $first_write)"
      fi
    elif [ "$LOGICAL" = 0 ]; then
      ck=$(grep -n 'check-super.sh' "$CLEAN" | head -1 | cut -d: -f1)
      if [ -n "$ck" ] && [ "$ck" -lt "$first_write" ]; then
        ok "super size check (line $ck) runs before the first write (line $first_write)"
        grep -q 'E1002' "$CLEAN" && ok "a failed size check aborts the install"
      elif [ -n "$ck" ]; then
        bad "the super size check (line $ck) runs after the first write (line $first_write)"
      else
        bad "no check-super.sh call: the super write has no size check"
      fi
    fi
  else
    bad "the script writes no partition at all"
  fi
else
  bad "cannot read META-INF/com/google/android/updater-script"
fi
fi

# ------------------------------------------------------- 5. phone size check
echo
echo "5. Phone-side size check"
CS=$TMP/check-super.sh
if [ "$BASE" = 1 ]; then
  CS=$TMP/check-base.sh
  if unzip -p "$ZIP" check-base.sh > "$CS" 2>/dev/null && [ -s "$CS" ]; then
    bsz=0
    for part in boot dtbo vendor odm; do
      zs=$(zsize "$part.img")
      [ -n "$zs" ] || continue
      up=$(echo "$part" | tr 'a-z' 'A-Z')
      exp=$(sed -n "s/^EXPECTED_${up}=\([0-9][0-9]*\)$/\1/p" "$CS" | head -1)
      if [ -z "$exp" ]; then
        bad "check-base.sh has no numeric EXPECTED_${up}=: the $part check cannot run"
        bsz=1
      elif [ "$exp" != "$zs" ]; then
        bad "check-base.sh expects $part at $exp bytes, the zip holds $zs bytes"
        bsz=1
      else
        ok "check-base.sh expects $part at its real size ($exp bytes)"
      fi
    done
    pin_grep=0
    for part in boot dtbo vendor odm; do
      grep -q "by-name/$part" "$CS" || pin_grep=1
    done
    [ "$pin_grep" = 0 ] && ok "check-base.sh covers boot, dtbo, vendor and odm" \
      || bad "check-base.sh does not read every target partition"
    grep -q 'mapper/vendor' "$CS" && grep -q 'mapper/odm' "$CS" \
      && ok "check-base.sh reads the mapped vendor and odm when the super table exists" \
      || warn "check-base.sh does not handle the mapped vendor and odm"
    if grep -q 'REAL.*-lt.*EXPECTED' "$CS"; then
      ok "check-base.sh refuses a partition smaller than its image"
    else
      bad "check-base.sh does not compare the real partition size with the image"
    fi
    [ "$bsz" = 0 ] || true
  else
    bad "cannot read check-base.sh"
  fi
elif [ "$VENDOR" = 1 ]; then
  CS=$TMP/check-vendor.sh
  if unzip -p "$ZIP" check-vendor.sh > "$CS" 2>/dev/null && [ -s "$CS" ]; then
    exp=$(sed -n "s/^EXPECTED_VENDOR=\([0-9][0-9]*\)$/\1/p" "$CS" | head -1)
    vsz=$(zsize vendor.img)
    if [ -z "$exp" ]; then
      bad "check-vendor.sh has no numeric EXPECTED_VENDOR=: the vendor check cannot run"
    elif [ -n "$vsz" ] && [ "$exp" != "$vsz" ]; then
      bad "check-vendor.sh expects vendor at $exp bytes, the zip holds $vsz bytes"
    else
      ok "check-vendor.sh expects vendor at its real size ($exp bytes)"
    fi
    expo=$(sed -n "s/^EXPECTED_ODM=\([0-9][0-9]*\)$/\1/p" "$CS" | head -1)
    osz=$(zsize odm.img)
    if [ -n "$osz" ]; then
      if [ -z "$expo" ] || [ "$expo" = 0 ]; then
        bad "the zip carries odm.img but check-vendor.sh has EXPECTED_ODM=0"
      elif [ "$expo" != "$osz" ]; then
        bad "check-vendor.sh expects odm at $expo bytes, the zip holds $osz bytes"
      else
        ok "check-vendor.sh expects odm at its real size ($expo bytes)"
      fi
    else
      ok "no odm.img: check-vendor.sh leaves the odm partition alone"
    fi
    if grep -q 'by-name/vendor' "$CS" && grep -q 'mapper/vendor' "$CS"; then
      ok "check-vendor.sh reads the mapped and the by-name vendor"
    else
      bad "check-vendor.sh does not handle both vendor paths"
    fi
    if grep -q 'REAL.*-lt.*EXPECTED' "$CS"; then
      ok "check-vendor.sh refuses a partition smaller than its image"
    else
      bad "check-vendor.sh does not compare the real partition size with the image"
    fi
  else
    bad "cannot read check-vendor.sh"
  fi
elif [ "$LOGICAL" = 1 ] && [ -n "$(zsize install-logical.sh)" ]; then
  ok "the size checks are inside install-logical.sh: every image is compared with its real partition before the first write"
elif unzip -p "$ZIP" check-super.sh > "$CS" 2>/dev/null && [ -s "$CS" ]; then
  exp=$(sed -n "s/^EXPECTED=\([0-9][0-9]*\)$/\1/p" "$CS" | head -1)
  if [ -z "$exp" ]; then
    bad "check-super.sh has no numeric EXPECTED=: the check cannot run"
  elif [ -n "$SUPER_SZ" ] && [ "$exp" != "$SUPER_SZ" ]; then
    bad "check-super.sh expects $exp bytes, super.img is $SUPER_SZ bytes"
  else
    ok "check-super.sh expects the real super.img size ($exp bytes)"
  fi
  grep -q 'by-name/boot' "$CS" \
    && ok "check-super.sh also checks the boot partition" \
    || warn "check-super.sh checks super only: boot and dtbo have no size check"
  if grep -q 'REAL.*-lt.*EXPECTED' "$CS" || grep -Fq 'num_lt "$REAL" "$EXPECTED"' "$CS"; then
    ok "check-super.sh refuses a partition smaller than the image"
  else
    bad "check-super.sh does not compare the real partition size with the image"
  fi
else
  bad "cannot read check-super.sh"
fi

# ------------------------------------------------------- 6. size manifests
echo
echo "6. Manifests"
SUM=$TMP/images.sha256
if unzip -p "$ZIP" images.sha256 > "$SUM" 2>/dev/null && [ -s "$SUM" ]; then
  bad_sum=0
  while read -r sha sz name; do
    [ -n "${name:-}" ] || continue
    zs=$(zsize "$name")
    if [ -z "$zs" ]; then
      warn "images.sha256 lists $name, the zip has no such file"
      continue
    fi
    if [ "$sz" != "$zs" ]; then
      bad "images.sha256 says $name is $sz bytes, the zip holds $zs bytes"
      bad_sum=1
    fi
  done < "$SUM"
  [ "$bad_sum" = 0 ] && ok "images.sha256 sizes match the files in the zip"
else
  warn "no images.sha256 in the zip"
fi

unzip -p "$ZIP" FLASH-INFO.txt > "$TMP/flash-info.txt" 2>/dev/null
if [ -s "$TMP/flash-info.txt" ]; then
  while read -r n s; do
    case "$n" in
      super|boot|dtbo|system|system_ext|product|vendor|odm)
        zs=$(zsize "$n.img")
        [ -n "$zs" ] || continue
        if [ "$s" != "$zs" ]; then
          warn "FLASH-INFO.txt says $n is $s bytes, the zip holds $zs bytes"
        else
          ok "FLASH-INFO.txt agrees with the zip for $n ($s bytes)"
        fi ;;
    esac
  done < <(awk '/ bytes$/ { print $1, $(NF - 1) }' "$TMP/flash-info.txt")
fi

# ------------------------------------------------------- 7. deep scan
if [ "$DEEP" = 1 ] && [ -n "$SUPER_SZ" ] && command -v python3 >/dev/null 2>&1; then
  echo
  echo "7. Deep scan of super.img (reads the whole image)"
  unzip -p "$ZIP" super.img 2>/dev/null | python3 "$DIR/deep-scan.py" > "$TMP/deep" 2>/dev/null || true
  D_SIZE=$(awk '$1 == "size" { print $2 }' "$TMP/deep")
  D_SHA=$(awk '$1 == "sha256" { print $2 }' "$TMP/deep")
  D_LAST=$(awk '$1 == "last_nonzero" { print $2 }' "$TMP/deep")
  if [ -n "$D_SIZE" ] && [ "$D_SIZE" = "$SUPER_SZ" ]; then
    ok "deep: read $D_SIZE bytes, sha256 $D_SHA"
    if [ "$D_LAST" -ge 0 ]; then
      tail=$((D_SIZE - 1 - D_LAST))
      ok "deep: last non-zero byte at $D_LAST, $((tail / 1048576)) MiB of zero tail"
      if [ "$tail" -lt "$MINFREE" ]; then
        warn "deep: the zero tail is smaller than $((MINFREE / 1048576)) MiB: the cut may have removed data"
      fi
    fi
  else
    warn "deep: could not read super.img to the end"
  fi
fi

# ------------------------------------------------------------------- plan
echo
if [ "$MODE" = shell ]; then
  echo "WRITE PLAN (read from update-binary; every write starts at offset 0)"
else
  echo "WRITE PLAN (read from updater-script; every write starts at offset 0)"
fi
printf '  %-4s %-28s %-14s %s\n' line target image size
for i in "${!WDEST[@]}"; do
  WSZ=$(zsize "${WIMG[$i]}")
  [ -n "$WSZ" ] || WSZ="-"
  printf '  %-4s %-28s %-14s %s\n' \
    "${WLINE[$i]:-?}" "${WDEST[$i]}" "${WIMG[$i]:-?}" "$WSZ"
done
echo

# ---------------------------------------------------------------- verdict
if [ "$FAIL" -gt 0 ]; then
  echo "VERDICT: REFUS - $FAIL blocking problem(s), $WARN warning(s), $OK check(s) passed"
  echo "Do not flash this zip."
  exit 1
fi
echo "VERDICT: PASS - $OK check(s) passed, $WARN warning(s)"
exit 0
