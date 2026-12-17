# OriginOS 7 for the Galaxy S20 (x1s)

Unofficial port of OriginOS 7 (Android 17, vivo X500 base `PD2609`) to the
Samsung Galaxy S20, Exynos 990, device `x1s`.

Author: Matt (camzzz). TikTok: [@flobrg59](https://www.tiktok.com/@flobrg59).

No boot on a phone is recorded in this repository. What is measured, what is
checked and what is unknown is in [`docs/STATE.md`](docs/STATE.md) and
[`docs/ETAT-DES-FONCTIONS.md`](docs/ETAT-DES-FONCTIONS.md).

## Requirements

| Item | Requirement |
|---|---|
| Phone | SM-G980F (S20 4G) or SM-G981B (S20 5G), device `x1s`. The installer stops before the first write on any other model. |
| Bootloader | Unlocked, with `vbmeta` from the ArtisanROM pack (verification disabled). |
| Recovery | TWRP for `x1s` already installed. |
| Firmware | Android 13 factory build of the exact model, kept on a PC for Odin. |
| Storage | A microSD card or a USB stick. The data wipe erases internal storage. |
| Battery | Above 50 %. |
| Root | Optional, one method at a time: Magisk, APatch, KernelSU-Next or ReSukiSU. See [`docs/ROOT.md`](docs/ROOT.md). |

## Installation

The install guides share the same steps and file names:
[`docs/INSTALL.md`](docs/INSTALL.md) (English),
[`docs/INSTALL-FR.md`](docs/INSTALL-FR.md) (French),
[`docs/INSTALL-ES.md`](docs/INSTALL-ES.md) (Spanish).

The zip writes `super` in full, table included, then `boot`, then `dtbo`. It
does not rewrite `vbmeta`, `metadata`, `recovery` or the bootloader. The
installer backs up `boot` and `dtbo` before the first write.

Check the zip SHA256 against [`docs/DOWNLOAD.md`](docs/DOWNLOAD.md). Links,
sizes and hashes of the current build are on that page.

The published v10 ROM needs the boot-only fix `OriginOS7-boot-fix-v11.zip` for
the AOSP 17 ramdisk root directories (`/apex`, `/bootstrap-apex`,
`/linkerconfig`, `/tmp`). It applies over v10 in TWRP and writes `boot` only.
The link, size and SHA-256 are in [`docs/DOWNLOAD.md`](docs/DOWNLOAD.md)
section 0b-bis. The full 5.8 GiB zip was not rebuilt.

To roll back `boot`, restore the backup images in TWRP. To restore the `super`
table, use `OriginOS7-restore-super-x1s.zip`. Without a PC, follow
[`RECOVERY.md`](RECOVERY.md). For a failed boot, use
[`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md).
A full return to Samsung firmware needs Odin and a Windows PC; see chapter 8 of
that page.

## Releases

Release notes: [`releases/RELEASE_NOTES.md`](releases/RELEASE_NOTES.md).
Release index: [`releases/README.md`](releases/README.md). Changelog:
[`CHANGELOG.md`](CHANGELOG.md).

## Documentation

[`docs/INDEX.md`](docs/INDEX.md) lists every page by topic. Main entry points:

- [`docs/INSTALL.md`](docs/INSTALL.md): install, error codes and rollback.
- [`docs/FIRST-BOOT-RUNBOOK.md`](docs/FIRST-BOOT-RUNBOOK.md): first-boot checks from a PC.
- [`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md): recovery and Odin.
- [`docs/ETAT-DES-FONCTIONS.md`](docs/ETAT-DES-FONCTIONS.md): feature files, evidence and gaps.
- [`docs/CAMERA.md`](docs/CAMERA.md), [`docs/FINGERPRINT.md`](docs/FINGERPRINT.md), [`docs/NETWORK.md`](docs/NETWORK.md): hardware subjects.
- [`docs/BUILD.md`](docs/BUILD.md) and [`docs/SOURCES.md`](docs/SOURCES.md): build inputs and commands.

## Credits

vivo OriginOS 7 system base, Samsung factory vendor and odm for `x1s`,
ArtisanKRNL kernel, the `y2s` reference port by redminote11tech, and the
erofs-utils, lz4 and mkbootimg tools. Full list with sources:
[`CREDITS.md`](CREDITS.md).

## Licence

The scripts and documentation written for this project are under GPL-3.0 or
later, see [`LICENSE`](LICENSE). Proprietary vivo, Samsung or Google files are
not redistributed and are not covered by that licence. Third-party components,
with licence, provenance and hash: [`THIRD-PARTY.md`](THIRD-PARTY.md).

## Disclaimer

Unofficial project, not linked to vivo, Samsung or ArtisanROM. Flashing voids
the warranty and trips Knox. A bad flash can make the phone unusable. You flash
at your own risk. See [`DISCLAIMER.md`](DISCLAIMER.md).
