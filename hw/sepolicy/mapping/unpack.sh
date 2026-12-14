#!/bin/sh
# Rebuild mapping/30.0.cil from the file stored in this directory.
# The file hw/sepolicy/mapping/30.0.cil.b64 is the gzip of the real Android 11
# mapping/30.0.cil (123 876 bytes). Its suffix says what it was uploaded as, not
# what it holds: this script sniffs the first bytes, so it works either way.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
SRC="$DIR/30.0.cil.b64"
OUT="${1:-$DIR/30.0.cil}"
WANT=006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd

[ -f "$SRC" ] || { echo "missing $SRC"; exit 1; }
MAGIC=$(od -An -tx1 -N2 "$SRC" | tr -d ' ')
case "$MAGIC" in
  1f8b) gzip -dc "$SRC" > "$OUT"; HOW=gzip ;;
  *)    base64 -d "$SRC" > "$OUT"; HOW=base64 ;;
esac
[ "$HOW" = gzip ] || { gzip -dc "$OUT" > "$OUT.tmp" 2>/dev/null && mv "$OUT.tmp" "$OUT"; }
GOT=$(sha256sum "$OUT" | cut -d' ' -f1)
if [ "$GOT" != "$WANT" ]; then
  echo "REFUSED: $OUT has sha256 $GOT, want $WANT"
  exit 2
fi
echo "ok: $OUT $(wc -c < "$OUT") bytes, sha256 $GOT"
