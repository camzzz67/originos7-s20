#!/usr/bin/env bash
# Stage 18: measure the partitions. This stage cuts nothing.
#
# Question: the system of the vivo OTA does not fit the super group of the S20
# once the factory vendor (1 072 431 104 bytes) replaces the LineageOS one.
# Before any cut, this stage writes the numbers: the size of each packed image,
# the size of each tree, the 25 largest directories, what ci/debloat.txt really
# removes, and the duplicates inside system.
#
# Output: reports/measure.txt (kept with the run report) and a short summary in
# reports/last-run.md.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"
M="$PWD/reports/measure.txt"
GROUP=9437184000          # ci/build12.sh BUDGET: the super group of the S20
MARGIN=$((52 * 1024 * 1024))
TARGET=$((GROUP - MARGIN))
T="$W/vivo/root"

S="$T/system"; [ -d "$S/system/priv-app" ] && S="$S/system"
SE="$T/system_ext"; [ -d "$SE/system_ext/priv-app" ] && SE="$SE/system_ext"
P="$T/product"; [ -d "$P/product/app" ] && P="$P/product"

MB() { echo $(( $(stat -c%s "$1") / 1048576 )); }
ALIGNED() { [ -f "$1" ] && echo $(( ($(stat -c%s "$1") + 4095) / 4096 * 4096 )) || echo 0; }

{
  echo "MEASURE - $(date -Iseconds)"
  echo ""
  echo "== 1. Packed images in out/ (bytes, Mio)"
  for n in system system_ext product vendor odm boot dtbo super; do
    f="$O/$n.img"
    if [ -s "$f" ]; then
      printf '   %-11s %12d  %6d Mio\n' "$n.img" "$(stat -c%s "$f")" "$(MB "$f")"
    else
      printf '   %-11s %12s\n' "$n.img" "absent"
    fi
  done
  echo ""
  echo "== 2. Budget of the super group (from ci/build12.sh)"
  SS=$(ALIGNED "$O/system.img"); ES=$(ALIGNED "$O/system_ext.img"); PS=$(ALIGNED "$O/product.img")
  VS=$(ALIGNED "$O/vendor.img"); OS=$(ALIGNED "$O/odm.img")
  SUM=$((SS + ES + PS + VS + OS))
  echo "   group  $GROUP bytes ($((GROUP / 1048576)) Mio), margin $MARGIN bytes"
  echo "   limit  $TARGET bytes ($((TARGET / 1048576)) Mio)"
  echo "   system $SS  system_ext $ES  product $PS  vendor $VS  odm $OS"
  echo "   sum    $SUM bytes ($((SUM / 1024 / 1024)) Mio), free $((TARGET - SUM)) bytes"
  if [ "$SUM" -gt "$TARGET" ]; then
    echo "   DEFICIT $((SUM - TARGET)) bytes ($(((SUM - TARGET) / 1048576 + 1)) Mio): the partitions do not fit"
  else
    echo "   fits, $(((TARGET - SUM) / 1048576)) Mio of the margin stay free"
  fi
  echo ""
  echo "== 3. Trees (du -sm, Mio)"
  for d in "$T" "$S" "$SE" "$P" "$T/vendor" "$T/odm"; do
    [ -d "$d" ] || continue
    printf '   %-40s %6s Mio\n' "${d#$W/}" "$(sudo du -sm "$d" 2>/dev/null | cut -f1)"
  done
  echo ""
  echo "== 4. The 25 largest directories of each partition (Mio)"
  for pair in "system:$S" "system_ext:$SE" "product:$P"; do
    name=${pair%%:*}; root=${pair#*:}
    echo "   -- $name (${root#$W/})"
    [ -d "$root" ] || { echo "      absent"; continue; }
    find "$root" -mindepth 1 -maxdepth 3 -type d -print0 2>/dev/null \
      | xargs -0 -r sudo du -sm 2>/dev/null | sort -rn | head -25 \
      | awk -v p="      " '{ printf "%s%6s Mio  %s\n", p, $1, $2 }'
  done
  echo ""
  echo "== 5. The 25 largest apk folders of the system (Mio)"
  for d in app priv-app; do
    [ -d "$S/$d" ] || continue
    echo "   -- system/$d"
    sudo du -sm "$S/$d"/* 2>/dev/null | sort -rn | head -25 \
      | awk -v p="      " '{ printf "%s%6s Mio  %s\n", p, $1, $2 }'
  done
  echo ""
  echo "== 6. What ci/debloat.txt removes, entry by entry"
  while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    n=$(printf '%s' "$line" | tr -d ' \r')
    [ -n "$n" ] || continue
    hit=""
    for d in app priv-app; do
      [ -d "$S/$d/$n" ] && hit="$d/$n"
    done
    if [ -n "$hit" ]; then
      echo "   still there  $hit  ($(sudo du -sm "$S/$hit" 2>/dev/null | cut -f1) Mio)"
    else
      echo "   absent       $n"
    fi
  done < "$PWD/ci/debloat.txt"
  echo ""
  echo "== 7. Duplicates inside the system"
  echo "   - a name in both app/ and priv-app/:"
  for d in "$S/app"/*; do
    [ -d "$d" ] || continue
    n=$(basename "$d")
    [ -d "$S/priv-app/$n" ] && echo "      $n (app $( sudo du -sm "$d" 2>/dev/null | cut -f1) Mio, priv-app $(sudo du -sm "$S/priv-app/$n" 2>/dev/null | cut -f1) Mio)"
  done
  echo "   - compiled code files"
  for e in odex vdex art oat; do
    c=$(sudo find "$S" -type f -name "*.$e" 2>/dev/null | wc -l)
    s=$(sudo find "$S" -type f -name "*.$e" -printf '%s\n' 2>/dev/null | awk '{t+=$1} END {print int(t/1048576)}')
    echo "      .$e: $c files, ${s:-0} Mio"
  done
  echo "   - a second system root inside the tree"
  [ -d "$S/system" ] && echo "      nested $S/system exists ($(sudo du -sm "$S/system" 2>/dev/null | cut -f1) Mio)" \
                     || echo "      no system/system"
  for d in product system_ext vendor odm; do
    [ -d "$S/$d" ] && echo "      $S/$d exists ($(sudo du -sm "$S/$d" 2>/dev/null | cut -f1) Mio): not part of system" \
                   || echo "      no system/$d"
  done
  echo ""
  echo "== 7b. system/custom: the biggest folder, its 10 largest subdirectories (Mio)"
  C="$S/custom"
  if [ -d "$C" ]; then
    sudo du -sm "$C" 2>/dev/null | awk -v p="   " '{ printf "%s%6s Mio  %s\n", p, $1, $2 }'
    sudo du -sm "$C"/* 2>/dev/null | sort -rn | head -10 \
      | awk -v p="   " '{ printf "%s%6s Mio  %s\n", p, $1, $2 }'
    echo "   second level:"
    sudo find "$C" -mindepth 1 -maxdepth 2 -type d -print0 2>/dev/null \
      | xargs -0 -r sudo du -sm 2>/dev/null | sort -rn | head -10 \
      | awk -v p="      " '{ printf "%s%6s Mio  %s\n", p, $1, $2 }'
    echo "   what the 3169 Mio of custom/app are (its 10 largest subdirectories, Mio):"
    sudo du -sm "$C"/app/* 2>/dev/null | sort -rn | head -10 \
      | awk -v p="      " '{ printf "%s%6s Mio  %s\n", p, $1, $2 }'
    echo "   and custom/priv-app:"
    sudo du -sm "$C"/priv-app/* 2>/dev/null | sort -rn | head -10 \
      | awk -v p="      " '{ printf "%s%6s Mio  %s\n", p, $1, $2 }'
    echo "   file kinds (top 8 by count):"
    sudo find "$C" -type f -printf '%f\n' 2>/dev/null | sed 's/.*\.//' | sort | uniq -c \
      | sort -rn | head -8 | awk -v p="      " '{ printf "%s%6s  .%s\n", p, $1, $2 }'
    echo "   five file names, as they are:"
    sudo find "$C" -type f 2>/dev/null | head -5 | awk -v p="      " '{ print p $0 }'
  else
    echo "   absent"
  fi
  echo ""
  echo "== 8. The reference, for scale"
  echo "   y2s system.img 7 585 669 120 bytes (7234 Mio), ext4, uncompressed"
  echo "   this build's system.img: see section 1: EROFS, lz4hc"
} >> "$M" 2>&1

{
  echo ""
  echo "## 23. Measure (no cut)"
  echo ""
  grep -E "^== |^   (group|limit|system |sum |DEFICIT|fits)" "$M"
} >> "$R" 2>/dev/null || true
echo "measure written: reports/measure.txt"
grep -E "^   (sum|DEFICIT|fits)" "$M" | head -3
exit 0
