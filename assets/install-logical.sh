#!/sbin/sh
# install-logical.sh - write the system of the ROM.
#
# Two layouts, one script:
#
#   super route (preferred). The zip carries one super.img, built by
#   ci/make-super.sh with a table whose sizes come from the images. The script
#   checks the real size of the super partition, writes the whole image to
#   /dev/block/by-name/super, and reads it back. One write; the five logical
#   partitions and their table are in that file.
#
#   per-image route (fallback). The zip carries the five images and no
#   super.img. The script writes each one into /dev/block/mapper/<name> of the
#   table the phone already has, and refuses when an image is bigger than its
#   partition.
#
# Called from the edify updater-script:
#   package_extract_file("install-logical.sh", "/tmp/install-logical.sh");
#   if (run_program("/sbin/sh", "/tmp/install-logical.sh") != "0") then
#     abort("E1100: install refused, nothing was written.");
#   endif;
#
# Exit codes:
#   0  every write finished and was read back
#  30  a logical partition is missing from the super table
#  31  a dm device exists but its dm/name is not the expected one
#  32  the resolved path is not a block device
#  33  the size of the partition cannot be read
#  34  the image is missing from the zip, or empty
#  35  the image is bigger than its logical partition
#  36  dd failed
#  37  the read-back sha256 differs from the build fingerprint
#  38  zeroing the tail failed
#  39  the boot/dtbo backup failed
#  40  $ZIPFILE is not set or not readable
#  47  FLASH-INFO.txt is absent, invalid, has no version or an unsupported format
#  48  FLASH-INFO.txt super sizes differ from the real super partition or zip
#  49  the liblp table of super.img does not match FLASH-INFO.txt
#  41  images.sha256 has no line for this image
#  42  no super partition on this phone, or it is not a block device
#  43  the size of the super partition cannot be read
#  44  super.img is bigger than the super partition
#  45  the write of super.img failed
#  46  the read-back sha256 of super differs from the build fingerprint

set -u
LOG=/tmp/install-logical.log
: > "$LOG"
say() { echo "$*" | tee -a "$LOG"; }
die() { say "$2"; say "REFUSED code $1"; exit "$1"; }

[ -n "${ZIPFILE:-}" ] && [ -r "$ZIPFILE" ] || die 40 "no readable zip in \$ZIPFILE (code 40)"
Z="$ZIPFILE"

# TWRP's sh compares with 32-bit signed integers: a byte size above 2^31
# becomes negative in a shell test against 0. Byte comparisons use awk (64-bit).
is_num() {
  case "$1" in ''|*[!0-9]*) return 1 ;; esac
  return 0
}
num_gt() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 > b + 0) }'; }
num_le() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 <= b + 0) }'; }
blocks_mib() { awk -v n="$1" 'BEGIN { printf "%.0f\n", int((n + 0 + 1048575) / 1048576) }'; }

# size of an entry inside the zip, from its central directory
img_size() {
  unzip -l "$Z" "$1" 2>/dev/null | awk -v f="$1" '$4==f {print $1; exit}'
}

# sha256 of an entry, from the manifest ci/build12.sh writes:
# "sha256  size  name". Either column order is accepted.
want_sha() {
  unzip -p "$Z" images.sha256 2>/dev/null \
    | awk -v f="$1" '($2==f || $3==f) && $1 ~ /^[0-9a-f]+$/ {print $1; exit}'
}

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

# FLASH-INFO.txt is the source of the expected sizes and version.
INFO=$(unzip -p "$Z" FLASH-INFO.txt 2>/dev/null) \
  || die 47 "cannot read FLASH-INFO.txt from $Z (code 47)"
[ -n "$INFO" ] || die 47 "FLASH-INFO.txt is empty (code 47)"
fi_get() {
  printf '%s\n' "$INFO" | awk -F= -v k="$1" \
    '$1 == k { n++; v = substr($0, length(k) + 2) } END { if (n != 1) exit 1; print v }'
}
fi_part_size() {
  printf '%s\n' "$FI_PARTS" | awk -F= -v p="$1" '$1 == p { print $2; exit }'
}
FI_FORMAT=$(fi_get FORMAT) || die 47 "FLASH-INFO has no single FORMAT (code 47)"
[ "$FI_FORMAT" = 1 ] || die 47 "unsupported FLASH-INFO FORMAT '$FI_FORMAT' (want 1, code 47)"
FI_VERSION=$(fi_get VERSION) || die 47 "FLASH-INFO has no single VERSION (code 47)"
case "$FI_VERSION" in
  ""|*[!A-Za-z0-9._/-]*) die 47 "FLASH-INFO VERSION is invalid (code 47)" ;;
esac
FI_SUPER_PARTITION=$(fi_get SUPER_PARTITION) || die 47 "FLASH-INFO has no SUPER_PARTITION (code 47)"
FI_SUPER_IMAGE=$(fi_get SUPER_IMAGE) || die 47 "FLASH-INFO has no SUPER_IMAGE (code 47)"
FI_GROUP=$(fi_get GROUP_NAME) || die 47 "FLASH-INFO has no GROUP_NAME (code 47)"
FI_GROUP_MAX=$(fi_get GROUP_MAX) || die 47 "FLASH-INFO has no GROUP_MAX (code 47)"
FI_COUNT=$(fi_get PARTITION_COUNT) || die 47 "FLASH-INFO has no PARTITION_COUNT (code 47)"
for v in "$FI_SUPER_PARTITION" "$FI_SUPER_IMAGE" "$FI_GROUP_MAX" "$FI_COUNT"; do
  is_num "$v" || die 47 "FLASH-INFO has a non-numeric size/count '$v' (code 47)"
done
[ "$FI_GROUP" = "group_basic" ] \
  || die 47 "FLASH-INFO GROUP_NAME is '$FI_GROUP', want group_basic (code 47)"
[ "$FI_COUNT" = 5 ] \
  || die 47 "FLASH-INFO PARTITION_COUNT is $FI_COUNT, want 5 (code 47)"
FI_PARTS=$(printf '%s\n' "$INFO" | awk '
  $1 == "PARTITION" {
    if (NF != 3 || seen[$2]++) bad = 1
    else { print $2 "=" $3; n++ }
  }
  END { if (bad || n != 5) exit 1 }
') || die 47 "FLASH-INFO must list five PARTITION name size lines (code 47)"
for p in system system_ext product vendor odm; do
  v=$(fi_part_size "$p")
  [ -n "$v" ] || die 47 "FLASH-INFO has no PARTITION $p (code 47)"
  is_num "$v" || die 47 "FLASH-INFO PARTITION $p is not numeric (code 47)"
  num_gt "$v" 0 || die 47 "FLASH-INFO PARTITION $p is zero (code 47)"
done
FI_SUM=$(printf '%s\n' "$FI_PARTS" | awk -F= '{ s += $2 } END { printf "%.0f\n", s }')
num_le "$FI_SUM" "$FI_GROUP_MAX" \
  || die 47 "FLASH-INFO partitions sum $FI_SUM > group maximum $FI_GROUP_MAX (code 47)"

# size in bytes of a block device, whatever TWRP provides
dev_size() {
  dsz=$(blockdev --getsize64 "$1" 2>/dev/null)
  if [ -z "${dsz:-}" ]; then
    nm=$(readlink -f "$1" 2>/dev/null); nm=${nm##*/}
    [ -n "$nm" ] && [ -r "/sys/class/block/$nm/size" ] \
      && dsz=$(awk -v s="$(cat "/sys/class/block/$nm/size" 2>/dev/null)" \
        'BEGIN { printf "%.0f\n", (s + 0) * 512 }')
  fi
  # No fallback on a regular file: the caller has already required a block
  # device, and stat reports 0 for one. When the two probes above give
  # nothing, the size stays unknown and the caller refuses with code 33.
  [ -n "${dsz:-}" ] && is_num "$dsz" && num_gt "$dsz" 0 && echo "$dsz"
}

# ---------------------------------------------------------------- 1. backup
# Everything goes to /sdcard/OriginOS7-backup. /tmp/OriginOS7-backup is used
# only when /sdcard is not mounted.
was_mounted() {
  awk -v p="$1" '$2 == p { found = 1 } END { exit found ? 0 : 1 }' /proc/mounts 2>/dev/null
}
BK=/sdcard/OriginOS7-backup
if ! was_mounted /sdcard; then
  BK=/tmp/OriginOS7-backup
fi
mkdir -p "$BK" 2>/dev/null || die 39 "cannot create backup folder $BK (code 39)"

for p in boot dtbo; do
  [ -e "/dev/block/by-name/$p" ] || die 39 "no /dev/block/by-name/$p, nothing written (code 39)"
  dd if="/dev/block/by-name/$p" of="$BK/$p.img" bs=1048576 2>>"$LOG" \
    || die 39 "cannot back up $p (code 39)"
  s=$(sha256sum "$BK/$p.img" | cut -d' ' -f1)
  say "backup $p: $(stat -c%s "$BK/$p.img") bytes, sha256 $s"
done
say "backup folder: $BK"

# ------------------------------------------------------- 2. the super route
SSZ=$(img_size super.img)
if [ -n "${SSZ:-}" ] && is_num "$SSZ" && num_gt "$SSZ" 0; then
  DEV="${SUPER_DEV:-/dev/block/by-name/super}"
  [ -e "$DEV" ] || die 42 "this zip carries super.img but $DEV does not exist (code 42)"
  REAL=$(readlink -f "$DEV" 2>/dev/null)
  [ -n "${REAL:-}" ] && [ -b "$REAL" ] || die 42 "$DEV is not a block device (code 42)"
  DSZ=$(dev_size "$REAL")
  [ -n "${DSZ:-}" ] || die 43 "cannot read the size of $REAL (code 43)"
  [ "$FI_SUPER_PARTITION" = "$DSZ" ] \
    || die 48 "FLASH-INFO SUPER_PARTITION is $FI_SUPER_PARTITION bytes, the real super partition is $DSZ bytes (code 48)"
  [ "$FI_SUPER_IMAGE" = "$SSZ" ] \
    || die 48 "FLASH-INFO SUPER_IMAGE is $FI_SUPER_IMAGE bytes, super.img in the zip is $SSZ bytes (code 48)"
  if ! num_le "$SSZ" "$DSZ"; then
    EXCESS=$(awk -v s="$SSZ" -v d="$DSZ" 'BEGIN { printf "%.0f\n", s - d }')
    die 44 "super.img is $SSZ bytes, the super partition is $DSZ bytes: $EXCESS too many (code 44)"
  fi
  TABLE=$(lp_table "$Z") || die 49 "cannot read the liblp table of super.img (code 49)"
  T_DEV=$(printf '%s\n' "$TABLE" | awk '$1 == "device" && $2 == "super" { print $3; exit }')
  T_GMAX=$(printf '%s\n' "$TABLE" | awk -v g="$FI_GROUP" '$1 == "group" && $2 == g { print $3; exit }')
  T_COUNT=$(printf '%s\n' "$TABLE" | awk '$1 == "partition" { n++ } END { print n + 0 }')
  [ "$T_DEV" = "$FI_SUPER_PARTITION" ] \
    || die 49 "liblp device super is '${T_DEV:-absent}', FLASH-INFO says $FI_SUPER_PARTITION (code 49)"
  [ "$T_GMAX" = "$FI_GROUP_MAX" ] \
    || die 49 "liblp group $FI_GROUP maximum is '${T_GMAX:-absent}', FLASH-INFO says $FI_GROUP_MAX (code 49)"
  [ "$T_COUNT" = 5 ] \
    || die 49 "liblp table lists $T_COUNT partitions, FLASH-INFO says 5 (code 49)"
  for p in system system_ext product vendor odm; do
    want=$(fi_part_size "$p")
    got=$(printf '%s\n' "$TABLE" | awk -v p="$p" '$1 == "partition" && $2 == p { print $3; exit }')
    [ "$got" = "$want" ] \
      || die 49 "liblp partition $p is '${got:-absent}' bytes, FLASH-INFO says $want bytes (code 49)"
  done
  say "FLASH-INFO: format $FI_FORMAT version $FI_VERSION, super $FI_SUPER_PARTITION/$FI_SUPER_IMAGE, group $FI_GROUP maximum $FI_GROUP_MAX"

  WANT=$(want_sha super.img)
  [ -n "${WANT:-}" ] || die 41 "no fingerprint for super.img in images.sha256 (code 41)"
  say "super: image $SSZ bytes, partition $REAL $DSZ bytes, sha256 $WANT"

  say "writing super.img to $REAL"
  unzip -p "$Z" super.img | dd of="$REAL" bs=4194304 conv=fsync,notrunc 2>>"$LOG" \
    || die 45 "the write of super.img failed (code 45)"

  # Read-back. One reader, at the size of the image in the zip, from offset 0:
  # head keeps asking until it has $SSZ bytes, so a short read from the
  # partition cannot make the range shorter than the bytes just written.
  GOT=$(head -c "$SSZ" "$REAL" 2>/dev/null | sha256sum | cut -d' ' -f1)
  [ "$GOT" = "$WANT" ] \
    || die 46 "super: read back $GOT, want $WANT over the first $SSZ bytes (code 46)"
  say "read back ok: super, $SSZ bytes"
  say "done: super written in one pass, the five partitions are in its table"
  exit 0
fi

# ------------------------------------------- 3. per-image route (fallback)
# Resolve one logical partition. Prints the device path, or returns 1.
resolve() {
  want="$1"
  cand="/dev/block/mapper/$want"
  if [ -e "$cand" ]; then
    real=$(readlink -f "$cand" 2>/dev/null)
    [ -n "$real" ] && { echo "$real"; return 0; }
  fi
  found=""
  for n in /sys/block/dm-*/dm/name; do
    [ -r "$n" ] || continue
    nm=$(cat "$n" 2>/dev/null | tr -d '\n"')
    if [ "$nm" = "$want" ]; then
      d=${n#/sys/block/}; d=${d%%/*}
      found="/dev/block/$d"
      break
    fi
  done
  [ -n "$found" ] || return 1
  echo "$found"
  return 0
}

PARTITIONS="system vendor odm product system_ext"

DEVS=""
for p in $PARTITIONS; do
  d=$(resolve "$p") || die 30 "logical partition '$p' is not in the super table (code 30)"
  say "found $p -> $d"
  DEVS="$DEVS $p=$d"
done

for p in $PARTITIONS; do
  dev=""
  for e in $DEVS; do [ "${e%%=*}" = "$p" ] && dev=${e#*=}; done

  real=$(readlink -f "$dev" 2>/dev/null) || die 32 "$p: cannot resolve $dev (code 32)"
  [ -b "$real" ] || die 32 "$p: $real is not a block device (code 32)"

  dsz=$(dev_size "$real")
  [ -n "${dsz:-}" ] || die 33 "$p: cannot read the size of $real (code 33)"

  isz=$(img_size "$p.img")
  [ -n "${isz:-}" ] && is_num "$isz" && num_gt "$isz" 0 || die 34 "$p: $p.img missing from the zip or empty (code 34)"
  num_le "$isz" "$dsz" || die 35 "$p: image $isz > partition $dsz (code 35)"

  want=$(want_sha "$p.img")
  [ -n "${want:-}" ] || die 41 "$p: no fingerprint for $p.img in images.sha256 (code 41)"

  eval "SZ_$p=$isz DSZ_$p=$dsz SHA_$p=$want"
  say "check $p: image $isz / partition $dsz bytes, sha256 $want"
done

say "no super.img in this zip: the five partitions are written in place"
say "all five partitions checked, starting the writes"

# ------------------------------------------------------------- 4. write
for p in $PARTITIONS; do
  dev=""
  for e in $DEVS; do [ "${e%%=*}" = "$p" ] && dev=${e#*=}; done
  say "writing $p.img to $dev"
  unzip -p "$Z" "$p.img" | dd of="$dev" bs=4194304 conv=fsync,notrunc 2>>"$LOG"
  rc=$?
  [ "$rc" = 0 ] || die 36 "$p: dd failed with $rc (code 36)"
done

# ------------------------------------------------------------ 5. read back
for p in $PARTITIONS; do
  dev=""
  for e in $DEVS; do [ "${e%%=*}" = "$p" ] && dev=${e#*=}; done
  eval "isz=\$SZ_$p; want=\$SHA_$p"
  blocks=$(blocks_mib "$isz")
  got=$(dd if="$dev" bs=1048576 count="$blocks" 2>/dev/null \
        | head -c "$isz" | sha256sum | cut -d' ' -f1)
  [ "$got" = "$want" ] || die 37 "$p: read back $got, want $want (code 37)"
  say "read back ok: $p"
done

# ------------------------------------------------- 6. tail, vendor and odm
# A different filesystem used to live there (Android 11, ext4). Zeroing the
# tail removes any stale superblock.
for p in vendor odm; do
  dev=""
  for e in $DEVS; do [ "${e%%=*}" = "$p" ] && dev=${e#*=}; done
  eval "isz=\$SZ_$p; dsz=\$DSZ_$p"
  rest=$(awk -v d="$dsz" -v i="$isz" 'BEGIN { printf "%.0f\n", d - i }')
  num_gt "$rest" 0 || { say "$p: no tail"; continue; }
  count=$(awk -v r="$rest" 'BEGIN { printf "%.0f\n", int(r / 4096) }')
  say "zeroing $rest bytes after $p.img"
  dd if=/dev/zero of="$dev" bs=4096 seek="$isz" oflag=seek_bytes conv=notrunc \
     count="$count" 2>>"$LOG" \
    || die 38 "$p: cannot zero the tail (code 38)"
done

say "done: 5 logical partitions written and read back"
exit 0
