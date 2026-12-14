#!/usr/bin/env bash
# Stage 16: boot.img, dtbo.img, the SELinux mapping gate, and a flat tree.
#
# boot/dtbo: build2 downloads the ArtisanROM zip and leaves boot.img and
# dtbo.img in work/dl/artisan/: use them first, then the base zip of stage 15.
#
# SELinux gate: the Android 17 init of the vivo system asks for
# system/etc/selinux/mapping/30.0.cil. The vivo system ships 31.0 and newer, not
# 30.0, and neither factory image has a mapping/ at all
# (docs/STOCK-VENDOR-X1S.md 1.1). Where that file comes from is a separate
# workstream: this build does not invent it and does not copy one. If it is
# absent, the build stops here, names the file, and writes reports/abort.txt so
# nothing is packed or published.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"; T="$W/vivo/root"
A="$W/art"; D="$W/dl/artisan"
{ echo ""; echo "## 22. Boot, dtbo, SELinux mapping, flat tree"; echo ""; } >> "$R"
mkdir -p "$A" "$O" "$PWD/reports"

abort() {
  echo "- ECHEC: $*" >> "$R"
  echo "$*" > "$PWD/reports/abort.txt"
  echo "ERROR: $*"
  exit 1
}

put() { # name
  local n=$1
  if [ -s "$A/$n" ]; then echo "- $n: already in $A" >> "$R"; return 0; fi
  if [ -s "$D/$n" ]; then cp -f "$D/$n" "$A/$n" && { echo "- $n: from $D ($(stat -c%s "$A/$n") bytes)" >> "$R"; return 0; }; fi
  local BZ="$W/dl/base.zip"
  if [ -s "$BZ" ]; then
    local e
    e=$(unzip -Z1 "$BZ" 2>/dev/null | grep -E "(^|/)$n\$" | head -1)
    if [ -n "${e:-}" ]; then
      unzip -o -j -q "$BZ" "$e" -d "$A" && { echo "- $n: from base.zip ($(stat -c%s "$A/$n") bytes)" >> "$R"; return 0; }
    fi
  fi
  echo "- ECHEC $n: no source" >> "$R"
  return 1
}

put boot.img || abort "boot.img not found: no ArtisanROM copy in work/dl/artisan and no base.zip"
put dtbo.img || abort "dtbo.img not found: no ArtisanROM copy in work/dl/artisan and no base.zip"

# --- SELinux mapping -------------------------------------------------------
MAP=""
for c in "$T/system/etc/selinux/mapping/30.0.cil" \
         "$T/system/system/etc/selinux/mapping/30.0.cil"; do
  [ -s "$c" ] && { MAP="$c"; break; }
done
if [ -z "$MAP" ]; then
  have=$(ls "$T/system/system/etc/selinux/mapping/" 2>/dev/null | tr '\n' ' ')
  [ -n "$have" ] || have=$(ls "$T/system/etc/selinux/mapping/" 2>/dev/null | tr '\n' ' ')
  abort "system/etc/selinux/mapping/30.0.cil is missing (mapping/ holds: ${have:-nothing}). The Android 17 init asks for it; the vivo system has none. Its provenance is the SELinux workstream: this build does not create it."
fi
echo "- mapping: ${MAP#$W/} ($(stat -c%s "$MAP") bytes, sha256 $(sha256sum "$MAP" | cut -d' ' -f1))" >> "$R"

# --- flat tree -------------------------------------------------------------
PT="$W/ptree"
rm -rf "$PT"; mkdir -p "$PT"
for p in system product system_ext vendor odm; do
  src="$T/$p"
  [ -d "$src" ] || continue
  if [ -d "$src/$p" ] && [ ! -d "$src/bin" ] && [ ! -d "$src/app" ] && [ ! -d "$src/etc" ]; then
    src="$src/$p"
    echo "- flat tree: $p is nested, link to ${src#$W/}" >> "$R"
  fi
  ln -s "$src" "$PT/$p"
done
echo "$PT" > "$PWD/reports/tree.txt"
echo "- flat tree: $PT -> $(ls -A "$PT" | tr '\n' ' ')" >> "$R"
[ -f "$PT/system/bin/init" ] && echo "- flat tree: system/bin/init present" >> "$R" \
  || echo "- flat tree: system/bin/init MISSING" >> "$R"

for f in "$A/boot.img" "$A/dtbo.img" "$O/vendor.img" "$O/odm.img"; do
  [ -s "$f" ] && echo "OK $f $(stat -c%s "$f")" || echo "MANQUE $f"
done
exit 0
