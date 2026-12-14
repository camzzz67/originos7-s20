#!/usr/bin/env bash
set -uo pipefail
WORK="${WORK:-$PWD/work}"
DL="$WORK/dl"
REPORT="$PWD/reports/last-run.md"
SUPER_GROUP=9432989696
mkdir -p "$DL" "$WORK/bin" "$PWD/reports"
: > "$REPORT"
FAILS=0
phase() { printf '\n## %s\n\n' "$*" >> "$REPORT"; printf '\n=== %s ===\n' "$*"; }
ok()    { printf 'ok: %s\n' "$*" | tee -a "$REPORT"; }
bad()   { FAILS=$((FAILS+1)); printf 'ECHEC: %s\n' "$*" | tee -a "$REPORT"; }
note()  { printf '%s\n' "$*" >> "$REPORT"; }
mio()   { echo $(( $(stat -c%s "$1") / 1024 / 1024 )); }

export PATH="$WORK/bin:$HOME/go/bin:$PATH"

# A file in the repo turns the content build on: no env variable, no input.
[ -f .content-build ] && CONTENT=1

phase "1. Outils"
if ! command -v lpmake >/dev/null; then
  git clone -q --depth 1 https://github.com/Rprop/aosp15_partition_tools "$WORK/pt" 2>>"$REPORT" || bad "clone partition_tools"
  find "$WORK/pt" -maxdepth 2 -type f -name 'lpmake' -exec cp -f {} "$WORK/bin/" \; 2>/dev/null
  find "$WORK/pt" -maxdepth 2 -type f -name 'lpunpack' -exec cp -f {} "$WORK/bin/" \; 2>/dev/null
  chmod +x "$WORK/bin/"* 2>/dev/null
fi
for t in lpmake lpunpack payload-dumper-go fsck.erofs mkfs.erofs brotli getfattr; do
  command -v "$t" >/dev/null && ok "$t" || bad "$t absent"
done

phase "2. OTA vivo"
OTA="$DL/vivo-ota.zip"
if [ ! -s "$OTA" ]; then
  curl -fL --retry 2 -o "$OTA" "$OTA_URL" 2>>"$REPORT" || bad "telechargement OTA"
fi
if [ -s "$OTA" ]; then note "- OTA : $(mio "$OTA") Mo"; fi

phase "3. Partitions vivo"
payload-dumper-go -p system,product,system_ext -o "$DL/vivo" "$OTA" 2>&1 | tail -8 | tee -a "$REPORT"
for p in system product system_ext; do
  if [ -f "$DL/vivo/$p.img" ]; then note "- $p.img : $(mio "$DL/vivo/$p.img") Mo"; else bad "$p.img absent"; fi
done

phase "4. Arbres vivo"
sudo mkdir -p "$WORK/vivo/root"
for p in system product system_ext; do
  if [ -f "$DL/vivo/$p.img" ]; then
    sudo fsck.erofs --extract="$WORK/vivo/root/$p" "$DL/vivo/$p.img" >/dev/null 2>>"$REPORT" && ok "$p extrait" || bad "$p extraction"
  fi
done
note "xattr selinux : $(sudo getfattr -n security.selinux --only-values "$WORK/vivo/root/system/build.prop" 2>/dev/null | cut -c1-40)"

phase "5. Gros dossiers du system vivo"
sudo du -sm "$WORK/vivo/root/system"/* 2>/dev/null | sort -rn | head -30 | tee -a "$REPORT"
note "- system extrait : $(sudo du -sm "$WORK/vivo/root/system" | cut -f1) Mo"
note "- system.img     : $(mio "$DL/vivo/system.img") Mo"

phase "6. ArtisanROM"
ART="$DL/artisan.zip"
if [ ! -s "$ART" ]; then curl -fL --retry 2 -o "$ART" "$ARTISAN_URL" 2>>"$REPORT" || bad "telechargement Artisan"; fi
mkdir -p "$DL/artisan"
for f in vendor odm; do
  unzip -o -q -j "$ART" "$f.new.dat.br" -d "$DL/artisan" 2>/dev/null
  if [ -f "$DL/artisan/$f.new.dat.br" ]; then
    brotli -d -f -o "$DL/artisan/$f.raw" "$DL/artisan/$f.new.dat.br" 2>>"$REPORT"
    note "- $f : $(mio "$DL/artisan/$f.raw") Mo, magic $(od -An -tx4 -j 1024 -N 4 "$DL/artisan/$f.raw" | tr -d ' \n')"
  else
    bad "$f.new.dat.br absent du zip"
  fi
done
for f in boot.img dtbo.img; do
  unzip -o -q -j "$ART" "$f" -d "$DL/artisan" 2>/dev/null && note "- $f : $(mio "$DL/artisan/$f") Mo"
done
unzip -p "$ART" META-INF/com/google/android/updater-script 2>/dev/null | head -40 | tee -a "$REPORT"

phase "7. Budget"
need=$(mio "$DL/vivo/system.img")
have_group=$(( SUPER_GROUP / 1024 / 1024 ))
note "- groupe super : $have_group Mo"
note "- system vivo  : $need Mo"
note "- reste        : $(( have_group - need )) Mo"
if [ "$need" -gt "$(( have_group - 2000 ))" ]; then
  bad "system trop gros pour le super du S20"
else
  ok "system compatible"
fi

phase "8. GApps"
GZ="$DL/gapps.zip"
GAPPS_URL="https://github.com/MindTheGapps/17.0.0-arm64/releases/download/MindTheGapps-17.0.0-arm64-20261127_104311/MindTheGapps-17.0.0-arm64-20261127_104311.zip"
GAPPS_SHA256="3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75"
if [ "${CONTENT:-0}" = 1 ]; then
  if [ ! -s "$GZ" ]; then
    curl -fL --retry 3 -o "$GZ.part" "$GAPPS_URL" 2>>"$REPORT" && mv "$GZ.part" "$GZ" || bad "telechargement GApps"
  fi
  if [ -s "$GZ" ]; then
    GOT=$(sha256sum "$GZ" | cut -d' ' -f1)
    if [ "$GOT" = "$GAPPS_SHA256" ]; then ok "GApps $(mio "$GZ") Mo, sha256 ok"; else bad "SHA256 GApps: $GOT"; fi
  fi
else
  note "- GApps : non telechargees (CONTENT=$CONTENT, build de test)"
fi

phase "9. Bilan"
note "- date : $(date -Iseconds)"
note "- echecs : $FAILS"
echo "echecs: $FAILS"
exit 0
