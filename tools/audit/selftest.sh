#!/usr/bin/env bash
# selftest.sh - prove that the audit tools say PASS and REFUS at the right time.
#
# Builds two small fake zips for the TEST device of devices.conf:
#   good.zip  writes super, boot and dtbo, with a size check before the write
#   bad.zip   calls update_dynamic_partitions and writes vbmeta
# Then it runs the analyzer and the simulator. No phone, no 9 GiB file.

set -uo pipefail

DIR=$(cd "$(dirname "$0")" && pwd)
CONF=$DIR/devices.conf
TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT

FAILS=0
say() { printf '%s\n' "$*"; }
pass() { say "  [ OK ]  $*"; }
fail() { FAILS=$((FAILS + 1)); say "  [FAIL]  $*"; }

getval() {
  awk -v d=TEST -v k="$1" '
    $1 == d { for (i = 2; i <= NF; i++) {
                split($i, p, "="); if (p[1] == k) { print p[2]; exit } } }
  ' "$CONF"
}
SUPER=$(getval super)
BOOT=$(getval boot)
DTBO=$(getval dtbo)
MINFREE=$(getval min_free)
IMG=$(( SUPER - MINFREE ))

# ---------------------------------------------------------------- fake images
make_super() { # path size
  truncate -s "$2" "$1"
  # liblp geometry at 4096: magic gDla, then a metadata header magic nearby.
  printf '\x67\x44\x6c\x61' | dd of="$1" bs=1 seek=4096 conv=notrunc status=none
  printf '\x30\x50\x4c\x41' | dd of="$1" bs=1 seek=8192 conv=notrunc status=none
}
sha() { sha256sum "$1" | cut -d' ' -f1; }

build_zip() { # dir, script, destzip
  local d=$1 script=$2 out=$3
  rm -rf "$d"; mkdir -p "$d/META-INF/com/google/android"
  make_super "$d/super.img" "$IMG"
  truncate -s "$BOOT" "$d/boot.img"
  truncate -s "$DTBO" "$d/dtbo.img"
  printf 'fake update-binary\n' > "$d/META-INF/com/google/android/update-binary"
  printf '%s\n' "$script" > "$d/META-INF/com/google/android/updater-script"
  cat > "$d/check-super.sh" <<EOF
#!/sbin/sh
DEV=/dev/block/by-name/super
EXPECTED=$IMG
REAL=\$(blockdev --getsize64 "\$DEV")
if [ "\$REAL" -lt "\$EXPECTED" ]; then exit 10; fi
exit 0
EOF
  {
    printf '%s  %s  super.img\n' "$(sha "$d/super.img")" "$(stat -c%s "$d/super.img")"
    printf '%s  %s  boot.img\n'  "$(sha "$d/boot.img")"  "$(stat -c%s "$d/boot.img")"
    printf '%s  %s  dtbo.img\n'  "$(sha "$d/dtbo.img")"  "$(stat -c%s "$d/dtbo.img")"
  } > "$d/images.sha256"
  printf 'super (whole image, metadata inside)  %s bytes\nboot  %s bytes\ndtbo  %s bytes\n' \
    "$IMG" "$BOOT" "$DTBO" > "$d/FLASH-INFO.txt"
  ( cd "$d" && zip -rq "$out" . )
}

GOOD_SCRIPT='assert(run_program("/sbin/dd", "if=/dev/block/by-name/boot", "of=/sdcard/boot.img") == "0", "E5001");
if (run_program("/sbin/sh", package_extract_file("check-super.sh")) != "0") then
  abort("E1002: super check failed");
endif;
assert(package_extract_file("super.img", "/dev/block/by-name/super"), "E1001: super write failed");
package_extract_file("boot.img", "/dev/block/by-name/boot") || abort("E1001: boot failed");
package_extract_file("dtbo.img", "/dev/block/by-name/dtbo") || abort("E1001: dtbo failed");'

BAD_SCRIPT='assert(update_dynamic_partitions(package_extract_file("dynamic_partitions_op_list"), package_extract_file("unsparse_super_empty.img")));
assert(package_extract_file("super.img", "/dev/block/by-name/super"), "E1001");
package_extract_file("vbmeta.img", "/dev/block/by-name/vbmeta");'

say "1. Build the fake zips"
build_zip "$TMP/good" "$GOOD_SCRIPT" "$TMP/good.zip"
build_zip "$TMP/bad"  "$BAD_SCRIPT"  "$TMP/bad.zip"
pass "good.zip $(( $(stat -c%s "$TMP/good.zip") / 1024 )) KiB, image $IMG bytes"
say ""

say "2. The analyzer must PASS the safe zip"
if bash "$DIR/audit-zip.sh" "$TMP/good.zip" --device TEST --conf "$CONF" > "$TMP/good.log" 2>&1; then
  pass "good.zip: PASS"
else
  fail "good.zip was refused"
  sed 's/^/    /' "$TMP/good.log"
fi
grep -q 'VERDICT: PASS' "$TMP/good.log" && pass "the verdict line says PASS" \
  || fail "no PASS verdict"

say ""
say "3. The analyzer must REFUSE the unsafe zip"
if bash "$DIR/audit-zip.sh" "$TMP/bad.zip" --device TEST --conf "$CONF" > "$TMP/bad.log" 2>&1; then
  fail "bad.zip was accepted"
else
  pass "bad.zip: REFUS"
fi
for want in "update_dynamic_partitions" "vbmeta"; do
  if grep -q "$want" "$TMP/bad.log"; then
    pass "the refusal names $want"
  else
    fail "the refusal does not name $want"
  fi
done

say ""
say "4. The size check must refuse an oversized image"
cp -r "$TMP/good" "$TMP/big"
truncate -s $(( SUPER + 4096 )) "$TMP/big/super.img"
( cd "$TMP/big" && zip -rq "$TMP/big.zip" . )
if bash "$DIR/audit-zip.sh" "$TMP/big.zip" --device TEST --conf "$CONF" > "$TMP/big.log" 2>&1; then
  fail "an oversized super.img was accepted"
else
  pass "oversized super.img: REFUS"
  grep -q 'past the end' "$TMP/big.log" && pass "the refusal says the write goes past the end" \
    || fail "the refusal does not say why"
fi

say ""
say "5. The simulator must pass"
if bash "$DIR/simulate-write.sh" --device TEST --conf "$CONF" > "$TMP/sim.log" 2>&1; then
  pass "simulate-write.sh: PASS"
else
  fail "simulate-write.sh failed"
  sed 's/^/    /' "$TMP/sim.log"
fi
grep -q 'stayed inside its partition' "$TMP/sim.log" \
  && pass "the simulator says every write stayed inside its partition" \
  || fail "no in-bounds verdict"

say ""
if [ "$FAILS" -gt 0 ]; then
  say "SELFTEST: FAIL - $FAILS problem(s)"
  exit 1
fi
say "SELFTEST: PASS - the audit accepts a safe zip and refuses an unsafe one"
exit 0
