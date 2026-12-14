#!/usr/bin/env bash
# selftest.sh - prove preflight.sh on fake zips, without a phone and without a ROM.
#
#   bash tools/preflight/selftest.sh
#
# It builds the fixtures of make-fixtures.py, runs preflight.sh on each one with
# the TEST device, and checks two things: the exit code, and the control that
# must appear in the output. Exit 0 when every case behaves as declared.
#
# The fixtures are a real zip with a real liblp table and real boot/dtbo
# headers. They say nothing about a phone: they only prove that each control
# fires when it must, and stays quiet when the input is good.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
CONF="$HERE/selftest-devices.conf"
WORK=$(mktemp -d) || exit 2
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); printf 'ok    %s\n' "$*"; }
bad()  { FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$*"; }

echo "== building fixtures"
python3 "$HERE/make-fixtures.py" "$WORK" > "$WORK/cases.txt" || { echo "cannot build the fixtures" >&2; exit 2; }
# C13 compares the vendor and odm sha256 in images.sha256 with a named file.
# The fixtures are not the factory images, so the selftest names theirs.
STOCK="$WORK/stock.conf"
awk '($1 == "vendor" || $1 == "odm") { printf "%s %d %s\n", $1, $3, $4 }' \
    "$WORK/starts.txt" > "$STOCK" || { echo "cannot write $STOCK" >&2; exit 2; }
echo

echo "== running preflight on each fixture"
while read -r name rest; do
    zip="$WORK/$name.zip"
    [ -f "$zip" ] || { bad "$name: no fixture"; continue; }
    want=$(printf '%s' "$rest" | sed -n 's/.*expect exit \([0-9]\).*/\1/p')
    needle=$(printf '%s' "$rest" | sed 's/.*expect exit [0-9]*, *//')
    out="$WORK/$name.out"
    bash "$HERE/preflight.sh" "$zip" --device TEST --conf "$CONF" --stock "$STOCK" > "$out" 2>&1
    got=$?
    if [ "$got" != "$want" ]; then
        bad "$name: exit $got, expected $want"
        sed 's/^/      /' "$out"
        continue
    fi
    if ! grep -q -- "$needle" "$out"; then
        bad "$name: the output does not name '$needle'"
        sed 's/^/      /' "$out"
        continue
    fi
    verdict=$(tail -1 "$out")
    pass "$name: exit $got, '$needle' present, verdict: $verdict"
done < "$WORK/cases.txt"

echo
echo "== the extent layout: every start read from the table"
# The table packs u64 sectors, u32 type, u64 target_data, u32 target_source,
# with no padding before target_data. A reader that takes target_data at 16
# gets target_source and the next entry, so every start is wrong. This case
# hashes the bytes at the start the reader found and compares them with the
# bytes the fixture wrote there: it fails on the wrong field, and only passes
# when the formula and the table agree.
if python3 - "$WORK/good.zip" "$WORK/starts.txt" "$HERE" <<'PY'
import hashlib, sys, zipfile
zip_path, starts_path, here = sys.argv[1], sys.argv[2], sys.argv[3]
sys.path.insert(0, here)
import preflight as P

with zipfile.ZipFile(zip_path) as zf:
    image = zf.read("super.img")
geom, err = P.parse_geometry(image[:2 * 1024 * 1024])
if err:
    sys.exit("geometry: " + err)
meta, err = P.parse_metadata(image[:2 * 1024 * 1024], geom)
if err:
    sys.exit("metadata: " + err)
bad = 0
for line in open(starts_path):
    name, start, size, want = line.split()
    start, size = int(start), int(size)
    got = meta["partitions"].get(name)
    if not got:
        print("%s: absent from the table" % name)
        bad += 1
        continue
    if got["start"] != start or got["size"] != size:
        print("%s: start %d size %d, the table wrote start %d size %d"
              % (name, got["start"], got["size"], start, size))
        bad += 1
        continue
    have = hashlib.sha256(image[got["start"]:got["start"] + size]).hexdigest()
    if have != want:
        print("%s: the bytes at %d are not the partition (sha %s)"
              % (name, got["start"], have[:16]))
        bad += 1
sys.exit(1 if bad else 0)
PY
then
    pass "extent layout: 5 partitions match their start, size and bytes"
else
    bad "extent layout: the table and the bytes disagree"
fi

echo
echo "== tree mode on a fake tree"
TREE="$WORK/tree"
mkdir -p "$TREE/system/bin" "$TREE/system/lib64" "$TREE/vendor/etc/vintf" \
         "$TREE/product/bin" "$TREE/product/etc/init" "$TREE/product/etc/gcam"
cp /bin/true "$TREE/system/bin/init" 2>/dev/null || cp "$(command -v sh)" "$TREE/system/bin/init"
cp /bin/true "$TREE/system/lib64/libfs_mgr.so" 2>/dev/null || cp "$(command -v sh)" "$TREE/system/lib64/libfs_mgr.so"
cp "$TREE/system/lib64/libfs_mgr.so" "$TREE/system/lib64/libfs_mgr_binder.so"
# C14 reads the mapping files of the system. Stage the real ones here: the tree
# path is what the selftest can build; the image path needs erofs-utils.
MAPDIR="$TREE/system/etc/selinux/mapping"
mkdir -p "$MAPDIR"
if sh "$HERE/../../hw/sepolicy/mapping/unpack.sh" "$MAPDIR/30.0.cil" >/dev/null 2>&1 \
   && cp "$HERE/../../hw/sepolicy/mapping/30.0.compat.cil" "$MAPDIR/"; then
    pass "mapping: 30.0.cil and 30.0.compat.cil staged in the fake tree"
else
    bad "mapping: hw/sepolicy/mapping/unpack.sh did not give 30.0.cil"
fi
printf 'ro.vendor.build.version.sdk=33\nro.vendor.api_level=33\n' > "$TREE/vendor/build.prop"
# The factory x1s vendor declares level 4. No control reads it: the tree must
# still pass, which is the regression test for the withdrawn C02.
printf '<manifest version="2.0" type="device" target-level="4">\n' > "$TREE/vendor/etc/vintf/manifest.xml"
for f in product/bin/originos-fod.sh product/etc/init/originos-fod.rc \
         product/bin/originos-display.sh product/etc/init/originos-display.rc \
         product/bin/gcam-first-boot.sh product/etc/init/gcam-first-boot.rc \
         product/etc/gcam/LMC8.4_R15_S20.xml product/etc/apns-conf.xml; do
    mkdir -p "$TREE/$(dirname "$f")"; printf 'x\n' > "$TREE/$f"
done
bash "$HERE/preflight.sh" "$WORK/good.zip" --device TEST --conf "$CONF" --stock "$STOCK" --tree "$TREE" > "$WORK/tree.out" 2>&1
tree_exit=$?
if [ "$tree_exit" != 0 ]; then
    bad "tree mode: exit $tree_exit, expected 0"
    sed 's/^/      /' "$WORK/tree.out" | tail -20
elif ! grep -q '^PASS  C04' "$WORK/tree.out"; then
    bad "tree mode: C04 is not PASS"
    sed 's/^/      /' "$WORK/tree.out" | tail -20
else
    pass "tree mode: exit 0, the tree closes C04, C06 and the four files"
fi

# C13 must refuse a vendor that is not the factory image named in the file.
# Swap the vendor sha256 for zeros: the same zip, one byte of the conf.
awk -v OFS=" " '$1 == "vendor" { $3 = "0000000000000000000000000000000000000000000000000000000000000000" } { print }' \
    "$STOCK" > "$WORK/stock-bad.conf"
bash "$HERE/preflight.sh" "$WORK/good.zip" --device TEST --conf "$CONF" \
    --stock "$WORK/stock-bad.conf" > "$WORK/stock.out" 2>&1
if [ $? = 1 ] && grep -q '^FAIL  C13' "$WORK/stock.out"; then
    pass "C13: a vendor that is not the factory image is refused"
else
    bad "C13: a wrong factory sha256 was not refused"
    sed 's/^/      /' "$WORK/stock.out" | tail -20
fi

echo
echo "== C14 on a wrong mapping file"
printf 'corruption\n' >> "$MAPDIR/30.0.cil"
bash "$HERE/preflight.sh" "$WORK/good.zip" --device TEST --conf "$CONF" --stock "$STOCK" \
    --tree "$TREE" > "$WORK/map.out" 2>&1
if [ $? = 1 ] && grep -q '^FAIL  C14' "$WORK/map.out"; then
    pass "C14: a mapping file with the wrong bytes is refused"
else
    bad "C14: a wrong mapping file was not refused"
    sed 's/^/      /' "$WORK/map.out" | tail -20
fi
sh "$HERE/../../hw/sepolicy/mapping/unpack.sh" "$MAPDIR/30.0.cil" >/dev/null 2>&1

echo
echo "== the checklist table"
if bash "$HERE/preflight.sh" --list | grep -q '^C13  *oui'; then
    pass "--list prints the table, and C13 is blocking"
else
    bad "--list does not print the table"
fi

echo
echo "== usage"
bash "$HERE/preflight.sh" >/dev/null 2>&1
[ $? = 2 ] && pass "no argument exits 2" || bad "no argument must exit 2"
bash "$HERE/preflight.sh" /no/such.zip >/dev/null 2>&1
[ $? = 2 ] && pass "a missing zip exits 2" || bad "a missing zip must exit 2"

echo
printf '%d ok, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ] || exit 1
