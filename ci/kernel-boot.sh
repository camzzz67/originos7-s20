#!/usr/bin/env bash
# kernel-boot.sh - give the ROM build the boot.img of our own kernel, checked.
#
# Prints, on stdout, the absolute path of the boot.img the pack must carry. A
# child cannot export to the shell that called it, so the caller does:
#   KERNEL_BOOT=$(bash ci/kernel-boot.sh) || exit 1
# Everything else (diagnosis, the report) goes to stderr and reports/kernel.txt.
#
# Where the file comes from:
#   * KERNEL_BOOT_SRC=<file>: a local file. Test hook of ci/rehearse.sh, and
#     the way to use a boot.img built by hand.
#   * otherwise the artifact of the last successful run of
#     .github/workflows/kernel.yml, found with `gh`.
#
# In both cases the bytes are checked against kernel/boot-source-pinned.txt:
#   <bytes> <sha256> <origin>
# A different size or a different sha256 stops the build (exit 2). This is the
# source boot, the artifact of kernel.yml, before the ramdisk edit. The pin of
# the boot.img the build really packs (source + hw/boot/05-ramdisk-fstab.sh) is
# kernel/boot-pinned.txt; tools/verify/check-zip.sh checks the zip against it.
#
# When no kernel can be found:
#   ALLOW_STOCK_BOOT=1  exit 0, print nothing, and write a warning in capitals.
#                       The caller then falls back to the ArtisanROM boot.img.
#   anything else       exit 1. The build stops: a pack with a kernel nobody
#                       built here is the failure this stage exists to prevent.
#
# Re-pin after a new kernel build:
#   bash ci/kernel-boot.sh --pin kernel/out/<tag>/boot.img
set -uo pipefail
# Size of the boot partition of x1s on the firmware of SW REV 23, in bytes: 59
# MiB. Measured with blockdev --getsize64 on the phone, and the same number is
# in the LineageOS device tree (BOARD_BOOTIMAGE_PARTITION_SIZE).
BOOT_MAX="${BOOT_MAX:-61865984}"
W="${WORK:-$PWD/work}"
R="$PWD/reports/kernel.txt"
PIN="${KERNEL_PIN_FILE:-${KERNEL_SOURCE_PIN_FILE:-$PWD/kernel/boot-source-pinned.txt}}"
DEST="$W/kernel/boot.img"
mkdir -p "$PWD/reports" "$W/kernel"
: > "$R"

say()  { printf '%s\n' "$*" >&2; printf '%s\n' "$*" >> "$R"; }
die()  { local m=$1 rc=${2:-1}; say "ECHEC: $m"; printf 'KERNEL-BOOT: %s\n' "$m" >&2; exit "$rc"; }

# ------------------------------------------------------------------ --pin
if [ "${1:-}" = "--pin" ]; then
  f=${2:-}
  [ -s "$f" ] || die "--pin needs a boot.img"
  b=$(stat -c%s "$f"); s=$(sha256sum "$f" | cut -d' ' -f1)
  cat > "$PIN" <<EOF
# The source boot.img of the ROM build (ci/kernel-boot.sh): the artifact of a
# kernel.yml run, BEFORE hw/boot/05-ramdisk-fstab.sh. The boot.img the build
# really packs, after that edit, is pinned in kernel/boot-pinned.txt.
#
# Measured on a real build, recorded here on purpose: the ROM workflow
# downloads the artifact of a kernel.yml run and refuses any boot.img whose
# bytes are not these. A new kernel build means a new pin:
#   bash ci/kernel-boot.sh --pin <boot.img>
#
# bytes sha256 origin
$b $s $(basename "$(dirname "$f")")/$(basename "$f")
EOF
  printf 'pinned %s bytes %s\n' "$b" "$s" >&2
  printf '%s\n' "$PIN"
  exit 0
fi

# ------------------------------------------------------------------- pin
[ -s "$PIN" ] || die "no pin file at $PIN: the kernel of the pack is unknown"
read -r PBYTES PSHA PORIGIN <<EOF
$(awk '!/^[[:space:]]*#/ && NF >= 2 { print; exit }' "$PIN")
EOF
case "${PBYTES:-}" in ''|*[!0-9]*) die "$PIN has no '<bytes> <sha256> <origin>' line";; esac
[ "${#PSHA}" = 64 ] || die "$PIN: sha256 '$PSHA' is not 64 hex characters"
say "- source pin: $PBYTES bytes, sha256 $PSHA ($PORIGIN)"

# ----------------------------------------------------------------- source
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
SRC=""; FETCH=1
if [ -n "${KERNEL_BOOT_SRC:-}" ]; then
  # A local file is the whole answer: never fall through to the artifact.
  FETCH=0
  if [ -s "$KERNEL_BOOT_SRC" ]; then
    SRC="$KERNEL_BOOT_SRC"
    say "- source: $KERNEL_BOOT_SRC (KERNEL_BOOT_SRC)"
  elif [ "${ALLOW_STOCK_BOOT:-0}" = 1 ]; then
    say "AVERTISSEMENT: KERNEL_BOOT_SRC=$KERNEL_BOOT_SRC is absent"
  else
    die "KERNEL_BOOT_SRC=$KERNEL_BOOT_SRC is absent"
  fi
fi
if [ "$FETCH" = 1 ] && [ -z "$SRC" ]; then
  command -v gh >/dev/null 2>&1 \
    || die "gh is not installed, so the kernel artifact cannot be fetched"
  ID=$(gh run list --workflow=kernel.yml --status=success --limit 1 \
        --json databaseId -q '.[0].databaseId' 2>>"$R") || ID=""
  [ -n "${ID:-}" ] || {
    [ "${ALLOW_STOCK_BOOT:-0}" = 1 ] && { say "AVERTISSEMENT: no successful kernel.yml run"; } \
      || die "no successful kernel.yml run: build the kernel first"
  }
  if [ -n "${ID:-}" ]; then
    say "- kernel run: $ID (last successful run of kernel.yml)"
    gh run download "$ID" -D "$TMP" >>"$R" 2>&1 \
      || die "run $ID has no downloadable artifact (they expire after 14 days): re-run kernel.yml"
    SRC=$(find "$TMP" -type f -name boot.img -print -quit 2>/dev/null)
    [ -n "${SRC:-}" ] || die "the artifact of run $ID holds no boot.img (kernel.yml must upload kernel/out/*/boot.img)"
  fi
fi

# ------------------------------------------------------------- no kernel
if [ -z "$SRC" ]; then
  [ "${ALLOW_STOCK_BOOT:-0}" = 1 ] || die "no kernel boot.img"
  say ""
  say "############################################################"
  say "#  AVERTISSEMENT: AUCUN NOYAU A NOUS DANS CE PACK           #"
  say "#  ALLOW_STOCK_BOOT=1 : le boot.img d'ArtisanROM est utilise #"
  say "#  Ce pack ne contient pas le noyau compile pour ce depot.   #"
  say "############################################################"
  printf '::warning::ALLOW_STOCK_BOOT=1: the pack carries the ArtisanROM boot.img, not our kernel\n' >&2
  exit 0
fi

# ----------------------------------------------------------------- check
B=$(stat -c%s "$SRC"); S=$(sha256sum "$SRC" | cut -d' ' -f1)
say "- received: $B bytes, sha256 $S"
if [ "$B" -gt "$BOOT_MAX" ]; then
  say "- ECHEC: $B bytes, the boot partition holds $BOOT_MAX bytes"
  die "this boot.img does not fit the boot partition: $B > $BOOT_MAX bytes" 3
fi
say "- fits: $(( BOOT_MAX - B )) bytes free in the boot partition"
if [ "$B" != "$PBYTES" ] || [ "$S" != "$PSHA" ]; then
  say "- ECHEC: the boot.img does not match the source pin"
  die "boot.img is $B bytes / $S, the pin says $PBYTES bytes / $PSHA" 2
fi
cp -f "$SRC" "$DEST" || die "cannot write $DEST"
[ "$(sha256sum "$DEST" | cut -d' ' -f1)" = "$PSHA" ] || die "$DEST changed while copying"
printf '%s\n' "$DEST" > "$W/kernel/boot.path"
say "- copied: $DEST (sha256 $PSHA, unchanged)"
say "KERNEL_BOOT $DEST $PSHA"
printf '%s\n' "$DEST"
exit 0
