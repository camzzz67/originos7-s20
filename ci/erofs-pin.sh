#!/usr/bin/env bash
# The mkfs.erofs that writes an image layout a 4.19 kernel can mount.
#
# erofs-utils 1.9 dropped the old lz4 layout: it ignores -E legacy-compress and
# sets feature_incompat = 0x1 (LZ4_0PADDING), which the 4.19 kernel of our boot
# image cannot mount. The workflow therefore builds erofs-utils 1.8.1 from a
# pinned tarball. This stage owns that pin: it checks the mkfs.erofs in PATH,
# rebuilds it from the pinned tarball when it is not the right one (with
# --with-selinux: without it --file-contexts does not exist and the image
# ships without SELinux labels), then packs a real probe image and reads the
# bytes back. Any doubt stops the build here, not in the EROFS guard an hour
# later. No silent fallback.
#
# What it records in reports/last-run.md:
#   - the version string of the mkfs.erofs that will be used, its path, its
#     sha256, and the sha256 of the source tarball;
#   - a probe image packed with the options ci/build9.sh uses, including
#     --file-contexts: magic e2e1f5e0 and feature_incompat 00000000 expected.
#
# Usage: bash ci/erofs-pin.sh
# Exit:  0 a pinned 1.8.1 mkfs.erofs with selinux support is in PATH and
#          writes the old layout
#        1 the tool cannot be built, or the probe image is wrong

set -uo pipefail

R="$PWD/reports/last-run.md"
PIN=/usr/local/share/erofs-pin.txt
WANT=1.8.1
TARBALL_SHA=5dbf7b492f7682462b97a77121d43ca7609cd90e65f8c96931aefc820a6f0da3
URL="https://codeload.github.com/erofs/erofs-utils/tar.gz/refs/tags/v$WANT"

say() { echo "$*" >> "$R"; echo "$*"; }

say ""
say "## 0b. erofs-utils, the tool that writes system.img"
say ""

ver_of() { mkfs.erofs --version 2>/dev/null | head -1 | sed 's/.*) //; s/[[:space:]]*$//'; }
has_fc() { mkfs.erofs --help 2>&1 | grep -q -- '--file-contexts'; }

good() {
  command -v mkfs.erofs >/dev/null || return 1
  [ "$(ver_of)" = "$WANT" ] || return 1
  has_fc
}

build_pin() {
  say "- building erofs-utils $WANT from the pinned tarball, with selinux support"
  sudo apt-get install -y -qq build-essential autoconf automake libtool pkg-config \
    liblz4-dev liblzma-dev uuid-dev zlib1g-dev libselinux1-dev >/dev/null 2>&1 \
    || { say "- ECHEC: the build packages of erofs-utils are not installed"; return 1; }
  curl -fsSL -o /tmp/erofs-utils.tgz "$URL" \
    || { say "- ECHEC: $URL cannot be downloaded"; return 1; }
  echo "$TARBALL_SHA  /tmp/erofs-utils.tgz" | sha256sum -c - >/dev/null 2>&1 \
    || { say "- ECHEC: the tarball does not match its pinned sha256 $TARBALL_SHA"; return 1; }
  rm -rf /tmp/erofs-utils && mkdir -p /tmp/erofs-utils
  tar xzf /tmp/erofs-utils.tgz -C /tmp/erofs-utils --strip-components=1 \
    || { say "- ECHEC: the tarball cannot be unpacked"; return 1; }
  ( cd /tmp/erofs-utils \
    && ./autogen.sh >/dev/null 2>&1 \
    && ./configure --prefix=/usr/local --with-selinux >/dev/null 2>&1 \
    && make -j"$(nproc)" >/dev/null 2>&1 \
    && sudo make install >/dev/null 2>&1 ) \
    || { say "- ECHEC: erofs-utils $WANT fails to build (configure --with-selinux)"; return 1; }
  sudo ln -sf /usr/local/bin/mkfs.erofs /usr/bin/mkfs.erofs
  sudo ln -sf /usr/local/bin/fsck.erofs /usr/bin/fsck.erofs
  hash -r 2>/dev/null || true
  return 0
}

if good; then
  say "- mkfs.erofs in PATH is already the pinned build"
else
  say "- mkfs.erofs in PATH is not the pinned $WANT with --file-contexts"
  build_pin || { echo "ERROR: the pinned mkfs.erofs $WANT cannot be built, no build"; exit 1; }
fi

if ! good; then
  say "- ECHEC: after the build, mkfs.erofs is still not $WANT with --file-contexts"
  say "  found: $(command -v mkfs.erofs) version $(ver_of 2>/dev/null || echo unknown)"
  echo "ERROR: mkfs.erofs is not the pinned $WANT with --file-contexts, no build"
  exit 1
fi

BIN=$(command -v mkfs.erofs)
VER=$(ver_of)
BIN_SHA=$(sha256sum "$BIN" | cut -d' ' -f1)
say "- mkfs.erofs: $BIN, version $VER, sha256 $BIN_SHA"
say "- source tarball: $URL, sha256 $TARBALL_SHA"

# A real image, packed here with the options ci/build9.sh uses, read back from
# the bytes: the same four bytes the EROFS guard of ci/images-fit.sh reads.
ST=$(mktemp -d)
mkdir -p "$ST/src/etc/selinux/mapping"
printf 'x\n' > "$ST/src/etc/selinux/mapping/30.0.cil"
head -c 131072 /dev/zero > "$ST/src/libblob"
printf '/etc/selinux/mapping/30.0.cil u:object_r:system_file:s0\n' > "$ST/fc"
mkfs.erofs -zlz4hc,12 -E legacy-compress --mount-point=/system --file-contexts="$ST/fc" \
  "$ST/t.img" "$ST/src" >/dev/null 2>&1
RC=$?
if [ "$RC" != 0 ]; then
  say "- ECHEC: the probe image was not written (mkfs.erofs exit $RC)"
  rm -rf "$ST"
  echo "ERROR: mkfs.erofs cannot write the probe image with --file-contexts, no build"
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

say "- OK: $VER writes layout 1, feature_incompat 0, with --file-contexts: what the 4.19 kernel mounts"
printf 'version=%s\ntarball_sha256=%s\nmkfs_sha256=%s\nsource=codeload.github.com/erofs/erofs-utils/tar.gz/refs/tags/v%s\n' \
  "$WANT" "$TARBALL_SHA" "$BIN_SHA" "$WANT" | sudo tee "$PIN" >/dev/null 2>&1 || true
