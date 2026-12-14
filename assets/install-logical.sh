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

# size in bytes of a block device, whatever TWRP provides
dev_size() {
  dsz=$(blockdev --getsize64 "$1" 2>/dev/null)
  if [ -z "${dsz:-}" ]; then
    nm=$(readlink -f "$1" 2>/dev/null); nm=${nm##*/}
    [ -n "$nm" ] && [ -r "/sys/class/block/$nm/size" ] \
      && dsz=$(( $(cat "/sys/class/block/$nm/size") * 512 ))
  fi
  # No fallback on a regular file: the caller has already required a block
  # device, and stat reports 0 for one. When the two probes above give
  # nothing, the size stays unknown and the caller refuses with code 33.
  [ -n "${dsz:-}" ] && [ "$dsz" -gt 0 ] && echo "$dsz"
}

# ---------------------------------------------------------------- 1. backup
BK=/external_sd/OriginOS7-backup
mkdir -p "$BK" 2>/dev/null || BK=/tmp/OriginOS7-backup
mkdir -p "$BK" 2>/dev/null || die 39 "cannot create a backup folder (code 39)"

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
if [ -n "${SSZ:-}" ] && [ "$SSZ" -gt 0 ]; then
  DEV=/dev/block/by-name/super
  [ -e "$DEV" ] || die 42 "this zip carries super.img but $DEV does not exist (code 42)"
  REAL=$(readlink -f "$DEV" 2>/dev/null)
  [ -n "${REAL:-}" ] && [ -b "$REAL" ] || die 42 "$DEV is not a block device (code 42)"
  DSZ=$(dev_size "$REAL")
  [ -n "${DSZ:-}" ] || die 43 "cannot read the size of $REAL (code 43)"
  [ "$SSZ" -le "$DSZ" ] \
    || die 44 "super.img is $SSZ bytes, the super partition is $DSZ bytes: $(( SSZ - DSZ )) too many (code 44)"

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
  [ -n "${isz:-}" ] && [ "$isz" -gt 0 ] || die 34 "$p: $p.img missing from the zip or empty (code 34)"
  [ "$isz" -le "$dsz" ] || die 35 "$p: image $isz > partition $dsz (code 35)"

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
  blocks=$(( (isz + 1048575) / 1048576 ))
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
  rest=$(( dsz - isz ))
  [ "$rest" -gt 0 ] || { say "$p: no tail"; continue; }
  say "zeroing $rest bytes after $p.img"
  dd if=/dev/zero of="$dev" bs=4096 seek="$isz" oflag=seek_bytes conv=notrunc \
     count=$(( rest / 4096 )) 2>>"$LOG" \
    || die 38 "$p: cannot zero the tail (code 38)"
done

say "done: 5 logical partitions written and read back"
exit 0
