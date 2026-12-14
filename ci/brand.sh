#!/usr/bin/env bash
# Stage: write the S20 identity into the vivo trees before the images are built.
# ro.product.model must read S20, and the build line must carry the branding.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"
S="$W/vivo/root/system"; [ -d "$S/system/priv-app" ] && S="$S/system"
P="$W/vivo/root/product"; [ -d "$P/product/app" ] && P="$P/product"
DEVICE="${BRAND_DEVICE:-S20}"
LINE="Origin OS 7 for S20 by camzzz | TikTok: flobrg59"
{ echo ""; echo "## 19. Branding"; echo ""; } >> "$R"

patch_prop() {
  local file="$1" key="$2" value="$3"
  [ -f "$file" ] || return 0
  sudo awk -v k="$key" -v v="$value" '
    BEGIN { done = 0 }
    {
      if (index($0, k "=") == 1) { print k "=" v; done = 1; next }
      print
    }
    END { if (!done) print k "=" v }
  ' "$file" > /tmp/prop.tmp && sudo cp /tmp/prop.tmp "$file" && rm -f /tmp/prop.tmp
}

[ -d "$S" ] || { echo "ECHEC: system tree missing" >> "$R"; exit 1; }
for d in "$S" "$P"; do
  for f in "$d/build.prop" "$d/system/build.prop" "$d/etc/build.prop"; do
    [ -f "$f" ] || continue
    patch_prop "$f" ro.product.model "$DEVICE"
    patch_prop "$f" ro.product.system.model "$DEVICE"
    patch_prop "$f" ro.product.vendor.model "$DEVICE"
    patch_prop "$f" ro.product.odm.model "$DEVICE"
    patch_prop "$f" ro.product.device x1s
    patch_prop "$f" ro.product.system.device x1s
    patch_prop "$f" ro.build.display.id "$LINE"
    patch_prop "$f" ro.build.flavor camzzz_x1s-user
    patch_prop "$f" ro.camzzz.rom "Origin OS 7 for S20"
    patch_prop "$f" ro.camzzz.author camzzz
    patch_prop "$f" ro.camzzz.tiktok flobrg59
    echo "- patched ${f#$W/vivo/root/}" >> "$R"
    echo "BRAND ${f#$W/vivo/root/} model=$(sudo grep -m1 '^ro.product.model=' "$f" | cut -d= -f2)"
  done
done

sudo mkdir -p "$S/etc"
sudo tee "$S/etc/camzzz-rom.txt" >/dev/null <<EOF
=========================================
  Origin OS 7 for S20 by camzzz
  TikTok: flobrg59
=========================================
Appareil  : Samsung Galaxy S20 ($DEVICE)
Base      : vivo OriginOS 7 (Android 17)
Socle     : ArtisanROM Aether, Exynos 990
Construit : $(date -Iseconds)
=========================================
EOF
echo "- wrote system/etc/camzzz-rom.txt" >> "$R"
echo "- build line: $LINE" >> "$R"
echo "- date: $(date -Iseconds)" >> "$R"
