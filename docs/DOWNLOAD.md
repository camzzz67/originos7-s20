# Download OriginOS 7 for the S20

This page is prepared for the next release. Fields marked `TO FILL` (à remplir) are empty on purpose. Fill them from the build output, `FLASH-INFO.txt` and the publish report only. Do not copy values from an older release.

The release record is [docs/ZIP.txt](ZIP.txt) and the publication checks are in [PUBLISH-CHECKLIST.md](PUBLISH-CHECKLIST.md).

## 0. Single link

Repository: <https://github.com/camzzz67/originos7-s20>. Repository releases carry the base (`base-v1.0.0`), the `super` table (`restore-v1.0.0`), the kernel (`kernel-boot`) and CI reports (`ci-report`), not the ROM. The next ROM zip is published as one file on GoFile. Put its link in section 0b after publication.

## 0b. Next release fields to fill

`tools/release/update-docs.sh` rewrites the link, total size and SHA256 lines at build time. Fill the MD5 line from the same measured file. These fields describe the exact zip being published, not an earlier build.

- Link : <https://gofile.io/d/DSsJfaQ9>
- Taille totale : 5 815 301 603 bytes (5.42 GiB)
- SHA256 : `0a987a446790a620abcaef3c5cd241dc1e0a342a85e491b919fd11c19a65295a`
- MD5 : `7d8ed3f18b014fa31121940ad17159f6`

## 0c. Contents of the ROM

Fill every line from the build report and the staged trees. Leave a line marked `TO FILL` when the build does not measure it yet.

- Version and tag: TO FILL
- Base firmware and source device: TO FILL
- Port payload and source build: TO FILL
- Kernel image and SHA256: TO FILL
- `dtbo` source and SHA256: TO FILL
- Logical partitions in `super.img`: TO FILL (take the names and sizes from `FLASH-INFO.txt`)
- HIDL/AIDL libraries added to `system`: TO FILL (take the list and count from the HIDL library manifest and stage report)
- Removed packages or components: TO FILL
- Known gaps and untested functions: TO FILL

## 0d. What the zip contains and what it does not contain

Fill the measured file list from `unzip -l`. The expected layout is below. A line that differs stops publication and needs an explanation in the release notes.

| Entry | Role | Value to fill |
|---|---|---|
| `super.img` | Whole `super` partition image with its liblp table | size, SHA256 |
| `boot.img` | Kernel and ramdisk for the `boot` partition | size, SHA256 |
| `dtbo.img` | Device tree overlay for the `dtbo` partition | size, SHA256 |
| `META-INF/com/google/android/update-binary` | Shell installer entry point | size, SHA256 |
| `META-INF/com/google/android/updater-script` | Installer metadata file | size, SHA256 |
| `install-logical.sh` | Writes `super.img`, then `boot` and `dtbo` | size, SHA256 |
| `check-super.sh` | Checks the real `super` partition size before a write | size, SHA256 |
| `images.sha256` | Size and SHA256 of the images in the zip | size, SHA256 |
| `FLASH-INFO.txt` | Readable sizes, partition table and warnings | size, SHA256 |

The zip does not contain images for `vbmeta`, `metadata`, `userdata`, `bootloader`, `recovery`, `modem`, `misc`, `persist`, `EFS` or `param`. It does not write those partitions. Confirm this list from `unzip -l` and `FLASH-INFO.txt` before publication.

## 0e. Install in TWRP

Do not flash until the file size, SHA256 and MD5 in section 0b are filled and match the file.

1. On the PC, check the zip:

   ```sh
   sha256sum OriginOS7-S20.zip
   md5sum OriginOS7-S20.zip
   ```

   Compare both values with section 0b and with `docs/ZIP.txt`. Also compare the file size in bytes. If a value is missing or differs, stop.

2. Copy `OriginOS7-S20.zip` to a microSD card or USB stick. Keep a second copy on the PC. Do not keep the only copy in internal storage.
3. Boot TWRP: hold `Volume Up` and `Power` until the TWRP screen appears.
4. Optional: use `Backup` to save `Boot` and `Dtbo` to the microSD card or USB stick.
5. Use `Wipe` > `Format Data`, type `yes` and confirm. Wait for `Done`. Format Data erases internal storage, so the zip must stay on the microSD card, on the USB stick, or be copied again from the PC.
6. Use `Install`, select `OriginOS7-S20.zip`, then swipe to confirm.
7. Check the screen output. The installer must accept `SM-G980F` or `SM-G981B`, save the backup, pass `check-super.sh`, write `super.img`, read it back, write `boot.img` and `dtbo.img`, and read both back. Stop on any `REFUSED` line.
8. Use `Reboot` > `System`.
9. After boot, record the result of each function in [TESTING.md](TESTING.md). Do not report a function as working before you see it work.

Files and partitions written by the installer: `super`, `boot`, `dtbo`. Files and partitions not written by the installer: `vbmeta`, `metadata`, `userdata`, `bootloader`, `recovery`, `modem`, `misc`, `persist`, `EFS`, `param` and every other partition.

## 1. Files to download

| File | Role | Where |
|---|---|---|
| `OriginOS7-S20.zip` | The ROM, one file | GoFile link in section 0b |
| `sha256.txt` | Hash of the zip and of each release file | Release |
| `boot-x1s-fit.tar` | Pinned `boot` image for Odin AP | Release, when present |
| `OriginOS7-look-<version>.zip` | Look pack, optional Magisk module | Release, when present |
| `boot-magisk-*.img` | `boot` image rooted by Magisk | Release, when present |
| `boot-apatch.img` | `boot` image rooted by APatch | Release, when present |
| `Magisk-*.apk`, `KernelSU_Next_*.apk`, `ReSukiSU_*.apk`, `APatch_*.apk` | Manager applications for the root methods | Release, when present |
| Odin pack (ArtisanROM Aether) | Unlocked `vbmeta`, TWRP | See `odin/README.md` |
| `OriginOS7-super-restore.zip` | Restores an empty `super` table | Release |

No file is split. There is no `.part00`, no `cat` command and no assembly step. A zip larger than 2 GiB is not a GitHub release asset. It is served by the GoFile link.

## 2. Verify the zip

The zip is larger than 2 GiB. A SHA256 hash is the full check. On Linux or macOS, in the file's folder:

```sh
sha256sum OriginOS7-S20.zip
```

Windows PowerShell:

```powershell
Get-FileHash .\OriginOS7-S20.zip -Algorithm SHA256 | Format-List
```

Compare the result with the `- SHA256 :` line in section 0b and with `sha256.txt`. Both must match. In TWRP's terminal:

```sh
sha256sum /sdcard/OriginOS7-S20.zip
```

## 3. Other files

`sha256.txt` uses the `sha256sum` format. To verify one file:

```sh
sha256sum -c sha256.txt --ignore-missing
```

The Odin pack does not come from this repository. It comes from the ArtisanROM release. Its hash is in `odin/sha256.txt`. See `odin/README.md` and [INSTALL.md](INSTALL.md).

## 4. Root

The ROM includes no root. Four methods are described in [ROOT.md](ROOT.md), with the exact file to flash and the rollback. Install one at a time.
