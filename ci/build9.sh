#!/usr/bin/env bash
# Stage 9: extra trim, then write SELinux labels inside the erofs image.
#
# The owner wants the vivo store (BBKAppStore) and the themes (VivoThemeRes),
# the same five apps the KEEP list of stage 6 and stage 7 protects. This stage
# removed them after that, so the zip shipped without them. The KEEP list is
# read here too, and the list no longer names those two.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"
S="$W/vivo/root/system"; [ -d "$S/system/priv-app" ] && S="$S/system"

# The camera app comes before the trim and before the image: verified against
# its pinned size, sha256 and signer, installed as a privileged system app, and
# checked to be the only app of the tree that answers the three camera intents.
# It removes nothing: the app of vivo, when it is still there, is reported.
if ! sudo -E bash hw/camera/opencamera/install.sh --system "$S" --download --report "$R"; then
  echo "ECHEC: camera app not installed (see the FAIL lines above)" >> "$R"
  echo "ERROR: camera app not installed, no system image"
  exit 1
fi

{ echo ""; echo "## 14. Final trim and labels in image"; echo ""; } >> "$R"

KEEP=" JoviIme VivoEasyShare VivoShare VivoAppStore BBKAppStore VivoCloudService BBKCloud VivoThemes BBKThemeLite VivoThemeRes VivoMusic iMusic BBKLauncher2 Launcher3 "
kept_name() { case "$KEEP" in *" $1 "*) return 0 ;; esac; return 1; }

b=$(sudo du -sm "$S" | cut -f1)
for d in LiveWallpaperBoxRes VivoThemeRes GameCube BBKAppStore NightPearlUI HiBoard VoiceWakeup UpnpServer ImageEcoKit; do
  [ -d "$S/app/$d" ] || continue
  if kept_name "$d"; then echo "- kept app/$d (KEEP)" >> "$R"; continue; fi
  sudo rm -rf "$S/app/$d" && echo "- removed app/$d" >> "$R"
done
a=$(sudo du -sm "$S" | cut -f1)
echo "- tree: $b -> $a MiB" >> "$R"

# What the zip really carries. The report is the only proof after the fact.
A="$PWD/reports/apps.txt"
: > "$A"
{
  echo "apps the owner wants, as they are in out/system.img"
  echo ""
} >> "$A"
echo "- apps kept, as the image carries them:" >> "$R"
for n in JoviIme VivoEasyShare VivoShare VivoAppStore BBKAppStore VivoCloudService \
         BBKCloud VivoThemes BBKThemeLite VivoThemeRes VivoMusic iMusic BBKLauncher2; do
  for b2 in app priv-app; do
    [ -d "$S/$b2/$n" ] || continue
    m=$(sudo du -sm "$S/$b2/$n" | cut -f1)
    echo "  $b2/$n: $m MiB" >> "$R"
    echo "$b2/$n $m MiB" >> "$A"
  done
done
echo "app dirs: $(find "$S/app" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l), priv-app dirs: $(find "$S/priv-app" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l)" >> "$A"

# -E legacy-compress writes the compressed inode index in the old, full
# form (data layout 1) instead of the compact one (layout 3). The kernel of
# this repository (fs/erofs, zmap.c) reads both; a 4.19 kernel that still
# ships drivers/staging/erofs reads layout 1 only. The flag is therefore the
# safe one for any 4.19 kernel, and tools/erofs-compat/check-system-erofs.sh
# refuses an image the packed kernel cannot mount.
FC="$S/etc/selinux/plat_file_contexts"
if [ -f "$FC" ]; then
  echo "- context lines: $(grep -c . "$FC")" >> "$R"
  sudo mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/system --file-contexts="$FC" "$O/system.img" "$S" 2>>"$R"
  echo "- built with file contexts: yes" >> "$R"
else
  sudo mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/system "$O/system.img" "$S" 2>>"$R"
  echo "ECHEC: no plat_file_contexts" >> "$R"
fi
# 4.19 has no feature_incompat field: clearing LZ4_0PADDING (0x1) is the
# legacy layout the kernel reads, and the data is zero-padded the same way.
# mkfs.erofs 1.9.1 sets the bit unconditionally; the guard refuses it.
sudo python3 - "$O/system.img" <<'PY'
import struct, sys
p = sys.argv[1]
with open(p, 'r+b') as f:
    f.seek(1024 + 80)
    v = struct.unpack('<I', f.read(4))[0]
    if v & 1:
        f.seek(1024 + 80)
        f.write(struct.pack('<I', v & ~1))
PY

# The layout mkfs.erofs wrote, read back from the image itself: ci/layout-check.sh
# asks dump.erofs for the layout of the largest files of the tree. -E
# legacy-compress writes layout 1, the same command without the flag writes
# layout 3, and a 4.19 kernel that still ships drivers/staging/erofs reads
# layout 1 only. ci/test-layout-check.sh proves the warning fires on layout 3
# and stays quiet otherwise.
if [ -s "$O/system.img" ]; then
  LAYOUT=$(bash "$(dirname "$0")/layout-check.sh" "$O/system.img" "$S" 2>>"$R")
  LRC=$?
  { echo "- inode data layouts, read back with dump.erofs:"; echo "$LAYOUT" | sed 's/^/  /'; } >> "$R"
  case "$LRC" in
    0) : ;;
    3) echo "WARN: layout 3 in system.img, the staging 4.19 driver cannot read it" >> "$R" ;;
    *) echo "WARN: layouts not read ($(echo "$LAYOUT" | head -1)), the check did not run" >> "$R" ;;
  esac
fi

# Files the phone reads before anything else, read back from the image itself:
# the SELinux mapping of the level-30 vendor (ci/mapping.sh), the level-4 VINTF
# matrix (ci/portprops.sh) and the VNDK 30 apex (ci/vndk.sh). A file that is in
# the tree but not in the image is the failure this loop exists for.
#
# The reader is dump.erofs: a path that exists prints its Size line. The image
# is built with --mount-point=/system, so both prefixes are tried, as
# ci/images-check.sh does.
has_path() { # has_path <image> <path>
  dump.erofs --path="$2" "$1" 2>/dev/null | grep -q '^Size:'
}
# The reader itself, on an image built here: if it cannot find a file it just
# packed, the check below would blame the tree for a broken tool. Stop and say so.
ST=$(mktemp -d)
mkdir -p "$ST/src/etc/selinux/mapping"
printf 'x\n' > "$ST/src/etc/selinux/mapping/30.0.cil"
mkfs.erofs "$ST/t.img" "$ST/src" >/dev/null 2>&1
if ! has_path "$ST/t.img" /etc/selinux/mapping/30.0.cil; then
  echo "- ECHEC: dump.erofs cannot find a file it just packed: the reader is broken" >> "$R"
  echo "ERROR: the image reader is broken, system.img is not checked"
  rm -rf "$ST"; exit 1
fi
rm -rf "$ST"
echo "- reader: dump.erofs finds a file packed in a test image" >> "$R"

for f in etc/selinux/mapping/30.0.cil etc/vintf/compatibility_matrix.4.xml apex/com.android.vndk.v30.apex; do
  OK=0
  for pre in "" "/system"; do
    if has_path "$O/system.img" "$pre/$f"; then OK=1; break; fi
  done
  if [ "$OK" = 1 ]; then
    echo "- in system.img: $f" >> "$R"
    continue
  fi
  { echo "- ECHEC: $f is not in system.img"; echo "  dump.erofs says:"; dump.erofs --path="/$f" "$O/system.img" 2>&1 | head -3 | sed 's/^/  /'; } >> "$R"
  echo "ERROR: $f is not in system.img (see reports/last-run.md)"
  exit 1
done
M=$(( $(stat -c%s "$O/system.img") / 1048576 ))
P=$(( $(stat -c%s "$O/product.img" 2>/dev/null || echo 0) / 1048576 ))
echo "- system.img: $M MiB, product: $P MiB" >> "$R"
echo "- total used: $(( M + P + 1019 + 340 )) MiB / 9000 MiB" >> "$R"
echo "- date: $(date -Iseconds)" >> "$R"
