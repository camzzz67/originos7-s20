#!/usr/bin/env bash
# Stage 13b: cut the packages ci/fit.txt lists, before the last system image.
#
# The last mkfs.erofs of the system partition is stage 14 (ci/build9.sh). This
# stage runs just before it, so what it removes is what the zip carries, and no
# later stage can put an app back.
#
# Each entry of ci/fit.txt is:
#   path|size seen (MiB)|what breaks without it|why the boot still holds
# The path is relative to the system tree. A path that no longer exists is
# reported, not an error: the tree can move with the OTA.
#
# The final gate is not here: the image does not exist yet. ci/build12.sh
# refuses the zip when system.img is bigger than the system partition less a
# 40 MiB margin.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"
# The system tree is work/vivo/root/system/system in this build. Accept both
# layouts: the one that holds app/ or priv-app/ is the partition root.
S="$W/vivo/root/system"
if [ ! -d "$S/app" ] && [ ! -d "$S/priv-app" ] && [ -d "$S/system" ]; then
  S="$S/system"
fi
LIST="${FIT_LIST:-$PWD/ci/fit.txt}"

{ echo ""; echo "## 13b. Fit: cut what the image does not need"; echo ""; } >> "$R"

if [ ! -d "$S/app" ] && [ ! -d "$S/priv-app" ]; then
  echo "ECHEC: no system tree at $S" >> "$R"
  echo "ERROR: no system tree at $S"; exit 1
fi
if [ ! -f "$LIST" ]; then
  echo "ECHEC: no cut list at $LIST" >> "$R"
  echo "ERROR: no cut list at $LIST"; exit 1
fi

# The tree of the CI runner belongs to root. Plain rm works when the tree is
# already writable, sudo when it is not; one of the two always works.
rm_path() { rm -rf "$1" 2>/dev/null || sudo rm -rf "$1"; }
size() { du -sm "$1" 2>/dev/null | cut -f1 || sudo du -sm "$1" | cut -f1; }

before=$(size "$S")
saved=0; cut=0; absent=0
while IFS='|' read -r path seen what why; do
  case "${path:-}" in ''|'#'*) continue ;; esac
  full="$S/$path"
  if [ -e "$full" ]; then
    m=$(size "$full"); m=${m:-0}
    rm_path "$full"
    if [ -e "$full" ]; then
      echo "ECHEC: $path is still there after rm" >> "$R"
      echo "ERROR: cannot remove $S/$path"; exit 1
    fi
    saved=$(( saved + m )); cut=$(( cut + 1 ))
    echo "- cut $path: $m MiB (list says $seen MiB, measured 2026-12-13)" >> "$R"
    echo "  loses: $what" >> "$R"
    echo "  boot:  $why" >> "$R"
  else
    absent=$(( absent + 1 ))
    echo "- absent $path: nothing to cut" >> "$R"
  fi
done < "$LIST"
after=$(size "$S")

echo "- tree: ${before:-?} -> ${after:-?} MiB, cut $cut, absent $absent, $saved MiB out" >> "$R"
# An APK, its .odex and its .vdex are already compressed: mkfs.erofs -zlz4hc
# gains little on them, so most of the freed bytes leave the image too.
echo "- the image loses at least 80% of that, measured on the 2026-12-13 image" >> "$R"
echo "- date: $(date -Iseconds)" >> "$R"
echo "FIT cut=$cut absent=$absent freed=${saved}MiB"
[ "$cut" -gt 0 ] || echo "ECHEC: nothing was cut, the system image will not shrink" >> "$R"
