#!/sbin/sh
# Read FLASH-INFO.txt from the zip and compare its expected sizes and version
# with the real phone and with the liblp table inside super.img. This runs
# before any write. ci/build12.sh replaces EXPECTED_BYTES with the real size
# of the image it built; the other size and the version come from FLASH-INFO.
#
# Usage: ZIPFILE=/path/to/OriginOS7-S20.zip sh /tmp/check-super.sh
#        (an argument also names the zip when ZIPFILE is not set)
# Environment: SUPER_DEV overrides /dev/block/by-name/super for a bench.
#
# Exit codes: 0 the image fits and the table matches FLASH-INFO,
#             10 the partition is too small,
#             11 no super partition, 12 the size cannot be read,
#             13 FLASH-INFO.txt is absent, invalid or has an unsupported
#                FORMAT or no VERSION,
#             14 a size in FLASH-INFO.txt differs from the real super
#                partition, the zip entry or the image size,
#             15 the liblp table of super.img cannot be read or does not match
#                FLASH-INFO.txt (group, partition names or sizes).
DEV="${SUPER_DEV:-/dev/block/by-name/super}"
EXPECTED=EXPECTED_BYTES
Z="${ZIPFILE:-${1:-}}"

# TWRP's sh compares with 32-bit signed integers: a byte size above 2^31
# becomes negative in a shell test against 0. Byte comparisons use awk (64-bit).
is_num() {
  case "$1" in ''|*[!0-9]*) return 1 ;; esac
  return 0
}
num_gt() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 > b + 0) }'; }
num_le() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 <= b + 0) }'; }
num_lt() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 < b + 0) }'; }

# Print group, device and partition sizes from the liblp metadata of super.img.
lp_table() {
  unzip -p "$1" super.img 2>/dev/null \
    | dd bs=4096 count=20 2>/dev/null \
    | od -An -tu1 -v \
    | awk '
      { for (i = 1; i <= NF; i++) b[++n] = $i + 0 }
      function u16(p) { return b[p+1] + 256 * b[p+2] }
      function u32(p) { return b[p+1] + 256 * b[p+2] + 65536 * b[p+3] + 16777216 * b[p+4] }
      function u64(p) { return u32(p) + (2 ^ 32) * u32(p+4) }
      function str(p, len,   s, i, c) {
        s = ""
        for (i = 0; i < len; i++) {
          c = b[p+1+i]
          if (c == 0) break
          s = s sprintf("%c", c)
        }
        return s
      }
      END {
        if (n < 77824) { print "ERROR short liblp metadata"; exit 3 }
        if (b[4097] != 103 || b[4098] != 68 || b[4099] != 108 || b[4100] != 97) {
          print "ERROR no liblp geometry"; exit 3
        }
        if (u32(4100) != 52) { print "ERROR bad liblp geometry size"; exit 3 }
        base = 12288
        if (b[base+1] != 48 || b[base+2] != 80 || b[base+3] != 76 || b[base+4] != 65) {
          print "ERROR no liblp header"; exit 3
        }
        if (u16(base+4) != 10) { print "ERROR unsupported liblp metadata major"; exit 3 }
        hs = u32(base+8)
        ts = u32(base+44)
        if (hs < 128 || ts <= 0 || base + hs + ts > n) {
          print "ERROR bad liblp metadata size"; exit 3
        }
        po = u32(base+80); pn = u32(base+84); ps = u32(base+88)
        eo = u32(base+92); en = u32(base+96); es = u32(base+100)
        go = u32(base+104); gn = u32(base+108); gs = u32(base+112)
        bo = u32(base+116); bn = u32(base+120); bs = u32(base+124)
        tbl = base + hs
        if (ps < 52 || es < 24 || gs < 48 || bs < 64) { print "ERROR bad entry size"; exit 3 }
        if (tbl + po + pn * ps > base + hs + ts || tbl + eo + en * es > base + hs + ts ||
            tbl + go + gn * gs > base + hs + ts || tbl + bo + bn * bs > base + hs + ts) {
          print "ERROR table outside metadata"; exit 3
        }
        for (i = 0; i < gn; i++) {
          p = tbl + go + i * gs
          nm = str(p, 36)
          if (nm != "") printf "group %s %.0f\n", nm, u64(p+40)
        }
        for (i = 0; i < bn; i++) {
          p = tbl + bo + i * bs
          nm = str(p+24, 36)
          if (nm != "") printf "device %s %.0f\n", nm, u64(p+16)
        }
        for (i = 0; i < pn; i++) {
          p = tbl + po + i * ps
          nm = str(p, 36)
          fe = u32(p+40)
          ne = u32(p+44)
          tot = 0
          for (j = 0; j < ne; j++) {
            idx = fe + j
            if (idx >= en) { print "ERROR extent index"; exit 3 }
            ep = tbl + eo + idx * es
            tot += u64(ep) * 512
          }
          if (nm != "") printf "partition %s %.0f\n", nm, tot
        }
        if (pn == 0) { print "ERROR no partitions"; exit 3 }
        exit 0
      }
    '
}

echo "super size check: device $DEV, image $EXPECTED bytes"

if [ ! -e "$DEV" ]; then
  echo "super size check: no $DEV on this phone"
  exit 11
fi

REAL=""
if command -v blockdev >/dev/null 2>&1; then
  REAL=$(blockdev --getsize64 "$DEV" 2>/dev/null)
fi
if [ -z "$REAL" ]; then
  N=$(readlink -f "$DEV" 2>/dev/null)
  N=${N##*/}
  if [ -n "$N" ] && [ -r "/sys/class/block/$N/size" ]; then
    REAL=$(awk -v s="$(cat "/sys/class/block/$N/size" 2>/dev/null)" \
      'BEGIN { printf "%.0f\n", (s + 0) * 512 }')
  fi
fi
if [ -z "$REAL" ] && [ -f "$DEV" ]; then
  REAL=$(stat -c%s "$DEV" 2>/dev/null)
fi

if [ -z "$REAL" ] || ! is_num "$REAL" || ! num_gt "$REAL" 0; then
  echo "super size check: cannot read the size of $DEV"
  exit 12
fi

# FLASH-INFO.txt is the source of the expected sizes and of the format/release
# version. No field, a duplicate field or an unknown FORMAT refuses the install.
if [ -z "$Z" ] || [ ! -r "$Z" ]; then
  echo "super size check: no readable zip (ZIPFILE) for FLASH-INFO.txt"
  exit 13
fi
command -v unzip >/dev/null 2>&1 || { echo "super size check: unzip is missing"; exit 13; }
INFO=$(unzip -p "$Z" FLASH-INFO.txt 2>/dev/null) || {
  echo "super size check: cannot read FLASH-INFO.txt from $Z"
  exit 13
}
[ -n "$INFO" ] || { echo "super size check: FLASH-INFO.txt is empty"; exit 13; }
fi_get() {
  printf '%s\n' "$INFO" | awk -F= -v k="$1" \
    '$1 == k { n++; v = substr($0, length(k) + 2) } END { if (n != 1) exit 1; print v }'
}
fi_part_size() {
  printf '%s\n' "$FI_PARTS" | awk -F= -v p="$1" '$1 == p { print $2; exit }'
}

FI_FORMAT=$(fi_get FORMAT) || { echo "super size check: FLASH-INFO has no single FORMAT"; exit 13; }
[ "$FI_FORMAT" = 1 ] || {
  echo "super size check: unsupported FLASH-INFO FORMAT '$FI_FORMAT' (want 1)"
  exit 13
}
FI_VERSION=$(fi_get VERSION) || { echo "super size check: FLASH-INFO has no single VERSION"; exit 13; }
case "$FI_VERSION" in
  ""|*[!A-Za-z0-9._/-]*) echo "super size check: FLASH-INFO VERSION is invalid"; exit 13 ;;
esac
FI_SUPER_PARTITION=$(fi_get SUPER_PARTITION) || { echo "super size check: FLASH-INFO has no SUPER_PARTITION"; exit 13; }
FI_SUPER_IMAGE=$(fi_get SUPER_IMAGE) || { echo "super size check: FLASH-INFO has no SUPER_IMAGE"; exit 13; }
FI_GROUP=$(fi_get GROUP_NAME) || { echo "super size check: FLASH-INFO has no GROUP_NAME"; exit 13; }
FI_GROUP_MAX=$(fi_get GROUP_MAX) || { echo "super size check: FLASH-INFO has no GROUP_MAX"; exit 13; }
FI_COUNT=$(fi_get PARTITION_COUNT) || { echo "super size check: FLASH-INFO has no PARTITION_COUNT"; exit 13; }
for v in "$FI_SUPER_PARTITION" "$FI_SUPER_IMAGE" "$FI_GROUP_MAX" "$FI_COUNT"; do
  is_num "$v" || { echo "super size check: FLASH-INFO has a non-numeric size/count '$v'"; exit 13; }
done
[ "$FI_GROUP" = "group_basic" ] || {
  echo "super size check: FLASH-INFO GROUP_NAME is '$FI_GROUP', want group_basic"
  exit 13
}
[ "$FI_COUNT" = 5 ] || {
  echo "super size check: FLASH-INFO PARTITION_COUNT is $FI_COUNT, want 5"
  exit 13
}
FI_PARTS=$(printf '%s\n' "$INFO" | awk '
  $1 == "PARTITION" {
    if (NF != 3 || seen[$2]++) bad = 1
    else { print $2 "=" $3; n++ }
  }
  END { if (bad || n != 5) exit 1 }
') || { echo "super size check: FLASH-INFO must list five PARTITION name size lines"; exit 13; }
for p in system system_ext product vendor odm; do
  v=$(fi_part_size "$p")
  if [ -z "$v" ]; then
    echo "super size check: FLASH-INFO has no PARTITION $p"
    exit 13
  fi
  is_num "$v" || { echo "super size check: FLASH-INFO PARTITION $p is not numeric"; exit 13; }
  num_gt "$v" 0 || { echo "super size check: FLASH-INFO PARTITION $p is zero"; exit 13; }
done
FI_SUM=$(printf '%s\n' "$FI_PARTS" | awk -F= '{ s += $2 } END { printf "%.0f\n", s }')
num_le "$FI_SUM" "$FI_GROUP_MAX" || {
  echo "super size check: FLASH-INFO partitions sum $FI_SUM > group maximum $FI_GROUP_MAX"
  exit 14
}

if [ "$REAL" != "$FI_SUPER_PARTITION" ]; then
  echo "super size check: FLASH-INFO SUPER_PARTITION is $FI_SUPER_PARTITION bytes, the real super partition is $REAL bytes"
  exit 14
fi
if [ "$EXPECTED" != "$FI_SUPER_IMAGE" ]; then
  echo "super size check: built EXPECTED is $EXPECTED bytes, FLASH-INFO SUPER_IMAGE is $FI_SUPER_IMAGE bytes"
  exit 14
fi
ZSZ=$(unzip -l "$Z" super.img 2>/dev/null | awk '$4 == "super.img" { print $1; exit }')
if [ -z "$ZSZ" ] || ! is_num "$ZSZ"; then
  echo "super size check: super.img is not in $Z"
  exit 14
fi
if [ "$ZSZ" != "$FI_SUPER_IMAGE" ]; then
  echo "super size check: FLASH-INFO SUPER_IMAGE is $FI_SUPER_IMAGE bytes, super.img in the zip is $ZSZ bytes"
  exit 14
fi

echo "super size check: partition $REAL bytes, image $EXPECTED bytes, FLASH-INFO format $FI_FORMAT version $FI_VERSION"

if num_lt "$REAL" "$EXPECTED"; then
  echo "super size check: TOO SMALL, the image needs $EXPECTED bytes and the partition has $REAL"
  exit 10
fi

TABLE=$(lp_table "$Z") || {
  echo "super size check: cannot read the liblp table of super.img"
  exit 15
}
T_DEV=$(printf '%s\n' "$TABLE" | awk '$1 == "device" && $2 == "super" { print $3; exit }')
T_GMAX=$(printf '%s\n' "$TABLE" | awk -v g="$FI_GROUP" '$1 == "group" && $2 == g { print $3; exit }')
T_COUNT=$(printf '%s\n' "$TABLE" | awk '$1 == "partition" { n++ } END { print n + 0 }')
[ "$T_DEV" = "$FI_SUPER_PARTITION" ] || {
  echo "super size check: liblp device super is '${T_DEV:-absent}', FLASH-INFO says $FI_SUPER_PARTITION"
  exit 15
}
[ "$T_GMAX" = "$FI_GROUP_MAX" ] || {
  echo "super size check: liblp group $FI_GROUP maximum is '${T_GMAX:-absent}', FLASH-INFO says $FI_GROUP_MAX"
  exit 15
}
[ "$T_COUNT" = 5 ] || {
  echo "super size check: liblp table lists $T_COUNT partitions, FLASH-INFO says 5"
  exit 15
}
for p in system system_ext product vendor odm; do
  want=$(fi_part_size "$p")
  got=$(printf '%s\n' "$TABLE" | awk -v p="$p" '$1 == "partition" && $2 == p { print $3; exit }')
  if [ "$got" != "$want" ]; then
    echo "super size check: liblp partition $p is '${got:-absent}' bytes, FLASH-INFO says $want bytes"
    exit 15
  fi
done

FREE_MIB=$(awk -v r="$REAL" -v e="$EXPECTED" 'BEGIN { printf "%.0f\n", (r - e) / 1048576 }')
echo "super size check: ok, FLASH-INFO matches the table; $FREE_MIB MiB stay free"
exit 0
