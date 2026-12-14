# Changelog

## v0.1.0-pre — 2026-12-12

First pre-release. Experimental: the zip builds, the five images are measured and
their labels are read back.

### Added

- One flashable zip, direct link in the README; its size and SHA256 are in
  `docs/ZIP.txt` and in `sha256.txt` of the release.
- Mirror in four parts on the release page.
- Boot and dtbo backup inside the installer (`/sdcard/OriginOS7-backup/`).
- `super.img` built with `lpmake`: 8 996 MiB, inside the S20 budget.
- Two debloat passes: vivo `system` 9 348 → 6 922 MiB.
- SELinux labels written into the image with `mkfs.erofs --file-contexts`.
- Device check in the installer: SM-G980F and SM-G981B only.

### Verified

- SELinux labels read back through a kernel `erofs` mount
  (`system_file`, plus `zygote_exec` on `app_process64`, `toolbox_exec` on
  `toybox`, `file_contexts_file` on `plat_file_contexts`), read on the built
  image and on the stock image. Earlier builds wrote `system_file` on every
  file because the contexts were rewritten without the `/system/` prefix.

### Open

- The first boot on a phone: no measurement yet.

## Unreleased

### Added

- Cloud build workflow (GitHub Actions) with OTA and ArtisanROM inputs.
- Partition size checks against the S20 `super` budget.
- Debloat list for vivo system apps.
- Branding: device name `S20`, build line
  `Origin OS 7 for S20 by camzzz | TikTok: flobrg59`.
- English, French and Chinese documentation.

### Findings

- vivo X500 `system` is 9 348 MiB; the S20 budget is 8 996 MiB in total.
  At least 2.2 GiB must be removed before a `super` image can exist.
- ArtisanROM flashes dynamic partitions with `update_dynamic_partitions` and
  `block_image_update`, not a single `super.img`.

### Not done

- No measurement of a first boot on a phone.
- SELinux label preservation after `fsck.erofs` extraction is not confirmed.
