#!/bin/sh
# selftest.sh - test the vendor replacement installer without a phone.
#
# It runs the update-binary of a built zip against a fake /dev/block and a fake
# /sdcard, with a fake getprop. The device paths are rewritten in a copy of the
# script; the real script keeps the real paths.
#
#   sh hw/vendor/selftest.sh out/OriginOS7-vendor-x1s.zip
#
# The zip must already exist: a full run writes 253 MiB into the temporary
# directory. Exit code 0 means every check passed.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
ROOT=$(cd "$HERE/../.." && pwd)
ZIP=${1:-"$ROOT/out/OriginOS7-vendor-x1s.zip"}
[ -s "$ZIP" ] || { echo "no zip: $ZIP"; echo "usage: sh hw/vendor/selftest.sh <zip>"; exit 2; }
ZIP=$(cd "$(dirname "$ZIP")" && pwd)/$(basename "$ZIP")

T=$(mktemp -d 2>/dev/null || echo "/tmp/vendor-selftest-$$")
mkdir -p "$T" || exit 1
trap 'rm -rf "$T"' 0 1 2 15

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); printf 'OK   %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
has() {
  if grep -q -F -- "$2" "$T/run.txt" 2>/dev/null; then pass "$1"; else fail "$1"; fi
}

echo "1. fake phone"
D=$T/dev/block/by-name
M=$T/dev/block/mapper
mkdir -p "$D" "$M" "$T/bin" "$T/sdcard"
truncate -s 268435456 "$D/boot" || exit 1
truncate -s 253452288 "$M/vendor" || exit 1
head -c 65536 /dev/zero > "$T/vendor.keep"

cat > "$T/bin/getprop" <<'EOF'
#!/bin/sh
case "$1" in
  ro.boot.em.model) echo "${FAKE_MODEL:-SM-G980F}" ;;
  ro.product.device) echo "${FAKE_DEVICE:-x1s}" ;;
  ro.build.product) echo "${FAKE_DEVICE:-x1s}" ;;
esac
EOF
chmod +x "$T/bin/getprop"

echo "2. unpack"
mkdir -p "$T/pkg"
( cd "$T/pkg" && unzip -q "$ZIP" ) || { echo "cannot unzip"; exit 1; }
sed -e "s|/dev/block/by-name/|$D/|g" \
    -e "s|/dev/block/mapper/|$M/|g" \
    -e "s|/sdcard/|$T/sdcard/|g" \
    "$T/pkg/META-INF/com/google/android/update-binary" > "$T/pkg/run.sh"
sed -e "s|/dev/block/by-name/|$D/|g" \
    -e "s|/dev/block/mapper/|$M/|g" \
    "$T/pkg/check-vendor.sh" > "$T/pkg/check.new"
mv "$T/pkg/check.new" "$T/pkg/check-vendor.sh"

run() {
  ( cd "$T/pkg" && PATH="$T/bin:$PATH" sh ./run.sh ) > "$T/run.txt" 2>&1
  echo $?
}
untouched() { head -c 65536 "$M/vendor" | cmp -s - "$T/vendor.keep"; }

echo "3. refusals"
FAKE_MODEL=beyond1 run > /dev/null
has 'wrong model: refused' 'E3004'
untouched && pass 'wrong model: vendor untouched' || fail 'wrong model: vendor untouched'

FAKE_DEVICE=beyond2 run > /dev/null
has 'wrong device: refused' 'E3004'

mv "$T/pkg/vendor.img" "$T/pkg/vendor.keep"
run > /dev/null
has 'missing vendor.img: refused' 'E1000'
untouched && pass 'missing vendor.img: vendor untouched' || fail 'missing vendor.img: vendor untouched'
mv "$T/pkg/vendor.keep" "$T/pkg/vendor.img"

cp "$T/pkg/vendor.img" "$T/pkg/v.keep"
printf 'x' >> "$T/pkg/vendor.img"
run > /dev/null
has 'damaged vendor.img: refused' 'E1000'
untouched && pass 'damaged vendor.img: vendor untouched' || fail 'damaged vendor.img: vendor untouched'
mv "$T/pkg/v.keep" "$T/pkg/vendor.img"

truncate -s 1024 "$T/vendor.small"
mv "$M/vendor" "$T/vendor.ok"
mv "$T/vendor.small" "$M/vendor"
run > /dev/null
has 'vendor partition too small: refused' 'E1002'
mv "$T/vendor.ok" "$M/vendor"

echo "4. good install"
CODE=$(run)
[ "$CODE" = 0 ] && pass 'install: exit 0' || { fail 'install: exit 0'; tail -5 "$T/run.txt"; }
has 'install: done printed' 'done: vendor is the LineageOS 24.0 x1s image'
cmp -s "$M/vendor" "$T/pkg/vendor.img" && pass 'install: vendor written' || fail 'install: vendor written'
has 'install: odm left alone' 'odm: no image in this package'
[ -s "$T/sdcard/OriginOS7-backup/vendor-before-vendorzip.img" ] \
  && pass 'install: vendor backed up' || fail 'install: vendor backed up'
head -c 268435456 /dev/zero | cmp -s - "$D/boot" \
  && pass 'install: boot untouched' || fail 'install: boot untouched'

echo "5. audit"
if bash "$ROOT/tools/audit/audit-zip.sh" --deep "$ZIP" > "$T/audit.txt" 2>&1; then
  pass 'audit: PASS'
else
  fail 'audit: PASS'
  tail -5 "$T/audit.txt"
fi

printf '\n%s reussites, %s echecs\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
