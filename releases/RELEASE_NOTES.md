# Origin OS 7 for S20 — next release notes

**State: draft.** Fill every field marked `TO FILL` (à remplir) from the build output and the publication report before publishing. This page carries no invented values.

The same release fields are on [docs/DOWNLOAD.md](../docs/DOWNLOAD.md). The checks to run before publication are in [docs/PUBLISH-CHECKLIST.md](../docs/PUBLISH-CHECKLIST.md).

## Release fields

- Version and tag: TO FILL
- Release date: TO FILL
- GoFile link: <https://gofile.io/d/DSsJfaQ9>
- Total size: 5 815 301 603 bytes (5.42 GiB)
- SHA-256: `0a987a446790a620abcaef3c5cd241dc1e0a342a85e491b919fd11c19a65295a`
- MD5: `7d8ed3f18b014fa31121940ad17159f6`

The ROM is one zip named `OriginOS7-S20.zip`. A zip under 2 GiB is a release asset. A larger zip is served by the GoFile link and is not split into parts. The release also holds `sha256.txt`, `sizes.txt`, the look module when built, and the root packs (`boot-magisk-*.img`, `boot-apatch.img` and the manager APKs). Compare the SHA-256 with the line of `sha256.txt` that names `OriginOS7-S20.zip`. Root methods: [docs/ROOT.md](../docs/ROOT.md).

## ROM contents

- Base firmware and source device: TO FILL
- Port payload and source build: TO FILL
- Kernel image and SHA-256: TO FILL
- `dtbo` source and SHA-256: TO FILL
- Logical partitions in `super.img`: TO FILL (names and sizes from `FLASH-INFO.txt`)
- HIDL/AIDL libraries added to `system`: TO FILL (list and count from the HIDL library manifest and stage report)
- Removed packages or components: TO FILL

## What is in the zip

| Entry | Role | Size and SHA-256 to fill |
|---|---|---|
| `super.img` | Whole `super` partition image with its liblp table | TO FILL |
| `boot.img` | Kernel and ramdisk for the `boot` partition | TO FILL |
| `dtbo.img` | Device tree overlay for the `dtbo` partition | TO FILL |
| `META-INF/com/google/android/update-binary` | Shell installer entry point | TO FILL |
| `META-INF/com/google/android/updater-script` | Installer metadata file | TO FILL |
| `install-logical.sh` | Writes `super.img`, then `boot` and `dtbo` | TO FILL |
| `check-super.sh` | Checks the real `super` partition size before a write | TO FILL |
| `images.sha256` | Size and SHA-256 of the images in the zip | TO FILL |
| `FLASH-INFO.txt` | Readable sizes, partition table and warnings | TO FILL |

## What is not in the zip

The zip does not contain images for `vbmeta`, `metadata`, `userdata`, `bootloader`, `recovery`, `modem`, `misc`, `persist`, `EFS` or `param`. It does not write those partitions. Confirm both lists with `unzip -l` and `FLASH-INFO.txt` before publication.

## Install in TWRP

See [docs/INSTALL.md](../docs/INSTALL.md) for the full guide with recovery steps. The short procedure is:

1. Check the file size, SHA-256 and MD5 against the release fields and `docs/ZIP.txt`. Stop if a value is missing or differs.
2. Copy `OriginOS7-S20.zip` to a microSD card or USB stick. Keep a second copy on the PC.
3. Boot TWRP with `Volume Up` and `Power`.
4. Optional: use `Backup` to save `Boot` and `Dtbo` to the microSD card or USB stick.
5. Use `Wipe` > `Format Data`, type `yes` and confirm. Wait for `Done`. Format Data erases internal storage, so keep the zip on the microSD card or USB stick, or copy it again after this step.
6. Use `Install`, select `OriginOS7-S20.zip`, then swipe to confirm.
7. Check the log. The installer must accept `SM-G980F` or `SM-G981B`, back up `boot` and `dtbo`, pass `check-super.sh`, write `super.img`, read it back, write `boot.img` and `dtbo.img`, and read both back. Stop on any `REFUSED` line.
8. Use `Reboot` > `System`.

## Checks before publication

Run every command in [docs/PUBLISH-CHECKLIST.md](../docs/PUBLISH-CHECKLIST.md) in order. Record the results here before publication:

- Preflight: TO FILL
- Zip audit: TO FILL
- Release verification: TO FILL
- Documentation controls: TO FILL

## Known gaps

- No measurement on a phone for boot, display, touch, Wi-Fi, Bluetooth, mobile data, calls, sound, cameras or fingerprint after this build. Fill the result table in [docs/TESTING.md](../docs/TESTING.md) only after a real first boot.
- Report only what you see work.
