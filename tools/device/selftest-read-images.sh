#!/bin/sh
# selftest-read-images.sh - build fake ROMs and run read-images.sh on them.
#
# The fixtures are real EROFS images (made by mkfs.erofs) inside a real liblp
# super.img inside a real zip. They prove the plumbing, not the vivo build.
#
#   sh tools/device/selftest-read-images.sh
#
# Needs python3, mkfs.erofs (erofs-utils), fsck.erofs, zip. Stops and says the
# package name when one is missing.

set -u
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${TMPDIR:-/tmp}/read-images-selftest
FAIL=0

say() { printf '%s\n' "$*"; }
check() { # <name> <shell condition, evaluated here>
    if eval "$2"; then
        say "  PASS  $1"
    else
        say "  FAIL  $1"
        FAIL=$((FAIL + 1))
    fi
}

for t in python3 mkfs.erofs fsck.erofs zip; do
    if ! command -v "$t" >/dev/null 2>&1; then
        say "STOP: $t is missing."
        case $t in
            mkfs.erofs|fsck.erofs) say "      install erofs-utils: sudo apt install erofs-utils" ;;
            *) say "      install it (Debian/Ubuntu: sudo apt install $t)" ;;
        esac
        exit 2
    fi
done

rm -rf "$WORK"; mkdir -p "$WORK/build"

# ---------------------------------------------------------------- fixtures
mk_tree() { # <dir> <full:0|1>
    d=$1; full=$2
    rm -rf "$d"
    mkdir -p "$d/system/lib64" "$d/system/framework" \
             "$d/system_ext/lib64" "$d/system_ext/etc/selinux/mapping" \
             "$d/vendor/bin/hw" "$d/vendor/etc/init" "$d/vendor/lib64"
    if [ "$full" -eq 1 ]; then
        for f in libhidlbase.so libhwbinder.so libbase.so libcutils.so libutils.so; do
            printf 'fixture of %s\n' "$f" > "$d/system/lib64/$f"
        done
        printf 'fixture jar\n' > "$d/system/framework/android.hardware.health-V2.0-java.jar"
        printf 'fixture of libhidlbase.so\n' > "$d/system_ext/lib64/libhidlbase.so"
        printf 'fixture of libhwbinder.so\n' > "$d/system_ext/lib64/libhwbinder.so"
        printf 'mapping 30.0 fixture\n' > "$d/system_ext/etc/selinux/mapping/30.0.cil"
        printf 'fixture service\n' > "$d/vendor/bin/hw/android.hardware.health@2.1-service-samsung"
        printf 'fixture rild\n' > "$d/vendor/bin/hw/rild"
        printf 'fixture rc\n' > "$d/vendor/etc/init/android.hardware.health@2.1-service-samsung.rc"
        printf 'fixture ril lib\n' > "$d/vendor/lib64/libsec-ril.so"
    fi
}

assemble() { # <out> <system.img> <system_ext.img> <vendor.img>
    python3 - "$1" "$2" "$3" "$4" <<'PY'
import hashlib, os, struct, sys
out, sysimg, seimg, vimg = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
MIB = 1024 * 1024
meta_off = 12288
hsize, tsize = 128, 512
places = [("system", 8 * MIB, sysimg), ("system_ext", 16 * MIB, seimg),
          ("vendor", 24 * MIB, vimg)]

img = bytearray(4096 + 4096 + 4096 + 4096 + tsize)
tail = struct.pack("<III", 65536, 1, 4096)
bare = b"gDla" + struct.pack("<I", 52) + b"\0" * 32 + tail
assert len(bare) == 52
img[4096:4096 + 52] = bare[:8] + hashlib.sha256(bare).digest() + tail

parts = b""; extents = b""
for name, at, path in places:
    sectors = (os.path.getsize(path) + 511) // 512
    # LpMetadataPartition: name[36], pad, u32 first_extent_index at 40,
    # u32 num_extents at 44, entry 64 bytes.
    parts += name.encode().ljust(36, b"\0") + b"\0" * 4 + struct.pack("<II", len(extents) // 24, 1) + b"\0" * 16
    extents += struct.pack("<QIQI", sectors, 0, at // 512, 0)

tables = (parts + extents).ljust(tsize, b"\0")
h = struct.pack("<4sHHI", b"0PLA", 10, 2, hsize)
h += b"\0" * 32
h += struct.pack("<I", tsize) + hashlib.sha256(tables).digest()
h += struct.pack("<III", 0, len(parts) // 64, 64)
h += struct.pack("<III", len(parts), len(extents) // 24, 24)
h += struct.pack("<III", 0, 0, 0)
h += struct.pack("<III", 0, 0, 0)
h = h.ljust(hsize, b"\0")
h = h[:12] + hashlib.sha256(h[:12] + b"\0" * 32 + h[44:]).digest() + h[44:]
img[meta_off:meta_off + hsize] = h
img[meta_off + hsize:meta_off + hsize + tsize] = tables

with open(out, "wb") as w:
    w.write(img)
    for name, at, path in places:
        w.seek(at)
        with open(path, "rb") as r:
            while True:
                b = r.read(1 << 20)
                if not b: break
                w.write(b)
    w.truncate(24 * MIB + os.path.getsize(vimg))
PY
}

build_case() { # <case> <full>
    c=$1
    mk_tree "$WORK/build/tree-$c" "$2"
    for p in system system_ext vendor; do
        mkfs.erofs "$WORK/build/$p-$c.img" "$WORK/build/tree-$c/$p" >/dev/null 2>&1 || return 1
    done
    assemble "$WORK/build/super-$c.img" "$WORK/build/system-$c.img" \
             "$WORK/build/system_ext-$c.img" "$WORK/build/vendor-$c.img" || return 1
    mkdir -p "$WORK/build/zip-$c"
    cp "$WORK/build/super-$c.img" "$WORK/build/zip-$c/super.img" || return 1
    ( cd "$WORK/build/zip-$c" && zip -q -0 "$WORK/build/rom-$c.zip" super.img ) || return 1
    return 0
}

say "SELFTEST read-images.sh"
say "work: $WORK"

say ""
say "1. a ROM that has everything (zip with super.img)"
build_case full 1 || FAIL=$((FAIL + 1))
check "fixture built" '[ -s "$WORK/build/rom-full.zip" ]'
sh "$HERE/read-images.sh" "$WORK/build/rom-full.zip" --work "$WORK/run-full" > "$WORK/out-full.txt" 2>&1
check "exit 0" '[ $? -eq 0 ]'
check "reports five system libraries present" '[ "$(grep -c "ABSENT" "$WORK/out-full.txt")" -le 1 ]'
check "reports a sha256 for libhidlbase.so" 'grep "/system/lib64/libhidlbase.so" "$WORK/out-full.txt" | grep -Eq "[0-9a-f]{64}"'
check "reads system_ext/lib64 too" '! grep "/system_ext/lib64/libhwbinder.so" "$WORK/out-full.txt" | grep -q ABSENT'
check "lists 30.0.cil" 'grep -q "mapping/30.0.cil" "$WORK/out-full.txt"'
check "finds the HIDL health jar" 'grep "/system/framework/android.hardware.health-V2.0-java.jar" "$WORK/out-full.txt" | grep -Eq "[0-9a-f]{64}"'
check "finds the vendor health service" 'grep "/vendor/bin/hw/android.hardware.health@2.1-service-samsung" "$WORK/out-full.txt" | grep -Eq "[0-9a-f]{64}"'
check "finds the vendor health rc" 'grep "/vendor/etc/init/android.hardware.health@2.1-service-samsung.rc" "$WORK/out-full.txt" | grep -Eq "[0-9a-f]{64}"'
check "finds rild" 'grep "/vendor/bin/hw/rild" "$WORK/out-full.txt" | grep -Eq "[0-9a-f]{64}"'
check "finds libsec-ril.so" 'grep "/vendor/lib64/libsec-ril.so" "$WORK/out-full.txt" | grep -Eq "[0-9a-f]{64}"'
check "verdict: 5 libraries there" 'grep -q "the 5 HIDL libraries are all in /system/lib64" "$WORK/out-full.txt"'
check "verdict: HIDL fallback exists" 'grep -q "the HIDL client is there" "$WORK/out-full.txt"'
check "verdict: vendor health complete" 'grep -q "service and .rc are there" "$WORK/out-full.txt"'
check "verdict: radio can start" 'grep -q "rild and libsec-ril.so are there" "$WORK/out-full.txt"'

say ""
say "2. a ROM with nothing installed (super.img input)"
build_case bare 0 || FAIL=$((FAIL + 1))
sh "$HERE/read-images.sh" "$WORK/build/super-bare.img" --work "$WORK/run-bare" > "$WORK/out-bare.txt" 2>&1
check "exit 0 on a bare image" '[ $? -eq 0 ]'
check "five libraries ABSENT" '[ "$(grep -c "ABSENT" "$WORK/out-bare.txt")" -ge 5 ]'
check "verdict counts 0 of 5" 'grep -q "0 of 5 present, 5 absent" "$WORK/out-bare.txt"'
check "verdict: no HIDL health client" 'grep -q "no \*health\*.jar" "$WORK/out-bare.txt"'
check "verdict: vendor health fatal" 'grep -q "system_server dies at" "$WORK/out-bare.txt"'
check "verdict: no rild" 'grep -q "radio: no rild" "$WORK/out-bare.txt"'

say ""
say "3. a zip with a standalone vendor.img and no vendor in super"
python3 - "$WORK/build/super-bare.img" "$WORK/build/super-nv.img" <<'PY'
import hashlib, struct, sys
# Same table, but the vendor name is renamed so the super holds no vendor
# partition. The table checksum is recomputed, otherwise the fixture is broken.
src, dst = sys.argv[1], sys.argv[2]
d = bytearray(open(src, "rb").read())
off = d.find(b"0PLA", 4096, 1 << 20)
if off < 0: raise SystemExit("no metadata header in the fixture")
hsize = struct.unpack_from("<I", d, off + 8)[0]
tsize = struct.unpack_from("<I", d, off + 44)[0]
t0 = off + hsize
tables = bytes(d[t0:t0 + tsize]).replace(b"vendor", b"vendox", 1)
d[t0:t0 + tsize] = tables
d[off + 48:off + 80] = hashlib.sha256(tables).digest()
h = bytes(d[off:off + hsize])
d[off + 12:off + 44] = hashlib.sha256(h[:12] + b"\0" * 32 + h[44:]).digest()
open(dst, "wb").write(d)
PY
mkdir -p "$WORK/build/zip-mixed"
cp "$WORK/build/super-nv.img" "$WORK/build/zip-mixed/super.img"
cp "$WORK/build/vendor-full.img" "$WORK/build/zip-mixed/vendor.img"
( cd "$WORK/build/zip-mixed" && zip -q -0 "$WORK/build/rom-mixed.zip" super.img vendor.img )
sh "$HERE/read-images.sh" "$WORK/build/rom-mixed.zip" --work "$WORK/run-mixed" > "$WORK/out-mixed.txt" 2>&1
check "exit 0 with a standalone vendor.img" '[ $? -eq 0 ]'
check "vendor.img extracted from the zip" 'grep -q "vendor.img extracted" "$WORK/out-mixed.txt"'
check "rild found in the standalone vendor" 'grep "/vendor/bin/hw/rild" "$WORK/out-mixed.txt" | grep -Eq "[0-9a-f]{64}"'
check "--no-vendor skips the vendor" 'sh "$HERE/read-images.sh" "$WORK/build/rom-mixed.zip" --work "$WORK/run-novendor" --no-vendor 2>&1 | grep -q "skipped (--no-vendor)"'

say ""
say "4. an input that is not a super image"
printf "not a super image\n" > "$WORK/build/junk.img"
sh "$HERE/read-images.sh" "$WORK/build/junk.img" --work "$WORK/run-junk" > "$WORK/out-junk.txt" 2>&1
check "stops with exit 1" '[ $? -eq 1 ]'
check "says the file is not liblp" 'grep -q "not a liblp image" "$WORK/out-junk.txt"'

say ""
say "5. a missing tool is named"
env PATH=/nonexistent /bin/sh "$HERE/read-images.sh" "$WORK/build/rom-full.zip" --work "$WORK/run-tool" > "$WORK/out-tool.txt" 2>&1
check "stops with exit 2" '[ $? -eq 2 ]'
check "names the missing tool" 'grep -Eq "python3 +: MISSING|sha256sum +: MISSING" "$WORK/out-tool.txt"'

say ""
if [ "$FAIL" -eq 0 ]; then say "SELFTEST PASSED"; exit 0; fi
say "SELFTEST FAILED: $FAIL check(s)"
exit 1
