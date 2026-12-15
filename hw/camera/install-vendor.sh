#!/usr/bin/env bash
# install-vendor.sh - put the ten camera HIDL libraries in the vendor image.
#
# Why: the Samsung camera service is a 64-bit vendor binary. It links ten AOSP
# HIDL camera libraries, and the vendor linker namespace cannot read
# /system/lib64. The seven device and common libraries are in the vivo system
# the build already extracts; the three provider libraries must be built from
# AOSP (hw/camera/prebuilt/build-provider.sh). This stage copies the ten into
# vendor/lib64, checks the closure, and repacks vendor.img.
#
# Two modes:
#   default            non-blocking. If all ten pins are present and conform,
#                      install the ten libraries. If any pin or file is missing
#                      or does not match, install NOTHING (never seven alone:
#                      the closure would be false), write the status file read
#                      by ci/build12.sh, and exit 0. The zip manifest then
#                      carries: camera: not installed — provider pins missing.
#   CAMERA_STRICT=1    strict. The same missing pin or file is a refusal with a
#                      non-zero exit code (11 for a build, 2 for --check). Use
#                      this mode for the release once the three provider
#                      libraries exist.
#
# In both modes an install refuses:
#   - a soname of REQUIRED with no line in SHA256SUMS;
#   - a source file that is missing, has another size or another SHA-256;
#   - a file that is not ELF64/AArch64, or whose SONAME is not its name;
#   - a name that already exists in vendor/lib64 or vendor/lib64/hw;
#   - a closure check that leaves a NEEDED soname unresolved;
#   - an image bigger than the vendor partition (1 072 431 104 bytes).
#
# Usage:
#   bash hw/camera/install-vendor.sh
#   bash hw/camera/install-vendor.sh --vendor-img out/vendor.img \
#       --vivo-tree work/vivo/root/system
#   bash hw/camera/install-vendor.sh --check
#   CAMERA_STRICT=1 bash hw/camera/install-vendor.sh --check
#
# Options:
#   --vendor-img FILE  the vendor image to modify. Default: out/vendor.img.
#   --vivo-tree DIR    the extracted vivo system (with lib64/).
#                      Default: work/vivo/root/system.
#   --prebuilt DIR     the folder with REQUIRED, SHA256SUMS, vendor/lib64/.
#                      Default: hw/camera/prebuilt.
#   --work DIR         the temporary tree. Default: out/camera-vendor.
#   --report FILE      the build report. Default: reports/last-run.md.
#   --status FILE      status file read by ci/build12.sh when nothing is
#                      installed. Default: out/camera-not-installed.
#   --check            check the ten sources and the pins, write nothing.
#                      Default: exit 0 even when not installed. With
#                      CAMERA_STRICT=1: exit 2 while the ten are not complete.
#
# Exit codes: 0 done, or skipped in the default non-blocking mode; 2 bad usage
#             (or strict --check with missing pins); 3 a tool is missing;
#             10 a manifest problem; 11 strict mode: a source is missing or
#             does not match; 12 a size, hash, class or SONAME differs;
#             13 a name already exists in the vendor tree; 14 cannot extract;
#             15 the closure check failed; 16 cannot repack; 17 the image is
#             bigger than the partition.
#
# Nothing here is applied to a phone: this script writes out/vendor.img only.

set -uo pipefail

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE=.
ROOT=$(CDPATH= cd -- "$HERE/../.." 2>/dev/null && pwd) || ROOT=.

VENDOR_IMG=${VENDOR_IMG:-$ROOT/out/vendor.img}
VIVO_TREE=${VIVO_TREE:-$ROOT/work/vivo/root/system}
PREBUILT=${PREBUILT:-$ROOT/hw/camera/prebuilt}
WORK=${WORK:-$ROOT/out/camera-vendor}
REPORT=${REPORT:-$ROOT/reports/last-run.md}
STATUS=${STATUS:-$ROOT/out/camera-not-installed}
PART_MAX=1072431104
CHECK=0
STRICT=0
[ "${CAMERA_STRICT:-0}" = 1 ] && STRICT=1

say() { printf '%s\n' "$*"; }
ok()  { printf 'OK    %s\n' "$*"; }
die() { printf 'ERROR %s\n' "$1" >&2; exit "${2:-1}"; }

usage() { sed -n '2,61p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
  case "$1" in
    --vendor-img) VENDOR_IMG=${2:-}; shift 2 ;;
    --vivo-tree) VIVO_TREE=${2:-}; shift 2 ;;
    --prebuilt) PREBUILT=${2:-}; shift 2 ;;
    --work) WORK=${2:-}; shift 2 ;;
    --report) REPORT=${2:-}; shift 2 ;;
    --status) STATUS=${2:-}; shift 2 ;;
    --check) CHECK=1; shift ;;
    -h|--help) usage ;;
    *) die "unknown option: $1 (try --help)" 2 ;;
  esac
done

for t in sha256sum readelf stat awk; do
  command -v "$t" >/dev/null 2>&1 || die "$t is missing" 3
done
if [ -e "$VIVO_TREE/FIXTURE-MARKER" ]; then
  if [ "${ORIGINOS_FIXTURE:-0}" != "1" ] || [ "$CHECK" != 1 ]; then
    die "REFUSED: FIXTURE-MARKER in $VIVO_TREE: a real build does not accept a test tree" 2
  fi
fi
[ -s "$PREBUILT/REQUIRED" ] || die "MISSING REQUIRED: $PREBUILT/REQUIRED" 10
[ -s "$PREBUILT/SHA256SUMS" ] || die "MISSING SHA256SUMS: $PREBUILT/SHA256SUMS" 10
[ -d "$VIVO_TREE" ] || die "MISSING vivo system tree: $VIVO_TREE (--vivo-tree)" 11

SONAMES=$(grep -v '^[[:space:]]*#' "$PREBUILT/REQUIRED" | grep -v '^[[:space:]]*$')

# <sha> <bytes> for one soname, or nothing.
pin_of() {
  awk -v n="$1" '$3==n {print $1, $2; exit}' "$PREBUILT/SHA256SUMS"
}

# Where the source of one soname is.
source_of() {
  local n=$1
  case "$n" in
    *provider@2.*) printf '%s\n' "$PREBUILT/vendor/lib64/$n" ;;
    *)
      if [ -s "$VIVO_TREE/lib64/$n" ]; then
        printf '%s\n' "$VIVO_TREE/lib64/$n"
      else
        printf '%s\n' "$VIVO_TREE/system/lib64/$n"
      fi ;;
  esac
}

say "1. sources and pins"
COUNT=0
MISSING=0
for n in $SONAMES; do
  SRC=$(source_of "$n")
  read -r WANT_SHA WANT_SIZE <<EOF
$(pin_of "$n")
EOF
  if [ -z "${WANT_SHA:-}" ]; then
    say "   MISSING pin  $n (add its line to $PREBUILT/SHA256SUMS)"
    MISSING=$((MISSING + 1))
    continue
  fi
  if [ ! -s "$SRC" ]; then
    say "   MISSING file $n ($SRC)"
    MISSING=$((MISSING + 1))
    continue
  fi
  GOT_SIZE=$(stat -c%s "$SRC")
  GOT_SHA=$(sha256sum "$SRC" | cut -d' ' -f1)
  if [ "$GOT_SIZE" != "$WANT_SIZE" ] || [ "$GOT_SHA" != "$WANT_SHA" ]; then
    say "   MISMATCH $n: $GOT_SIZE bytes, sha256 $GOT_SHA"
    say "            expected $WANT_SIZE bytes, sha256 $WANT_SHA"
    MISSING=$((MISSING + 1))
    continue
  fi
  CLASS=$(readelf -h "$SRC" 2>/dev/null | awk '/Class:/{print $2}')
  MACH=$(readelf -h "$SRC" 2>/dev/null | awk '/Machine:/{print $2}')
  SONAME=$(readelf -d "$SRC" 2>/dev/null | awk -F'[][]' '/SONAME/{print $2}')
  if [ "$CLASS" != "ELF64" ] || [ "$MACH" != "AArch64" ] || [ "$SONAME" != "$n" ]; then
    say "   BAD ELF  $n: $CLASS/$MACH, SONAME ${SONAME:-none}"
    MISSING=$((MISSING + 1))
    continue
  fi
  ok "$n  $GOT_SIZE bytes  $GOT_SHA"
  COUNT=$((COUNT + 1))
done

if [ "$MISSING" -gt 0 ]; then
  say ""
  if [ "$STRICT" = 1 ]; then
    say "REFUSED: $MISSING of the ten camera libraries are missing or do not match."
    say "  The three provider libraries are built with:"
    say "    bash hw/camera/prebuilt/build-provider.sh --aosp /path/to/aosp"
    say "  Then add their three lines to $PREBUILT/SHA256SUMS."
    [ "$CHECK" = 1 ] && exit 2
    exit 11
  fi
  say "NOT INSTALLED: camera: not installed — provider pins missing"
  say "  $MISSING of the ten camera libraries are missing or do not match."
  say "  Nothing was copied and the vendor image is unchanged (never seven alone)."
  if [ "$CHECK" = 1 ]; then
    say "CHECK: NOT INSTALLED (nothing was written; exit 0 in the default mode)"
  else
    mkdir -p "$(dirname "$STATUS")" || die "cannot create $(dirname "$STATUS")" 14
    printf '%s\n' "camera: not installed — provider pins missing" > "$STATUS" \
      || die "cannot write $STATUS" 14
    say "  The build continues; the zip manifest carries the status line above."
    say "  Set CAMERA_STRICT=1 to make this a build failure."
  fi
  exit 0
fi
ok "ten of ten sources present, pinned and ELF64/AArch64"

if [ "$CHECK" = 1 ]; then
  say ""
  say "CHECK: PASS (nothing was written)"
  exit 0
fi

say
say "2. extract $VENDOR_IMG"
[ -s "$VENDOR_IMG" ] || die "no vendor image at $VENDOR_IMG" 14
rm -rf "$WORK" || die "cannot clean $WORK" 14
mkdir -p "$WORK/tree" || die "cannot create $WORK/tree" 14
MAGIC_EROFS=$(od -An -tx1 -j1024 -N4 "$VENDOR_IMG" | tr -d ' \n')
MAGIC_EXT4=$(od -An -tx1 -j1080 -N2 "$VENDOR_IMG" | tr -d ' \n')
if [ "$MAGIC_EROFS" = "e2e1f5e0" ]; then
  command -v fsck.erofs >/dev/null 2>&1 || die "fsck.erofs is missing (erofs-utils)" 3
  fsck.erofs --extract="$WORK/tree" "$VENDOR_IMG" >"$WORK/extract.log" 2>&1 \
    || die "fsck.erofs failed: see $WORK/extract.log" 14
  ok "EROFS tree extracted"
elif [ "$MAGIC_EXT4" = "53ef" ]; then
  command -v debugfs >/dev/null 2>&1 || die "debugfs is missing (e2fsprogs)" 3
  debugfs -R "rdump / $WORK/tree" "$VENDOR_IMG" >"$WORK/extract.log" 2>&1 \
    || die "debugfs failed: see $WORK/extract.log" 14
  ok "ext4 tree extracted"
else
  die "$VENDOR_IMG is neither EROFS nor ext4 (magic $MAGIC_EROFS / $MAGIC_EXT4)" 14
fi

say
say "3. collisions"
COLL=0
for n in $SONAMES; do
  if [ -e "$WORK/tree/lib64/$n" ] || [ -e "$WORK/tree/lib64/hw/$n" ]; then
    say "   COLLISION $n already exists in the vendor tree"
    COLL=$((COLL + 1))
  fi
done
[ "$COLL" = 0 ] || die "$COLL name(s) already exist in vendor/lib64: nothing was written" 13
ok "no name of the ten exists in vendor/lib64 or vendor/lib64/hw"

say
say "4. copy"
mkdir -p "$WORK/tree/lib64" || die "cannot create $WORK/tree/lib64" 14
for n in $SONAMES; do
  SRC=$(source_of "$n")
  install -m 0644 "$SRC" "$WORK/tree/lib64/$n" || die "cannot copy $n" 14
done
ok "ten files in $WORK/tree/lib64"

say
say "5. closure"
bash "$ROOT/tools/verify/check-camera-closure.sh" --tree "$WORK/tree" --system "$VIVO_TREE" \
  || die "the closure check failed: a NEEDED soname is missing" 15

say
say "6. repack"
FCTX="$WORK/tree/etc/selinux/vendor_file_contexts"
[ -s "$FCTX" ] || die "no vendor_file_contexts in the vendor tree" 16
command -v mkfs.erofs >/dev/null 2>&1 || die "mkfs.erofs is missing (erofs-utils)" 3
NEW="$WORK/vendor.img"
rm -f "$NEW"
mkfs.erofs -zlz4hc,12 --mount-point=/vendor --file-contexts="$FCTX" "$NEW" "$WORK/tree" \
  >"$WORK/mkfs.log" 2>&1 || { sed -n '1,10p' "$WORK/mkfs.log" >&2; die "mkfs.erofs failed" 16; }
[ -s "$NEW" ] || die "mkfs.erofs wrote no image" 16
NEW_SIZE=$(stat -c%s "$NEW")
[ "$NEW_SIZE" -le "$PART_MAX" ] || die "new image is $NEW_SIZE bytes, above $PART_MAX" 17
NEW_SHA=$(sha256sum "$NEW" | cut -d' ' -f1)
ok "vendor.img $NEW_SIZE bytes, sha256 $NEW_SHA, $((PART_MAX - NEW_SIZE)) bytes free"

say
say "7. install"
cp -f "$NEW" "$VENDOR_IMG" || die "cannot write $VENDOR_IMG" 16
GOT_SHA=$(sha256sum "$VENDOR_IMG" | cut -d' ' -f1)
[ "$GOT_SHA" = "$NEW_SHA" ] || die "the written image is not the image just built" 16
ok "$VENDOR_IMG replaced"
rm -f "$STATUS" 2>/dev/null || true

{
  echo ""
  echo "## Camera libraries in the vendor image"
  echo ""
  echo "- ten HIDL camera libraries in vendor/lib64: $(echo "$SONAMES" | tr '\n' ' ')"
  echo "- vendor.img: $NEW_SIZE bytes, sha256 $NEW_SHA, $((PART_MAX - NEW_SIZE)) bytes free"
  echo "- closure: tools/verify/check-camera-closure.sh PASS"
  echo "- date: $(date -Iseconds)"
} >> "$REPORT" 2>/dev/null || true

say ""
say "DONE"
say "  image $VENDOR_IMG"
say "  next  ci/build12.sh packs it"
exit 0
