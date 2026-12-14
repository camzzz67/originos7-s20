#!/bin/sh
# read-images.sh - answer the questions the build still leaves open, from a ROM.
#
#   1. Are libhidlbase.so, libhwbinder.so, libbase.so, libcutils.so and
#      libutils.so inside /system/lib64 and /system_ext/lib64?
#   2. What is inside /system_ext/etc/selinux/mapping/ ?
#   3. Does the system carry a HIDL health client
#      (/system/framework/*health*.jar), and does the vendor carry the health
#      service, its .rc, the radio binary rild, and libsec-ril.so?
#
# Usage:
#   sh tools/device/read-images.sh OriginOS7-S20.zip
#   sh tools/device/read-images.sh super.img
#   sh tools/device/read-images.sh rom.zip --work /tmp/read --keep
#   sh tools/device/read-images.sh rom.zip --no-vendor
#
# The script reads the zip or super.img, reads the liblp table at offset 4096,
# finds the byte range of each partition it needs, opens them read-only, and
# prints tables plus a verdict per question. It never writes to a phone.
#
# It needs python3 and sha256sum. It uses fsck.erofs (package erofs-utils) or,
# when that is absent, mount with a loop device.
#
# Exit code: 0 answered, 1 the input could not be read, 2 a required tool is
# missing.

set -u

WORK=""
KEEP=0
READ_VENDOR=1
INPUT=""

say()  { printf '%s\n' "$*"; }
rule() { printf '%s\n' "------------------------------------------------------------"; }
die()  { printf 'STOP: %s\n' "$*" >&2; exit 2; }

usage() {
    sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'
    exit 2
}

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)   usage ;;
        --work)      [ $# -ge 2 ] || die "--work needs a directory"; WORK=$2; shift 2 ;;
        --keep)      KEEP=1; shift ;;
        --no-vendor) READ_VENDOR=0; shift ;;
        -*)          die "unknown option: $1" ;;
        *)           if [ -n "$INPUT" ]; then die "only one input file is read"; fi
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
if [ "$EROFSCK" -eq 0 ]; then
    if command -v mount >/dev/null 2>&1; then
        say "  mount       : found, will be tried with a loop device (may need root)"
    else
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

# ------------------------------------------------------------- the sources
SUPER=""
ZIP_INPUT=0
ZIP_VENDOR=""
ZIP_ODM=""
if [ "$(dd if="$INPUT" bs=1 count=2 2>/dev/null)" = "PK" ]; then
    ZIP_INPUT=1
fi

unzip_list() { # <zip> <suffix>
    python3 - "$1" "$2" <<'PY'
import sys, zipfile
try:
    z = zipfile.ZipFile(sys.argv[1])
except Exception:
    sys.exit(1)
for n in z.namelist():
    if n.lower().endswith(sys.argv[2]):
        print(n)
PY
}

unzip_member() { # <zip> <member> <dest>
    if command -v unzip >/dev/null 2>&1; then
        unzip -p "$1" "$2" > "$3" 2>/dev/null
    else
        python3 - "$1" "$2" "$3" <<'PY'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
with z.open(sys.argv[2]) as r, open(sys.argv[3], "wb") as w:
    while True:
        b = r.read(1 << 20)
        if not b: break
        w.write(b)
PY
    fi
}

if [ "$ZIP_INPUT" -eq 1 ]; then
    say ""
    say "ZIP"
    say "  file: $INPUT ($(wc -c < "$INPUT" | tr -d ' ') bytes)"
    if command -v unzip >/dev/null 2>&1; then
        unzip -l "$INPUT" 2>/dev/null | grep -E "super\.img|vendor\.img|odm\.img|images\.sha256" | sed 's/^/  /'
    fi
    m=$(unzip_list "$INPUT" "super.img" | head -1)
    if [ -n "$m" ]; then
        unzip_member "$INPUT" "$m" "$WORK/super.img"
        [ -s "$WORK/super.img" ] && SUPER="$WORK/super.img"
    fi
    if [ "$READ_VENDOR" -eq 1 ]; then
        m=$(unzip_list "$INPUT" "vendor.img" | head -1)
        if [ -n "$m" ]; then
            unzip_member "$INPUT" "$m" "$WORK/vendor.img"
            [ -s "$WORK/vendor.img" ] && ZIP_VENDOR="$WORK/vendor.img"
        fi
        m=$(unzip_list "$INPUT" "odm.img" | head -1)
        if [ -n "$m" ]; then
            unzip_member "$INPUT" "$m" "$WORK/odm.img"
            [ -s "$WORK/odm.img" ] && ZIP_ODM="$WORK/odm.img"
        fi
    fi
    [ -n "$SUPER" ] && say "  super.img extracted: $(wc -c < "$SUPER" | tr -d ' ') bytes"
    [ -n "$ZIP_VENDOR" ] && say "  vendor.img extracted: $(wc -c < "$ZIP_VENDOR" | tr -d ' ') bytes"
    [ -n "$ZIP_ODM" ] && say "  odm.img extracted: $(wc -c < "$ZIP_ODM" | tr -d ' ') bytes"
    if [ -z "$SUPER" ] && [ -z "$ZIP_VENDOR" ] && [ -z "$ZIP_ODM" ]; then
        rule
        say "STOP: this file holds no super.img, vendor.img or odm.img."
        exit 1
    fi
else
    SUPER="$INPUT"
fi

# --------------------------------------------------------------- liblp
TABLE="$WORK/table.txt"
: > "$TABLE"
if [ -n "$SUPER" ]; then
    say ""
    say "SUPER"
    say "  file  : $SUPER"
    say "  bytes : $(wc -c < "$SUPER" | tr -d ' ')"
    python3 - "$SUPER" "$TABLE" <<'PY'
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
    if grep -q '^INFO' "$TABLE" 2>/dev/null; then
        grep '^INFO' "$TABLE" | sed 's/^INFO /  table : /'
        say "  the partitions this script reads:"
        for p in system system_ext vendor; do
            line=$(grep "^PART $p " "$TABLE" 2>/dev/null | head -1)
            if [ -n "$line" ]; then
                say "    $p : starts at byte $(printf '%s' "$line" | cut -d' ' -f3), size $(printf '%s' "$line" | cut -d' ' -f4)"
            else
                say "    $p : NOT IN THE TABLE"
            fi
        done
    else
        rule
        say "STOP: $SUPER is not a liblp image or its table is broken."
        grep -v '^INFO' "$TABLE" 2>/dev/null | sed 's/^/  /'
        exit 1
    fi
fi

# ------------------------------------------------------ read one partition
FIVE="libhidlbase.so libhwbinder.so libbase.so libcutils.so libutils.so"
TWO="libhidlbase.so libhwbinder.so"

report_file() { # <label> <path>
    if [ -f "$2" ]; then
        printf '  %-52s %10s  %s\n' "$1" "$(wc -c < "$2" | tr -d ' ')" "$(sha256sum "$2" | cut -d' ' -f1)"
    else
        printf '  %-52s %10s  %s\n' "$1" "-" "ABSENT"
    fi
}

# report_glob <label> <dir> <pattern>; prints every match, or one ABSENT line
report_glob() {
    label=$1; dir=$2; pat=$3
    found=0
    for f in "$dir"/$pat; do
        [ -e "$f" ] || continue
        found=1
        report_file "$label/$(basename "$f")" "$f"
    done
    [ "$found" -eq 0 ] && report_file "$label/$pat" "/nonexistent"
    return 0
}

tree_root() { # <partition> <dir>
    for r in "$2/$1" "$2"; do
        [ -d "$r" ] && { printf '%s\n' "$r"; return 0; }
    done
    return 1
}

extract_image() { # <name> <image path>
    name=$1; img=$2
    SRC="$WORK/src-$name"
    rm -rf "$SRC"; mkdir -p "$SRC"
    if [ "$EROFSCK" -eq 1 ]; then
        if ! fsck.erofs "$img" >/dev/null 2>&1; then
            say "  $name: not a sound EROFS image"
            return 1
        fi
        fsck.erofs --extract="$SRC" "$img" >/dev/null 2>&1
        say "  $name: read into $SRC"
        return 0
    fi
    if mount -o "loop,ro,offset=0" "$img" "$SRC" 2>/dev/null; then
        say "  $name: mounted read-only from a loop device"
        return 0
    fi
    say "  $name: cannot read it without erofs-utils"
    say "         install erofs-utils (Debian/Ubuntu: sudo apt install erofs-utils)"
    return 1
}

read_partition() { # <name>
    name=$1
    line=$(grep "^PART $name " "$TABLE" 2>/dev/null | head -1)
    [ -n "$line" ] || return 1
    start=$(printf '%s' "$line" | cut -d' ' -f3)
    size=$(printf '%s' "$line" | cut -d' ' -f4)
    img="$WORK/$name.img"
    rm -f "$img"
    need=$((size / 1048576 + 64))
    free=$(df -Pk "$WORK" 2>/dev/null | awk 'NR==2 {print int($4/1024)}')
    if [ -n "${free:-}" ] && [ "$free" -lt "$need" ]; then
        say "  $name: not enough free space to copy it ($need MiB needed, $free MiB free)"
        return 1
    fi
    say "  $name: copying $size bytes (this is the slow part)"
    dd if="$SUPER" of="$img" bs=4096 skip=$((start / 4096)) \
       count=$(((size + 4095) / 4096)) 2>/dev/null
    extract_image "$name" "$img" || { rm -f "$img"; return 1; }
    [ "$KEEP" -eq 1 ] || rm -f "$img"
    return 0
}

say ""
say "PARTITIONS"
ok_system=0; ok_se=0; ok_vendor=0
read_partition system && ok_system=1
read_partition system_ext && ok_se=1
if [ "$READ_VENDOR" -eq 1 ]; then
    if grep -q '^PART vendor ' "$TABLE" 2>/dev/null; then
        read_partition vendor && ok_vendor=1
    elif [ -n "$ZIP_VENDOR" ]; then
        extract_image vendor "$ZIP_VENDOR" && ok_vendor=1
    else
        say "  vendor: no vendor.img and no vendor partition"
    fi
else
    say "  vendor: skipped (--no-vendor)"
fi

# ------------------------------------------------------------------ answers
say ""
rule
say "SYSTEM AND SYSTEM_EXT"
rule
printf '  %-52s %10s  %s\n' "path" "bytes" "sha256"
printf '  %-52s %10s  %s\n' "----------------------------------------------------" "----------" "------"

if [ "$ok_system" -eq 1 ]; then
    root=$(tree_root system "$WORK/src-system" || printf '%s\n' "$WORK/src-system")
    for f in $FIVE; do report_file "/system/lib64/$f" "$root/lib64/$f"; done
else
    for f in $FIVE; do report_file "/system/lib64/$f" "/nonexistent"; done
fi

if [ "$ok_se" -eq 1 ]; then
    root=$(tree_root system_ext "$WORK/src-system_ext" || printf '%s\n' "$WORK/src-system_ext")
    for f in $TWO; do report_file "/system_ext/lib64/$f" "$root/lib64/$f"; done
else
    for f in $TWO; do report_file "/system_ext/lib64/$f" "/nonexistent"; done
fi

say ""
say "  HIDL health client in the system (the section 17.3 fallback):"
if [ "$ok_system" -eq 1 ]; then
    sroot=$(tree_root system "$WORK/src-system" || printf '%s\n' "$WORK/src-system")
    report_glob "/system/framework" "$sroot/framework" "*health*.jar"
else
    report_file "/system/framework/*health*.jar" "/nonexistent"
fi

say ""
rule
say "SELINUX MAPPING"
rule
mapdir=""
if [ "$ok_se" -eq 1 ]; then
    root=$(tree_root system_ext "$WORK/src-system_ext" || printf '%s\n' "$WORK/src-system_ext")
    for c in "$root/etc/selinux/mapping" "$root/system_ext/etc/selinux/mapping"; do
        [ -d "$c" ] && { mapdir=$c; break; }
    done
fi
has30=0
if [ -n "$mapdir" ]; then
    say "  directory: $mapdir"
    n=0
    for f in "$mapdir"/*.cil; do
        [ -f "$f" ] || continue
        n=$((n + 1))
        report_file "/system_ext/etc/selinux/mapping/$(basename "$f")" "$f"
    done
    [ "$n" -eq 0 ] && say "  the directory exists and holds no .cil file"
    [ -f "$mapdir/30.0.cil" ] && has30=1
else
    if [ "$ok_se" -eq 1 ]; then
        say "  no /etc/selinux/mapping directory in system_ext"
    else
        say "  system_ext could not be read, so the mapping is unknown"
    fi
fi

say ""
rule
say "VENDOR: HEALTH AND RADIO"
rule
has_health_bin=0; has_health_rc=0; has_rild=0; has_secril=0
if [ "$ok_vendor" -eq 1 ]; then
    vroot=$(tree_root vendor "$WORK/src-vendor" || printf '%s\n' "$WORK/src-vendor")
    say "  directory: $vroot"
    report_glob "/vendor/bin/hw" "$vroot/bin/hw" "android.hardware.health@2.1-service*"
    for f in "$vroot"/bin/hw/android.hardware.health@2.1-service*; do [ -e "$f" ] && has_health_bin=1; done
    report_file "/vendor/bin/hw/rild" "$vroot/bin/hw/rild"
    [ -f "$vroot/bin/hw/rild" ] && has_rild=1
    report_file "/vendor/bin/rild" "$vroot/bin/rild"
    [ -f "$vroot/bin/rild" ] && has_rild=1
    report_file "/vendor/etc/init/android.hardware.health@2.1-service-samsung.rc" \
                "$vroot/etc/init/android.hardware.health@2.1-service-samsung.rc"
    [ -f "$vroot/etc/init/android.hardware.health@2.1-service-samsung.rc" ] && has_health_rc=1
    report_file "/vendor/lib64/libsec-ril.so" "$vroot/lib64/libsec-ril.so"
    [ -f "$vroot/lib64/libsec-ril.so" ] && has_secril=1
else
    for p in "/vendor/bin/hw/android.hardware.health@2.1-service*" "/vendor/bin/hw/rild" \
             "/vendor/bin/rild" "/vendor/etc/init/android.hardware.health@2.1-service-samsung.rc" \
             "/vendor/lib64/libsec-ril.so"; do
        printf '  %-52s %10s  %s\n' "$p" "-" "UNKNOWN (vendor not read)"
    done
fi

# ------------------------------------------------------------------ verdict
say ""
rule
say "VERDICT"
rule
present=0; absent=0; absent_list=""
if [ "$ok_system" -eq 1 ]; then
    root=$(tree_root system "$WORK/src-system" || printf '%s\n' "$WORK/src-system")
    for f in $FIVE; do
        if [ -f "$root/lib64/$f" ]; then present=$((present + 1)); else absent=$((absent + 1)); absent_list="$absent_list $f"; fi
    done
    if [ "$absent" -eq 0 ]; then
        say "  the 5 HIDL libraries are all in /system/lib64."
    else
        say "  $present of 5 present, $absent absent:$absent_list"
        say "  without these, hwservicemanager and the vendor HALs fail at link time,"
        say "  with CANNOT LINK EXECUTABLE in logcat, and the screen stays black."
    fi
else
    say "  system was not read: the five libraries are UNKNOWN, not absent."
fi

if [ "$ok_se" -eq 0 ]; then
    say "  system_ext was not read: the 30.0 mapping is UNKNOWN."
elif [ "$has30" -eq 1 ]; then
    say "  system_ext/etc/selinux/mapping/30.0.cil is present: nothing to add."
else
    say "  system_ext/etc/selinux/mapping/30.0.cil is ABSENT (see docs/BOOT-DIAG.md 13.4)."
fi

hjar=0
if [ "$ok_system" -eq 1 ]; then
    sroot=$(tree_root system "$WORK/src-system" || printf '%s\n' "$WORK/src-system")
    for f in "$sroot"/framework/*health*.jar; do [ -e "$f" ] && hjar=1; done
fi
if [ "$ok_system" -eq 0 ]; then
    say "  health, system side: UNKNOWN (system not read)."
elif [ "$hjar" -eq 1 ]; then
    say "  health, system side: the HIDL client is there, so the 17.3 fallback exists."
else
    say "  health, system side: no *health*.jar, so only an AIDL IHealth would be found."
fi
if [ "$ok_vendor" -eq 0 ]; then
    say "  health, vendor side: UNKNOWN (vendor not read)."
else
    if [ "$has_health_bin" -eq 1 ] && [ "$has_health_rc" -eq 1 ]; then
        say "  health, vendor side: service and .rc are there. If the system has the HIDL"
        say "  client, the battery gauge works and system_server does not wait."
    elif [ "$has_health_rc" -eq 1 ] || [ "$has_health_bin" -eq 1 ]; then
        say "  health, vendor side: PARTIAL. The .rc without the binary, or the reverse,"
        say "  starts no service; check the half that is ABSENT above."
    else
        say "  health, vendor side: no 2.1 service and no .rc. system_server dies at"
        say "  BatteryService unless an AIDL IHealth answers (docs/BOOT-DIAG.md 17.4)."
    fi
fi

if [ "$ok_vendor" -eq 0 ]; then
    say "  radio: UNKNOWN (vendor not read)."
elif [ "$has_rild" -eq 1 ] && [ "$has_secril" -eq 1 ]; then
    say "  radio: rild and libsec-ril.so are there. Calls and data can start."
elif [ "$has_rild" -eq 1 ]; then
    say "  radio: rild is there but libsec-ril.so is ABSENT. rild starts and fails at"
    say "  load; no call, no data, boot not affected."
else
    say "  radio: no rild. The vendor declares IRadio and serves nothing: no call,"
    say "  no data, boot not affected (docs/BOOT-DIAG.md 17.5)."
fi

if [ "$KEEP" -eq 1 ] && [ "$ok_system" -eq 1 ]; then
    say ""
    say "  the copied partition images are kept in $WORK"
fi
say ""
say "Done. Nothing was written to a phone."
exit 0
