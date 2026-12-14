#!/usr/bin/env bash
# Stage 14: patch the extracted trees before the images are packed.
#
# Order matters: system patches must come before the system.img build (build6)
# and product files before the product.img build (build7). This stage runs
# between build4 and build6.
#
# Every step runs alone. A step that fails writes ECHEC in the report and the
# build goes on: a patch that cannot apply must not cost the zip.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; T="$W/vivo/root"
mkdir -p "$PWD/reports"
{ echo ""; echo "## 20. Patches on the tree"; echo ""; } >> "$R"
OK=0; KO=""; N=0

st() {
  local name=$1; shift
  N=$((N+1)); local log="$PWD/reports/stage-$N.log"
  printf -- '- %s\n' "$name" >> "$R"
  if "$@" > "$log" 2>&1; then
    OK=$((OK+1))
    printf '  verdict: ok\n' >> "$R"
    grep -Ei 'apply|installed|wrote|written|done|patched|PASS' "$log" | head -6 | sed 's/^/  /' >> "$R"
  else
    KO="$KO [$name]"
    printf '  verdict: ECHEC (non bloquant)\n' >> "$R"
    tail -8 "$log" | sed 's/^/  /' >> "$R"
  fi
}

[ -d "$T" ] || { echo "- no tree at $T" >> "$R"; exit 1; }
# Absolute path: the kits record their files relative to the tree.
T=$(cd "$T" && pwd)
echo "- tree: $T" >> "$R"

# The kits read <tree>/system/...: --tree must be the folder that CONTAINS the
# system image root. The OTA puts it one level down (root/system/system), so
# passing the OTA root made every system kit fail on "jar not found" and the
# vivo services were never neutralised. Resolve it once, from bin/init.
IMG=""
for c in "$T/system/system" "$T/system"; do
  [ -f "$c/bin/init" ] && { IMG=$c; break; }
done
[ -n "$IMG" ] || { echo "- no system image root under $T: no bin/init" >> "$R"; echo "ERROR: no system image root under $T"; exit 1; }
STREE=$(dirname "$IMG")
echo "- system image root: ${IMG#$W/}" >> "$R"
echo "- tree given to the system kits (holds system/): ${STREE#$W/}" >> "$R"

# --- 0. vivo services: 22 init files off, 11 packages out ----------------
# The list is measured on the real vivo image; the owner keeps file sharing,
# store, cloud, themes, music and the JoviIme keyboard. Blocking: a .rc that
# starts a service on hardware this phone does not have must not reach the
# image, and the last run skipped this step in silence.
L1="$PWD/reports/stage-1.log"
printf -- '- vivo neutralize services\n' >> "$R"
if sudo -E bash hw/vivo/neutralize-boot-services.sh --tree "$STREE" --apply --with-packages > "$L1" 2>&1; then
  OK=$((OK+1)); N=$((N+1))
  printf '  verdict: ok\n' >> "$R"
  grep -Ei 'apply|rename|moved|off|done' "$L1" | head -6 | sed 's/^/  /' >> "$R"
else
  printf '  verdict: ECHEC (bloquant)\n' >> "$R"
  tail -8 "$L1" | sed 's/^/  /' >> "$R"
  echo "ERROR: the vivo services could not be neutralised (see $L1)"
  exit 1
fi
# The gate: every .rc of the list is now .rc.off, and none is still loading.
WANT=$(grep -vE '^\s*(#|$)' hw/vivo/targets/services-off.tsv | wc -l)
OFF=$(sudo find "$IMG/etc/init" -maxdepth 1 -name '*.rc.off' 2>/dev/null | wc -l)
ON=$(sudo find "$IMG/etc/init" -maxdepth 1 -name '*.rc' 2>/dev/null | wc -l)
echo "- init: $OFF neutralised .rc, $ON active .rc left, list asks $WANT" >> "$R"
[ "$OFF" -ge "$WANT" ] || { echo "- ECHEC: only $OFF of $WANT .rc are neutralised" >> "$R"; echo "ERROR: only $OFF of $WANT vivo .rc are neutralised in $IMG/etc/init"; exit 1; }

# --- 1. Boot -------------------------------------------------------------
# 01 needs a source tree that holds the adapted init and libfs_mgr files.
if [ -n "${BASE_TREE:-}" ] && [ -d "${BASE_TREE:-}" ]; then
  st "boot 01 triplet" sudo -E bash hw/boot/01-boot-triplet.sh --tree "$T" --source "$BASE_TREE" --apply
else
  printf -- '- boot 01 triplet: skipped, no base tree (BASE_TREE is not set)\n' >> "$R"
fi
st "boot 02 vivo services" sudo -E bash hw/boot/02-vivo-services.sh --tree "$STREE" --apply
st "boot 03 display smali" sudo -E bash hw/boot/03-framework-smali.sh --tree "$STREE" --target display --apply
# The vibrator effect id is getEffectId()I of PrebakedSegment in framework.jar.
# VibratorController has no such method: it calls this one.
st "boot 03 vibration smali" sudo -E bash hw/boot/03-framework-smali.sh --tree "$STREE" --target vibration --apply
st "boot 04 radio ims" sudo -E bash hw/boot/04-radio-ims.sh --tree "$STREE" --apply

# --- 2. Fingerprint and display: both write into product/ ----------------
st "fingerprint coloros-fod" sudo -E sh hw/fingerprint/coloros-fod/install-product.sh "$T" --apply
st "display 120 Hz" sudo -E sh hw/display/force/install.sh "$T" --apply

# --- 3. Finishes ---------------------------------------------------------
st "polish 01 gallery" sudo -E bash hw/polish/01-gallery-algo.sh --tree "$T" --apply
st "polish 02 vibration" sudo -E bash hw/polish/02-vibration.sh --tree "$T" --apply
st "polish 03 cutout" sudo -E bash hw/polish/03-cutout.sh --tree "$T" --apply
st "polish 04 brightness" sudo -E bash hw/polish/04-brightness.sh --tree "$T" --apply

# --- 4. Network ----------------------------------------------------------
# The vivo OTA ships no apns-conf.xml in product/, and stage 7 rebuilds
# product.img after this, so the file written here lands in the zip. When the
# tree has no file at all, take the LineageOS list as the base: it is the one
# docs/NETWORK.md and hw/network/apns/OPERATORS.md quote, and the merge step
# only replaces the FR- blocks, so the roaming APNs stay.
PD="$T/product"
[ -d "$PD/app" ] || { [ -d "$PD/product" ] && PD="$PD/product"; }
AP=""
for c in "$PD/etc/apns-conf.xml" "$PD/system/etc/apns-conf.xml" \
         "$T/system/system/etc/apns-conf.xml" "$T/system/etc/apns-conf.xml"; do
  [ -f "$c" ] && { AP="$c"; break; }
done
[ -z "$AP" ] && AP=$(sudo find "$T" -maxdepth 5 -name apns-conf.xml 2>/dev/null | head -1)
BASE="$AP"
BASE_NOTE="from the tree"
if [ -z "$BASE" ]; then
  BASE=/tmp/apns-base.xml
  BASE_NOTE="downloaded from LineageOS 22.1"
  curl -fsSL --max-time 90 -o "$BASE" \
    https://raw.githubusercontent.com/LineageOS/android_vendor_lineage/lineage-22.1/prebuilt/common/etc/apns-conf.xml \
    || BASE=""
fi
if [ -n "$BASE" ] && [ -s "$BASE" ]; then
  sudo mkdir -p "$PD/etc"
  echo "- network apns base: $BASE_NOTE ($(stat -c%s "$BASE") bytes)" >> "$R"
  st "network apns" sudo -E bash hw/network/apns/build-apns-conf.sh \
    --base "$BASE" --out "$PD/etc/apns-conf.xml" --apply
else
  printf -- '- network apns: ECHEC, no apns-conf.xml in the tree and the download failed\n' >> "$R"
  KO="$KO [network apns]"
fi

echo "- patches ok: $OK" >> "$R"
echo "- patches failed:${KO:- none}" >> "$R"
echo "PATCHES ok $OK failed:${KO:- none}"
