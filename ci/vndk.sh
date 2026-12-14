#!/usr/bin/env bash
# Stage 16b: the VNDK 30 apex, before the system image is packed.
#
# The vendor is an Android 11 vendor: its HALs are built against VNDK 30. The
# vivo system has no com.android.vndk.* apex at all (docs/VNDK-APEX.md), so
# those HALs cannot load: the screen stays black. The reference port ships the
# apex in its system image, so this build puts it there too.
#
# hw/vndk/fetch.sh gets the file from the reference system image at build time
# and checks its own sha256. This stage checks it again, puts it in
# system/apex/ of the tree ci/build9.sh packs, and reads it back.
#
# Hard stop: another size, another sha256, a missing file, or a file that does
# not read back at the packed path.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"; T="$W/vivo/root"
{ echo ""; echo "## 16b. VNDK 30 apex"; echo ""; } >> "$R"

NAME=com.android.vndk.v30.apex
BYTES=114761728
SHA=af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b

abort() {
  echo "- ECHEC: $*" >> "$R"
  echo "$*" > "$PWD/reports/abort.txt"
  echo "ERROR: $*"
  exit 1
}

# REHEARSE=1 skips the fetch: hw/vndk/fetch.sh downloads a 4.5 GiB reference
# image and the apex has a fixed sha256, which a dry run cannot produce.
# Never set in CI.
if [ "${REHEARSE:-0}" = 1 ]; then
  echo "- REHEARSE: skipped, hw/vndk/fetch.sh needs a 4.5 GiB image" >> "$R"
  echo "- REHEARSE: $NAME is NOT in the packed system" >> "$R"
  echo "SKIP vndk (REHEARSE)"
  exit 0
fi

S="$T/system"
[ -d "$S/system/priv-app" ] && S="$S/system"
[ -d "$S" ] || abort "no vivo system tree under $T"
DIR="$S/apex"
echo "- tree packed by build9: ${S#$W/}" >> "$R"

# out/ is owned by root by now (the build writes the images with sudo), so the
# download goes to work/: fetch.sh writes two 4.5 GiB files before it cleans up.
V="$W/vndk"
mkdir -p "$V"
[ -s "$V/$NAME" ] || {
  echo "- fetch: sh hw/vndk/fetch.sh $V" >> "$R"
  sh hw/vndk/fetch.sh "$V" >> "$R" 2>&1 || abort "hw/vndk/fetch.sh did not give $NAME (see reports/last-run.md)"
}

got=$(stat -c%s "$V/$NAME" 2>/dev/null || echo 0)
[ "$got" = "$BYTES" ] || abort "$NAME is $got bytes, want $BYTES"
got=$(sha256sum "$V/$NAME" | cut -d' ' -f1)
[ "$got" = "$SHA" ] || abort "$NAME has sha256 $got, want $SHA"
echo "- source: $V/$NAME $BYTES bytes, sha256 $got" >> "$R"

sudo mkdir -p "$DIR" || abort "cannot create $DIR"
sudo cp -f "$V/$NAME" "$DIR/$NAME" || abort "cannot write $DIR/$NAME"
sudo chmod 0644 "$DIR/$NAME"

for f in "$DIR/$NAME"; do
  sudo test -f "$f" || abort "$NAME is not at ${DIR#$W/}, the path the packed system reads"
done
got=$(sudo sha256sum "$DIR/$NAME" | cut -d' ' -f1)
[ "$got" = "$SHA" ] || abort "$NAME at ${DIR#$W/} has sha256 $got, want $SHA"
echo "- in tree: ${DIR#$W/}/$NAME $(sudo stat -c%s "$DIR/$NAME") bytes, sha256 $got" >> "$R"

# Free room is the reason the two apps are cut in build9: say the number.
echo "- free in super before packing: see ci/build12.sh; this file adds 109 Mio" >> "$R"
echo "VNDK $DIR/$NAME $SHA"
exit 0
