# Download OriginOS 7 for the S20

This page records the published **v10** release. All fields come from the measured zip and its re-read from GoFile; no value is copied from an older release.

The release record is [docs/ZIP.txt](ZIP.txt) and the publication checks are in [PUBLISH-CHECKLIST.md](PUBLISH-CHECKLIST.md).

## 0. Single link

Repository: <https://github.com/camzzz67/originos7-s20>. Repository releases carry the base (`base-v1.0.0`), the `super` table (`restore-v1.0.0`), the kernel (`kernel-boot`) and CI reports (`ci-report`), not the ROM. The ROM zip is published as one file on GoFile, at the link in section 0b.

## 0b. Published release fields (v10)

`tools/release/update-docs.sh` rewrites the link, total size and SHA256 lines at build time. The MD5 line is filled from the same measured file. These fields describe the exact zip published as v10, not an earlier build. The older v6, v7, v8, v9 and `boot-fix-v9` releases are kept unchanged and are not deleted; do not flash v6 to v9. **v10 replaces v9: v9 carries the old 32-bit size checks (false refusal code 13/47) and the old `boot.img` (`d33f057d...`) that stops at the first-stage root switch. v10 carries the corrected scripts and the rebuilt `boot.img` (`89fbedd6...`).**

- Link : <https://gofile.io/d/HnabzqPZ>
- Taille totale : 5 815 333 069 octets (5.42 GiB)
- SHA256 : `5c5a87a3ca8431f9f1435e6a07fc7cafe361c4a3be690dd72a78047fa712825a`
- MD5 : `f6ffdc1bc3302923033fde9227460d44`

The v10 zip was built in streaming from the v9 zip on GoFile: unchanged entries (`super.img`, `dtbo.img`, `updater-script` and the directories) were copied with their compressed bytes, CRC and SHA-256 intact; the replaced entries were compressed from the repository and the rebuilt boot. `super.img` is unchanged from v9 (SHA-256 `c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d`). `boot.img` is rebuilt to 44 883 968 bytes, SHA-256 `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a`; it adds the root rc files, `prop.default` `ro.sf.lcd_density=600`, logical fstab rows and the four-byte non-SAR `init` patch, and writes the recomputed mkbootimg `id` `ae77aa00...`. The installer scripts in the zip are `assets/update-binary` (8 735 B), `assets/install-logical.sh` (16 675 B) and `assets/check-super.sh` with `EXPECTED=9437184000` (10 709 B). `images.sha256` has the new `boot.img` line; `FLASH-INFO.txt` is `FORMAT=1`, `VERSION=v10`, boot size `44883968`.

## 0b-bis. Boot fix v11 (boot-only, applies over v10)

The v10 ramdisk root has no `/apex`, `/bootstrap-apex`, `/linkerconfig` or `/tmp` directory. AOSP 17 second-stage `init` calls `MountExtraFilesystems()`, which fatally mounts tmpfs on `/apex`, `/bootstrap-apex` (when `NeedsTwoMountNamespaces()` is true) and `/linkerconfig` before `apexd` and `zygote`; `init.rc` early-init also mounts tmpfs on `/tmp` before `apexd-bootstrap`. The v11 `boot.img` adds those four root directories (mode 0755, root owner) and changes nothing else: all 17 v10 cpio entries, the kernel, the dtb and the header fields other than `ramdisk_size`/`id` are unchanged. The v10 full zip remains the ROM; v11 is boot-only and applies over v10. The full 5.8 GiB zip was not rebuilt (disk too small).

- TWRP zip: `OriginOS7-boot-fix-v11.zip` — 20 607 113 bytes, SHA-256 `1922d68d3d794f06f74f067b0faaf61b47da757cc5cfb7905e7c2f70f5fdc68e`, MD5 `87b741c7c80cba68d8c727912bc621b4` — <https://gofile.io/d/xgtdXPhq>
- `boot.img` alone: 44 883 968 bytes, SHA-256 `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591` — <https://gofile.io/d/LVHHd241>
- Release/tag: `boot-fix-v11` on `main`; v10 and its release stay visible.
- Zip contents: `boot.img`, `boot.sha256`, `images.sha256`, `FLASH-INFO.txt`, `META-INF/com/google/android/update-binary` and `updater-script`. No `super.img`, no `dtbo.img`.
- Install: in TWRP, install `OriginOS7-boot-fix-v11.zip` over v10. The installer checks model `SM-G980F`/`SM-G981B`, device `x1s` and the `boot.img` SHA-256, backs up the current boot to `/sdcard/OriginOS7-backup/boot-before-bootfix.img`, writes `boot` only, reads it back and compares the hash.
- Static checks: `check_boot` PASS, `check-boot-fstab.py` PASS, `check-sizes.sh` 58 passed / 0 failed, `check-route.sh` OK; see `reports/BOOT-REVIEW-v11.md`. A second static pass on the five remaining risks (bootloader, SELinux v30, `/data` FBE, HAL/VINTF/VNDK, early stops) found no new static hard point on the documented `Format Data` path; blank `/data` without `Format Data` stops the mount, and device `secilc`, FBE/keymaster/keystore2, HAL registration (including `health`) and the bootloader `id` remain unproven. A 2026-12-17 follow-up on `health` and the vivo display services found that v10 keeps `vspflinger.rc`/`vspr.rc` active (no neutralisation in the v10 build record) and that the health fix is conditional; the fixes are prepared in `hw/health/` and `hw/vivo/display-services-off.sh` for the next rebuild. The revised full-boot probability is **10–20 %** (see `reports/BOOT-REVIEW-v11.md` §12).

## 0c. Contents of the ROM

- Version and tag: **v10**, `FORMAT=1`
- Base firmware and source device: Samsung Galaxy S20 `x1s` (Exynos 990, SM-G980F/SM-G981B), factory vendor/odm from firmware `G981BXXHYB1` (CSC `BOG`); system port from vivo X500 `PD2609`
- Port payload and source build: vivo OriginOS 7, Android 17, source build `17.0.14.9.W10.V000L1`
- Kernel image and SHA256: `boot.img`, 44 883 968 bytes, SHA-256 `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a` (rebuilt non-SAR boot)
- `dtbo` source and SHA256: `dtbo.img`, 1 115 448 bytes, SHA-256 `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` (unchanged copy)
- Logical partitions in `super.img`: five partitions in `group_basic`; `system` 7 374 635 008 B, `system_ext` 357 564 416 B, `product` 399 507 456 B, `vendor` 1 235 238 912 B, `odm` 1 048 576 B. Device `super` 9 437 184 000 B, group maximum 9,432,989,696 B, `super.img` 9 437 184 000 B.
- HIDL/AIDL libraries added to `system`: 48 client libraries (45 arm64 in `/system/lib64`, 3 arm in `/system/lib`), listed in `reports/hidl-closure.md` and `work/out/publish/libs48.tsv`
- `sk_dup` fix in `vendor`: `vendor.img` 1 234 194 432 bytes, SHA-256 `c9b92277eeddb1b9ba6fd1f59a4f5ad4a1b7eb1c13c99f1444271530f639383e`; added `vendor/lib64/libsk_dup_compat.so` (3512 bytes, SHA-256 `53fa8ff33ff6546879be0b02ce51a966b8561234f46b66e133b42ea46b9283e2`); `vendor/lib64/libucsengine.so` unchanged (original SHA-256 `b9cc1c308003621520cd085057ecb8fd54cdc91601c0f2217fd2b7649de93dc5`); patched `vendor/bin/hw/wpa_supplicant` (2 976 200 -> 3 073 673 bytes, SHA-256 `6678615802bea91b4baaf5a183df0fa0916d0de326c1cc42f072709f92020d39`) with direct `DT_NEEDED libsk_dup_compat.so`; closure `wpa_supplicant -> libsk_dup_compat.so -> /system/lib64/libcrypto.so` (`OPENSSL_sk_dup`); 24/24 direct NEEDED resolved; `FLASH-INFO.txt` corrected (no microSD/USB backup copy claim)
- Removed packages or components: none added or removed in this rebuild; `vendor_dlkm` is not in the table
- Known gaps and untested functions: the ROM has never booted on an S20 and has not been tested at runtime; boot, display, touch, Wi-Fi, Bluetooth, mobile data, calls, sound, cameras and fingerprint are unverified

## 0d. What the zip contains and what it does not contain

Measured from the zip central directory and the streaming re-read of every entry. Every entry is present and its decompressed CRC and SHA-256 match.

| Entry | Role | Size (bytes) | SHA-256 |
|---|---|---:|---|
| `super.img` | Whole `super` partition image with its liblp table | 9 437 184 000 | `c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d` |
| `boot.img` | Kernel and ramdisk for the `boot` partition | 44 883 968 | `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a` |
| `dtbo.img` | Device tree overlay for the `dtbo` partition | 1 115 448 | `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` |
| `META-INF/com/google/android/update-binary` | Shell installer entry point | 8 735 | `0c23c8e2a4ce567792a60f9ab977e78110bfa7cb6495369f56e0036dc46e40d5` |
| `META-INF/com/google/android/updater-script` | Installer metadata file | 3 931 | `fae8ef212f0ec2d888e940b2022d35f16418506708fcc73d1064359358b47524` |
| `install-logical.sh` | Writes `super.img`, then `boot` and `dtbo` | 16 675 | `52fb3e74be3abaaa64d1ecec7d1e541c15b9ee41429a4ca39fbb76ccc40fec6b` |
| `check-super.sh` | Checks the real `super` partition size before a write | 10 709 | `07fa370119c4e7cca75830359e47509cdc5f0eec779cf581bb2fd25e89cbef9b` |
| `images.sha256` | Size and SHA-256 of the images in the zip | 257 | `5480a33f42bc6f663f460a7f9122695fef0adfbef452b5f4222540b98cf7e492` |
| `FLASH-INFO.txt` | Readable sizes, partition table and warnings | 2 019 | `abe8ba13d6c404754d2959c89706b5e3ce444168946d6e8dd0f47196499d20ec` |

The zip does not contain images for `vbmeta`, `metadata`, `userdata`, `bootloader`, `recovery`, `modem`, `misc`, `persist`, `EFS` or `param`. It does not write those partitions.

## 0e. Install in TWRP

Do not flash until the file size, SHA256 and MD5 in section 0b are filled and match the file.

1. On the PC, check the zip:

   ```sh
   sha256sum OriginOS7-S20.zip
   md5sum OriginOS7-S20.zip
   ```

   Compare both values with section 0b and with `docs/ZIP.txt`. Also compare the file size in bytes. If a value is missing or differs, stop.

2. Copy `OriginOS7-S20.zip` to the phone or to a microSD card or USB stick. Keep a second copy on the PC. Do not keep the only copy in internal storage.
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

## 5. Published checks (v10)

For v10 the zip was rebuilt and uploaded in streaming; the 5.8 GiB file was never written to the project disk (3.3 GiB free). The checks below were run on the GoFile copy:

- Streaming re-read from GoFile: size 5 815 333 069 and Content-Range OK; full-zip SHA-256 `5c5a87a3...` and MD5 `f6ffdc1b...` OK; 13 central-directory entries, names, ZIP64 offsets/sizes/CRC, local headers OK; CRC and decompressed SHA-256 of every entry OK.
- Unchanged entries equal v9: `super.img` 9 437 184 000 B SHA-256 `c56e22a0...`, `dtbo.img` 1 115 448 B SHA-256 `7200573f...`, `updater-script` `fae8ef21...` and the four directories. `boot.img` equals `89fbedd6...`.
- Replaced small files equal the repository: `update-binary` `0c23c8e2...`, `install-logical.sh` `52fb3e74...`, `check-super.sh` `07fa3701...` with `EXPECTED=9437184000`, `images.sha256` `5480a33f...`, `FLASH-INFO.txt` `abe8ba13...` (`VERSION=v10`, boot `44883968`). `sh -n` passed for both shell scripts.
- Preflight controls run against the verified entries: `check_table` (liblp metadata of the 16 MiB `super.img` prefix: five partitions in `group_basic`, group maximum 9,432,989,696 B, 64.00 MiB tail margin), `check_boot` (header v2, fstab, EROFS kernel cmdline) and `check_installer` (FLASH-INFO etc.) all **PASS**. `lpdump` is absent; the Python liblp fallback was used.
- Central directory parsed with `zipfile` and `unzip -l` on a sparse mirror of the exact layout: 13 entries, readable.
- Not run this turn: `audit-zip.sh --deep`, `tools/release/verify-zip.sh` and `verify-release.sh` on the full 5.8 GiB local file (disk too small; `fsck.erofs` absent), `zip -T` on the full remote file, preflight `check_content`/`check_libs` (need full EROFS trees), and EROFS re-extraction of `system`/`vendor`. The large partition payloads are the v9 bytes, whose hashes match; the earlier v9 audit and `verify-release.sh` results remain recorded in the v9 release notes and reports, not re-measured here.
- Documentation checks: `check-sizes.sh` (without zip), `check-route.sh`, `check-third-party.sh` and local Markdown links run after the docs update.
- GoFile: one-file upload accepted by the API with matching size and MD5; the page copy was re-read in full and compared with the streaming build hash.
