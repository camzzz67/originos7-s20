#!/bin/sh
# run.sh - prove what assets/install-logical.sh does, without a phone.
#
# The installer runs unchanged. This bench builds the decor it expects:
#   - a simulated root ($FAKE_ROOT): /dev/block, /external_sd, /sdcard, /tmp;
#   - five fake logical partitions and fake boot/dtbo, as regular files that
#     fake-root.so reports as block devices;
#   - a fake $ZIPFILE built here: the five .img with known content, plus
#     images.sha256;
#   - a PATH with fake dd (logs writes, can fail one) and fake blockdev
#     (sizes), so the real unzip, sha256sum and readback stay real.
#
# For every refusal that happens before the first write, the fake devices must
# keep their exact content and the log must show no write started.
#
# Usage: sh tools/install-test/run.sh
#   KEEP=1      keep the work directory
#   CC=/path    C compiler for fake-root.c
# Exit: 0 when every case matches, 1 when a case fails, 2 when the bench cannot
# run (no compiler, no unzip, LD_PRELOAD blocked...).
set -u
set -f

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO=$(CDPATH= cd -- "$HERE/../.." && pwd)
SCRIPT=$REPO/assets/install-logical.sh
CC=${CC:-cc}
KEEP=${KEEP:-0}
REAL_PATH=${PATH:-/usr/bin:/bin}

die() { printf 'run.sh: %s\n' "$*" >&2; exit 2; }

[ -f "$SCRIPT" ] || die "no installer at $SCRIPT"
REAL_DD=$(command -v dd 2>/dev/null || true)
[ -n "$REAL_DD" ] || die "dd not found in PATH"
for t in unzip zip sha256sum od find mktemp tr head cut awk grep sed python3; do
  command -v "$t" >/dev/null 2>&1 || die "$t not found in PATH"
done

WORK=$(mktemp -d "${TMPDIR:-/tmp}/install-test.XXXXXX") || die "mktemp failed"
cleanup() {
  if [ "$KEEP" = 1 ]; then
    printf 'work directory kept: %s\n' "$WORK"
  else
    rm -rf "$WORK"
  fi
}
trap cleanup EXIT HUP INT TERM

PASS=0
FAIL=0
RC=0

ok() { PASS=$((PASS + 1)); printf 'PASS  %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$*"; }
die_bench() { printf 'run.sh: %s\n' "$*" >&2; exit 2; }

# --------------------------------------------------------------- the shim
printf 'installer : %s\n' "$SCRIPT"
if ! "$CC" -O2 -Wall -Wextra -fPIC -shared \
     -o "$WORK/fake-root.so" "$HERE/fake-root.c" 2> "$WORK/cc.log"; then
  sed -n '1,20p' "$WORK/cc.log" >&2
  die_bench "cannot compile fake-root.c (set CC=, need a C compiler)"
fi

mkdir -p "$WORK/probe/dev/block/mapper"
: > "$WORK/probe/dev/block/mapper/probe"
if ! env FAKE_ROOT="$WORK/probe" LD_PRELOAD="$WORK/fake-root.so" \
       /bin/sh -c '[ -b /dev/block/mapper/probe ]'; then
  die_bench "the shim is inert here: LD_PRELOAD is blocked, the bench cannot simulate block devices"
fi

# ------------------------------------------------------- fake tools, images
mkdir -p "$WORK/bin"

cat > "$WORK/bin/blockdev" <<'FAKE'
#!/bin/sh
# Fake blockdev: the size of the simulated partition file. When
# FAKE_BLOCKDEV_EMPTY names a partition, print nothing (code 33).
[ "${1:-}" = "--getsize64" ] || exit 1
f=${2:-}
[ -n "$f" ] || exit 1
case " ${FAKE_BLOCKDEV_EMPTY:-} " in
  *" ${f##*/} "*) exit 0 ;;
esac
exec stat -c%s "$f"
FAKE

cat > "$WORK/bin/mkdir" <<'FAKE'
#!/bin/sh
# Fake mkdir: coreutils' mkdir -p walks the path with a directory fd and
# misses the simulated root, so create one component at a time here.
parents=0
dirs=''
for a in "$@"; do
  case "$a" in
    -p|--parents) parents=1 ;;
    -*) ;;
    *) dirs="$dirs $a" ;;
  esac
done
for d in $dirs; do
  case "$d" in
    /*) ;;
    *) /usr/bin/mkdir "$@" && continue; exit 1 ;;
  esac
  if [ "$parents" = 0 ]; then
    /usr/bin/mkdir "$d" || exit 1
    continue
  fi
  cur=''
  oldifs=$IFS
  IFS=/
  for comp in $d; do
    [ -n "$comp" ] || continue
    cur=$cur/$comp
    /usr/bin/mkdir "$cur" 2>/dev/null || { [ -d "$cur" ] || exit 1; }
  done
  IFS=$oldifs
done
exit 0
FAKE
chmod +x "$WORK/bin/mkdir"

cat > "$WORK/bin/dd" <<'FAKE'
#!/bin/sh
# Fake dd around the real one. It logs every write to a mapper device, fails
# one write on demand (code 36) and corrupts one read-back on demand (code 37).
log=${DD_LOG:-/dev/null}
for a in "$@"; do
  case "$a" in
    of=/dev/block/mapper/*) printf '%s\n' "$a" >> "$log" ;;
  esac
done
if [ -n "${FAKE_DD_FAIL:-}" ]; then
  for a in "$@"; do
    if [ "$a" = "of=/dev/block/mapper/$FAKE_DD_FAIL" ]; then
      printf 'dd: simulated write error on %s\n' "$FAKE_DD_FAIL" >&2
      exit 1
    fi
  done
fi
if [ -n "${FAKE_DD_CORRUPT:-}" ] && [ "${1:-}" = "if=/dev/block/mapper/$FAKE_DD_CORRUPT" ]; then
  t=$(mktemp "${TMPDIR:-/tmp}/install-test-corrupt.XXXXXX") || exit 1
  "$REAL_DD" "$@" > "$t" 2>/dev/null || { rm -f "$t"; exit 1; }
  printf 'X' | "$REAL_DD" of="$t" bs=1 seek=0 conv=notrunc 2>/dev/null
  cat "$t"
  rm -f "$t"
  exit 0
fi
exec "$REAL_DD" "$@"
FAKE
chmod +x "$WORK/bin/blockdev" "$WORK/bin/dd"

SRC=$WORK/src
mkdir -p "$SRC"

mkimg() { # file tag kibibytes
  { printf 'ORIGINOS7-INSTALL-TEST %s\n' "$2"
    dd if=/dev/zero bs=1024 count="$3" 2>/dev/null
  } | head -c $(( $3 * 1024 )) > "$1"
}

mkimg "$SRC/system.img" system 300
mkimg "$SRC/system_ext.img" system_ext 180
mkimg "$SRC/product.img" product 200
mkimg "$SRC/vendor.img" vendor 260
mkimg "$SRC/odm.img" odm 1
cat > "$SRC/FLASH-INFO.txt" <<'FI'
FORMAT=1
VERSION=v9-bench
SUPER_PARTITION=268435456
SUPER_IMAGE=268435456
GROUP_NAME=group_basic
GROUP_MAX=2000000
PARTITION_COUNT=5
PARTITION system 307200
PARTITION system_ext 184320
PARTITION product 204800
PARTITION vendor 266240
PARTITION odm 1024
FI
( cd "$SRC" && sha256sum system.img system_ext.img product.img vendor.img odm.img \
    > images.sha256 )

build_zip() { # out members...
  _out=$1
  shift
  ( cd "$SRC" && rm -f "$_out" && zip -q -X -0 "$_out" "$@" FLASH-INFO.txt )
}

ZIP_OK=$WORK/zip-ok.zip
build_zip "$ZIP_OK" system.img system_ext.img product.img vendor.img odm.img images.sha256 \
  || die_bench "cannot build the reference zip"

ZIP_NO_IMG=$WORK/zip-no-product-img.zip
build_zip "$ZIP_NO_IMG" system.img system_ext.img vendor.img odm.img images.sha256 \
  || die_bench "cannot build the zip without product.img"

cp "$SRC/images.sha256" "$WORK/images.sha256.all"
grep -v ' product\.img$' "$WORK/images.sha256.all" > "$SRC/images.sha256"
ZIP_NO_SHA=$WORK/zip-no-product-sha.zip
build_zip "$ZIP_NO_SHA" system.img system_ext.img product.img vendor.img odm.img images.sha256 \
  || die_bench "cannot build the zip without the product fingerprint"
cp "$WORK/images.sha256.all" "$SRC/images.sha256"

# ---------------------------------------------------------- simulated phone
R=$WORK/root
PART_SIZES='system=1024 system_ext=512 product=512 vendor=768 odm=64'

fill() { # file kibibytes, filled with O so a write is visible
  head -c $(( $2 * 1024 )) /dev/zero | tr '\0' 'O' > "$1"
}

root_new() {
  rm -rf "$R"
  mkdir -p "$R/dev/block/mapper" "$R/dev/block/by-name" "$R/tmp" "$R/external_sd"
  printf 'GUARD mapper/super\n' > "$R/dev/block/mapper/super"
  for g in super vbmeta metadata userdata; do
    printf 'GUARD by-name/%s\n' "$g" > "$R/dev/block/by-name/$g"
  done
  printf 'ORIGINAL BOOT SENTINEL\n' > "$R/dev/block/by-name/boot"
  printf 'ORIGINAL DTBO SENTINEL\n' > "$R/dev/block/by-name/dtbo"
  for e in $PART_SIZES; do
    fill "$R/dev/block/mapper/${e%%=*}" "${e#*=}"
  done
}

snapshot() {
  ( cd "$R/dev/block" && find . -type f | sort | while IFS= read -r f; do
      printf '%s %s\n' "$f" "$(sha256sum "$f" | cut -d' ' -f1)"
    done )
}

guards() {
  for g in mapper/super by-name/super by-name/vbmeta by-name/metadata by-name/userdata; do
    printf '%s %s\n' "$g" "$(sha256sum "$R/dev/block/$g" | cut -d' ' -f1)"
  done
}

# Run the installer exactly as it ships, with the simulated environment.
run_install() { # extra KEY=VALUE...
  {
    printf 'PATH=%s\n' "$WORK/bin:$REAL_PATH"
    printf 'FAKE_ROOT=%s\n' "$R"
    printf 'LD_PRELOAD=%s\n' "$WORK/fake-root.so"
    printf 'DD_LOG=%s\n' "$WORK/dd.log"
    printf 'REAL_DD=%s\n' "$REAL_DD"
    printf 'ZIPFILE=%s\n' "$ZIP_OK"
    for kv in "$@"; do printf '%s\n' "$kv"; done
  } > "$WORK/extra.env"
  : > "$WORK/dd.log"
  env -i /bin/sh -c 'set -a; . "$1"; set +a; exec /bin/sh "$2"' \
    sh "$WORK/extra.env" "$SCRIPT" > "$WORK/out.log" 2>&1
  RC=$?
  OUT=$WORK/out.log
  LOG=$R/tmp/install-logical.log
}

begin() { # label
  root_new
  BEFORE=$(snapshot)
  GUARDS=$(guards)
  printf '\n-- %s\n' "$1"
}

expect_code() { # label want
  if [ "$RC" = "$2" ]; then
    ok "$1: exit $RC"
  else
    bad "$1: exit $RC, want $2"
    sed -n '1,20p' "$OUT"
  fi
}

expect_no_write() { # label code
  if [ "$(snapshot)" = "$BEFORE" ]; then
    ok "$1: every fake device keeps its content"
  else
    bad "$1: a fake device changed before the refusal"
  fi
  if [ -n "$(guards)" ] && [ "$(guards)" = "$GUARDS" ]; then
    ok "$1: super, vbmeta, metadata, userdata untouched"
  else
    bad "$1: a guard device changed"
  fi
  if grep -q 'starting the writes' "$LOG" 2>/dev/null; then
    bad "$1: the log says the writes started"
  else
    ok "$1: the log shows no write started"
  fi
  if [ -s "$WORK/dd.log" ]; then
    bad "$1: dd wrote $(tr '\n' ' ' < "$WORK/dd.log")"
  else
    ok "$1: no dd write to any mapper device"
  fi
  if grep -q "REFUSED code $2" "$LOG" 2>/dev/null; then
    ok "$1: the log carries 'REFUSED code $2'"
  else
    bad "$1: the log carries no 'REFUSED code $2'"
  fi
}

tail_is_zero() { # partition byte-offset
  _b=$(dd if="$R/dev/block/mapper/$1" bs=1 skip="$2" count=4096 2>/dev/null \
       | od -v -An -tx1 | tr -d ' \n')
  [ -n "$_b" ] || return 1
  case $_b in *[!0]*) return 1 ;; esac
  return 0
}

expect_written() { # label
  for p in system system_ext product vendor odm; do
    _isz=$(stat -c%s "$SRC/$p.img")
    _want=$(sha256sum "$SRC/$p.img" | cut -d' ' -f1)
    _got=$(dd if="$R/dev/block/mapper/$p" bs=1024 \
             count=$(( (_isz + 1023) / 1024 )) 2>/dev/null \
           | head -c "$_isz" | sha256sum | cut -d' ' -f1)
    if [ "$_got" = "$_want" ]; then
      ok "$1: $p holds $p.img byte for byte"
    else
      bad "$1: $p does not hold $p.img"
    fi
  done
  if [ "$(guards)" = "$GUARDS" ]; then
    ok "$1: super, vbmeta, metadata, userdata untouched"
  else
    bad "$1: a guard device changed"
  fi
  if tail_is_zero vendor 266240 && tail_is_zero odm 1024; then
    ok "$1: the vendor and odm tails are zeroed"
  else
    bad "$1: a vendor or odm tail is not zeroed"
  fi
  if grep -q 'read back ok: system' "$LOG" && grep -q 'read back ok: odm' "$LOG"; then
    ok "$1: the log shows the read-back of the written partitions"
  else
    bad "$1: the log misses a read-back line"
  fi
  if grep -q 'done: 5 logical partitions' "$LOG"; then
    ok "$1: the log ends with the success line"
  else
    bad "$1: the log has no success line"
  fi
  if [ -s "$WORK/dd.log" ] && ! grep -qv 'of=/dev/block/mapper/\(system\|vendor\|odm\|product\|system_ext\)$' "$WORK/dd.log"; then
    ok "$1: dd wrote to the five mapper devices only"
  else
    bad "$1: dd wrote elsewhere or did not write"
  fi
}

# ---------------------------------------------------------- static reading
# The installer writes raw targets it is allowed to name: /dev/block/by-name/super,
# boot and dtbo. A by-name node of a logical partition never appears, because it
# lives inside super; vbmeta, metadata and userdata are out of its reach.
begin 'static: the installer never names a forbidden target'
src=$(sed 's/#.*//' "$SCRIPT")
if printf '%s\n' "$src" | grep -qE 'lpmake|by-name/(system|system_ext|product|vendor|odm|vbmeta|metadata|userdata)'; then
  bad "static: the installer names lpmake or a forbidden by-name node"
else
  ok "static: no lpmake, no by-name node of a logical partition, no vbmeta, metadata or userdata"
fi

begin 'static: byte sizes use awk, not shell arithmetic'
left=""
for s in assets/check-super.sh assets/install-logical.sh assets/update-binary; do
  code=$(sed 's/#.*//' "$REPO/$s")
  if printf '%s\n' "$code" | grep -qE '\$\(\(|(\[|test)[^]]*-(gt|ge|lt|le)([^A-Za-z_]|$)'; then
    left="$left $s"
  fi
done
if [ -z "$left" ]; then
  ok 'static: no shell arithmetic comparison on byte sizes in the three installer scripts'
else
  bad "static: shell arithmetic comparison remains in:$left"
fi

# ------------------------------------------------------------------- cases
begin 'zip unset ($ZIPFILE empty)'
run_install 'ZIPFILE='
expect_code 'zip unset (40)' 40

begin 'zip absent'
run_install "ZIPFILE=$WORK/no-such-zip.zip"
expect_code 'zip absent (40)' 40

begin 'a logical partition is missing from the table (odm)'
rm -f "$R/dev/block/mapper/odm"
BEFORE=$(snapshot)
run_install
expect_code 'missing odm (30)' 30
expect_no_write 'missing odm' 30

begin 'the partition size cannot be read (product, blockdev silent)'
run_install FAKE_BLOCKDEV_EMPTY=product
expect_code 'unreadable size (33)' 33
expect_no_write 'unreadable size' 33

begin 'an image is missing from the zip (product.img)'
run_install "ZIPFILE=$ZIP_NO_IMG"
expect_code 'missing product.img (34)' 34
expect_no_write 'missing product.img' 34

begin 'an image is bigger than its partition (product, 200 KiB image in 64 KiB)'
fill "$R/dev/block/mapper/product" 64
BEFORE=$(snapshot)
run_install
expect_code 'image too big (35)' 35
expect_no_write 'image too big' 35

begin 'images.sha256 has no line for product.img'
run_install "ZIPFILE=$ZIP_NO_SHA"
expect_code 'no product fingerprint (41)' 41
expect_no_write 'no product fingerprint' 41

begin 'dd fails on the vendor write'
run_install FAKE_DD_FAIL=vendor
expect_code 'dd failure (36)' 36
if grep -q 'dd failed with 1' "$LOG"; then
  ok 'dd failure: the log shows the failed write'
else
  bad 'dd failure: the log has no failed write line'
fi
if grep -q 'of=/dev/block/mapper/vendor' "$WORK/dd.log"; then
  ok 'dd failure: dd received the vendor write'
else
  bad 'dd failure: dd never got the vendor write'
fi

begin 'the read-back of system differs'
run_install FAKE_DD_CORRUPT=system
expect_code 'read-back mismatch (37)' 37
if grep -q 'read back .*want' "$LOG"; then
  ok 'read-back mismatch: the log shows got and want'
else
  bad 'read-back mismatch: the log has no read-back failure line'
fi

begin 'happy path: five images, five partitions, five fingerprints'
run_install
expect_code 'happy path (0)' 0
if [ "$RC" = 38 ] && grep -q 'notrunc' "$LOG" 2>/dev/null; then
  printf 'NOTE  defect: the installer cannot finish because dd rejects oflag=seek_bytes,notrunc\n'
  printf 'NOTE  notrunc is a conv= flag. The five partitions were written before the refusal.\n'
fi
expect_written 'happy path'

# ------------------------------------------- check-super: size above 2^31
# Run the real check-super.sh on a liblp fixture whose system partition is
# 7,374,635,008 bytes (v9), above 2^31: it must pass, not say "is zero".
printf '\n-- check-super.sh: partition size above 2^31 (system=7374635008)\n'
CS=$WORK/check-super-case
mkdir -p "$CS/bin"
CS_SUPER_PART=9437184000
CS_SUPER_IMG=9437184000
CS_GROUP_MAX=$(awk 'BEGIN { printf "%.0f\n", 9437184000 - 4 * 1048576 }')
cat > "$CS/FLASH-INFO.txt" <<FI
FORMAT=1
VERSION=v9-bench
SUPER_PARTITION=9437184000
SUPER_IMAGE=9437184000
GROUP_NAME=group_basic
GROUP_MAX=$CS_GROUP_MAX
PARTITION_COUNT=5
PARTITION system 7374635008
PARTITION system_ext 357564416
PARTITION product 399507456
PARTITION vendor 1235238912
PARTITION odm 1048576
FI
python3 - "$CS/super.img" <<'PY'
import struct, sys
parts = [("system", 7374635008), ("system_ext", 357564416),
         ("product", 399507456), ("vendor", 1235238912), ("odm", 1048576)]
device = 9437184000
group_max = device - 4 * 1048576
sector_size = 512
align = 1048576
geom_size = 4096
reserved = 4096
max_meta = 65536
start = align // sector_size
p_tab = b""
e_tab = b""
sector = start
for k, (name, size) in enumerate(parts):
    if size % sector_size:
        raise SystemExit("partition size not sector aligned: " + name)
    p_tab += struct.pack("<36sIIII", name.encode(), 1, k, 1, 1)
    e_tab += struct.pack("<QIQI", size // sector_size, 0, sector, 0)
    sector += size // sector_size
g_tab = (struct.pack("<36sIQ", b"default", 0, 0) +
         struct.pack("<36sIQ", b"group_basic", 0, group_max))
b_tab = struct.pack("<QIIQ36sI", start, align, 0, device, b"super", 0)
tables = p_tab + e_tab + g_tab + b_tab
header = (struct.pack("<IHHI", 0x414c5030, 10, 0, 128) + b"\0" * 32 +
          struct.pack("<I", len(tables)) + b"\0" * 32)
header += struct.pack("<III", 0, len(parts), 52)
header += struct.pack("<III", len(p_tab), len(parts), 24)
header += struct.pack("<III", len(p_tab) + len(e_tab), 2, 48)
header += struct.pack("<III", len(p_tab) + len(e_tab) + len(g_tab), 1, 64)
assert len(header) == 128
geom = (struct.pack("<II", 0x616c4467, 52) + b"\0" * 32 +
        struct.pack("<III", max_meta, 2, 4096))
geom += b"\0" * (geom_size - len(geom))
raw = bytearray(81920)
raw[reserved:reserved + geom_size] = geom
raw[reserved + geom_size:reserved + 2 * geom_size] = geom
at = reserved + 2 * geom_size
raw[at:at + len(header) + len(tables)] = header + tables
with open(sys.argv[1], "wb") as f:
    f.write(raw)
PY
cat > "$CS/bin/unzip" <<'FAKE'
#!/bin/sh
case "${1:-}" in
  -p)
    shift
    case "${2:-}" in
      FLASH-INFO.txt) cat "$CS_FIX/FLASH-INFO.txt" ;;
      super.img) head -c 81920 "$CS_FIX/super.img" ;;
      *) exit 1 ;;
    esac ;;
  -l)
    shift
    name=${2:-}
    printf 'Archive:  %s\n' "$1"
    printf '  Length      Date    Time    Name\n'
    printf '%s\n' '---------  ---------- -----   ----'
    if [ -z "$name" ] || [ "$name" = super.img ]; then
      printf '%s  2026-12-16 00:00   super.img\n' "$CS_SUPER_IMG"
    fi ;;
  *) exit 1 ;;
esac
FAKE
cat > "$CS/bin/blockdev" <<'FAKE'
#!/bin/sh
[ "${1:-}" = "--getsize64" ] || exit 1
printf '%s\n' "${CS_DEV_SIZE:?}"
FAKE
chmod +x "$CS/bin/unzip" "$CS/bin/blockdev"
: > "$CS/super.dev"
: > "$CS/fake.zip"
sed "s/^EXPECTED=EXPECTED_BYTES\$/EXPECTED=$CS_SUPER_IMG/" "$REPO/assets/check-super.sh" \
  > "$CS/check-super.sh"
env PATH="$CS/bin:$REAL_PATH" CS_FIX="$CS" CS_SUPER_IMG="$CS_SUPER_IMG" \
  CS_DEV_SIZE="$CS_SUPER_PART" ZIPFILE="$CS/fake.zip" SUPER_DEV="$CS/super.dev" \
  sh "$CS/check-super.sh" > "$CS/out.log" 2>&1
CS_RC=$?
if [ "$CS_RC" = 0 ]; then
  ok 'check-super > 2^31: exit 0'
else
  bad "check-super > 2^31: exit $CS_RC, want 0"
  sed 's/^/  | /' "$CS/out.log"
fi
if grep -Fq 'super size check: ok, FLASH-INFO matches the table; 0 MiB stay free' "$CS/out.log"; then
  ok 'check-super > 2^31: table and partition sizes pass'
else
  bad 'check-super > 2^31: missing success line'
  sed 's/^/  | /' "$CS/out.log"
fi
if grep -Fq 'FLASH-INFO PARTITION system is zero' "$CS/out.log"; then
  bad 'check-super > 2^31: system=7374635008 was declared zero'
else
  ok 'check-super > 2^31: system=7374635008 is not declared zero'
fi

# ------------------------------------------------------------------ verdict
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
if [ "$FAIL" -ne 0 ]; then
  printf 'work directory: %s\n' "$WORK"
  KEEP=1
  exit 1
fi
exit 0
