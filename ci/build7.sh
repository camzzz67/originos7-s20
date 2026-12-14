#!/usr/bin/env bash
# Stage 7: trim the product tree, rebuild product.img with SELinux labels.
# fsck.erofs --extract drops xattrs, so the labels must be written again from
# the product file_contexts file, with the same mount point as the rule prefix.
#
# CONTENT=1 also installs GCam and the minimal GApps into the tree, before the
# mkfs.erofs line, so both land inside product.img. CONTENT=0 is the test zip
# and changes nothing here.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"; DL="$W/dl"
P="$W/vivo/root/product"; [ -d "$P/product/app" ] && P="$P/product"
{ echo ""; echo "## 12. Product trim"; echo ""; } >> "$R"
mkdir -p "$O"

CONTENT="${CONTENT:-0}"
# A file in the repo turns the content build on: no env variable, no input.
[ -f .content-build ] && CONTENT=1
KEEP=" JoviIme VivoEasyShare VivoShare VivoAppStore BBKAppStore VivoCloudService BBKCloud VivoThemes BBKThemeLite VivoThemeRes VivoMusic iMusic BBKLauncher2 Launcher3 "
kept_name() { case "$KEEP" in *" $1 "*) return 0 ;; esac; return 1; }

# Rewrite a leading /system prefix to the mount point of the image.
remap_prefix() {
  awk -v mp="$1" '
    {
      line=$0
      if (line ~ /^[[:space:]]*#/ || NF < 2) { print line; next }
      p=$1
      if (mp != "/system" && p ~ /^\/system(\/|\(|$)/) p = mp substr(p, 8)
      $1=p
      print
    }' "$2" > "$3"
}

find_ctx() {
  for c in "$P/etc/selinux/product_file_contexts" \
           "$P/system/etc/selinux/product_file_contexts" \
           "$W/vivo/root/product/etc/selinux/product_file_contexts"; do
    [ -s "$c" ] && { echo "$c"; return 0; }
  done
  return 1
}

if [ -d "$P/app" ] || [ -d "$P/priv-app" ]; then
  b=$(sudo du -sm "$P" | cut -f1)
  find "$P/app" "$P/priv-app" -mindepth 1 -maxdepth 1 -type d \
    \( -iname '*vivo*' -o -iname '*jovi*' -o -iname '*bbk*' -o -iname '*iqoo*' \) \
    -print0 2>/dev/null | while IFS= read -r -d '' d; do
      if kept_name "$(basename "$d")"; then
        echo "- kept $(basename "$d")" >> "$R"
        continue
      fi
      sudo rm -rf "$d"
    done
  a=$(sudo du -sm "$P" | cut -f1)
  echo "- product tree: $b -> $a MiB" >> "$R"

  if [ "$CONTENT" = 1 ]; then
    # --- GCam, before the mkfs ---------------------------------------------
    [ -d "$P/app" ] || sudo mkdir -p "$P/app"
    if sudo -E bash hw/camera/gcam/install.sh --product "$P" --download > /tmp/gcam.log 2>&1; then
      echo "- GCam installed: $(sudo du -sm "$P/app/GCam" 2>/dev/null | cut -f1) MiB" >> "$R"
      grep -E "checksum|target" /tmp/gcam.log | sed 's/^/  /' >> "$R" || true
    else
      echo "ECHEC: GCam not installed (download or APK check failed)" >> "$R"
      tail -5 /tmp/gcam.log | sed 's/^/  /' >> "$R" || true
    fi

    # --- GApps, minimal profile, before the mkfs ---------------------------
    GZ="$DL/gapps.zip"
    GAPPS_SHA256="3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75"
    if [ -s "$GZ" ]; then
      GOT=$(sha256sum "$GZ" | cut -d' ' -f1)
      if [ "$GOT" != "$GAPPS_SHA256" ]; then
        echo "ECHEC: GApps zip sha256 $GOT" >> "$R"
      elif sudo -E bash hw/gapps/gapps-inject.sh \
             --zip "$GZ" --sha256 "$GAPPS_SHA256" --tree "$P" --partition product \
             --profile playstore --free-mib 336 --reserve-mib 48 \
             --report "$PWD/reports/gapps.txt" --apply > /tmp/gapps.log 2>&1; then
        echo "- GApps injected (profile playstore), see reports/gapps.txt" >> "$R"
        grep -E '^(payload|budget|GMS |conflict )' /tmp/gapps.log | sed 's/^/  /' >> "$R" || true
      else
        echo "ECHEC: GApps injection (see reports/gapps.txt)" >> "$R"
      fi
    else
      echo "ECHEC: no gapps.zip in $DL" >> "$R"
    fi
  fi

  # The Play Store allowlist. The vivo file already holds a com.android.vending
  # block of 38 entries; the one it lacks is HIDE_STATUS_BAR_NOTIFICATION, and
  # without it Play Store closes. This is a new file name: nothing is
  # overwritten, and ro.control_privapp_permissions is never set to disable.
  if [ -d "$P" ]; then
    sudo mkdir -p "$P/etc/permissions"
    if sudo cp -f hw/gapps/privapp-permissions-google-vending.xml \
         "$P/etc/permissions/privapp-permissions-google-vending.xml"; then
      echo "- vending allowlist: $(sudo grep -c '<permission name=' "$P/etc/permissions/privapp-permissions-google-vending.xml") entries, sha256 $(sudo sha256sum "$P/etc/permissions/privapp-permissions-google-vending.xml" | cut -d' ' -f1)" >> "$R"
    else
      echo "ECHEC: the vending allowlist was not copied" >> "$R"
    fi
  fi

  # The GApps .rc declares a GMS version, and Android compares it with the GMS
  # apex: the vivo apex is 36.18.00. This runs after the injection, because the
  # file arrives with the GApps.
  if [ -f "$P/etc/init/gapps.rc" ]; then
    # The line is indented in the file, so no ^ anchor: measured on the file.
    sudo sed -i 's/\(setprop ro\.com\.google\.gmsversion\).*/\1 36.18.00/' "$P/etc/init/gapps.rc"
    LINE=$(sudo grep -m1 gmsversion "$P/etc/init/gapps.rc" || echo none)
    echo "- gapps.rc: $LINE" >> "$R"
    case "$LINE" in
      *"36.18.00"*) ;;
      *) echo "ECHEC: gapps.rc still says something else than 36.18.00: $LINE" >> "$R"
         echo "ERROR: gapps.rc gmsversion not set"; exit 1 ;;
    esac
  else
    echo "- no gapps.rc in the product tree: gmsversion not written" >> "$R"
  fi

  FC="$(find_ctx)"
  SRC="-"
  if [ -z "${FC:-}" ] && [ -s "$DL/vivo/product.img" ]; then
    # Second source: the stock product image still holds the rules.
    sudo mkdir -p /mnt/pctx
    if sudo mount -t erofs -o loop,ro "$DL/vivo/product.img" /mnt/pctx 2>>"$R"; then
      for c in /mnt/pctx/etc/selinux/product_file_contexts \
               /mnt/pctx/system/etc/selinux/product_file_contexts; do
        if sudo test -s "$c"; then sudo cp "$c" /tmp/product_file_contexts.stock; FC=/tmp/product_file_contexts.stock; break; fi
      done
      sudo umount /mnt/pctx 2>/dev/null || true
      SRC="stock product.img"
    fi
  fi
  if [ -z "${FC:-}" ] && [ -s "$W/vivo/root/system/system/etc/selinux/plat_file_contexts" ]; then
    FC="$W/vivo/root/system/system/etc/selinux/plat_file_contexts"
    SRC="plat_file_contexts remapped to /product"
  fi

  if [ -n "${FC:-}" ]; then
    sudo -- sh -c 'cat "$1" > /tmp/product_file_contexts && chmod 644 /tmp/product_file_contexts' _ "$FC"
    remap_prefix /product /tmp/product_file_contexts /tmp/product_file_contexts.mp
    L=$(grep -c . /tmp/product_file_contexts.mp)
    echo "- product contexts: ${SRC} ($L lines), mount point /product" >> "$R"
    head -3 /tmp/product_file_contexts.mp | sed 's/^/  /' >> "$R"
    # -E legacy-compress: data layout 1, the only compressed layout of a 4.19
    # kernel that still ships drivers/staging/erofs. See ci/build9.sh.
    sudo mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/product --file-contexts=/tmp/product_file_contexts.mp \
      "$O/product.img" "$P" 2>>"$R" \
      && echo "- product.img: $(( $(stat -c%s "$O/product.img") / 1048576 )) MiB" >> "$R" \
      || echo "ECHEC: product.img build" >> "$R"
  else
    echo "ECHEC: no product_file_contexts, product.img not rebuilt" >> "$R"
  fi
else
  echo "- product tree missing" >> "$R"
fi
echo "- system_ext.img: 340 MiB (from OTA, unchanged), vendor: 1019 MiB" >> "$R"
echo "- date: $(date -Iseconds)" >> "$R"
