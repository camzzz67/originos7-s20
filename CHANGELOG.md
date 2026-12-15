# Changelog

This changelog follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Entries run from newest to oldest. Measured facts and unproven items are kept
apart.

## [unreleased] — 2026-12-14

### Fixed

- `code 46` on a correctly written `super` was a false positive. The read-back
  read the partition in 1 MiB blocks with `dd … count=`; a short read counts as
  a full block, so the stream stopped before the image size and the hash
  covered a shorter range. The read-back now reads bytes 0 to size of
  `super.img` − 1 in one read (`head -c`, which does not stop on a short read),
  then compares them with the image hash. Installation continues to `boot` and
  `dtbo` (`assets/install-logical.sh:112-118`).
- Read-back test bench: `tools/install-test/super-readback.sh`, 10 checks on
  files, including a truncated target and a stream of short reads.

## [rom-v1] — 2026-12-13

### Added

- VNDK v30 in the image: `com.android.vndk.v30.apex`, 114 761 728 bytes, hash
  `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b`, placed
  in `/system/apex` before packing. The build downloads it and rejects a
  different hash (`ci/vndk.sh`, `hw/vndk/fetch.sh`, `docs/VNDK-APEX.md`).
- Bloat removal in two passes, then a final pass: the vivo `system` goes from
  9 348 MiB to 6 974 MiB (`ci/build6.sh`, `ci/build9.sh`, `docs/SOURCES.md`).
- GApps `playstore` profile: Play Store (`Phonesky`), GoogleServicesFramework
  and Play services (GMS apex) are written into `product` before the first boot,
  with their privileged permissions (`ci/build7.sh`,
  `hw/gapps/gapps-inject.sh`, `docs/GAPPS-MAGISK.md`).
- Per-logical-partition installer: `system`, `system_ext`, `product`, `vendor`
  and `odm` were written one by one, then read back and compared
  (`assets/install-logical.sh`, `assets/updater-script`). It is replaced now:
  the current installer writes the whole `super.img`, table included, then
  `boot`, then `dtbo` (`assets/update-binary:98-101`,
  `assets/install-logical.sh:92-120`).
- Look module, separate from the ROM: a Magisk module with Lawnchair, two
  wallpapers, the Inter font, four sounds and an animation profile, with a
  rollback (`hw/look/`, `docs/LOOK.md`).
- Public presentation: README, documentation index, credits, licence and
  disclaimer (`README.md`, `docs/INDEX.md`, `CREDITS.md`, `LICENSE`,
  `DISCLAIMER.md`).

### Verified off the phone

- The five images mount, and `getfattr` reads `security.selinux` on every
  sampled file: `system` 120/120, `system_ext` 120/120, `product` 120/120,
  `vendor` 120/120, `odm` 10/10 (`docs/ETAT-DES-FONCTIONS.md`).
- The labels of `system` match the original vivo image on the 36 common files
  of the sample, `product` on 96, and `system_ext` on 120
  (`docs/ETAT-DES-FONCTIONS.md`).
- The VNDK v30 apex is in the tree, then in the image, with the same hash
  (`reports/last-run.md`).
- The look module passes 55 checks without a phone
  (`hw/look/selftest.sh`). The apply tool passes 59 checks on a test tree
  (`hw/look/selftest-apply-look.sh`, `hw/look/README.md`).

### Unproven

- First boot on a real S20: no reading (`docs/ETAT-DES-FONCTIONS.md`).
- Screen, touch, brightness, Wi-Fi, Bluetooth, telephony, data, audio, camera,
  sensors, fingerprint, Play Store and root: no reading on the device
  (`docs/ETAT-DES-FONCTIONS.md`).
- The look module has not been flashed, and the launcher has not been seen on
  screen (`docs/LOOK.md`).
- Play Integrity and banking applications are expected to fail because of the
  unlocked bootloader and patched `vbmeta`
  (`docs/ETAT-DES-FONCTIONS.md`).

## [v0.1.0-pre] — 2026-12-12

First pre-release. The zip builds, the five images are measured and their
labels are read back.

### Added

- One flashable zip with a direct link in the README, and a mirror in four
  parts on the release page. Size and SHA256 are in `docs/ZIP.txt` and
  `sha256.txt` of the release.
- `super.img` built with `lpmake`: 8 996 MiB image (9 000 MiB stated for the
  `super` budget), inside the S20 budget.
- Backup of `boot` and `dtbo` by the installer in `/sdcard/OriginOS7-backup/`.
- Model check in the installer: SM-G980F and SM-G981B only.
- Two debloat passes: vivo `system` goes from 9 348 MiB to 6 922 MiB.
- SELinux labels written into the images with `mkfs.erofs --file-contexts`.
- Cloud build workflow (GitHub Actions) with OTA and ArtisanROM inputs.
- Partition size checks against the S20 `super` budget.
- Debloat list for vivo system apps.
- Branding: device name `S20`, build line
  `Origin OS 7 for S20 by camzzz | TikTok: flobrg59`.
- English, French and Chinese documentation.

### Verified

- SELinux labels were read back through a kernel `erofs` mount, both on the
  built image and on the stock image: `system_file`, plus `zygote_exec` on
  `app_process64`, `toolbox_exec` on `toybox`, and `file_contexts_file` on
  `plat_file_contexts`. Earlier builds wrote `system_file` on every file
  because the contexts were rewritten without the `/system/` prefix.

### Findings

- The vivo X500 `system` is 9 348 MiB. The S20 budget is 8 996 MiB in total,
  so at least 2.2 GiB must be removed before a `super` image can exist.
- ArtisanROM flashes dynamic partitions with `update_dynamic_partitions` and
  `block_image_update`, not with a single `super.img`.

### Unproven

- No boot on a phone.
- SELinux label preservation after `fsck.erofs` extraction was not confirmed.
