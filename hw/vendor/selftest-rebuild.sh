#!/usr/bin/env bash
# selftest-rebuild.sh - test hw/vendor/rebuild-vendor.sh without a phone.
#
# It builds two small base images (one ext4, one EROFS), a manifest, a fragment
# and a fake secilc, then runs the real script and checks what it produced and
# what it refused. The zip's installer is checked by reading its shell code: the
# real write path needs a device, so it is not run here.
#
# Needs: mke2fs (e2fsprogs), mkfs.erofs and fsck.erofs (erofs-utils), zip,
# unzip. Stops with an explanation when one is missing.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
SUT=$HERE/rebuild-vendor.sh
T=${TMPDIR:-/tmp}/vendor-rebuild-selftest
PASS=0
FAIL=0

ok()   { PASS=$((PASS+1)); printf 'PASS  %s\n' "$*"; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$*"; }
has()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', wanted '$3')"; fi; }
hasf() { if [ -f "$2" ]; then ok "$1"; else bad "$1 (missing $2)"; fi; }
hasn() { if [ ! -f "$2" ]; then ok "$1"; else bad "$1 ($2 exists)"; fi; }
stop() { printf 'STOP: %s\n' "$*" >&2; exit 2; }

for t in mke2fs mkfs.erofs fsck.erofs zip unzip sha256sum; do
  command -v "$t" >/dev/null 2>&1 || stop "$t is missing. Install e2fsprogs and erofs-utils."
done

rm -rf "$T"
mkdir -p "$T/bin" "$T/fixture/etc/selinux" "$T/frag" || stop "cannot create $T"

# A vendor tree: one CIL, one file context, one unrelated file.
printf '(type hal_camera_default)\n(type hal_camera_service_202604)\n' > "$T/fixture/etc/selinux/vendor_sepolicy.cil"
printf '/vendor/bin/hw/android\\.hardware\\.camera\\.provider-service\\.samsung u:object_r:hal_camera_default_exec:s0\n' > "$T/fixture/etc/selinux/vendor_file_contexts"
printf 'vendor marker\n' > "$T/fixture/marker.txt"
printf ';; placeholder for the public platform policy\n' > "$T/fixture/etc/selinux/plat_pub_versioned.cil"

# Base images: ext4 (populated with -d) and EROFS.
mke2fs -q -t ext4 -d "$T/fixture" "$T/base-ext4.img" 8192 || stop "mke2fs failed"
mkfs.erofs --quiet "$T/base-erofs.img" "$T/fixture" >/dev/null 2>&1 || stop "mkfs.erofs failed"

manifest() {
  # manifest <image> <file> [sha-override]
  local img=$1 out=$2 sha=${3:-}
  [ -n "$sha" ] || sha=$(sha256sum "$img" | awk '{print $1}')
  printf '%s  %s  vendor.img\n' "$sha" "$(stat -c%s "$img")" > "$out"
}

manifest "$T/base-ext4.img" "$T/man-ext4"
manifest "$T/base-erofs.img" "$T/man-erofs"

printf '(allow hal_camera_default hal_camera_service_202604 (service_manager (add find)))\n' > "$T/frag/good.cil"
printf 'type hal_camera_default;\n' > "$T/frag/bad.cil"

# Fake secilc: accepts by default, records its arguments, fails when asked.
cat > "$T/bin/secilc" <<'FAKE'
#!/bin/sh
printf '%s\n' "$*" >> "${SECILC_LOG:-/dev/null}"
[ "${SECILC_FAIL:-0}" = 1 ] && { echo "Bad allowx rule at vendor_sepolicy.cil:1" >&2; exit 1; }
exit 0
FAKE
chmod 0755 "$T/bin/secilc"

run() { # run <tag> <image> <manifest> <fragment> <extra args...>
  local tag=$1 img=$2 man=$3 frag=$4; shift 4
  OUT=$T/$tag/out WORK=$T/$tag/work PATH=$T/bin:$PATH \
    bash "$SUT" --img "$img" --manifest "$man" --cil "$frag" --out "$T/$tag/out" --work "$T/$tag/work" "$@" \
    > "$T/$tag.log" 2>&1
  echo $?
}

# ---------------------------------------------------------------- case 1, nominal ext4
RC=$(run c1 "$T/base-ext4.img" "$T/man-ext4" "$T/frag/good.cil")
has "1 nominal ext4, exit 0" "$RC" "0"
hasf "1 zip written" "$T/c1/out/OriginOS7-vendor-x1s.zip"
hasf "1 image rebuilt" "$T/c1/work/vendor.img"
has "1 image is EROFS" "$(od -An -tx1 -j1024 -N4 "$T/c1/work/vendor.img" | tr -d ' \n')" "e2e1f5e0"
IMG_SHA=$(sha256sum "$T/c1/work/vendor.img" | awk '{print $1}')
ZIP_SHA=$(unzip -p "$T/c1/out/OriginOS7-vendor-x1s.zip" vendor.img | sha256sum | awk '{print $1}')
has "1 the zip carries the new image" "$ZIP_SHA" "$IMG_SHA"
has "1 the zip lists 6 files" "$(unzip -l "$T/c1/out/OriginOS7-vendor-x1s.zip" | awk 'NR>3 && $4!=""' | wc -l)" "6"
has "1 images.sha256 matches the image" \
  "$(unzip -p "$T/c1/out/OriginOS7-vendor-x1s.zip" images.sha256 | awk '{print $1}')" "$IMG_SHA"
has "1 installer size is the new image size" \
  "$(unzip -p "$T/c1/out/OriginOS7-vendor-x1s.zip" check-vendor.sh | awk -F= '/^EXPECTED_VENDOR=/{print $2}')" \
  "$(stat -c%s "$T/c1/work/vendor.img")"
has "1 secilc was called" "$(grep -c 'secilc accepted' "$T/c1.log")" "1"

# The installer: extract and inspect its code, then check its syntax.
mkdir -p "$T/c1/x" && ( cd "$T/c1/x" && unzip -q "$T/c1/out/OriginOS7-vendor-x1s.zip" )
DDL=$(grep -c 'dd if=.*of=/dev/block' "$T/c1/x/META-INF/com/google/android/update-binary")
has "installer: four dd lines, all on vendor or odm" "$DDL" "4"
has "installer: every dd target is vendor or odm" \
  "$(grep 'dd if=.*of=/dev/block' "$T/c1/x/META-INF/com/google/android/update-binary" | grep -vc 'vendor\|odm')" "0"
has "installer: no super, boot or system write" \
  "$(grep 'dd if=.*of=/dev/block' "$T/c1/x/META-INF/com/google/android/update-binary" | grep -c 'super\|/boot\|system')" "0"
has "installer: reads vendor back and compares" \
  "$(grep -c 'G=$(dd if="$VENDOR_TARGET"' "$T/c1/x/META-INF/com/google/android/update-binary")" "1"
has "installer: sha256 checked before the write" \
  "$(grep -c 'sha256sum "\$NAME"' "$T/c1/x/META-INF/com/google/android/update-binary")" "1"
sh -n "$T/c1/x/META-INF/com/google/android/update-binary" 2>/dev/null && ok "installer: shell syntax" || bad "installer: shell syntax"
sh -n "$T/c1/x/check-vendor.sh" 2>/dev/null && ok "check-vendor: shell syntax" || bad "check-vendor: shell syntax"
has "1 the CIL carries one fragment block" "$(grep -c 'begin rebuild-vendor fragment' "$T/c1/work/tree/etc/selinux/vendor_sepolicy.cil")" "1"
has "1 the CIL carries the rule" "$(grep -c 'service_manager (add find)' "$T/c1/work/tree/etc/selinux/vendor_sepolicy.cil")" "1"

# ---------------------------------------------------------------- case 2, nominal EROFS
RC=$(run c2 "$T/base-erofs.img" "$T/man-erofs" "$T/frag/good.cil")
has "2 nominal EROFS, exit 0" "$RC" "0"
hasf "2 zip written" "$T/c2/out/OriginOS7-vendor-x1s.zip"

# ---------------------------------------------------------------- case 3, wrong sha
manifest "$T/base-ext4.img" "$T/man-bad" "1111111111111111111111111111111111111111111111111111111111111111"
RC=$(run c3 "$T/base-ext4.img" "$T/man-bad" "$T/frag/good.cil")
has "3 wrong sha256, exit 10" "$RC" "10"
hasn "3 wrong sha256, no zip" "$T/c3/out/OriginOS7-vendor-x1s.zip"
has "3 wrong sha256, the reason is printed" "$(grep -c 'does not match' "$T/c3.log")" "1"

# ---------------------------------------------------------------- case 4, policy refuses
RC=$(SECILC_FAIL=1 run c4 "$T/base-ext4.img" "$T/man-ext4" "$T/frag/good.cil")
has "4 secilc refuses, exit 21" "$RC" "21"
hasn "4 secilc refuses, no zip" "$T/c4/out/OriginOS7-vendor-x1s.zip"
has "4 secilc refuses, the original CIL is back" \
  "$(sha256sum "$T/c4/work/tree/etc/selinux/vendor_sepolicy.cil" | awk '{print $1}')" \
  "$(sha256sum "$T/fixture/etc/selinux/vendor_sepolicy.cil" | awk '{print $1}')"
has "4 secilc refuses, the first error is printed" "$(grep -c 'Bad allowx rule' "$T/c4.log")" "1"

# ---------------------------------------------------------------- case 5, no secilc
OUT=$T/c5/out WORK=$T/c5/work SECILC_BIN=no-such-secilc \
  bash "$SUT" --img "$T/base-ext4.img" --manifest "$T/man-ext4" \
  --cil "$T/frag/good.cil" --out "$T/c5/out" --work "$T/c5/work" > "$T/c5.log" 2>&1
has "5 no secilc, exit 20" "$?" "20"
hasn "5 no secilc, no zip" "$T/c5/out/OriginOS7-vendor-x1s.zip"

# ---------------------------------------------------------------- case 6, the explicit override
OUT=$T/c6/out WORK=$T/c6/work SECILC_BIN=no-such-secilc \
  bash "$SUT" --img "$T/base-ext4.img" --manifest "$T/man-ext4" \
  --cil "$T/frag/good.cil" --out "$T/c6/out" --work "$T/c6/work" --no-compile-check > "$T/c6.log" 2>&1
has "6 --no-compile-check without secilc, exit 0" "$?" "0"
has "6 --no-compile-check warns" "$(grep -c 'NOT compiled' "$T/c6.log")" "1"

# ---------------------------------------------------------------- case 7, existing zip
RC=$(run c1 "$T/base-ext4.img" "$T/man-ext4" "$T/frag/good.cil")
has "7 existing zip without --force, exit 40" "$RC" "40"

# ---------------------------------------------------------------- case 8, bad fragment
RC=$(run c8 "$T/base-ext4.img" "$T/man-ext4" "$T/frag/bad.cil")
has "8 fragment that is not CIL, exit 13" "$RC" "13"
hasn "8 fragment that is not CIL, no zip" "$T/c8/out/OriginOS7-vendor-x1s.zip"

# ---------------------------------------------------------------- case 9, no duplicate block
RC=$(run c1 "$T/base-ext4.img" "$T/man-ext4" "$T/frag/good.cil" --force)
has "9 second run with --force, exit 0" "$RC" "0"
has "9 still one fragment block" "$(grep -c 'begin rebuild-vendor fragment' "$T/c1/work/tree/etc/selinux/vendor_sepolicy.cil")" "1"

printf '\n%d PASS, %d FAIL\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || { printf 'SELFTEST FAILED\n'; exit 1; }
printf 'SELFTEST PASSED\n'
