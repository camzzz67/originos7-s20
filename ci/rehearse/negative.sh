#!/usr/bin/env bash
# Six guards of the build, each one broken on purpose. The size guard of the
# super image is the first one; ci/super-selftest.sh also breaks the guard of
# ci/make-super.sh, which refuses an image that does not fit before lpmake runs.
#
# A guard that never fired is not a guard. Each test builds the smallest input
# that must be refused, runs the real script, and reads its exit status. One
# line per test:
#
#   NEG <name> expect=<rc> got=<rc> PASS|FAIL
#
# Every run happens in a temporary directory that symlinks ci/, hw/, tools/ and
# assets/ from the repository: nothing is written in the real reports/ or out/.
#
# Usage: bash ci/rehearse/negative.sh
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
MKIMG="$HERE/inputs/mkerofs.py"
MKBOOT="$HERE/inputs/mkboot.py"
ROOT=$(mktemp -d)
trap 'rm -rf "$ROOT"' EXIT

PASS=0
FAIL=0
row() { # name expect got verdict [detail]
  printf 'NEG %-10s expect=%-3s got=%-3s %s%s\n' "$1" "$2" "$3" "$4" "${5:+  ($5)}"
  case "$4" in PASS) PASS=$((PASS+1)) ;; *) FAIL=$((FAIL+1)) ;; esac
}
note() { printf '   %s\n' "$*"; }

for f in "$MKIMG" "$MKBOOT"; do
  [ -f "$f" ] || { echo "ERROR: $f is missing"; exit 2; }
done

# ---------------------------------------------------------------- tool stubs
# This VM has no real sudo (the container sets "no new privileges") and no
# lpmake. The scripts under test call them with plain arguments, so a shim that
# drops the options and runs the command is enough.
mkdir -p "$ROOT/bin"
cat > "$ROOT/bin/sudo" <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do
  case "$1" in
    -E|-H|-n|-S|-k) shift ;;
    -u) shift; [ $# -gt 0 ] && shift ;;
    --) shift; break ;;
    -*) shift ;;
    *) break ;;
  esac
done
exec "$@"
EOF
cat > "$ROOT/bin/lpmake" <<'EOF'
#!/bin/sh
# Writes a raw super-like file: geometry magic "gDla" (liblp) at offset 4096.
out=""
prev=""
for a in "$@"; do
  [ "$prev" = "--output" ] && out=$a
  case "$a" in --output=*) out=${a#--output=} ;; esac
  prev=$a
done
[ -n "$out" ] || { echo "lpmake stub: no --output" >&2; exit 1; }
dd if=/dev/zero of="$out" bs=4096 count=256 status=none
printf 'gDla' | dd of="$out" bs=1 seek=4096 conv=notrunc status=none
exit 0
EOF
chmod +x "$ROOT/bin/sudo" "$ROOT/bin/lpmake"
export PATH="$ROOT/bin:$PATH"

# A sandbox: $PWD for a stage, with the repository parts it reads.
sb() { # sb <dir>
  local d=$1
  mkdir -p "$d/reports" "$d/out" "$d/work"
  ln -sfn "$REPO/ci" "$d/ci"
  ln -sfn "$REPO/tools" "$d/tools"
  ln -sfn "$REPO/assets" "$d/assets"
  ln -sfn "$REPO/hw" "$d/hw"
}

# ------------------------------------------------ 1. size of super.img
# The super image is the one write now. The packer checks it against the super
# partition twice: ci/make-super.sh refuses one that does not fit, and
# ci/build12.sh refuses one that is bigger than the partition before it reads
# the table. This test breaks the second one.
t_size() {
  local S="$ROOT/t1" rc
  sb "$S"
  for p in system system_ext product vendor odm; do
    dd if=/dev/zero of="$S/out/$p.img" bs=1k count=4 status=none
  done
  # The stage needs what every earlier stage writes: a boot image, a dtbo and
  # the ArtisanROM update-binary it copies.
  mkdir -p "$S/work/art" "$S/work/ot"
  python3 "$MKBOOT" --out "$S/work/art/boot.img" >/dev/null
  dd if=/dev/zero of="$S/work/art/dtbo.img" bs=1k count=4 status=none
  ( cd "$S/work/ot" && mkdir -p META-INF/com/google/android \
      && echo x > META-INF/com/google/android/update-binary \
      && zip -q -r ../artisan.zip META-INF )
  # Sparse file, one byte over the 9 432 989 696-byte super partition.
  truncate -s 9432989697 "$S/out/super.img"
  note "peak: sparse super.img of 9432989697 bytes, partition 9432989696"
  ( cd "$S" && WORK="$S/work" bash ci/build12.sh ) > "$S/b12.log" 2>&1
  rc=$?
  if [ "$rc" = 1 ] && grep -q 'bigger than the super partition' "$S/b12.log"; then
    row SUPER 1 "$rc" PASS "$(grep -m1 -o 'ERROR: super.img.*' "$S/b12.log" | cut -c1-90)"
  else
    row SUPER 1 "$rc" FAIL "$(tail -1 "$S/b12.log" | cut -c1-90)"
  fi
}

# ------------------------------------------------------ 2. EROFS guard
t_erofs() {
  local S="$ROOT/t2" a b c
  mkdir -p "$S"
  python3 "$MKIMG" --out "$S/good.img" >/dev/null
  printf 'CONFIG_EROFS_FS=y\nCONFIG_EROFS_FS_ZIP=y\nCONFIG_EROFS_FS_XATTR=y\nCONFIG_EROFS_FS_SECURITY=y\n' > "$S/yes.config"
  printf '# CONFIG_EROFS_FS is not set\n' > "$S/no.config"
  printf 'this file is not an image at all\n' > "$S/junk.bin"
  ( cd "$S" && sh "$REPO/tools/erofs-compat/check-system-erofs.sh" good.img yes.config ) > "$S/ok.log" 2>&1
  a=$?
  ( cd "$S" && sh "$REPO/tools/erofs-compat/check-system-erofs.sh" good.img no.config ) > "$S/no.log" 2>&1
  b=$?
  ( cd "$S" && sh "$REPO/tools/erofs-compat/check-system-erofs.sh" junk.bin yes.config ) > "$S/junk.log" 2>&1
  c=$?
  note "control (kernel with EROFS): rc=$a, $(tail -1 "$S/ok.log")"
  if [ "$b" = 1 ] && grep -q 'CONFIG_EROFS_FS' "$S/no.log" \
     && [ "$c" = 2 ] && grep -q 'unknown format' "$S/junk.log" && [ "$a" = 0 ]; then
    row EROFS "1,2" "$b,$c" PASS "kernel without EROFS: rc=$b; not an image: rc=$c"
  else
    row EROFS "1,2" "$b,$c" FAIL "control rc=$a, no-EROFS rc=$b, junk rc=$c"
  fi
}

# ---------------------------------------------------- 3. ramdisk fstab
t_fstab() {
  local S="$ROOT/t3" ok=0 bad=0 kind rc
  sb "$S"
  mkdir -p "$S/work/art"
  run_fstab() { # run_fstab <kind> <log>
    python3 "$MKBOOT" --fstab-kind "$1" --out "$S/work/art/boot.img" >/dev/null
    ( cd "$S" && bash ci/images-check.sh ) > "$2" 2>&1
    echo $?
  }
  rc=$(run_fstab ok "$S/ok.log")
  [ "$rc" = 0 ] && ok=1
  note "control (reference fstab): rc=$rc"
  for kind in erofs-first system-erofs product-wait; do
    rc=$(run_fstab "$kind" "$S/$kind.log")
    if [ "$rc" = 1 ] && grep -q '^BAD \|BAD ' "$S/$kind.log"; then
      bad=$((bad+1))
      note "$kind: rc=$rc, $(grep -m1 'BAD ' "$S/$kind.log" | cut -c1-96)"
    else
      note "$kind: rc=$rc (expected 1 and a BAD line)"
    fi
  done
  if [ "$bad" = 3 ] && [ "$ok" = 1 ]; then
    row FSTAB 1 "1,1,1" PASS "3 broken fstabs refused, reference fstab accepted"
  else
    row FSTAB 1 "$bad/3" FAIL "control rc=$ok, broken refused=$bad/3"
  fi
}

# ------------------------------------------- 4. a live vivo init service
t_vivo() {
  local S="$ROOT/t4" S2="$ROOT/t4b" a b c
  sb "$S"
  mkdir -p "$S/work/vivo/root/system/system/etc/init"
  printf 'service vivo_x /system/bin/vivo_x\n    class core\n' > "$S/work/vivo/root/system/system/etc/init/vivo_x.rc"
  chmod 0444 "$S/work/vivo/root/system/system/etc/init/vivo_x.rc"
  ( cd "$S" && bash ci/vivo-neutralize.sh ) > "$S/a.log" 2>&1
  a=$?

  sb "$S2"
  mkdir -p "$S2/work/vivo/root/system/system/etc/init"
  printf 'service vivo_y /system/bin/vivo_y\n    class core\n' > "$S2/work/vivo/root/system/system/etc/init/init.vivo.rc"
  ( cd "$S2" && bash ci/vivo-neutralize.sh ) > "$S2/b.log" 2>&1
  b=$?

  local S3="$ROOT/t4c"
  sb "$S3"
  mkdir -p "$S3/work/vivo/root/system/system/etc/init"
  printf 'service dcdiming /system/bin/dcdiming\n    class core\n' > "$S3/work/vivo/root/system/system/etc/init/dcdiming.rc"
  ( cd "$S3" && bash ci/vivo-neutralize.sh ) > "$S3/c.log" 2>&1
  c=$?
  note "control (no vivo service): rc=$c"
  note "write refused: rc=$a, $(grep -m1 'STILL ACTIVE' "$S/a.log" | cut -c1-70)"
  note "vivo service in an AOSP file: rc=$b, $(grep -m1 'CONFLICT' "$S2/b.log" | cut -c1-70)"
  if [ "$a" = 1 ] && grep -q 'STILL ACTIVE' "$S/a.log" \
     && [ "$b" = 2 ] && grep -q 'CONFLICT' "$S2/b.log" && [ "$c" = 0 ]; then
    row VIVO "1,2" "$a,$b" PASS "active service: rc=$a; AOSP file: rc=$b"
  else
    row VIVO "1,2" "$a,$b" FAIL "control rc=$c"
  fi
}

# --------------------------------------------- 5. level-4 VINTF matrix
t_matrix() {
  local S="$ROOT/t5" rc rc2
  sb "$S"
  rm -f "$S/hw"
  mkdir -p "$S/hw/core" "$S/hw/vintf"
  cp -a "$REPO/hw/core/props" "$S/hw/core/props"
  cp -a "$REPO/hw/vintf/compatibility_matrix.4.xml" "$S/hw/vintf/compatibility_matrix.4.xml"
  mkdir -p "$S/work/vivo/root/system/system/etc/init"
  printf 'ro.product.model=S20\n' > "$S/work/vivo/root/system/system/build.prop"
  ( cd "$S" && WORK="$S/work" bash ci/portprops.sh ) > "$S/ok.log" 2>&1
  rc=$?
  note "control (valid matrix): rc=$rc"
  printf '<compatibility-matrix type="device">\n</compatibility-matrix>\n' \
    > "$S/hw/vintf/compatibility_matrix.4.xml"
  ( cd "$S" && WORK="$S/work" bash ci/portprops.sh ) > "$S/bad.log" 2>&1
  rc2=$?
  if [ "$rc2" = 1 ] && grep -q 'does not parse\|root is\|type is' "$S/bad.log"; then
    row MATRIX 1 "$rc2" PASS "$(grep -m1 'ERROR' "$S/bad.log" | cut -c1-70)"
  else
    row MATRIX 1 "$rc2" FAIL "control rc=$rc, $(tail -1 "$S/bad.log" | cut -c1-70)"
  fi
}

# ------------------------------------------- 6. required property missing
t_props() {
  local S="$ROOT/t6" rc rc2 flag=""
  sb "$S"
  rm -f "$S/hw"
  mkdir -p "$S/hw/core" "$S/hw/vintf"
  cp -a "$REPO/hw/core/props" "$S/hw/core/props"
  cp -a "$REPO/hw/vintf/compatibility_matrix.4.xml" "$S/hw/vintf/compatibility_matrix.4.xml"
  mkdir -p "$S/work/vivo/root/system/system/etc/init"
  printf 'ro.product.model=S20\n' > "$S/work/vivo/root/system/system/build.prop"
  # Nothing writes ro.hw_timeout_multiplier any more: the gate must say so.
  sed -i '/^ro\.hw_timeout_multiplier=/d' "$S"/hw/core/props/*.prop
  grep -q -- '--check-only' "$REPO/ci/portprops.sh" && flag="--check-only"
  ( cd "$S" && WORK="$S/work" bash ci/portprops.sh $flag ) > "$S/bad.log" 2>&1
  rc=$?
  if [ "$rc" = 1 ] && grep -q 'ro.hw_timeout_multiplier' "$S/bad.log" "$S/reports/last-run.md"; then
    row PROPS 1 "$rc" PASS "flag='${flag:-none}', $(grep -m1 'ro.hw_timeout_multiplier' "$S/reports/last-run.md" | cut -c1-64)"
  else
    row PROPS 1 "$rc" FAIL "flag='${flag:-none}', $(tail -1 "$S/bad.log" | cut -c1-70)"
  fi
  note "build.prop keys after the failed run: $(grep -c . "$S/work/vivo/root/system/system/build.prop") line(s)"
}

t_size
t_erofs
t_fstab
t_vivo
t_matrix
t_props

echo
if [ "$FAIL" = 0 ]; then
  echo "NEGATIVE PASS ($PASS/6)"
  exit 0
fi
echo "NEGATIVE FAIL ($PASS passed, $FAIL failed)"
exit 1
