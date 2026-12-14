#!/usr/bin/env bash
# Stage: the root packs of the release.
#
# The ROM ships no root. Each root is a choice the owner makes after the flash:
#
#   magisk    boot image patched by Magisk's own boot_patch.sh (always built)
#   apatch    boot image patched by KernelPatch (built when APATCH_SUPERKEY is set)
#   ksunext   kernel driver, built by kernel/build-kernel.sh ROOT_DRIVER=ksunext
#   resukisu  kernel driver, built by kernel/build-kernel.sh ROOT_DRIVER=resukisu
#
# This stage builds the two boot images and fetches the four manager APKs, all
# pinned in hw/root/root.conf. It writes nothing into the ROM and touches no
# partition image.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"
BOOT="${KERNEL_BOOT:-$W/art/boot.img}"
DEST="$O/root"
{ echo ""; echo "## 21. Root packs"; echo ""; } >> "$R"

[ -s "$BOOT" ] || {
  echo "- no boot.img at $BOOT" >> "$R"
  echo "ECHEC: no boot.img for the root packs"
  exit 1
}
mkdir -p "$DEST" || { echo "ECHEC: cannot create $DEST" >> "$R"; exit 1; }
echo "- boot.img in: $BOOT ($(stat -c%s "$BOOT") bytes, sha256 $(sha256sum "$BOOT" | cut -d' ' -f1))" >> "$R"

if ! bash hw/root/root-image.sh --check >> "$R" 2>&1; then
  echo "- ECHEC: the root pins do not read" >> "$R"
  echo "ECHEC: hw/root/root-image.sh --check failed"
  exit 1
fi

# --- Magisk: the boot image every owner can use ---------------------------
# ci/rehearse.sh runs on a fake 8 KiB boot image whose header is real and whose
# bytes are not the pinned ones: hw/magisk refuses it, and right. The rehearsal
# proves the stage is wired and the pins read; the patch runs in a real build.
if [ "${REHEARSE:-0}" = 1 ]; then
  echo "- magisk: SKIP (REHEARSE: the fake boot image is not the pinned one)" >> "$R"
  echo "SKIP magisk (REHEARSE)"
elif bash hw/root/root-image.sh --root magisk --boot "$BOOT" --out "$DEST" >> "$R" 2>&1; then
  IMG=$(ls -1t "$DEST"/boot-magisk-*.img 2>/dev/null | head -1)
  echo "- magisk: ${IMG##*/} ($(stat -c%s "$IMG") bytes, sha256 $(sha256sum "$IMG" | cut -d' ' -f1))" >> "$R"
  echo "ROOT magisk ${IMG##*/} $(stat -c%s "$IMG")"
else
  echo "- ECHEC: the Magisk boot image was not built" >> "$R"
  echo "ECHEC: the Magisk boot image was not built"
  exit 1
fi

# --- APatch: only with a superkey, which is never written to the repo -----
if [ "${REHEARSE:-0}" = 1 ]; then
  echo "- apatch: SKIP (REHEARSE)" >> "$R"
  echo "SKIP apatch (REHEARSE)"
elif [ -n "${APATCH_SUPERKEY:-}" ]; then
  if bash hw/root/root-image.sh --root apatch --boot "$BOOT" --out "$DEST" --download >> "$R" 2>&1; then
    echo "- apatch: boot-apatch.img ($(stat -c%s "$DEST/boot-apatch.img") bytes, sha256 $(sha256sum "$DEST/boot-apatch.img" | cut -d' ' -f1))" >> "$R"
    echo "ROOT apatch boot-apatch.img $(stat -c%s "$DEST/boot-apatch.img")"
  else
    echo "- ECHEC: the APatch boot image was not built" >> "$R"
    echo "ECHEC: APatch was requested and its boot image failed"
    exit 1
  fi
else
  echo "- apatch: SKIP (APATCH_SUPERKEY is not set; the key is the owner's, never the repository's)" >> "$R"
  echo "SKIP apatch (no APATCH_SUPERKEY)"
fi

# --- The kernel-side roots: report what the kernel of this build carries --
KCFG="${KERNEL_CONFIG:-$W/kernel/src/out/.config}"
case "${ROOT_DRIVER:-none}" in
  none) echo "- kernel root: none (the kernel of this build carries no root driver)" >> "$R"
        echo "ROOT_KERNEL none" ;;
  *)
    if [ "${REHEARSE:-0}" = 1 ]; then
      echo "- kernel root: $ROOT_DRIVER asked, SKIP (REHEARSE: no kernel build)" >> "$R"
      echo "SKIP kernel-root $ROOT_DRIVER (REHEARSE)"
    elif bash hw/root/ksu-check.sh --flavor "$ROOT_DRIVER" --config "$KCFG" \
         --src "${KERNEL_SRC:-$W/kernel/src}" >> "$R" 2>&1; then
      echo "- kernel root: $ROOT_DRIVER, the built config carries it" >> "$R"
      echo "ROOT_KERNEL $ROOT_DRIVER ok"
    else
      echo "- ECHEC: the kernel was asked for $ROOT_DRIVER and does not carry it" >> "$R"
      echo "ECHEC: the kernel of this build does not carry $ROOT_DRIVER"
      exit 1
    fi
    ;;
esac

# --- The four managers ----------------------------------------------------
# Not gated: a manager is 7 to 17 MB and a download can fail. Its absence is
# named here and in the release page; it never removes a root pack.
if [ "${REHEARSE:-0}" = 1 ]; then
  echo "- managers: SKIP (REHEARSE: no download)" >> "$R"
  echo "SKIP managers (REHEARSE)"
elif bash hw/root/managers.sh --out "$DEST/managers" --download >> "$R" 2>&1; then
  echo "- managers: $(ls -1 "$DEST/managers"/*.apk 2>/dev/null | wc -l) APK verified in out/root/managers" >> "$R"
  echo "ROOT managers ok"
else
  echo "- managers: ECHEC, see the lines above (the boot images are still there)" >> "$R"
  echo "AVERTISSEMENT: the manager APKs were not all fetched"
fi

echo "- date: $(date -Iseconds)" >> "$R"
echo "ROOT done: $(ls -1 "$DEST"/*.img 2>/dev/null | wc -l) boot image(s) in out/root"
