# Log of the requests

Project diary: every request from Matt, what it aimed at, what it gave. From the
oldest to the newest. Times are in UTC.

## 1. Project framing

**Request.** Create a clean repository to port OriginOS 7 (vivo X500) to the
Samsung Galaxy S20 `x1s`, with a bilingual README, the branding
`Origin OS 7 for S20 by camzzz | TikTok: flobrg59`, and
`ro.product.model=S20`.

**Goal.** Lay the base: repository structure, documentation, scope (SM-G980F /
SM-G981B only).

**Result.** `originos7-s20` repository created, README EN/FR/ZH, MIT LICENSE,
`docs/` (base, method, flash, tracking, firmware, branding, build without a PC),
language buttons. No image produced at that stage.

## 2. Source analysis

**Request.** Check what the vivo OTA and the ArtisanROM zip really contain, and
say whether the port is possible.

**Goal.** Know the sizes and the format before promising anything.

**Result.** The OTA (`17.0.14.9.W10.V000L1`) is about 12 570 MB and holds an A/B
`payload.bin` with `system`, `product`, `system_ext` in erofs. ArtisanROM Aether
4.0.2 provides `vendor` (1 019 MB), `odm`, `boot` (64 MB) and `dtbo` (8 MB).
Blocking finding: the vivo `system` is 9 348 MB, the `super` budget of the S20 is
9 000 MiB. It has to be cut down.

## 3. First build pipeline

**Request.** Build the images and a flashable zip, without a PC, in the cloud.

**Goal.** Get a `super.img` that fits the budget.

**Result.** Scripts `ci/build2.sh` to `ci/build13.sh` and a GitHub Actions
workflow. Several iterations: erofs extraction, bloat removal, `mkfs.erofs`,
`lpmake`, zip assembly. The first rebuilt `system.img` is 9 348 MB, then 7 249,
then 6 922 MB after two bloat removal passes.

## 4. Size reduction

**Request.** Make `system` fit the budget without breaking the system.

**Goal.** Remove the useless vivo packages without touching the framework.

**Result.** `ci/debloat.txt` plus lists in `build6.sh` and `build9.sh`: packages
containing `vivo`, `jovi`, `bbk`, `iqoo`, plus LiveWallpaperBoxRes, GameCube,
NightPearlUI, HiBoard, VoiceWakeup, VivoThemeRes, BBKAppStore. Total of the five
partitions: 8 660 MiB out of 9 000.

## 5. `super.img` and TWRP zip

**Request.** Produce a flashable ROM, not only images.

**Goal.** A zip that installs in TWRP and writes all the partitions.

**Result.** `lpmake` builds `super.img` (9 000 MiB). `build12.sh` assembles the
zip with the Artisan `update-binary`, `update_dynamic_partitions`, the raw erofs
images for system/product/system_ext and the original sdat for vendor/odm.
`img2sdat` is dropped (missing Python modules on the runner).

## 6. Release publication

**Request.** Put the ROM in the GitHub releases and document size and SHA256.

**Goal.** A public download page.

**Result.** Release `v0.1.0-pre` with 4 parts of 1 900 MB + `sha256.txt`. GitHub
caps a release file at 2 GB, so the full zip cannot be there in one piece.

## 7. Goal tightened by Matt

**Request.** "Make the complete repo, the ROM in the releases, just flash the
zip and reboot system and have Origin OS 7." No gluing, no images one by one.
Three pieces of work: one file, prove the SELinux labels, reduce the risk of the
first boot.

**Goal.** Make the ROM usable by a person who does not want to understand the
port at all.

**Result.**
- Single zip hosted on gofile (GitHub refuses a 7 GB asset).
- `assets/updater-script`: model check, backup of `boot`/`dtbo` into
  `/sdcard/OriginOS7-backup/` before writing.
- `docs/INSTALL.md`: complete installation and rollback.
- First proof of the labels by kernel mount.

## 8. Discovery of the label defect

**Request.** Prove the SELinux labels other than with `getfattr`, and fix them if
they are wrong.

**Goal.** Without correct labels, the zip flashes and then leaves a black screen.

**Result.** The kernel mount shows that **all** files come out as
`u:object_r:system_file:s0`, `bin/app_process64` included. Cause: the paths of
`plat_file_contexts` were rewritten without the `/system/` prefix, so every
precise rule missed and the general rule applied.

## 9. Fix and new image

**Request.** Fix and ship again.

**Goal.** Have `zygote_exec` on `app_process64`, `toolbox_exec` on `toybox`,
`file_contexts_file` on `plat_file_contexts`.

**Result.** `build9.sh` uses `--file-contexts` with the original paths and
`--mount-point=/system`. New run: the three specific types come out correctly,
plus `system_file` on the jars and the props. Zip rebuilt, new gofile link,
README/INSTALL/STATUS/CHANGELOG/RELEASE_NOTES updated.

## 10. Completeness check of the zip

**Request.** Check that nothing is missing in the zip.

**Goal.** Avoid an incomplete zip that flashes halfway.

**Result.** `build12.sh` lists the 13 mandatory files and refuses to create the
zip if one of them is missing or empty. `build13.sh` also checks the labels of
`product.img`. `build7.sh` rebuilds `product.img` with its contexts
(`product_file_contexts`, otherwise the general `system_file` rule).

## 11. Handoff pack

**Request.** Prepare a pack for another AI agent on Matt's machine, with the S20
plugged in TWRP.

**Goal.** So the next agent can go on without asking anything again.

**Result.** `docs/HANDOFF.md`, this log, `handoff/GET-THE-ROM.txt`, and
`handoff/OriginOS7-S20-handoff.zip` built by the `handoff.yml` workflow (the
repository without binaries, with the reports and the scripts). A "Continue on
your machine" section in the README.

## 12. What those requests did not give

- No feature measured on a phone (screen, Wi-Fi, calls, camera…).
- The port can still fail on VINTF, camera HAL, IMS or fingerprint.

Those points are in `docs/STATUS.md` and in section 10 of `docs/HANDOFF.md`.
