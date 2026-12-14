#!/usr/bin/env bash
# Stage 4: debloat the vivo tree and rebuild system.img.
set -uo pipefail
W="${WORK:-$PWD/work}"; O="$PWD/out"; R="$PWD/reports/last-run.md"
mkdir -p "$O"
S="$W/vivo/root/system"
[ -d "$S/system/priv-app" ] && S="$S/system"
[ -d "$S/app" ] || { echo "no tree at $S" >>"$R"; exit 1; }
{
  echo ""
  echo "## 9. Debloat and rebuild"
  echo ""
} >> "$R"
n=0
# A file in the repo turns the content build on: no env variable, no input.
[ -f .content-build ] && CONTENT=1
# CONTENT=1 uses the short list: the pattern in build6 removes the rest, and a
# keep list protects the apps the owner wants.
LIST=ci/debloat.txt
[ "${CONTENT:-0}" = 1 ] && [ -f ci/debloat-content.txt ] && LIST=ci/debloat-content.txt
echo "- list: $LIST" >> "$R"
while IFS= read -r name; do
  case "$name" in ''|'#'*) continue;; esac
  for b in app priv-app; do
    if [ -d "$S/$b/$name" ]; then sudo rm -rf "${S:?}/$b/$name"; n=$((n+1)); fi
  done
done < "$LIST"
echo "- removed: $n" >> "$R"
sudo mkfs.erofs -zlz4hc --mount-point=/system "$O/system.img" "$S" 2>>"$R"
if [ -f "$O/system.img" ]; then
  M=$(( $(stat -c%s "$O/system.img") / 1024 / 1024 ))
  echo "- system.img: $M MiB" >> "$R"
  echo "- budget: 8996 MiB" >> "$R"
  echo "- left: $(( 8996 - M )) MiB" >> "$R"
  echo "system.img $M MiB"
fi
