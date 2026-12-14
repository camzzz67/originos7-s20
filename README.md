# OriginOS 7 — camzzz

**OriginOS 7 for the Galaxy S20 (x1s)**

Unofficial port of OriginOS 7 (Android 17, vivo X500 base `PD2609`) to the
Samsung Galaxy S20, Exynos 990, device code `x1s`. Author: Matt, branding
camzzz. Posted on TikTok: flobrg59.

State of the repository, checks and their result, inputs the build does not
hold: [`docs/STATE.md`](docs/STATE.md).

## What the build checks

The build states what it does, and refuses the zip when a check fails:

| Check | What is verified |
|---|---|
| Images | `system`, `system_ext` and `product` mount with `fsck.erofs`, and their SELinux labels can be read (`docs/STATUS.md`). |
| Kernel and EROFS | every system image is read by the kernel that ships in the same zip; an incompatible pair stops the build (`tools/erofs-compat/`). |
| `super` table | the five partitions are written into a new table, each size taken from the image and rounded to 1 MiB; `super.img` is at most 9 382 658 048 bytes for a 9 437 184 000 byte partition, and that file is what the zip installs (`ci/make-super.sh`). |
| Hashes | `images.sha256` gives the size and SHA256 of every image, and the zip is read back: the bytes counted are the bytes written (`ci/build12.sh`). |
| Files read at boot | `etc/selinux/mapping/30.0.cil` and `etc/vintf/compatibility_matrix.4.xml` are looked for in `system.img`; if one is missing, no zip. |

Hardware layers and patches are described layer by layer in
[`docs/ETAT-DES-FONCTIONS.md`](docs/ETAT-DES-FONCTIONS.md) and
[`docs/STATUS.md`](docs/STATUS.md). The HIDL display is detailed in
[`docs/AFFICHAGE-HIDL.md`](docs/AFFICHAGE-HIDL.md), the camera in
[`docs/CAMERA.md`](docs/CAMERA.md), the fingerprint in
[`docs/FINGERPRINT.md`](docs/FINGERPRINT.md), the radio in
[`docs/NETWORK.md`](docs/NETWORK.md) and GApps in
[`docs/GAPPS-MAGISK.md`](docs/GAPPS-MAGISK.md).

## What the image contains

| Layer | Source |
|---|---|
| `system`, `product`, `system_ext` | vivo OriginOS 7, Android 17, X500 phone, build `17.0.14.9.W10.V000L1` |
| `vendor`, `odm` | factory vendor and odm of the S20, Android 11, `G981BXXSNHYB1`, supplied by the ArtisanROM Aether 4.0.2 pack |
| Kernel | the kernel built by this repository (`kernel/`), Linux 4.19 non-GKI, hash pinned in `kernel/boot-pinned.txt` |
| Recovery | TWRP for `x1s`, installed separately, never replaced by the zip |

Sources and sizes: [`docs/SOURCES.md`](docs/SOURCES.md). Kernel and build:
[`docs/KERNEL.md`](docs/KERNEL.md). Vendor: [`docs/VENDOR.md`](docs/VENDOR.md).
Source, size and markers of every image, plus the partition table of the
phone: [`docs/IMAGES.md`](docs/IMAGES.md). Measurements on the S20+ reference
system (fingerprint, real sizes, packages, services, camera):
[`docs/REFERENCE-IMAGE.md`](docs/REFERENCE-IMAGE.md).

## Requirements

| Item | Requirement |
|---|---|
| Phone | SM-G980F (S20 4G) or SM-G981B (S20 5G), device `x1s`. No other model: the installer stops before the first write. |
| Bootloader | Unlocked, `vbmeta` from the ArtisanROM pack (verification disabled). |
| Recovery | TWRP for `x1s` already installed. |
| Firmware | The Android 13 factory build of the exact model, kept on a PC for Odin. |
| Storage | A microSD card or a USB stick: the data wipe erases internal storage. |
| Battery | Above 50 %. |
| Root | One of your choice: Magisk (patched `boot` image), APatch (`boot` image + KernelPatch), KernelSU-Next or ReSukiSU (driver in the kernel, `ROOT_DRIVER`). All four are described in `docs/ROOT.md`, with the file to flash and the rollback. One at a time. |

## Installation

Allow 10 to 20 minutes for the flash and 10 minutes for the first boot: these
are the estimates of this repository, not measurements.

Three install guides, same steps, same file names:
[`docs/INSTALL.md`](docs/INSTALL.md) in English,
[`docs/INSTALL-FR.md`](docs/INSTALL-FR.md) in French,
[`docs/INSTALL-ES.md`](docs/INSTALL-ES.md) in Spanish.

1. **Check the file.** In the TWRP terminal (`Advanced` > `Terminal`) or on a
   PC, run `sha256sum /external_sd/OriginOS7-S20.zip`. The hash must be the one
   published in [`docs/DOWNLOAD.md`](docs/DOWNLOAD.md). If it differs, stop:
   the zip is incomplete.

2. **Copy the zip to the microSD card or the USB stick.** The format in the
   next step erases internal storage. On screen: the file shows on the card,
   with its full size.

3. **Back up `boot` and `dtbo`.** `Backup` > tick `Boot` and `Dtbo`, nothing
   else > `Storage` > `Micro SD card` > swipe to confirm. On screen:
   `Backup completed`, then the files under `TWRP/BACKUPS/`. The installer also
   makes its own backup, but this one stays yours.

4. **Format the data.** `Wipe` > `Format Data` > type `yes` > confirm. On
   screen: format lines, then `Done.` Stay in TWRP.

5. **Install the zip.** `Install` > select `OriginOS7-S20.zip` > swipe to
   confirm. On screen, in this order:

   - the model check, then `backup of boot and dtbo to
     /sdcard/OriginOS7-backup` and `backup done`;
   - `running check-super.sh`, then `super size check: partition ... bytes,
     image ... bytes`;
   - `super: image ... bytes, partition ... bytes, sha256 ...`;
   - `writing super.img to /dev/block/by-name/super`, then
     `read back ok: super, ... bytes`;
   - `super written and read back`;
   - `writing boot.img (... bytes)`, `writing dtbo.img (... bytes)`, then
     `read back ok: boot, ... sha256 ...` and `read back ok: dtbo, ...`;
   - `done: super, boot and dtbo are written and read back`.

   The zip writes `super` in one pass: that file carries the table and the
   five partitions (`system`, `system_ext`, `product`, `vendor`, `odm`), with
   sizes computed from the images. It then writes `boot` and `dtbo`. It does
   **not** rewrite `vbmeta`, `metadata`, `recovery` or the bootloader.

6. **Reboot.** `Reboot` > `System`. The first boot takes several minutes: the
   system prepares its data. If the screen stays black for more than
   15 minutes, or if the phone reboots in a loop, go to
   [`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md).

### Error codes

The five `E` codes of the first table are written by `assets/updater-script`.
The internal codes of the second table are written by `assets/install-logical.sh`.

| Message | Meaning | Action |
|---|---|---|
| `E3004` | Model or device other than `SM-G980F` / `SM-G981B` / `x1s`. | Nothing was written. Check the model. |
| `E5001`, `E5002` | The backup of `boot` or `dtbo` failed. | Nothing was written. Check `/sdcard`, then try again. |
| `E1002` | The `super` partition is smaller than the image, or its size cannot be read. | Nothing was written. The check runs before the first write. |
| `E1100` | The installer refused, or did not finish. | Read `/tmp/install-logical.log`. The internal code says where it stopped. |
| `E1001` | Writing `boot` or `dtbo` failed. | `super` is already written. Flash `boot` and `dtbo` again. |

The internal code written by `assets/install-logical.sh` runs from 30 to 46, and
the diagnostic tools print it from `E1030` to `E1041`
(`tools/boot-diag/premier-demarrage.sh`).

| Code | Cause |
|---|---|
| 30 | A logical partition is missing from the `super` table. |
| 31 | The `dm` device name is not the expected one. |
| 32 | The resolved path is not a block device. |
| 33 | The partition size cannot be read. |
| 34 | An image is missing from the zip, or it is empty. |
| 35 | The image is larger than its partition. |
| 36 | `dd` failed. |
| 37 | The hash read back differs from the build hash. |
| 38 | Zeroing the tail of `vendor` or `odm` failed. |
| 39 | The backup of `boot` and `dtbo` failed. |
| 40 | `$ZIPFILE` is unset or cannot be read. |
| 41 | `images.sha256` has no line for that image. |
| 42 | No `super` partition, or it is not a block device. |
| 43 | The size of the `super` partition cannot be read. |
| 44 | `super.img` is larger than the `super` partition. |
| 45 | Writing `super.img` failed. |
| 46 | The `super` hash read back differs from the build hash. |

The step-by-step procedure, case by case, is in
[`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md),
chapter 11.
The guide for the phone alone, without a PC, is in
[`docs/INSTALL-FR.md`](docs/INSTALL-FR.md).

## Rollback

The installer backs up `boot` and `dtbo` before the first write, into
`/sdcard/OriginOS7-backup/` and, when the medium is mounted, into
`/external_sd/OriginOS7-backup/` or `/usb-otg/OriginOS7-backup/`.

To return to the previous boot: TWRP > `Install` > `Install Image` > `boot.img`
> target `Boot`, then the same with `dtbo.img` > target `Dtbo`, then `Wipe` >
`Format Data`, then `Reboot` > `System`. The system partitions keep the files of
the ROM.

To put the `super` table back to the original sizes, flash
`OriginOS7-restore-super-x1s.zip` (https://gofile.io/d/kGb6kGYi): it writes a
file of 67 108 864 bytes, the table with the five stock partitions and no data
inside. The phone then has no system and boots only into TWRP: a ROM must be
installed over it. It does not repair a `boot`, a `dtbo` or a `vendor` that is
already overwritten. See
[`docs/RESTORE-PARTITIONS.md`](docs/RESTORE-PARTITIONS.md).

For a full return to the Samsung firmware, a Windows PC and Odin are needed,
with the `AP` + `BL` + `CP` + `CSC` files of the exact model. Never tick
`Nand Erase` or `Re-Partition`. The steps are in
[`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md),
chapter 8.

## Downloads

<!-- DOWNLOADS SECTION: managed by the release publishing work.
     Do not write a size, a hash or a link here: the real numbers of rom-v1 are
     produced by that work and copied into docs/DOWNLOAD.md. -->

Release `rom-v1` is in preparation. The links, sizes and hashes will be written
here and in [`docs/DOWNLOAD.md`](docs/DOWNLOAD.md) at publication time. While
this line is here, no ROM file is announced as available.

## Documentation

Every page of `docs/` is grouped by theme in [`docs/INDEX.md`](docs/INDEX.md),
with duplicates and outdated pages marked.

## Credits

vivo OriginOS 7 system base, Samsung factory vendor and odm for `x1s`,
ArtisanKRNL kernel, the `y2s` reference port by redminote11tech, the
erofs-utils, lz4 and mkbootimg tools. The full list, with the sources, is in
[`CREDITS.md`](CREDITS.md).

## Licence

The scripts and the documentation written for this project are under GPL-3.0 or
later. Proprietary vivo, Samsung or Google files are not redistributed and are
not covered by that licence. See [`LICENSE`](LICENSE). Every third-party
component, with its licence, provenance and hash, is in
[`THIRD-PARTY.md`](THIRD-PARTY.md).

## Disclaimer

Unofficial project, not linked to vivo, Samsung or ArtisanROM. Flashing voids
the warranty and trips Knox. A bad flash can make the phone unusable. You flash
at your own risk. No proprietary vivo, Samsung or Google file is stored in this
repository. See [`DISCLAIMER.md`](DISCLAIMER.md).
