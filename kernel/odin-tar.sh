#!/usr/bin/env bash
# Pack boot.img into a tar that Odin accepts in the AP slot.
#
# The archive holds one member, `boot.img`, and nothing else: Odin reads the
# member name to decide which partition it writes. The archive is byte-identical
# on every run (ustar, owner 0/0, fixed date), so its sha256 is a usable proof.
#
# The size of boot.img is checked against the boot partition before the tar is
# written: an image one byte over is not written by dd and not written by Odin.
#
# Usage:
#   bash kernel/odin-tar.sh <boot.img> [out.tar]
#
# Exit status: 0 the tar is written, 1 bad input or image too big.

set -euo pipefail

BOOT="${1:-}"
OUT="${2:-boot-x1s-fit.tar}"
BOOT_MAX="${BOOT_MAX:-61865984}"

[ -n "$BOOT" ] || { echo "usage: odin-tar.sh <boot.img> [out.tar]" >&2; exit 1; }
[ -s "$BOOT" ] || { echo "error: no such file or empty: $BOOT" >&2; exit 1; }

SZ=$(stat -c %s "$BOOT")
if [ "$SZ" -gt "$BOOT_MAX" ]; then
  echo "error: boot.img is $SZ bytes, the boot partition holds $BOOT_MAX" >&2
  exit 1
fi

# The header, so a wrong file is refused here and not by the phone.
python3 - "$BOOT" <<'PY'
import struct, sys
b = open(sys.argv[1], "rb").read(2048)
if b[:8] != b"ANDROID!":
    sys.exit(f"{sys.argv[1]}: not an Android boot image")
ks, _, rs, _, _, _, _, ps, hv, _ = struct.unpack_from("<10I", b, 8)
print(f"boot.img: {ks} byte kernel, {rs} byte ramdisk, page {ps}, header v{hv}")
PY

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cp "$BOOT" "$TMP/boot.img"

# Odin does not need md5 or a fancy name; it needs a tar with the right member.
tar --format=ustar --owner=0 --group=0 --numeric-owner \
    --mtime='2026-01-01 00:00:00 UTC' \
    -cf "$OUT" -C "$TMP" boot.img

echo "---- tar -tvf $OUT"
tar -tvf "$OUT"
echo "----"
echo "tar:    $(stat -c %s "$OUT") bytes"
echo "sha256: $(sha256sum "$OUT" | cut -d' ' -f1)  $(basename "$OUT")"
