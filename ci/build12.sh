#!/usr/bin/env bash
# Stage 12: check every image (size + SHA256), read the table of super.img, then
# assemble the TWRP zip.
#
# The zip carries ONE system image: super.img, built by ci/make-super.sh with a
# table whose sizes come from the five images. assets/install-logical.sh checks
# the real size of the super partition, reads FLASH-INFO.txt, checks the liblp
# table, writes that file in one pass, and reads it back. The table the phone
# had (hw/partitions/device-layout.tsv) is replaced by this image, so its sizes
# no longer limit the build.
#
# The images stay in out/ and are checked here, because they are what the table
# is made of and ci/build13.sh reads their contents. They do not travel in the
# zip any more: super.img holds them.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"; P="$O/pkg"; A="$W/art"
BUDGET=9437184000
# super.img of the rebase table is the whole super device written by lpmake
# (9 437 184 000 B). The table keeps a 64 MiB zero tail; the phone-side check
# reads the real partition size before writing. No image cut is made here.
MARGIN=$(( 0 * 1024 * 1024 ))
TARGET=$(( BUDGET - MARGIN ))
GROUP_NAME="group_basic"
GROUP_MAX=$(( BUDGET - 4 * 1024 * 1024 ))
PARTS="system system_ext product vendor odm"
VERSION="${ROM_VERSION:-${GITHUB_REF_NAME:-local}}"
{ echo ""; echo "## 17. Flashable zip"; echo ""; } >> "$R"
mkdir -p "$O"

# system_ext.img is written by ci/make-super.sh, which runs before this stage:
# the table of super.img needs it. A missing image is a missing zip.
[ -f "$O/system_ext.img" ] || {
  echo "ECHEC: system_ext.img missing" >> "$R"
  echo "ERROR: system_ext.img missing, zip not written"; exit 1
}

# The kernel of the pack. KERNEL_BOOT names the boot.img of the kernel build
# (kernel/build-kernel.sh output); without it the ArtisanROM boot.img is used.
# Either way everything below, the EROFS guard included, reads THIS file, so a
# system image cannot be packed with a kernel that cannot mount it.
BOOT="${KERNEL_BOOT:-$A/boot.img}"
[ -s "$BOOT" ] || { echo "ECHEC: no boot.img" >> "$R"; echo "ERROR: boot.img missing: $BOOT"; exit 1; }
# Size of the boot partition of x1s on the firmware of SW REV 23: 61 865 984
# bytes (59 MiB), measured with blockdev --getsize64 on the phone and the same
# value as BOARD_BOOTIMAGE_PARTITION_SIZE in the LineageOS device tree. The
# installer writes boot with one dd; one byte over and dd writes nothing, the
# phone keeps its old kernel, and the ROM never starts. Refuse it here.
BOOT_MAX="${BOOT_MAX:-61865984}"
BOOTSZ=$(stat -c%s "$BOOT")
if [ "$BOOTSZ" -gt "$BOOT_MAX" ]; then
  echo "- ECHEC: boot.img $BOOTSZ bytes > partition boot $BOOT_MAX bytes" >> "$R"
  echo "ERROR: boot.img is $BOOTSZ bytes, the boot partition holds $BOOT_MAX: zip not written"
  exit 1
fi
echo "- boot.img of the pack: $BOOT ($BOOTSZ bytes, $(( BOOT_MAX - BOOTSZ )) bytes free in the boot partition)" >> "$R"
echo "BOOT $BOOTSZ $BOOT_MAX"

# name:source of every file in the zip. The partition images go inside
# super.img, so they are checked here but not copied to the zip.
IMG_SRC=""
for p in $PARTS; do IMG_SRC="$IMG_SRC $p.img:$O/$p.img"; done
IMG_SRC="$IMG_SRC boot.img:$BOOT dtbo.img:$A/dtbo.img"

MAN="$O/images.sha256"
: > "$MAN"
BAD=0
SUM=0
for p in $PARTS; do
  [ -f "$O/$p.img" ] && SUM=$(( SUM + ($(stat -c%s "$O/$p.img") + 4095) / 4096 * 4096 ))
done
echo "- image check before packaging:" >> "$R"
for e in $IMG_SRC; do
  n=${e%%:*}; f=${e#*:}
  if [ ! -s "$f" ]; then
    echo "- ECHEC $n: missing or empty ($f)" >> "$R"
    echo "ERROR: $n is missing or empty: $f"
    BAD=1; continue
  fi
  sz=$(stat -c%s "$f"); sh=$(sha256sum "$f" | cut -d' ' -f1)
  echo "- $n: $sz bytes, sha256 $sh" >> "$R"
  echo "IMAGE $n $sz $sh"
done
echo "- partitions sum: $SUM bytes / $BUDGET" >> "$R"
if [ "$BAD" = 0 ] && [ "$SUM" -gt "$TARGET" ]; then
  echo "- ECHEC: partitions do not fit in super with a $MARGIN byte margin" >> "$R"
  echo "ERROR: partitions need $SUM bytes, image limit is $TARGET bytes"
  BAD=1
fi
if [ "$BAD" != 0 ]; then
  echo "ERROR: image check failed, zip not written. See reports/last-run.md."
  echo "- zip not built: image check failed" >> "$R"
  exit 1
fi

# ------------------------------------------------------- super.img, one write
# ci/make-super.sh built this file from the five images: one table in
# group_basic, each partition rounded up to 1 MiB. This stage reads the table
# again, because a super.img left by an earlier stage would still be a valid
# image of another build.
SUPER="$O/super.img"
if [ ! -s "$SUPER" ]; then
  echo "ECHEC: super.img missing" >> "$R"
  echo "ERROR: super.img missing: run ci/make-super.sh before this stage"
  exit 1
fi
SSZ=$(stat -c%s "$SUPER")
if [ "$SSZ" -gt "$BUDGET" ]; then
  echo "- ECHEC: super.img $SSZ > budget $BUDGET" >> "$R"
  echo "ERROR: super.img is bigger than the super partition ($SSZ > $BUDGET)"
  exit 1
fi
# Read the real liblp table of super.img. The partition capacities are the
# ones stored by lpmake; each must hold its image and be 4 KiB aligned.
# FLASH-INFO.txt is generated from these real capacities, not from rounded
# image sizes: the table can carry more headroom than the image needs.
TABLE=$(mktemp)
if ! python3 tools/super/lp-read.py "$SUPER" > "$TABLE" 2>&1; then
  echo "- ECHEC: the table of super.img cannot be read:" >> "$R"
  sed 's/^/  /' "$TABLE" >> "$R"
  rm -f "$TABLE"
  echo "ERROR: the table of super.img cannot be read"
  exit 1
fi
table_size() {
  awk -v n="$1" '$1 == "partition" && $2 == n { print $3; exit }' "$TABLE"
}
BAD_TABLE=0
for p in $PARTS; do
  s=$(stat -c%s "$O/$p.img")
  t=$(table_size "$p")
  if [ -z "$t" ]; then
    echo "- ECHEC: $p is absent from the table of super.img" >> "$R"
    BAD_TABLE=1
  elif [ "$t" -lt "$s" ]; then
    echo "- ECHEC: $p capacity $t is smaller than its image $s" >> "$R"
    BAD_TABLE=1
  elif [ $(( t % 4096 )) -ne 0 ]; then
    echo "- ECHEC: $p capacity $t is not 4 KiB aligned" >> "$R"
    BAD_TABLE=1
  fi
done
if [ "$BAD_TABLE" != 0 ]; then
  sed 's/^/  /' "$TABLE" >> "$R"
  rm -f "$TABLE"
  echo "ERROR: the table of super.img does not list the five partitions at valid sizes"
  exit 1
fi
if ! grep -q "^group $GROUP_NAME: flags [0-9]*, maximum $GROUP_MAX$" "$TABLE"; then
  echo "- ECHEC: super.img has no group $GROUP_NAME with maximum $GROUP_MAX bytes" >> "$R"
  sed 's/^/  /' "$TABLE" >> "$R"
  rm -f "$TABLE"
  echo "ERROR: super.img group is not $GROUP_NAME:$GROUP_MAX"
  exit 1
fi
if ! grep -q "^block device super: $BUDGET bytes" "$TABLE"; then
  echo "- ECHEC: super.img device size is not $BUDGET bytes" >> "$R"
  sed 's/^/  /' "$TABLE" >> "$R"
  rm -f "$TABLE"
  echo "ERROR: super.img device size is not $BUDGET bytes"
  exit 1
fi
COUNT=$(awk '$1 == "partition" { n++ } END { print n + 0 }' "$TABLE")
if [ "$COUNT" != 5 ]; then
  echo "- ECHEC: super.img lists $COUNT partitions, want 5" >> "$R"
  sed 's/^/  /' "$TABLE" >> "$R"
  rm -f "$TABLE"
  echo "ERROR: super.img lists $COUNT partitions, want 5"
  exit 1
fi
{ echo "- table of super.img, read back:"; sed 's/^/  /' "$TABLE"; } >> "$R"
SSZ=$(stat -c%s "$SUPER")
echo "- super.img: $SSZ bytes ($(( SSZ / 1048576 )) MiB), partition $BUDGET bytes, free $(( (BUDGET - SSZ) / 1048576 )) MiB" >> "$R"
echo "SUPER $SSZ $BUDGET"

# A sparse image cannot be copied straight to a block device, and an image
# bigger than the physical partition fails at the end of the write: the exact
# failure seen on the phone. Both are refused here, before the zip is made.
SPARSE=$(od -An -tx1 -N4 "$O/super.img" | tr -d ' \n')
# liblp writes the geometry at offset 4096; its magic is 0x616c4467, which reads
# gDla. Measured on this build's own super.img, not from memory.
MAGIC=$(od -An -tx1 -j 4096 -N4 "$O/super.img" | tr -d ' \n')
echo "- super.img first bytes: $SPARSE, metadata magic at 4096: $MAGIC (want 67446c61)" >> "$R"
if [ "$SPARSE" = "3aff26ed" ]; then
  echo "ECHEC: super.img is sparse, it must be raw" >> "$R"
  echo "ERROR: super.img is sparse"; exit 1
fi
if [ "$MAGIC" != "67446c61" ]; then
  echo "ECHEC: no liblp geometry at offset 4096 in super.img (magic $MAGIC)" >> "$R"
  echo "ERROR: super.img has no liblp metadata"; exit 1
fi
echo "- super.img fits: $(( BUDGET - SSZ )) bytes free on the partition" >> "$R"

# The images are now partitions of super.img, whose size is checked above
# against the super partition of the phone. There is no separate system limit:
# system.img no longer has to fit a partition that the phone keeps, because the
# installer replaces that partition's table with the one in super.img.
SYSSZ=$(stat -c%s "$O/system.img")
echo "- system.img $SYSSZ bytes, inside super.img (partition $BUDGET bytes)" >> "$R"

# Files the phone reads before the first app: the SELinux mapping of the
# level-30 vendor and the level-4 VINTF matrix. ci/build9.sh checks them on the
# image it writes; this reads the same image again, because the zip is what
# leaves this machine and a stale system.img from an earlier stage would pass
# there. Absent means no zip.
# The reader is dump.erofs: a path that exists prints its Size line. The image
# is built with --mount-point=/system, so both prefixes are tried. (fsck.erofs
# 1.9.1 does not extract one path with --path: it fails on a file that is there.)
has_path() { # has_path <image> <path>
  dump.erofs --path="$2" "$1" 2>/dev/null | grep -q '^Size:'
}
for f in etc/selinux/mapping/30.0.cil etc/vintf/compatibility_matrix.202604.xml apex/com.android.vndk.v30.apex; do
  OK=0
  for pre in "" "/system"; do
    if has_path "$O/system.img" "$pre/$f"; then OK=1; break; fi
  done
  if [ "$OK" = 1 ]; then
    echo "- in system.img: $f" >> "$R"
    continue
  fi
  echo "- ECHEC: $f is not in system.img" >> "$R"
  dump.erofs --path="/$f" "$O/system.img" 2>&1 | head -3 | sed 's/^/  /' >> "$R"
  echo "ERROR: $f is not in system.img, zip not written"
  exit 1
done

# EROFS guard, before anything is packed: each image must be readable by the
# kernel in the boot image of this same zip. A mismatched pair stops the run
# here, and the guard writes the kernel config it read into the report.
for n in $PARTS; do
  f="$O/$n.img"
  [ -s "$f" ] || continue
  # odm.img is the 8 KiB ColorOS factory image kept byte-for-byte in the
  # unchanged super.img: feature_incompat 0x1 (LZ4_0PADDING) with no
  # compressed data (docs/IMAGES.md 11.7). The strict guard covers the
  # rebuilt images; odm stays untouched.
  if [ "$n" = odm ]; then
    echo "- erofs guard: odm.img factory image kept byte-for-byte (guard skipped)" >> "$R"
    continue
  fi
  if bash tools/erofs-compat/check-system-erofs.sh "$f" "$BOOT" >> "$R" 2>&1; then
    echo "- erofs guard: $n.img is readable by the kernel of $BOOT" >> "$R"
  else
    rc=$?
    echo "- ECHEC: erofs guard refused $n.img against $BOOT (rc=$rc)" >> "$R"
    echo "ERROR: $n.img does not match the kernel in $BOOT (guard rc=$rc), zip not written"
    exit 1
  fi
done

rm -rf "$P"; mkdir -p "$P/META-INF/com/google/android"
# The installer of the zip is OUR shell installer, never the update-binary of
# another ROM. v4 shipped the ArtisanROM edify installer (9 140 bytes) by
# mistake: it unpacks the whole zip in /tmp, whose RAM is too small for
# super.img (see docs/DEFECT-V4-INSTALLER.md). A wrong installer is refused
# here, before the zip is written.
UB="$P/META-INF/com/google/android/update-binary"
cp assets/update-binary "$UB" \
  || { echo "ECHEC: assets/update-binary" >> "$R"; echo "ERROR: assets/update-binary missing"; exit 1; }
chmod 0755 "$UB"
sh -n "$UB" || { echo "ECHEC: update-binary does not parse" >> "$R"; echo "ERROR: assets/update-binary syntax"; exit 1; }
UB_SZ=$(stat -c%s "$UB")
UB_LINE=$(head -n 1 "$UB")
if [ "$UB_LINE" != '#!/sbin/sh' ] || ! grep -qF 'install-logical.sh' "$UB" || [ "$UB_SZ" -ge 10000 ]; then
  echo "- ECHEC: update-binary $UB_SZ bytes, first line '$UB_LINE': must start with #!/sbin/sh, call install-logical.sh and stay under 10000 bytes" >> "$R"
  echo "ERROR: update-binary is not the shell installer of this build, zip not written"
  exit 1
fi
echo "- update-binary: $UB_SZ bytes, first line #!/sbin/sh, calls install-logical.sh" >> "$R"
# The manifest of what the zip carries: the super image, and the two images
# written directly to their partitions. The partition images are inside
# super.img, so they have no line here.
: > "$MAN"
for e in "super.img:$SUPER" "boot.img:$BOOT" "dtbo.img:$A/dtbo.img"; do
  n=${e%%:*}; f=${e#*:}
  sz=$(stat -c%s "$f"); sh=$(sha256sum "$f" | cut -d' ' -f1)
  printf '%s  %s  %s\n' "$sh" "$sz" "$n" >> "$MAN"
  echo "- packed $n: $sz bytes, sha256 $sh" >> "$R"
done
# The camera hook writes this file when it skipped the camera libraries
# (default non-blocking mode). Put the exact status line in the manifest of
# the zip, and in the readable list below.
CAMNOTE=""
[ -s "$O/camera-not-installed" ] && CAMNOTE=$(head -n 1 "$O/camera-not-installed")
if [ -n "$CAMNOTE" ]; then
  printf '%s\n' "$CAMNOTE" >> "$MAN"
  echo "- $CAMNOTE" >> "$R"
fi
cp assets/updater-script "$P/META-INF/com/google/android/updater-script"
if [ ! -s "$P/META-INF/com/google/android/updater-script" ]; then
  echo "ECHEC: assets/updater-script" >> "$R"; echo "ERROR: assets/updater-script missing"; exit 1
fi
if grep -Eq 'package_extract_file[[:space:]]*\([^)]*super\.img' "$P/META-INF/com/google/android/updater-script"; then
  echo "- ECHEC: updater-script extracts super.img with package_extract_file" >> "$R"
  echo "ERROR: updater-script has package_extract_file for super.img, zip not written"
  exit 1
fi
echo "- updater-script: no package_extract_file for super.img" >> "$R"
cp "$MAN" "$P/images.sha256"
# The size check that runs on the phone before the first write. EXPECTED is the
# real size of the super.img in this zip, not a number written by hand.
cp assets/check-super.sh "$P/check-super.sh" \
  || { echo "ECHEC: check-super.sh" >> "$R"; echo "ERROR: check-super.sh missing"; exit 1; }
sed -i "s/EXPECTED_BYTES/$SSZ/" "$P/check-super.sh"
grep -q "^EXPECTED=$SSZ$" "$P/check-super.sh" \
  || { echo "ECHEC: check-super.sh does not carry $SSZ" >> "$R"; echo "ERROR: check-super.sh was not filled with the image size"; exit 1; }
echo "- check-super.sh expects $SSZ bytes" >> "$R"
# The installer itself: one shell script, copied as it is. It reads the zip
# through $ZIPFILE, which TWRP exports, and writes the logical partitions.
cp assets/install-logical.sh "$P/install-logical.sh" \
  || { echo "ECHEC: install-logical.sh" >> "$R"; echo "ERROR: install-logical.sh missing"; exit 1; }
chmod 0755 "$P/install-logical.sh"
sh -n "$P/install-logical.sh" || { echo "ECHEC: install-logical.sh does not parse" >> "$R"; echo "ERROR: install-logical.sh syntax"; exit 1; }

# Readable list of what the flash writes, with the exact sizes. The first
# lines are the machine-readable source read by update-binary, install-logical.sh
# and check-super.sh: FORMAT, VERSION and the expected sizes of the five-partition
# group_basic table.
{
  echo "FORMAT=1"
  echo "VERSION=$VERSION"
  echo "SUPER_PARTITION=$BUDGET"
  echo "SUPER_IMAGE=$SSZ"
  echo "GROUP_NAME=$GROUP_NAME"
  echo "GROUP_MAX=$GROUP_MAX"
  echo "PARTITION_COUNT=5"
  for p in $PARTS; do
    echo "PARTITION $p $(table_size "$p")"
  done
  echo ""
  echo "Origin OS 7 for S20 by camzzz | TikTok: flobrg59"
  echo "Version: $VERSION"
  echo ""
  echo "This zip writes ONLY these partitions:"
  echo ""
  printf '  %-42s %s bytes\n' "super (one image, table inside)" "$SSZ"
  printf '  %-42s %s bytes\n' "boot" "$(stat -c%s "$BOOT")"
  printf '  %-42s %s bytes\n' "dtbo" "$(stat -c%s "$A/dtbo.img")"
  echo ""
  echo "The table inside super.img lists these five partitions in group_basic:"
  for p in $PARTS; do
    printf '  %-10s %14s bytes\n' "$p" "$(table_size "$p")"
  done
  echo ""
  echo "The group maximum is $GROUP_MAX bytes (the super partition is $BUDGET bytes)."
  echo "The installer writes super.img to /dev/block/by-name/super in one pass,"
  echo "after checking the real size of the partition. The five partitions and"
  echo "their sizes are inside that file, so nothing is written into an old"
  echo "table and no image has to be cut. The partition that takes this file"
  echo "holds $BUDGET octets; the image holds $SSZ octets: $(( (BUDGET - SSZ) / 1048576 )) MiB stay free."
  echo ""
  echo "Before the first write the installer reads FLASH-INFO.txt and runs"
  echo "check-super.sh. It checks the real size of the super partition, the"
  echo "super.img size, the version and every size of the liblp table against"
  echo "FLASH-INFO.txt. A missing field, an unknown format or a size that does"
  echo "not match the real table stops the install before any write. After the"
  echo "write it reads the partition back and compares the sha256 with"
  echo "images.sha256."
  echo ""
  echo "It does NOT write: vbmeta, metadata, userdata, bootloader, recovery,"
  echo "modem, EFS or any other partition. A failed boot is repairable in TWRP."
  echo ""
  echo "Before anything is written, boot and dtbo are saved to"
  echo "/sdcard/OriginOS7-backup/, with /tmp/OriginOS7-backup/ only when"
  echo "/sdcard is not mounted, and to microSD or USB if one is mounted."
  echo ""
  if [ -n "$CAMNOTE" ]; then
    echo "$CAMNOTE"
    echo ""
  fi
  echo "Install: TWRP > Install > this zip. Do Format Data BEFORE the flash."
} > "$P/FLASH-INFO.txt"
grep -q "^FORMAT=1$" "$P/FLASH-INFO.txt" && grep -q "^SUPER_PARTITION=$BUDGET$" "$P/FLASH-INFO.txt" \
  && grep -q "^SUPER_IMAGE=$SSZ$" "$P/FLASH-INFO.txt" \
  && grep -q "^GROUP_MAX=$GROUP_MAX$" "$P/FLASH-INFO.txt" \
  && [ "$(grep -c '^PARTITION ' "$P/FLASH-INFO.txt")" = 5 ] \
  || { echo "ECHEC: FLASH-INFO.txt fields" >> "$R"; echo "ERROR: FLASH-INFO.txt was not filled with the table sizes and version"; exit 1; }
echo "- FLASH-INFO.txt: VERSION=$VERSION, super $BUDGET/$SSZ, group $GROUP_NAME maximum $GROUP_MAX, 5 partitions" >> "$R"

rm -f "$TABLE"
# Copy, then read the copy back: the bytes in the zip must be the bytes checked.
COPY="super.img:$SUPER boot.img:$BOOT dtbo.img:$A/dtbo.img"
for e in $COPY; do
  n=${e%%:*}; f=${e#*:}
  cp "$f" "$P/$n" || { echo "ECHEC: copy $n" >> "$R"; echo "ERROR: cannot copy $n"; exit 1; }
  a=$(sha256sum "$f" | cut -d' ' -f1); b=$(sha256sum "$P/$n" | cut -d' ' -f1)
  if [ "$a" != "$b" ]; then
    echo "- ECHEC $n: copy sha256 $b != source $a" >> "$R"
    echo "ERROR: $n changed while copying, zip not written"
    exit 1
  fi
  echo "- copied $n, sha256 ok" >> "$R"
done

BAD=0
for f in super.img boot.img dtbo.img install-logical.sh check-super.sh \
         images.sha256 FLASH-INFO.txt \
         META-INF/com/google/android/update-binary META-INF/com/google/android/updater-script; do
  if [ -s "$P/$f" ]; then
    echo "- present: $f ($(stat -c%s "$P/$f") bytes)" >> "$R"
  else
    echo "ECHEC: missing $f" >> "$R"; BAD=1
  fi
done
echo "- super.img is in the zip ($SSZ bytes): this is the one write of the install" >> "$R"
[ "$BAD" = 0 ] || { echo "ERROR: file missing in package, zip not written"; echo "- zip not built" >> "$R"; exit 1; }
rm -f "$O/OriginOS7-S20.zip"
( cd "$P" && zip -r9 -q "$O/OriginOS7-S20.zip" . )
echo "- zip: $(( $(stat -c%s "$O/OriginOS7-S20.zip") / 1048576 )) MiB" >> "$R"
unzip -l "$O/OriginOS7-S20.zip" | tail -20 >> "$R"
echo "- date: $(date -Iseconds)" >> "$R"
echo "ZIPBUILT $O/OriginOS7-S20.zip $(stat -c%s "$O/OriginOS7-S20.zip")"
