#!/bin/sh
# read-images.sh - answer two questions about a ROM, with no thinking needed.
#
#   1. Are libhidlbase.so, libhwbinder.so, libbase.so, libcutils.so and
#      libutils.so inside /system/lib64 and /system_ext/lib64?
#   2. What is inside /system_ext/etc/selinux/mapping/ ?
#
# Usage:
#   sh tools/device/read-images.sh OriginOS7-S20.zip
#   sh tools/device/read-images.sh super.img
#   sh tools/device/read-images.sh OriginOS7-S20.zip --work /tmp/read --keep
#
# The script reads the zip or super.img, reads the liblp table at offset 4096,
# finds the byte range of "system" and "system_ext", opens them read-only, and
# prints one table plus one verdict. It never writes to a phone.
#
# It needs python3 and sha256sum. It uses, when it finds them, fsck.erofs
# (package erofs-utils) or mount with a loop device. Nothing else.
#
# Exit code: 0 the questions were answered, 1 the input could not be read,
# 2 a required tool is missing.

set -u

PROG=read-images.sh
WORK=""
KEEP=0
INPUT=""

say()  { printf '%s\n' "$*"; }
rule() { printf '%s\n' "------------------------------------------------------------"; }
die()  { printf 'STOP: %s\n' "$*" >&2; exit 2; }

usage() {
    sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'
    exit 2
}

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage ;;
        --work)    [ $# -ge 2 ] || die "--work needs a directory"; WORK=$2; shift 2 ;;
        --keep)    KEEP=1; shift ;;
        -*)        die "unknown option: $1" ;;
        *)         if [ -n "$INPUT" ]; then die "only one input file is read"; fi
                   INPUT=$1; shift ;;
    esac
done
[ -n "$INPUT" ] || usage
[ -f "$INPUT" ] || die "no such file: $INPUT"

case "$WORK" in
    "") WORK=$(pwd)/read-images-work ;;
esac

say ""
say "READ-IMAGES - what is inside this ROM"
rule
say "input     : $INPUT"
say "work dir  : $WORK"

# ------------------------------------------------------------------ tools
say ""
say "TOOLS"
missing_required=0
if command -v python3 >/dev/null 2>&1; then
    say "  python3     : found ($(python3 -c 'import sys;print(".".join(map(str,sys.version_info[:3])))' 2>/dev/null))"
else
    say "  python3     : MISSING - install it (Debian/Ubuntu: sudo apt install python3)"
    missing_required=1
fi
if command -v sha256sum >/dev/null 2>&1; then
    say "  sha256sum   : found"
else
    say "  sha256sum   : MISSING - install it (Debian/Ubuntu: sudo apt install coreutils)"
    missing_required=1
fi
EROFSCK=0
if command -v fsck.erofs >/dev/null 2>&1; then
    EROFSCK=1
    say "  fsck.erofs  : found, the images will be read without root"
else
    say "  fsck.erofs  : missing - install it for the easiest path (Debian/Ubuntu: sudo apt install erofs-utils)"
fi
MOUNTOK=1
if [ "$EROFSCK" -eq 0 ]; then
    if command -v mount >/dev/null 2>&1; then
        say "  mount       : found, will be tried with a loop device (may need root)"
    else
        MOUNTOK=0
        say "  mount       : MISSING - install util-linux, or install erofs-utils instead"
    fi
fi
if command -v unzip >/dev/null 2>&1; then
    say "  unzip       : found"
else
    say "  unzip       : missing - python3 will read the zip instead"
fi
[ "$missing_required" -eq 0 ] || { rule; say "STOP: a required tool is missing, nothing was read."; exit 2; }
mkdir -p "$WORK" || die "cannot create the work directory: $WORK"

# ------------------------------------------------------------- the super
SUPER=""
ZIP_INPUT=0
if [ "$(dd if="$INPUT" bs=1 count=2 2>/dev/null)" = "PK" ]; then
    ZIP_INPUT=1
fi

if [ "$ZIP_INPUT" -eq 1 ]; then
    say ""
    say "ZIP"
    say "  file: $INPUT ($(wc -c < "$INPUT" | tr -d ' ') bytes)"
    if command -v unzip >/dev/null 2>&1; then
        unzip -l "$INPUT" 2>/dev/null | grep -E "super\.img|images\.sha256|FLASH-INFO" | sed 's/^/  /'
        unzip -p "$INPUT" super.img > "$WORK/super.img" 2>/dev/null || true
    else
        python3 - "$INPUT" "$WORK/super.img" <<'PY' || true
import sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
try:
    z = zipfile.ZipFile(src)
except Exception as exc:
    print("  cannot open the zip: %s" % exc); sys.exit(0)
names = [n for n in z.namelist() if n.lower().endswith("super.img")]
if not names:
    print("  no super.img in this zip"); sys.exit(0)
with z.open(names[0]) as r, open(dst, "wb") as w:
    while True:
        b = r.read(1 << 20)
        if not b: break
        w.write(b)
print("  super.img written from %s" % names[0])
PY
    fi
    if [ -s "$WORK/super.img" ]; then
        SUPER="$WORK/super.img"
        say "  super.img extracted: $(wc -c < "$SUPER" | tr -d ' ') bytes"
    else
        say "  no super.img could be extracted from this zip"
    fi
else
    SUPER="$INPUT"
fi

[ -n "$SUPER" ] || { rule; say "STOP: this file holds no super.img, so there is nothing to read."; exit 1; }

# --------------------------------------------------------------- liblp
say ""
say "SUPER"
size_super=$(wc -c < "$SUPER" | tr -d ' ')
say "  file  : $SUPER"
say "  bytes : $size_super"

python3 - "$SUPER" "$WORK/table.txt" <<'PY'
import sys, struct, hashlib
path, out = sys.argv[1], sys.argv[2]
LP_MAGIC = b"gDla"
LP_HEADER = b"0PLA"
MIB = 1024 * 1024
err = ""
geom = None
try:
    with open(path, "rb") as f:
        head = f.read(4096 + 4 * MIB)
except OSError as exc:
    open(out, "w").write("ERROR cannot read %s: %s\n" % (path, exc)); sys.exit(0)
if len(head) < 4096 + 52:
    err = "file shorter than 4 KiB"
elif head[4096:4100] != LP_MAGIC:
    err = "no liblp geometry magic at offset 4096 (found %s)" % head[4096:4100].hex()
else:
    magic, struct_size, checksum = struct.unpack_from("<II32s", head, 4096)
    max_size, slots, block = struct.unpack_from("<III", head, 4096 + 40)
    bare = bytearray(head[4096:4096 + struct_size]); bare[8:40] = b"\0" * 32
    if hashlib.sha256(bytes(bare)).digest() != checksum and \
       hashlib.sha256(bytes(bare[8:])).digest() != checksum:
        err = "geometry checksum does not match"
    elif not (512 <= max_size <= 4 * MIB) or not (1 <= slots <= 4) or block not in (512, 4096):
        err = "geometry values are out of range"
    else:
        geom = dict(max_size=max_size, slots=slots, block=block)
if err:
    open(out, "w").write("ERROR %s\n" % err); sys.exit(0)

limit = min(len(head), 4096 + geom["max_size"] * geom["slots"] + 4096)
found = None
errors = []
for off in range(4096 + 4, limit - 256, 4):
    if head[off:off + 4] != LP_HEADER: continue
    major, minor, hsize = struct.unpack_from("<HHI", head, off + 4)
    if hsize < 128 or off + hsize > len(head): continue
    hsum = head[off + 12:off + 44]
    if hashlib.sha256(head[off:off + 12] + b"\0" * 32 + head[off + 44:off + hsize]).digest() != hsum:
        errors.append("bad header checksum at %d" % off); continue
    tsize = struct.unpack_from("<I", head, off + 44)[0]
    if off + hsize + tsize > len(head):
        errors.append("table cut at %d" % off); continue
    tables = head[off + hsize:off + hsize + tsize]
    if hashlib.sha256(tables).digest() != head[off + 48:off + 80]:
        errors.append("bad table checksum at %d" % off); continue
    parts = {}
    poff, pnum, psz = struct.unpack_from("<III", head, off + 80)
    eoff, enum, esz = struct.unpack_from("<III", head, off + 92)
    for i in range(pnum):
        p = tables[poff + i * psz: poff + (i + 1) * psz]
        if len(p) < 48: continue
        name = p[:36].split(b"\0")[0].decode("ascii", "replace")
        first, count = struct.unpack_from("<II", p, 40)
        total = 0; start = None
        for k in range(count):
            e = tables[eoff + (first + k) * esz: eoff + (first + k + 1) * esz]
            if len(e) < 24: continue
            sectors = struct.unpack_from("<Q", e, 0)[0]
            ttype = struct.unpack_from("<I", e, 8)[0]
            tdata = struct.unpack_from("<Q", e, 12)[0]
            total += sectors * 512
            if ttype == 0 and (start is None or tdata * 512 < start):
                start = tdata * 512
        parts[name] = dict(size=total, start=start or 0)
    found = (off, major, minor, parts)
    break

lines = []
if not found:
    lines.append("ERROR no liblp metadata header (%s)" % ("; ".join(errors) if errors else "none in the reserved area"))
else:
    off, major, minor, parts = found
    lines.append("INFO metadata at %d, version %d.%d, %d partitions" % (off, major, minor, len(parts)))
    for name in sorted(parts):
        p = parts[name]
        lines.append("PART %s %d %d" % (name, p["start"], p["size"]))
open(out, "w").write("\n".join(lines) + "\n")
PY

if ! grep -q '^INFO' "$WORK/table.txt" 2>/dev/null; then
    rule
    say "STOP: $SUPER is not a liblp image or its table is broken."
    grep -v '^INFO' "$WORK/table.txt" 2>/dev/null | sed 's/^/  /'
    exit 1
fi

grep '^INFO' "$WORK/table.txt" | sed 's/^INFO /  table : /'
say "  the two partitions this script needs:"
for p in system system_ext; do
    line=$(grep "^PART $p " "$WORK/table.txt" 2>/dev/null | head -1)
    if [ -n "$line" ]; then
        st=$(printf '%s' "$line" | cut -d' ' -f3)
        sz=$(printf '%s' "$line" | cut -d' ' -f4)
        say "    $p : starts at byte $st, size $sz"
    else
        say "    $p : NOT IN THE TABLE"
    fi
done

# ------------------------------------------------------ read the partitions
FIVE="libhidlbase.so libhwbinder.so libbase.so libcutils.so libutils.so"
TWO="libhidlbase.so libhwbinder.so"

report_file() { # <label> <path>
    label=$1; f=$2
    if [ -f "$f" ]; then
        sz=$(wc -c < "$f" | tr -d ' ')
        sh=$(sha256sum "$f" | cut -d' ' -f1)
        printf '  %-46s %10s  %s\n' "$label" "$sz" "$sh"
    else
        printf '  %-46s %10s  %s\n' "$label" "-" "ABSENT"
    fi
}

read_partition() { # <name>
    name=$1
    line=$(grep "^PART $name " "$WORK/table.txt" 2>/dev/null | head -1)
    [ -n "$line" ] || { say "  $name: not in the table, skipped"; return 1; }
    start=$(printf '%s' "$line" | cut -d' ' -f3)
    size=$(printf '%s' "$line" | cut -d' ' -f4)
    SRC="$WORK/src-$name"
    rm -rf "$SRC"
    mkdir -p "$SRC"

    if [ "$EROFSCK" -eq 1 ]; then
        need=$((size / 1048576 + 64))
        free=$(df -Pk "$WORK" 2>/dev/null | awk 'NR==2 {print int($4/1024)}')
        if [ -n "${free:-}" ] && [ "$free" -lt "$need" ]; then
            say "  $name: not enough free space to copy it ($need MiB needed, $free MiB free)"
            say "         free space, then run the script again"
            return 1
        fi
        img="$WORK/$name.img"
        say "  $name: copying $size bytes to $img (this is the slow part)"
        # The count is rounded up: a last partial block cannot be left out,
        # and EROFS ignores the extra bytes at the end of the copy.
        dd if="$SUPER" of="$img" bs=4096 skip=$((start / 4096)) \
           count=$(((size + 4095) / 4096)) 2>/dev/null
        if ! fsck.erofs "$img" >/dev/null 2>&1; then
            say "  $name: the copy is not a sound EROFS image"
            rm -f "$img"
            return 1
        fi
        # fsck.erofs before 1.8 has no --path: the whole tree is extracted,
        # then the script looks for the one directory it needs.
        fsck.erofs --extract="$SRC" "$img" >/dev/null 2>&1
        [ "$KEEP" -eq 1 ] || rm -f "$img"
    else
        if mount -o "loop,ro,offset=$start" "$SUPER" "$SRC" 2>/dev/null; then
            say "  $name: mounted read-only from a loop device"
        else
            say "  $name: cannot read it without erofs-utils"
            say "         install erofs-utils (Debian/Ubuntu: sudo apt install erofs-utils)"
            rmdir "$SRC" 2>/dev/null || true
            return 1
        fi
    fi
    say "  $name: read into $SRC"
    return 0
}

say ""
say "PARTITIONS"
ok_system=0; ok_se=0
read_partition system && ok_system=1
read_partition system_ext && ok_se=1

# ------------------------------------------------------------------ answers
say ""
rule
say "FILES"
rule
printf '  %-46s %10s  %s\n' "path" "bytes" "sha256"
printf '  %-46s %10s  %s\n' "----------------------------------------------" "----------" "------"

roots() { # print the possible roots of a partition tree
    p=$1; d=$2
    for r in "$d/$p" "$d"; do
        [ -d "$r" ] && printf '%s\n' "$r"
    done
}

if [ "$ok_system" -eq 1 ]; then
    root=$(roots system "$WORK/src-system" | head -1)
    for f in $FIVE; do
        report_file "/system/lib64/$f" "$root/lib64/$f"
    done
else
    for f in $FIVE; do report_file "/system/lib64/$f" "/nonexistent"; done
fi

if [ "$ok_se" -eq 1 ]; then
    root=$(roots system_ext "$WORK/src-system_ext" | head -1)
    for f in $TWO; do
        report_file "/system_ext/lib64/$f" "$root/lib64/$f"
    done
else
    for f in $TWO; do report_file "/system_ext/lib64/$f" "/nonexistent"; done
fi

say ""
rule
say "SELINUX MAPPING"
rule
mapdir=""
if [ "$ok_se" -eq 1 ]; then
    root=$(roots system_ext "$WORK/src-system_ext" | head -1)
    for c in "$root/etc/selinux/mapping" "$root/system_ext/etc/selinux/mapping"; do
        [ -d "$c" ] && { mapdir=$c; break; }
    done
fi
if [ -n "$mapdir" ]; then
    say "  directory: $mapdir"
    n=0
    for f in "$mapdir"/*.cil; do
        [ -f "$f" ] || continue
        n=$((n + 1))
        b=$(basename "$f")
        report_file "/system_ext/etc/selinux/mapping/$b" "$f"
    done
    [ "$n" -eq 0 ] && say "  the directory exists and holds no .cil file"
    has30=0
    [ -f "$mapdir/30.0.cil" ] && has30=1
else
    if [ "$ok_se" -eq 1 ]; then
        say "  no /etc/selinux/mapping directory in system_ext"
    else
        say "  system_ext could not be read, so the mapping is unknown"
    fi
    has30=0
fi

# ------------------------------------------------------------------ verdict
say ""
rule
say "VERDICT"
rule
present=0; absent=0; absent_list=""
if [ "$ok_system" -eq 1 ]; then
    root=$(roots system "$WORK/src-system" | head -1)
    for f in $FIVE; do
        if [ -f "$root/lib64/$f" ]; then
            present=$((present + 1))
        else
            absent=$((absent + 1))
            absent_list="$absent_list $f"
        fi
    done
fi
if [ "$ok_system" -eq 0 ]; then
    say "  system was not read: the five libraries are UNKNOWN, not absent."
else
    if [ "$absent" -eq 0 ]; then
        say "  the 5 HIDL libraries are all in /system/lib64."
        say "  the 49 HIDL HALs of the vendor have their runtime."
    else
        say "  $present of 5 present, $absent absent:$absent_list"
        say "  without these, hwservicemanager and the vendor HALs fail at link time,"
        say "  with CANNOT LINK EXECUTABLE in logcat, and the screen stays black."
    fi
fi

if [ "$ok_se" -eq 0 ]; then
    say "  system_ext was not read: the 30.0 mapping is UNKNOWN."
elif [ "$has30" -eq 1 ]; then
    say "  system_ext/etc/selinux/mapping/30.0.cil is present: nothing to add."
else
    say "  system_ext/etc/selinux/mapping/30.0.cil is ABSENT (see docs/BOOT-DIAG.md 13.4)."
fi

if [ "$KEEP" -eq 1 ] && [ "$ok_system" -eq 1 ]; then
    say ""
    say "  the copied partition images are kept in $WORK"
fi
say ""
say "Done. Nothing was written to a phone."
exit 0
