#!/bin/sh
# selftest.sh - test the base restore installer without a phone.
#
# It runs the update-binary of a built zip against a fake /dev/block and a fake
# /sdcard, with a fake getprop. The device paths are rewritten in a copy of the
# script; the real script keeps the real paths.
#
#   sh hw/base/selftest.sh out/OriginOS7-base-x1s.zip
#
# The zip must already exist: a full run writes 1.14 GiB into the temporary
# directory. Exit code 0 means every check passed.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
ROOT=$(cd "$HERE/../.." && pwd)
ZIP=${1:-"$ROOT/out/OriginOS7-base-x1s.zip"}
[ -s "$ZIP" ] || { echo "no zip: $ZIP"; echo "usage: sh hw/base/selftest.sh <zip>"; exit 2; }
ZIP=$(cd "$(dirname "$ZIP")" && pwd)/$(basename "$ZIP")

T=$(mktemp -d 2>/dev/null || echo "/tmp/base-selftest-$$")
mkdir -p "$T" || exit 1
trap 'rm -rf "$T"' 0 1 2 15

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); printf 'OK   %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
has() {
  if [ -f "$1" ] && grep -q -F -- "$2" "$1" 2>/dev/null; then pass "$3"; else fail "$3"; fi
}

echo "1. fake phone"
D="$T/dev/block/by-name"
M="$T/dev/block/mapper"
mkdir -p "$D" "$M" "$T/bin" "$T/sdcard"
truncate -s 67108864 "$D/boot" || exit 1
truncate -s 8388608 "$D/dtbo" || exit 1
truncate -s 1072431104 "$M/vendor" || exit 1
truncate -s 540672 "$M/odm" || exit 1
head -c 1048576 /dev/zero > "$T/boot.keep"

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
rm -rf "$T/pkg"
mkdir -p "$T/pkg"
( cd "$T/pkg" && unzip -q "$ZIP" ) || { echo "cannot unzip"; exit 1; }
sed -e "s|/dev/block/by-name/|$D/|g" \
    -e "s|/dev/block/mapper/|$M/|g" \
    -e "s|/sdcard/|$T/sdcard/|g" \
    "$T/pkg/META-INF/com/google/android/update-binary" > "$T/pkg/run.sh"
for f in "$T/pkg/check-base.sh"; do
  sed -e "s|/dev/block/by-name/|$D/|g" \
      -e "s|/dev/block/mapper/|$M/|g" "$f" > "$f.new"
  mv "$f.new" "$f"
done

run() {
  ( cd "$T/pkg" && PATH="$T/bin:$PATH" sh ./run.sh ) > "$T/run.txt" 2>&1
  echo $?
}
untouched() {
  head -c 1048576 "$D/boot" | cmp -s - "$T/boot.keep"
}

echo "3. refusals"
FAKE_MODEL=beyond1 run > /dev/null
has "$T/run.txt" 'E3004' 'wrong model: refused'
untouched && pass 'wrong model: boot untouched' || fail 'wrong model: boot untouched'

FAKE_DEVICE=beyond1 run > /dev/null
has "$T/run.txt" 'E3004' 'wrong device: refused'

mv "$T/pkg/odm.img" "$T/pkg/odm.keep"
run > /dev/null
has "$T/run.txt" 'E1000' 'missing odm.img: refused'
untouched && pass 'missing odm.img: boot untouched' || fail 'missing odm.img: boot untouched'
mv "$T/pkg/odm.keep" "$T/pkg/odm.img"

cp "$T/pkg/boot.img" "$T/pkg/boot.keep"
printf 'x' >> "$T/pkg/boot.img"
run > /dev/null
has "$T/run.txt" 'E1000' 'damaged boot.img: refused'
untouched && pass 'damaged boot.img: boot untouched' || fail 'damaged boot.img: boot untouched'
mv "$T/pkg/boot.keep" "$T/pkg/boot.img"

mv "$M/vendor" "$T/vendor.keep"
run > /dev/null
has "$T/run.txt" 'E1002' 'no vendor partition: refused'
untouched && pass 'no vendor partition: boot untouched' || fail 'no vendor partition: boot untouched'
mv "$T/vendor.keep" "$M/vendor"

echo "4. good install"
CODE=$(run)
[ "$CODE" = "0" ] && pass 'install: exit 0' || { fail 'install: exit 0'; tail -5 "$T/run.txt"; }
has "$T/run.txt" 'done: boot, dtbo, vendor and odm' 'install: done printed'
for p in boot dtbo; do
  if cmp -s "$D/$p" "$T/pkg/$p.img"; then pass "install: $p written"; else fail "install: $p written"; fi
done
for p in vendor odm; do
  if cmp -s "$M/$p" "$T/pkg/$p.img"; then pass "install: $p written"; else fail "install: $p written"; fi
done
[ -s "$T/sdcard/OriginOS7-backup/boot-before-base.img" ] && pass 'install: boot backed up' || fail 'install: boot backed up'
[ -s "$T/sdcard/OriginOS7-backup/dtbo-before-base.img" ] && pass 'install: dtbo backed up' || fail 'install: dtbo backed up'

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
