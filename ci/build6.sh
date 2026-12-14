#!/usr/bin/env bash
# Stage 6: app listing, trim the system tree, rebuild system.img.
#
# Two modes:
#   CONTENT=0 (default, the test zip): remove every app whose name matches
#     vivo/jovi/bbk/iqoo/vgame. This is the payload of the test zip.
#   CONTENT=1 (the content zip): the same pattern, minus a keep list, and the
#     vivo AI folders are removed by name. Apps the owner wants are never
#     removed in this mode.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"
S="$W/vivo/root/system"
[ -d "$S/system/priv-app" ] && S="$S/system"
[ -d "$S" ] || { echo "no tree" >> "$R"; exit 1; }

CONTENT="${CONTENT:-0}"
# A file in the repo turns the content build on: no env variable, no input.
[ -f .content-build ] && CONTENT=1

# Apps the owner wants kept, content build only. The name pattern must not
# remove these. JoviIme is the keyboard: without a keyboard the Google password
# cannot be typed on the first boot.
KEEP=" JoviIme VivoEasyShare VivoShare VivoAppStore BBKAppStore VivoCloudService BBKCloud VivoThemes BBKThemeLite VivoThemeRes VivoMusic iMusic BBKLauncher2 Launcher3 "
kept_name() { case "$KEEP" in *" $1 "*) return 0 ;; esac; return 1; }

{
  echo ""
  echo "## 11. Apps and stronger debloat"
  echo ""
  echo "- root: $S"
  echo "- mode: CONTENT=$CONTENT"
} >> "$R"
echo "- top app:" >> "$R"
sudo du -sm "$S"/app/* 2>/dev/null | sort -rn | head -20 >> "$R"
echo "- top priv-app:" >> "$R"
sudo du -sm "$S"/priv-app/* 2>/dev/null | sort -rn | head -20 >> "$R"
echo "- big dirs:" >> "$R"
for d in framework lib64 lib etc media usr; do
  [ -d "$S/$d" ] && sudo du -sm "$S/$d" >> "$R"
done
before=$(sudo du -sm "$S" | cut -f1)

if [ "$CONTENT" = 1 ]; then
  # vivo AI stack: no use outside China, and it is the biggest removable block.
  # These names do not match the vivo/jovi/bbk pattern, so they are explicit.
  echo "- AI folders removed:" >> "$R"
  for d in app/AIService app/VisionAid app/AIEngine app/VivoGptAgent priv-app/AiAgent; do
    [ -d "$S/$d" ] || continue
    m=$(sudo du -sm "$S/$d" | cut -f1)
    sudo rm -rf "${S:?}/$d"
    echo "  $d: $m MiB" >> "$R"
  done
fi

echo "- pattern trim:" >> "$R"
find "$S/app" "$S/priv-app" -mindepth 1 -maxdepth 1 -type d \
  \( -iname '*vivo*' -o -iname '*jovi*' -o -iname '*bbk*' -o -iname '*iqoo*' -o -iname '*vgame*' \) \
  -print0 2>/dev/null | while IFS= read -r -d '' d; do
    n=$(basename "$d")
    if kept_name "$n"; then
      echo "  kept $n" >> "$R"
      continue
    fi
    sudo rm -rf "$d"
  done

if [ "$CONTENT" = 1 ]; then
  echo "- kept by name:" >> "$R"
  for n in $KEEP; do
    for b in app priv-app; do
      [ -d "$S/$b/$n" ] && echo "  $b/$n: $(sudo du -sm "$S/$b/$n" | cut -f1) MiB" >> "$R"
    done
  done
fi

after=$(sudo du -sm "$S" | cut -f1)
echo "- before: $before MiB, after: $after MiB" >> "$R"
sudo mkfs.erofs -zlz4hc --mount-point=/system "$O/system.img" "$S" 2>>"$R"
if [ -f "$O/system.img" ]; then
  M=$(( $(stat -c%s "$O/system.img") / 1048576 ))
  echo "- rebuilt system.img: $M MiB" >> "$R"
  echo "- left for vendor/product/system_ext/odm: $(( 9000 - M )) MiB" >> "$R"
fi
