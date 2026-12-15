#!/usr/bin/env bash
# check-camera-closure.sh - prove that the camera service and its ten HIDL
# libraries close: every NEEDED soname is in the vendor tree or the system tree.
#
# Why: the Samsung camera service is a 64-bit vendor binary. It links ten AOSP
# HIDL camera libraries, and those libraries link the platform libraries of the
# vivo system. A missing soname is a service that does not start, and the phone
# gives no useful message. This gate reads the ELF headers, not a log.
#
# Usage:
#   bash tools/verify/check-camera-closure.sh --tree DIR --system DIR
#   bash tools/verify/check-camera-closure.sh --check
#
# Options:
#   --tree DIR      the extracted vendor tree (the image root, with lib64/).
#                   Default: out/camera-vendor/tree.
#   --system DIR    the extracted vivo system tree (with lib64/).
#                   Default: work/vivo/root/system.
#   --prebuilt DIR  the folder with REQUIRED, SHA256SUMS and vendor/lib64/.
#                   Default: hw/camera/prebuilt.
#   --check         read-only form for tools/verify/all.sh: check the ten
#                   source files and their NEEDED sonames, without a vendor
#                   tree. Exit 2 while the three provider libraries are not
#                   built, so the suite reports a missing input, not a pass.
#
# What it reads:
#   - the camera service bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64
#     (tree mode only);
#   - the ten sonames of REQUIRED, in lib64/ of the tree (tree mode) or at
#     their source (check mode);
#   - readelf -h for the class and the machine, readelf -d for NEEDED and
#     SONAME.
#
# Resolution: a NEEDED soname is found in lib64/, lib64/hw/, lib/, lib/hw/ of
# the vendor tree, then of the system tree. Nothing else is searched: the
# vendor linker namespace cannot read another path.
#
# Exit codes: 0 closed; 1 a soname is missing or a file is not ELF64/AArch64;
#             2 bad usage or a missing input (no tree, no system tree, the three
#             provider libraries not built in --check mode); 3 a tool is missing.
#
# Written to be read on a small terminal: one line per check, no colour.

set -uo pipefail

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE=.
ROOT=$(CDPATH= cd -- "$HERE/../.." 2>/dev/null && pwd) || ROOT=.

TREE="$ROOT/out/camera-vendor/tree"
SYSTEM="$ROOT/work/vivo/root/system"
PREBUILT="$ROOT/hw/camera/prebuilt"
CHECK=0

say() { printf '%s\n' "$*"; }
ok()  { printf 'OK    %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*" >&2; }
die() { printf 'ERROR %s\n' "$1" >&2; exit "${2:-2}"; }

usage() { sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
  case "$1" in
    --tree) TREE=${2:-}; shift 2 ;;
    --system) SYSTEM=${2:-}; shift 2 ;;
    --prebuilt) PREBUILT=${2:-}; shift 2 ;;
    --check) CHECK=1; shift ;;
    -h|--help) usage ;;
    *) die "unknown option: $1 (try --help)" 2 ;;
  esac
done

for t in readelf awk; do
  command -v "$t" >/dev/null 2>&1 || die "$t is missing" 3
done
for d in "$TREE" "$SYSTEM"; do
  if [ -e "$d/FIXTURE-MARKER" ] && [ "${ORIGINOS_FIXTURE:-0}" != "1" ]; then
    say "REFUSED: FIXTURE-MARKER in $d: this is not a real tree"
    exit 2
  fi
done
[ -s "$PREBUILT/REQUIRED" ] || { say "MISSING REQUIRED: $PREBUILT/REQUIRED"; exit 2; }
[ -d "$SYSTEM" ] || { say "MISSING system tree: $SYSTEM (--system)"; exit 2; }

# The ten sonames, in the order of REQUIRED.
SONAMES=$(grep -v '^[[:space:]]*#' "$PREBUILT/REQUIRED" | grep -v '^[[:space:]]*$')

# A source for one soname: the vendor tree in tree mode, the vivo tree for the
# seven and the prebuilt folder for the three in check mode.
source_of() {
  local n=$1
  if [ "$CHECK" = 0 ]; then
    printf '%s\n' "$TREE/lib64/$n"
    return 0
  fi
  case "$n" in
    *provider@2.*) printf '%s\n' "$PREBUILT/vendor/lib64/$n" ;;
    *)
      printf '%s\n' "$SYSTEM/lib64/$n" ;;
  esac
}

resolve() {
  local n=$1 d
  for d in "$TREE/lib64" "$TREE/lib64/hw" "$TREE/lib" "$TREE/lib/hw" \
           "$SYSTEM/lib64" "$SYSTEM/lib64/hw" "$SYSTEM/lib" "$SYSTEM/lib/hw"; do
    { [ -e "$d/$n" ] || [ -L "$d/$n" ]; } && return 0
  done
  return 1
}

MISSING=0
PROVIDER_MISSING=0
NEEDED=0
RESOLVED=0
CHECKED=0

check_one() { # path label
  local f=$1 label=$2 n class mach soname
  [ -s "$f" ] || { bad "$label: missing ($f)"; MISSING=$((MISSING + 1)); return 0; }
  class=$(readelf -h "$f" 2>/dev/null | awk '/Class:/{print $2}')
  mach=$(readelf -h "$f" 2>/dev/null | awk '/Machine:/{print $2}')
  if [ "$class" != "ELF64" ] || [ "$mach" != "AArch64" ]; then
    bad "$label: $class/$mach, not ELF64/AArch64"
    MISSING=$((MISSING + 1))
    return 0
  fi
  soname=$(readelf -d "$f" 2>/dev/null | awk -F'[][]' '/SONAME/{print $2}')
  if [ -n "$soname" ] && [ "$soname" != "$(basename "$f")" ]; then
    bad "$label: SONAME $soname, file $(basename "$f")"
    MISSING=$((MISSING + 1))
    return 0
  fi
  CHECKED=$((CHECKED + 1))
  for n in $(readelf -d "$f" 2>/dev/null | awk -F'[][]' '/NEEDED/{print $2}'); do
    NEEDED=$((NEEDED + 1))
    if resolve "$n"; then
      RESOLVED=$((RESOLVED + 1))
    else
      bad "$label: NEEDED $n is not in the vendor tree or the system tree"
      MISSING=$((MISSING + 1))
    fi
  done
}

if [ "$CHECK" = 1 ]; then
  say "camera closure, check mode (no vendor tree)"
  for n in $SONAMES; do
    f=$(source_of "$n")
    if [ ! -s "$f" ]; then
      case "$n" in
        *provider@2.*)
          say "MISSING $n: not built (run hw/camera/prebuilt/build-provider.sh)"
          PROVIDER_MISSING=$((PROVIDER_MISSING + 1))
          MISSING=$((MISSING + 1)) ;;
        *)
          bad "$n: not in $SYSTEM/lib64"
          MISSING=$((MISSING + 1)) ;;
      esac
      continue
    fi
    check_one "$f" "$n"
  done
  if [ "$MISSING" -gt 0 ]; then
    say ""
    if [ "$PROVIDER_MISSING" = "$MISSING" ]; then
      say "CAMERA-CLOSURE: MISSING $MISSING provider libraries (not built)"
      exit 2
    fi
    say "CAMERA-CLOSURE: FAIL"
    exit 1
  fi
  say ""
  say "CAMERA-CLOSURE: PASS ($CHECKED files, $NEEDED NEEDED, $RESOLVED resolved)"
  exit 0
fi

[ -d "$TREE" ] || { say "MISSING vendor tree: $TREE (--tree)"; exit 2; }
SERVICE="$TREE/bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64"
[ -s "$SERVICE" ] || { say "MISSING camera service: $SERVICE"; exit 2; }

say "camera closure, vendor tree $TREE"
say "system tree $SYSTEM"
say ""
check_one "$SERVICE" "camera service"
for n in $SONAMES; do
  check_one "$TREE/lib64/$n" "$n"
done

say ""
say "files $CHECKED, NEEDED $NEEDED, resolved $RESOLVED, missing $MISSING"
if [ "$MISSING" -gt 0 ]; then
  say "CAMERA-CLOSURE: FAIL"
  exit 1
fi
say "CAMERA-CLOSURE: PASS"
exit 0
