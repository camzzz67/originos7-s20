#!/bin/sh
# selftest.sh - test the restore installer without a phone.
#
# Builds the zip, then runs its update-binary against a fake /dev/block and a
# fake /sdcard, with a fake getprop. The device paths are rewritten in a copy of
# the script; the real script keeps the real paths.
#
#   sh tools/restore/selftest.sh
#
# Exit code 0 means every check passed.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
ROOT=$(cd "$HERE/../.." && pwd)
T=$(mktemp -d 2>/dev/null || echo "/tmp/restore-selftest-$$")
mkdir -p "$T" || exit 1
trap 'rm -rf "$T"' 0 1 2 15

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); printf 'OK   %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
has() {
  if [ -f "$1" ] && grep -q -F -- "$2" "$1" 2>/dev/null; then pass "$3"; else fail "$3"; fi
}

echo "1. build the zip"
bash "$HERE/build-restore-zip.sh" --out "$T/out" > "$T/build.log" 2>&1 \
  || { cat "$T/build.log"; echo "build failed"; exit 1; }
ZIP="$T/out/OriginOS7-restore-super-x1s.zip"
[ -s "$ZIP" ] && pass "zip written" || fail "zip written"

echo "2. fake phone"
D="$T/dev/block/by-name"
mkdir -p "$D" "$T/bin" "$T/sdcard"
truncate -s 9437184000 "$D/super" 2>/dev/null || dd if=/dev/zero of="$D/super" bs=1 count=0 seek=9437184000 2>/dev/null
head -c 1048576 /dev/zero > "$D/boot"
head -c 1048576 /dev/zero > "$D/dtbo"
cp "$D/boot" "$D/boot.keep"
cp "$D/dtbo" "$D/dtbo.keep"

cat > "$T/bin/getprop" <<'EOF'
#!/bin/sh
case "$1" in
  ro.boot.em.model) echo "${FAKE_MODEL:-SM-G980F}" ;;
  ro.product.device) echo "${FAKE_DEVICE:-x1s}" ;;
  ro.build.product) echo "${FAKE_DEVICE:-x1s}" ;;
esac
EOF
chmod +x "$T/bin/getprop"

rm -rf "$T/pkg"
mkdir -p "$T/pkg"
( cd "$T/pkg" && unzip -q "$ZIP" ) || { echo "cannot unzip"; exit 1; }
sed -e "s|/dev/block/by-name/|$D/|g" \
    -e "s|/sdcard/|$T/sdcard/|g" \
    -e 's|\[ -b "\$SUPER" \]|[ -e "$SUPER" ]|' \
    "$T/pkg/META-INF/com/google/android/update-binary" > "$T/pkg/run.sh"
# The installer runs "sh check-super.sh": rewrite that file in place, so the
# size check reads the fake partition and not the real one.
sed -e "s|/dev/block/by-name/|$D/|g" "$T/pkg/check-super.sh" > "$T/pkg/check-super.sh.new"
mv "$T/pkg/check-super.sh.new" "$T/pkg/check-super.sh"

run() {
  ( cd "$T/pkg" && PATH="$T/bin:$PATH" sh ./run.sh ) > "$T/run.txt" 2>&1
  echo $?
}

echo "3. refusals"
FAKE_MODEL=beyond1 run > /dev/null
has "$T/run.txt" 'E3004' 'wrong model : refused'
if cmp -s "$D/super" "$T/pkg/super.img"; then fail 'wrong model : super untouched'; else pass 'wrong model : super untouched'; fi

FAKE_DEVICE=beyond1 run > /dev/null
has "$T/run.txt" 'E3004' 'wrong device : refused'

mv "$T/pkg/super.img" "$T/pkg/super.keep"
run > /dev/null
has "$T/run.txt" 'E1000' 'missing super.img : refused'
mv "$T/pkg/super.keep" "$T/pkg/super.img"

cp "$T/pkg/super.img" "$T/pkg/super.keep"
printf 'x' >> "$T/pkg/super.img"
run > /dev/null
has "$T/run.txt" 'E1000' 'damaged super.img : refused'
mv "$T/pkg/super.keep" "$T/pkg/super.img"

echo "4. good install"
CODE=$(run)
[ "$CODE" = "0" ] && pass 'install : exit 0' || fail 'install : exit 0'
has "$T/run.txt" 'done: the super table has its five stock partitions' 'install : done printed'
if cmp -s "$D/super" "$T/pkg/super.img"; then pass 'install : super written'; else fail 'install : super written'; fi
if cmp -s "$D/boot" "$D/boot.keep" 2>/dev/null; then pass 'install : boot untouched'; else fail 'install : boot untouched'; fi
if cmp -s "$D/dtbo" "$D/dtbo.keep" 2>/dev/null; then pass 'install : dtbo untouched'; else fail 'install : dtbo untouched'; fi
[ -s "$T/sdcard/OriginOS7-backup/boot-before-restore.img" ] && pass 'install : boot backed up' || fail 'install : boot backed up'
[ -s "$T/sdcard/OriginOS7-backup/dtbo-before-restore.img" ] && pass 'install : dtbo backed up' || fail 'install : dtbo backed up'

echo "5. audit"
if bash "$ROOT/tools/audit/audit-zip.sh" --deep "$ZIP" > "$T/audit.txt" 2>&1; then
  pass 'audit : PASS'
else
  fail 'audit : PASS'
  tail -5 "$T/audit.txt"
fi

printf '\n%s reussites, %s echecs\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
