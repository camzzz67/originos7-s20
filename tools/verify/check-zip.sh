#!/usr/bin/env bash
# check-zip.sh - a gate for a finished ROM zip, before it is published.
#
# The v3 zip passed every check of that time and still could not boot: its
# system image had no SELinux 30.0 mapping, and its VNDK 30 APEX was absent
# (docs/BOOT-CERTAINTY.md sections 2 and 4). This script reads a finished zip
# and refuses it on those two defects, and on the sizes and the boot image.
#
# Usage:
#   bash tools/verify/check-zip.sh ROM.zip [WORKDIR] [--system-img FILE]
#   bash tools/verify/check-zip.sh --streaming ROM.zip-or-URL
#
# Arguments:
#   ROM.zip        the finished package. It is never written, never flashed.
#   WORKDIR        where the members are read. A fresh temporary directory
#                  when absent. KEEP=1 keeps it, else it is removed at exit.
#   --system-img   the system image that went into the zip. Use it when the
#                  zip carries super.img only: the mapping and the APEX are
#                  then read from that file, not from the 9 GiB super.img.
#
# What it reads, and how:
#   - `unzip -l` for the member list and the sizes. Nothing is decompressed to
#     get a size, and super.img is never unpacked;
#   - the zip member boot.img, extracted alone. It holds the fstab that fs_mgr
#     reads, and its size and sha256 must be the pinned ones;
#   - the system image (zip member system.img, or the file given by
#     --system-img) for the SELinux mapping and the VNDK APEX. With
#     dump.erofs on the machine it lists the two directories; without it, it
#     scans the image for the names and says so.
#   - FLASH-INFO.txt and check-vendor.sh of the zip, for the announced sizes;
#   - META-INF/com/google/android/update-binary and updater-script: the
#     installer must be our shell script (starts #!/sbin/sh, calls
#     install-logical.sh, under 10 000 bytes), and updater-script must not
#     extract super.img with package_extract_file (docs/DEFECT-V4-INSTALLER.md);
#   - the liblp table of super.img, by tools/verify/check-super.sh: the six
#     logical partitions must be there. The member is extracted when it is
#     small, and only its first 4 MiB are read when it is the real 9 GiB one.
#
# Every size and every pin comes from one place of the repository:
#   tools/audit/devices.conf   super, group, boot, dtbo, vendor, odm, min_free
#   kernel/boot-pinned.txt     the bytes and the sha256 of our boot.img
#   hw/sepolicy/mapping/       the SELinux mapping the system must carry
#
# Exit codes:
#   0  the zip is good
#   1  bad usage, or one of the inputs needed to prove the zip is missing
#   2  a partition is missing from the zip
#   3  an image is bigger than the partition it is written to
#   4  the SELinux mapping of the vendor is absent from the system
#   5  the fstab does not mount every partition
#   6  the VNDK APEX of the vendor is absent from the system
#   7  the boot.img in the zip is not the pinned one
#   8  FLASH-INFO.txt, or check-vendor.sh, does not agree with the images
#   9  the super table is not mountable, or a logical partition is absent
#  10  the installer is not ours: update-binary is not a shell script that
#      calls install-logical.sh in under 10 000 bytes, or updater-script
#      extracts super.img with package_extract_file
#
# Environment: DEVICE (default S20), DEVICES_CONF, BOOT_PIN_FILE, MAPPING_DIR,
# VNDK_APEX, KEEP. Each one replaces the default, for a test.
#
# Streaming mode (--streaming) delegates to tools/audit/stream-verify.py: no
# local zip, no extraction, no fsck.erofs. It checks the zip entries, super.img,
# boot.img, FLASH-INFO.txt, images.sha256 and the installer scripts over HTTP
# Range or a local stream, and exits 3 PARTIAL because the EROFS tree checks
# (EROFS contents, check_content, check_libraries, check_properties) are
# skipped.  The legacy kernel/boot-pinned.txt pin is not enforced in streaming
# mode; the local mode still checks it.

set -uo pipefail

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE=.
REPO=$(CDPATH= cd -- "$HERE/../.." && pwd) || REPO=.

DEVICE=${DEVICE:-S20}
CONF=${DEVICES_CONF:-$REPO/tools/audit/devices.conf}
PIN=${BOOT_PIN_FILE:-$REPO/kernel/boot-pinned.txt}
BASE=${BOOT_BASE_FILE:-}
MAPDIR=${MAPPING_DIR:-$REPO/hw/sepolicy/mapping}
KEEP=${KEEP:-0}

ZIP=""
WORK=""
SYSIMG=""
STREAM=0

usage() { sed -n '5,20p' "$0" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --system-img) SYSIMG=${2:-}; shift 2 || { usage >&2; exit 1; } ;;
    --boot-base) BASE=${2:-}; shift 2 || { usage >&2; exit 1; } ;;
    --streaming) STREAM=1; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "check-zip.sh: unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) if [ -z "$ZIP" ]; then ZIP=$1; shift
       elif [ -z "$WORK" ]; then WORK=$1; shift
       else echo "check-zip.sh: unexpected argument: $1" >&2; exit 1
       fi ;;
  esac
done

if [ -z "$ZIP" ]; then usage >&2; exit 1; fi
if [ "$STREAM" = 1 ]; then
  echo "streaming mode: kernel/boot-pinned.txt pin not enforced; local mode checks it"
  python3 "$REPO/tools/audit/stream-verify.py" "$ZIP" --device "$DEVICE" \
    --conf "$CONF" --repo-dir "$REPO"
  exit $?
fi
if [ ! -f "$ZIP" ]; then echo "check-zip.sh: no such zip: $ZIP" >&2; exit 1; fi
command -v unzip >/dev/null 2>&1 || { echo "check-zip.sh: unzip is not in PATH" >&2; exit 1; }
if [ ! -f "$CONF" ]; then echo "check-zip.sh: no $CONF" >&2; exit 1; fi

if [ -z "$WORK" ]; then
  WORK=$(mktemp -d 2>/dev/null || echo "/tmp/check-zip-$$")
  mkdir -p "$WORK" || { echo "check-zip.sh: cannot create a work directory" >&2; exit 1; }
fi
mkdir -p "$WORK" || exit 1
[ "$KEEP" = 1 ] || trap 'rm -rf "$WORK"' 0 1 2 15

PASS=0
ok()  { PASS=$((PASS + 1)); printf '  [ OK ]  %s\n' "$*"; }
note() { printf '  [note]  %s\n' "$*"; }
fail() { # code message
  printf '  [FAIL]  %s\n' "$2"
  printf '\nREFUSED: %s\n' "$2"
  exit "$1"
}

# --- sizes of the device, from the one place that holds them ----------------
getval() { # key
  awk -v d="$DEVICE" -v k="$1" '
    $1 == d { for (i = 2; i <= NF; i++) { split($i, a, "="); if (a[1] == k) print a[2] } }
  ' "$CONF" | head -1
}
SUPER=$(getval super)
GROUP=$(getval group)
BOOTMAX=$(getval boot)
DTBOMAX=$(getval dtbo)
for v in SUPER GROUP BOOTMAX DTBOMAX; do
  if [ -z "${!v}" ]; then
    echo "check-zip.sh: $CONF gives no value for device $DEVICE ($v)" >&2
    exit 1
  fi
done

# --- members ----------------------------------------------------------------
NAMES=$(unzip -Z1 "$ZIP" 2>/dev/null) || { echo "check-zip.sh: $ZIP is not a zip" >&2; exit 1; }

entry_of() { # name.img -> entry path, or nothing
  printf '%s\n' "$NAMES" | awk -v n="$1" '
    { base = $0; sub(/.*\//, "", base) }
    base == n { print; exit }
  '
}

size_of() { # name.img -> bytes, from unzip -l, nothing decompressed
  e=$(entry_of "$1")
  [ -n "$e" ] || return 1
  unzip -l "$ZIP" "$e" 2>/dev/null | awk -v e="$e" '$NF == e { print $1; exit }'
}

printf '\n1. The partitions of the zip\n'
have_super=0
for part in super boot dtbo; do
  sz=$(size_of "$part.img" || true)
  if [ -z "${sz:-}" ]; then
    fail 2 "$part.img is not in the zip: the install would stop on a missing partition"
  fi
  case "$part" in
    super) max=$SUPER ;;
    boot)  max=$BOOTMAX ;;
    dtbo)  max=$DTBOMAX ;;
  esac
  if [ "$sz" -gt "$max" ]; then
    fail 3 "$part.img is $sz bytes, the $part partition holds $max"
  fi
  ok "$part.img $sz bytes, under the $max of the partition"
  [ "$part" = super ] && have_super=1
done
SSZ=$(size_of super.img)
if [ "$SSZ" -gt "$GROUP" ]; then
  fail 3 "super.img is $SSZ bytes, the logical group holds $GROUP"
fi
ok "super.img $SSZ bytes, under the $GROUP of the logical group"

# --- the system image: zip member, or the file given by --system-img --------
SYS=""
if [ -n "$SYSIMG" ]; then
  [ -f "$SYSIMG" ] || { echo "check-zip.sh: no such system image: $SYSIMG" >&2; exit 1; }
  SYS=$SYSIMG
  note "system image: $SYSIMG (given by --system-img)"
else
  se=$(entry_of system.img)
  if [ -n "$se" ]; then
    unzip -p "$ZIP" "$se" > "$WORK/system.img" || { echo "check-zip.sh: cannot read system.img" >&2; exit 1; }
    SYS=$WORK/system.img
    note "system image: system.img of the zip, $(stat -c%s "$SYS" 2>/dev/null || echo '?') bytes extracted"
  fi
fi

erofs=0
if command -v dump.erofs >/dev/null 2>&1 && [ -n "$SYS" ]; then
  magic=$(dd if="$SYS" bs=1 skip=1024 count=4 2>/dev/null | od -An -tx1 | tr -d ' \n')
  [ "$magic" = "e2e1f5e0" ] && erofs=1
fi

list_dir() { # image path -> entries, one per line, from dump.erofs
  local img=$1 path=$2 out rc
  command -v dump.erofs >/dev/null 2>&1 || return 1
  out=$(dump.erofs --ls --path="$path" "$img" 2>/dev/null); rc=$?
  [ "$rc" = 0 ] || return 1
  printf '%s\n' "$out" | awk '$1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ { print $NF }' \
    | grep -vx '\.' | grep -vx '\.\.'
}

# --- 2. the SELinux mapping of the vendor -----------------------------------
printf '\n2. The SELinux mapping of the vendor\n'
WANT_MAP=$(ls "$MAPDIR" 2>/dev/null | sed 's/\.b64$//' | grep -E '^[0-9.]+\.cil$' | sort)
[ -n "$WANT_MAP" ] || { echo "check-zip.sh: no mapping in $MAPDIR" >&2; exit 1; }
if [ -z "$SYS" ]; then
  fail 1 "no system image: the zip carries super.img only, so the mapping cannot be read. Give --system-img with the system image that went into super.img"
fi
MAPGOT=""
if [ "$erofs" = 1 ]; then
  MAPGOT=$(list_dir "$SYS" /etc/selinux/mapping 2>/dev/null || true)
  [ -n "$MAPGOT" ] || fail 4 "system.img has no /etc/selinux/mapping: init stops with Unable to open SELinux policy"
  note "read with dump.erofs: /etc/selinux/mapping of system.img"
else
  for f in $WANT_MAP; do
    grep -qaF -- "$f" "$SYS" && MAPGOT="$MAPGOT$f
"
  done
  note "dump.erofs absent or the image is not EROFS: the names were searched in the bytes"
fi
for f in $WANT_MAP; do
  if printf '%s' "$MAPGOT" | grep -qxF -- "$f"; then
    ok "system.img holds $f"
  else
    fail 4 "system.img has no $f: the vendor declares policy 30.0, and init stops with Unable to open SELinux policy"
  fi
done

# --- 3. the fstab that mounts the partitions --------------------------------
printf '\n3. The fstab of the boot ramdisk\n'
unzip -p "$ZIP" "$(entry_of boot.img)" > "$WORK/boot.img" || { echo "check-zip.sh: cannot read boot.img" >&2; exit 1; }
python3 "$HERE/boot-fstab.py" "$WORK/boot.img" > "$WORK/fstab.txt" 2>"$WORK/fstab.err" || {
  cat "$WORK/fstab.err" >&2
  fail 5 "no fstab in the boot ramdisk: fs_mgr has nothing to mount"
}
WANT_FS="system vendor odm product system_ext vendor_dlkm"
MISSING=""
for m in $WANT_FS; do
  awk -v m="$m" '
    $1 !~ /^#/ && $1 == m && $2 == "/" m { found = 1 }
    END { exit found ? 0 : 1 }
  ' "$WORK/fstab.txt" || MISSING="$MISSING $m"
done
if [ -n "$MISSING" ]; then
  fail 5 "the fstab does not mount:$MISSING (rows: $(awk '$1 !~ /^#/ && NF >= 2 { printf "%s->%s ", $1, $2 }' "$WORK/fstab.txt" | cut -c1-160))"
fi
ok "the fstab mounts $WANT_FS at /<name>"

# --- 4. the VNDK APEX of the vendor ----------------------------------------
printf '\n4. The VNDK APEX\n'
APEX=${VNDK_APEX:-}
if [ -z "$APEX" ]; then
  major=$(printf '%s\n' $WANT_MAP | sed -n 's/^\([0-9]*\)\..*/\1/p' | head -1)
  APEX="com.android.vndk.v${major}.apex"
fi
APEXGOT=""
if [ "$erofs" = 1 ]; then
  APEXGOT=$(list_dir "$SYS" /apex 2>/dev/null || true)
  note "read with dump.erofs: /apex of system.img"
else
  grep -qaF -- "$APEX" "$SYS" && APEXGOT=$APEX
  note "dump.erofs absent or the image is not EROFS: the name was searched in the bytes"
fi
if printf '%s' "$APEXGOT" | grep -qxF -- "$APEX"; then
  ok "system.img holds /apex/$APEX"
else
  fail 6 "system.img has no /apex/$APEX: every HIDL client of the vendor links against it"
fi

# --- 5. the boot.img is the pinned one -------------------------------------
printf '\n5. The boot.img of the zip\n'
BSZ=$(stat -c%s "$WORK/boot.img" 2>/dev/null || echo 0)
BSHA=$(sha256sum "$WORK/boot.img" | cut -d' ' -f1)
[ -f "$PIN" ] || { echo "check-zip.sh: no pin file: $PIN" >&2; exit 1; }
read -r PSZ PSHA _ < <(grep -v '^#' "$PIN" | grep . | tail -1)
if [ "$BSZ" = "$PSZ" ] && [ "$BSHA" = "$PSHA" ]; then
  ok "boot.img is the pinned one: $BSZ bytes, sha256 $BSHA"
elif [ -n "${BASE:-}" ] || [ -f "$REPO/work/kernel/boot.img.orig" ] || [ -f "$REPO/work/art/boot.img.orig" ]; then
  # The pack applies hw/boot/05-ramdisk-fstab.sh --apply to the pinned boot,
  # so the packed boot.img no longer has the pin sha256. With --boot-base, or
  # the .orig backup that the patch leaves in work/, the gate proves that
  # everything except the ramdisk is still the pinned boot.
  if [ -z "${BASE:-}" ]; then
    for cand in "$REPO/work/kernel/boot.img.orig" "$REPO/work/art/boot.img.orig"; do
      [ -f "$cand" ] && BASE=$cand && break
    done
  fi
  [ -f "$BASE" ] || fail 7 "the boot base $BASE does not exist"
  read -r BSZ0 BSH0 _ < <(grep -v '^#' "$PIN" | grep . | tail -1)
  B0=$(stat -c%s "$BASE" 2>/dev/null || echo 0)
  BH0=$(sha256sum "$BASE" | cut -d' ' -f1)
  if [ "$B0" != "$BSZ0" ] || [ "$BH0" != "$BSH0" ]; then
    fail 7 "the boot base $BASE is $B0 bytes, sha256 $BH0; the pin is $BSZ0 bytes, sha256 $BSH0"
  fi
  if python3 "$HERE/boot-pin.py" "$BASE" "$WORK/boot.img"; then
    ok "boot.img is the pinned boot with our ramdisk: $BSZ bytes, sha256 $BSHA (pin $BSH0)"
  else
    fail 7 "boot.img is $BSZ bytes, sha256 $BSHA; it is not the pinned boot with only its ramdisk replaced"
  fi
else
  fail 7 "boot.img is $BSZ bytes, sha256 $BSHA; the pin is $PSZ bytes, sha256 $PSHA"
fi

# --- 6. FLASH-INFO.txt, and check-vendor.sh, against the images ------------
printf '\n6. FLASH-INFO.txt of the zip\n'
fe=$(entry_of FLASH-INFO.txt)
[ -n "$fe" ] || fail 8 "FLASH-INFO.txt is not in the zip"
unzip -p "$ZIP" "$fe" > "$WORK/FLASH-INFO.txt" || fail 8 "cannot read FLASH-INFO.txt"
# FLASH-INFO.txt is a table for a person: "super (one image, table inside)
# 9382658048 bytes". The size is the number before the word bytes, as
# tools/release/verify-zip.sh and the preflight read it.
info_super=$(awk '$1 == "super" && $NF == "bytes" && $(NF - 1) ~ /^[0-9]+$/ { print $(NF - 1); exit }' "$WORK/FLASH-INFO.txt")
if [ -z "${info_super:-}" ]; then
  fail 8 "FLASH-INFO.txt announces no super size: the installer cannot check the write"
fi
if [ "$info_super" != "$SSZ" ]; then
  fail 8 "FLASH-INFO.txt announces super $info_super bytes, super.img is $SSZ bytes"
fi
ok "FLASH-INFO.txt announces super $info_super bytes, as super.img is"

VSZ=$(size_of vendor.img || true)
if [ -n "${VSZ:-}" ]; then
  info_vendor=$(awk '$1 == "vendor" && $NF == "bytes" && $(NF - 1) ~ /^[0-9]+$/ { print $(NF - 1); exit }' "$WORK/FLASH-INFO.txt")
  if [ -n "${info_vendor:-}" ] && [ "$info_vendor" != "$VSZ" ]; then
    fail 8 "FLASH-INFO.txt announces vendor $info_vendor bytes, vendor.img is $VSZ bytes"
  fi
  ok "vendor.img $VSZ bytes, FLASH-INFO.txt agrees"
  ce=$(entry_of check-vendor.sh)
  if [ -n "$ce" ]; then
    unzip -p "$ZIP" "$ce" > "$WORK/check-vendor.sh" || fail 8 "cannot read check-vendor.sh"
    cv=$(sed -n 's/^EXPECTED_VENDOR=\([0-9]*\).*/\1/p' "$WORK/check-vendor.sh" | head -1)
    [ -n "${cv:-}" ] || fail 8 "check-vendor.sh announces no EXPECTED_VENDOR"
    if [ "$cv" != "$VSZ" ]; then
      fail 8 "check-vendor.sh annonces vendor $cv bytes, vendor.img is $VSZ bytes: the install stops before the write"
    fi
    ok "check-vendor.sh announces vendor $cv bytes, as vendor.img is"
  else
    note "no check-vendor.sh in this zip: a ROM zip writes vendor inside super"
  fi
else
  note "no vendor.img in this zip: vendor is inside super.img, nothing to compare"
fi

# --- 7. what super.img holds -------------------------------------------------
printf '\n7. The super table\n'
se=$(entry_of super.img)
HEADARG=""
if [ "$SSZ" -le $((64 * 1024 * 1024)) ]; then
  unzip -p "$ZIP" "$se" > "$WORK/super.img" || fail 9 "cannot read super.img"
  SIMG=$WORK/super.img
  note "super.img extracted whole: $SSZ bytes"
else
  unzip -p "$ZIP" "$se" | head -c 4194304 > "$WORK/super.head" 2>/dev/null
  SIMG=$WORK/super.head
  HEADARG="--head 4194304"
  note "super.img is $SSZ bytes: only the first 4 MiB were read, the metadata lives there"
fi
SUPEROUT=$(bash "$REPO/tools/verify/check-super.sh" "$SIMG" $HEADARG 2>&1)
src=$?
if [ "$src" != 0 ]; then
  printf '%s\n' "$SUPEROUT" | grep -E '^(PROBLEM|lp-super):' | head -4
  fail 9 "the super table cannot be mounted: $(printf '%s' "$SUPEROUT" | grep -E '^(PROBLEM|lp-super):' | head -1 | cut -c1-140)"
fi
LIST=$(printf '%s\n' "$SUPEROUT" | awk '$1 == "partition" { printf "%s ", $2 }')
ok "super.img holds the six logical partitions: $LIST"
COUNT=$(printf '%s\n' "$SUPEROUT" | awk '$1 == "partitions" { print $2 }')
ok "the metadata lists $COUNT logical partition(s), all inside the group"

# --- 8. the installer of the zip -------------------------------------------
# v4 shipped the ArtisanROM edify update-binary instead of our shell one, so
# TWRP unpacked the whole zip in /tmp and super.img did not fit
# (docs/DEFECT-V4-INSTALLER.md). The installer is checked here, member by
# member, before the zip can be published.
printf '\n8. The installer of the zip\n'
ube=$(entry_of update-binary)
[ -n "$ube" ] || fail 10 "META-INF/com/google/android/update-binary is not in the zip"
unzip -p "$ZIP" "$ube" > "$WORK/update-binary" || fail 10 "cannot read update-binary"
ubsz=$(stat -c%s "$WORK/update-binary" 2>/dev/null || echo 0)
[ "$ubsz" -gt 0 ] || fail 10 "update-binary is empty"
ubl=$(head -n 1 "$WORK/update-binary")
if [ "$ubl" = '#!/sbin/sh' ]; then
  ok "update-binary starts with #!/sbin/sh"
else
  fail 10 "update-binary starts with '$ubl', not '#!/sbin/sh': it is not our shell installer"
fi
if grep -qF 'install-logical.sh' "$WORK/update-binary"; then
  ok "update-binary calls install-logical.sh"
else
  fail 10 "update-binary does not call install-logical.sh: it is not our installer"
fi
if [ "$ubsz" -lt 10000 ]; then
  ok "update-binary is $ubsz bytes, under 10 000"
else
  fail 10 "update-binary is $ubsz bytes, 10 000 or more: it is not our shell installer"
fi
use=$(entry_of updater-script)
[ -n "$use" ] || fail 10 "updater-script is not in the zip"
unzip -p "$ZIP" "$use" > "$WORK/updater-script" || fail 10 "cannot read updater-script"
if grep -Eq 'package_extract_file[[:space:]]*\([^)]*super\.img' "$WORK/updater-script"; then
  fail 10 "updater-script has package_extract_file for super.img: TWRP would extract it in /tmp"
fi
ok "updater-script has no package_extract_file for super.img"

printf '\nZIP: OK - %s passes every check of this gate\n' "$(basename -- "$ZIP")"
exit 0
