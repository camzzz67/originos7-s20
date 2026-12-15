#!/usr/bin/env bash
# The mkfs.erofs that writes an image layout a 4.19 kernel can mount.
#
# erofs-utils 1.9 dropped the old lz4 layout. It ignores -E legacy-compress,
# sets feature_incompat = 0x1 (LZ4_0PADDING), and the 4.19 kernel of our boot
# image cannot mount the result. The workflow therefore builds erofs-utils
# 1.8.1 from a pinned tarball in its Tools step. This stage proves that the
# tool in PATH is that build, writes the three hashes in the report, and stops
# the run on any other version. No silent fallback: a wrong tool writes a
# wrong image, and the kernel refuses it hours later.
#
# What it records in reports/last-run.md:
#   - the version string of the mkfs.erofs that will be used;
#   - where that binary is, and its sha256;
#   - the sha256 of the source tarball the Tools step checked;
#   - a real probe: a tiny image packed here, with -E legacy-compress, whose
#     feature_incompat must read 00000000, the value 4.19 understands.
#
# Usage: bash ci/erofs-pin.sh
# Exit:  0 a pinned 1.8.x mkfs.erofs is in PATH and writes the old layout
#        1 any other version, or a probe image that carries feature_incompat,
#          which the build would ship as an unmountable image

set -uo pipefail

R="$PWD/reports/last-run.md"
PIN=/usr/local/share/erofs-pin.txt
WANT=1.8.1

say() { echo "$*" >> "$R"; echo "$*"; }

say ""
say "## 0b. erofs-utils, the tool that writes system.img"
say ""

if ! command -v mkfs.erofs >/dev/null; then
  say "- ECHEC: no mkfs.erofs in PATH: no system image can be written"
  echo "ERROR: no mkfs.erofs, the build stops here"
  exit 1
fi

BIN=$(command -v mkfs.erofs)
VER=$(mkfs.erofs --version 2>/dev/null | head -1 | sed 's/.*) //; s/[[:space:]]*$//')
VER=${VER:-unknown}
BIN_SHA=$(sha256sum "$BIN" | cut -d' ' -f1)

say "- mkfs.erofs: $BIN, version $VER, sha256 $BIN_SHA"

TARBALL_SHA=not-recorded
if [ -s "$PIN" ]; then
  TARBALL_SHA=$(sed -n 's/^tarball_sha256=//p' "$PIN")
  TARBALL_SHA=${TARBALL_SHA:-not-recorded}
  sed -n 's/^/  /p' "$PIN" >> "$R"
else
  say "- WARN: $PIN is absent, the source tarball hash is not recorded here"
fi

# One version only: the one the probe below was measured on.
case "$VER" in
  "$WANT") : ;;
  1.8|1.8.*) say "- accepted: 1.8.x writes the layout 4.19 mounts" ;;
  *)
    say "- ECHEC: $VER is not $WANT. erofs-utils 1.9 and newer ignore -E legacy-compress,"
    say "  set feature_incompat = 0x1 (LZ4_0PADDING), and the 4.19 kernel of this"
    say "  boot image cannot mount that image. The Tools step of the workflow installs"
    say "  the pinned $WANT; check that /usr/local/bin comes before /usr/bin in PATH."
    echo "ERROR: mkfs.erofs $VER cannot write a 4.19 image, no build"
    exit 1
    ;;
esac

# A real image, packed here with the options ci/build9.sh uses, read back from
# the bytes: the same four bytes the EROFS guard of ci/images-fit.sh reads.
ST=$(mktemp -d)
mkdir -p "$ST/src/etc/selinux/mapping"
printf 'x\n' > "$ST/src/etc/selinux/mapping/30.0.cil"
head -c 131072 /dev/zero > "$ST/src/libblob"
mkfs.erofs -zlz4hc,12 -E legacy-compress --mount-point=/system "$ST/t.img" "$ST/src" >/dev/null 2>&1
RC=$?
if [ "$RC" != 0 ]; then
  say "- ECHEC: the probe image was not written (mkfs.erofs exit $RC)"
  rm -rf "$ST"
  echo "ERROR: mkfs.erofs cannot write the probe image, no build"
  exit 1
fi
MAGIC=$(od -An -tx1 -N4 -j1024 "$ST/t.img" | tr -d ' \n')
INCOMP=$(od -An -tx4 -N4 -j1104 "$ST/t.img" | tr -d ' \n')
rm -rf "$ST"
say "- probe image: magic $MAGIC, feature_incompat $INCOMP"

if [ "$MAGIC" != "e2e1f5e0" ]; then
  say "- ECHEC: the probe image is not EROFS (magic $MAGIC)"
  echo "ERROR: mkfs.erofs wrote no EROFS image, no build"
  exit 1
fi
if [ "$INCOMP" != "00000000" ]; then
  say "- ECHEC: feature_incompat is $INCOMP, not 0: the image is in the >= 5.4"
  say "  layout and the 4.19 kernel of the pinned boot.img cannot mount it"
  echo "ERROR: mkfs.erofs writes a 5.4 layout (feature_incompat $INCOMP), no build"
  exit 1
fi

say "- OK: $VER writes the layout the 4.19 kernel of this boot image mounts"
say "- source tarball sha256: $TARBALL_SHA"
