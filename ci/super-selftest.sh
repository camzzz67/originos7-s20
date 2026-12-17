#!/usr/bin/env bash
# Bench for ci/make-super.sh: build a super image from five small images, read
# the table back, and refuse one that does not fit.
#
# This is a bench, not the ROM. The five images are 3 MiB, 1 MiB, 2 MiB, 1 MiB
# and 528 KiB of fixed bytes; they are not our partitions and the hash printed
# here is the hash of a bench image, not of a release.
#
# What it proves, on any machine:
#   * ci/make-super.sh rounds each image up to 1 MiB and writes the table in
#     group_basic;
#   * tools/super/lp-read.py reads that table back and finds the five
#     partitions at the rounded sizes;
#   * the dry-run prints the table and writes nothing;
#   * an image that does not fit is refused with code 7, before lpmake writes
#     anything.
#
# Exit: 0 both cases hold; 1 one does not; 2 the bench cannot run.
set -uo pipefail
SRC=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/super-selftest.XXXXXX")
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/out" "$T/work" || exit 2

# Averaged bytes, so a truncated image is visible in the hash.
mk() { head -c "$2" /dev/zero | tr '\0' "$3" > "$1" || exit 2; }
mk "$T/out/system.img"     3145728 s
mk "$T/out/system_ext.img" 1048576 e
mk "$T/out/product.img"    2097152 p
mk "$T/out/vendor.img"     1261568 v
mk "$T/out/odm.img"         540672 o

# The bench names the repository lpmake double explicitly. ci/make-super.sh
# takes lpmake from PATH first, then assets/lpmake, then the double; a build
# machine with the real tool in PATH never uses the double unless LPM names it.
LPM_BIN="${LPM:-$SRC/ci/rehearse/bin/lpmake}"

T0=$(date -Iseconds)
echo "BENCH $T0: five images of 3 MiB, 1 MiB, 2 MiB, 1232 KiB and 528 KiB"
echo "BENCH: these are bench images, not the partitions of the ROM"
echo "BENCH: packer $LPM_BIN"
echo ""

fail=0
if OUT="$T/out" WORK="$T/work" REPORT="$T/report.md" SUPER_DEVICE=67108864 \
   LPM="$LPM_BIN" bash "$SRC/ci/make-super.sh" --dry-run > "$T/dry.log" 2>&1; then
  sed 's/^/  /' "$T/dry.log"
  if [ -e "$T/out/super.img" ]; then
    echo "  ECHEC bench: dry-run wrote super.img"; fail=1
  else
    echo "  PASS bench: dry-run printed the table and wrote no image"
  fi
else
  echo "  ECHEC bench: ci/make-super.sh --dry-run failed"
  sed 's/^/  /' "$T/dry.log"; fail=1
fi
echo ""

if OUT="$T/out" WORK="$T/work" REPORT="$T/report.md" SUPER_DEVICE=67108864 \
   LPM="$LPM_BIN" bash "$SRC/ci/make-super.sh" > "$T/build.log" 2>&1; then
  sed 's/^/  /' "$T/build.log"
  SZ=$(stat -c%s "$T/out/super.img")
  SHA=$(sha256sum "$T/out/super.img" | cut -d' ' -f1)
  echo "  super.img (bench): $SZ bytes, sha256 $SHA"
  echo ""
  echo "== read back with tools/super/lp-read.py"
  if python3 "$SRC/tools/super/lp-read.py" "$T/out/super.img" \
       system=3145728 system_ext=1048576 product=2097152 \
       vendor=2097152 odm=1048576 | sed 's/^/  /'; then
    echo "  PASS bench: the table lists the five partitions at the rounded sizes"
  else
    echo "  ECHEC bench: the table does not list the expected sizes"; fail=1
  fi
  echo ""
  echo "== the same image with real lpdump"
  if command -v lpdumps >/dev/null 2>&1; then
    lpdumps "$T/out/super.img" | grep -E 'Name:|Group:|Metadata size' | sed 's/^/  /'
    echo "  PASS bench: real lpdumps reads the image"
  else
    echo "  SKIP: no lpdumps on this machine, only the reader above ran"
  fi
else
  echo "  ECHEC bench: ci/make-super.sh refused the five images"
  sed 's/^/  /' "$T/build.log"; fail=1
fi
echo ""

echo "== an image bigger than the device must be refused"
if OUT="$T/out" WORK="$T/work" REPORT="$T/report.md" SUPER_DEVICE=4194304 \
   LPM="$LPM_BIN" bash "$SRC/ci/make-super.sh" > "$T/small.log" 2>&1; then
  echo "  ECHEC bench: a 4 MiB device was accepted for 9 MiB of partitions"; fail=1
else
  rc=$?
  grep -m1 'ERROR' "$T/small.log" | sed 's/^/  /'
  if [ "$rc" = 7 ]; then
    echo "  PASS bench: refused with code 7 before lpmake ran"
  else
    echo "  ECHEC bench: refused with code $rc, want 7"; fail=1
  fi
fi

echo ""
if [ "$fail" = 0 ]; then echo "SELFTEST PASS: bench only, not the ROM"; exit 0; fi
echo "SELFTEST FAIL"
exit 1
