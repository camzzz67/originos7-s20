# Origin OS 7 for S20 — v10 release notes

**State: published as v10.** All values come from the streaming build and the full re-read of the uploaded zip from GoFile. **v10 replaces v9: v9 carries the old 32-bit size checks (false refusal code 13/47) and the old `boot.img` (`d33f057d...`) that stops at the first-stage root switch; v10 carries the corrected scripts and the rebuilt `boot.img` (`89fbedd6...`).** The older `v6`, `v7`, `v8`, `v9` and `boot-fix-v9` tags and releases are unchanged and are not deleted; do not flash them with this guide.

The same release fields are on [docs/DOWNLOAD.md](../docs/DOWNLOAD.md). The checks to run before publication are in [docs/PUBLISH-CHECKLIST.md](../docs/PUBLISH-CHECKLIST.md).

## Release fields

- Version and tag: **v10**
- Release date: **2026-12-16**
- GoFile link: <https://gofile.io/d/HnabzqPZ>
- Total size: 5 815 333 069 bytes (5.42 GiB)
- SHA-256: `5c5a87a3ca8431f9f1435e6a07fc7cafe361c4a3be690dd72a78047fa712825a`
- MD5: `f6ffdc1bc3302923033fde9227460d44`

The ROM is one zip named `OriginOS7-S20.zip`. A zip under 2 GiB is a release asset. A larger zip is served by the GoFile link and is not split into parts. Compare the SHA-256 with the line of `sha256.txt` that names `OriginOS7-S20.zip` when that file is present. Root methods: [docs/ROOT.md](../docs/ROOT.md).

The zip was rebuilt in streaming from the v9 entries: `super.img`, `dtbo.img`, `META-INF/com/google/android/updater-script` and the four directories were copied with their compressed bytes, CRC and SHA-256 unchanged; the replaced entries were compressed from the repository and the rebuilt boot. The 5.8 GiB zip was never written to the project disk. `super.img` stays at SHA-256 `c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d`; `boot.img` is rebuilt to 44 883 968 bytes, SHA-256 `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a`; the installer scripts are `assets/update-binary` (8 735 B), `assets/install-logical.sh` (16 675 B) and `assets/check-super.sh` with `EXPECTED=9437184000` (10 709 B).

## ROM contents

- Base firmware and source device: Samsung Galaxy S20 `x1s` (Exynos 990, SM-G980F/SM-G981B), factory vendor/odm from firmware `G981BXXHYB1` (CSC `BOG`); system port from vivo X500 `PD2609`
- Port payload and source build: vivo OriginOS 7, Android 17, source build `17.0.14.9.W10.V000L1`
- Kernel image and SHA-256: `boot.img`, 44 883 968 bytes, SHA-256 `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a` (rebuilt non-SAR boot)
- `dtbo` source and SHA-256: `dtbo.img`, 1 115 448 bytes, SHA-256 `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` (unchanged copy)
- Logical partitions in `super.img`: five partitions in `group_basic`; `system` 7 374 635 008 B, `system_ext` 357 564 416 B, `product` 399 507 456 B, `vendor` 1 235 238 912 B, `odm` 1 048 576 B. Device `super` 9 437 184 000 B, group maximum 9,432,989,696 B, `super.img` 9 437 184 000 B.
- HIDL/AIDL libraries added to `system`: 48 client libraries (45 arm64 in `/system/lib64`, 3 arm in `/system/lib`), listed in `reports/hidl-closure.md` and `work/out/publish/libs48.tsv`
- `sk_dup` fix in `vendor`: `vendor.img` 1 234 194 432 bytes, SHA-256 `c9b92277eeddb1b9ba6fd1f59a4f5ad4a1b7eb1c13c99f1444271530f639383e`; added `vendor/lib64/libsk_dup_compat.so` (3512 bytes, SHA-256 `53fa8ff33ff6546879be0b02ce51a966b8561234f46b66e133b42ea46b9283e2`); `vendor/lib64/libucsengine.so` unchanged (original SHA-256 `b9cc1c308003621520cd085057ecb8fd54cdc91601c0f2217fd2b7649de93dc5`); patched `vendor/bin/hw/wpa_supplicant` (2 976 200 -> 3 073 673 bytes, SHA-256 `6678615802bea91b4baaf5a183df0fa0916d0de326c1cc42f072709f92020d39`) with direct `DT_NEEDED libsk_dup_compat.so`; closure `wpa_supplicant -> libsk_dup_compat.so -> /system/lib64/libcrypto.so` (`OPENSSL_sk_dup`); 24/24 direct NEEDED resolved
- Removed packages or components: none added or removed in this rebuild; `vendor_dlkm` is not in the table

## Zip contents

| Entry | Size (bytes) | SHA-256 |
|---|---:|---|
| `super.img` | 9 437 184 000 | `c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d` |
| `boot.img` | 44 883 968 | `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a` |
| `dtbo.img` | 1 115 448 | `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` |
| `META-INF/com/google/android/update-binary` | 8 735 | `0c23c8e2a4ce567792a60f9ab977e78110bfa7cb6495369f56e0036dc46e40d5` |
| `META-INF/com/google/android/updater-script` | 3 931 | `fae8ef212f0ec2d888e940b2022d35f16418506708fcc73d1064359358b47524` |
| `install-logical.sh` | 16 675 | `52fb3e74be3abaaa64d1ecec7d1e541c15b9ee41429a4ca39fbb76ccc40fec6b` |
| `check-super.sh` | 10 709 | `07fa370119c4e7cca75830359e47509cdc5f0eec779cf581bb2fd25e89cbef9b` |
| `images.sha256` | 257 | `5480a33f42bc6f663f460a7f9122695fef0adfbef452b5f4222540b98cf7e492` |
| `FLASH-INFO.txt` | 2 019 | `abe8ba13d6c404754d2959c89706b5e3ce444168946d6e8dd0f47196499d20ec` |

`FLASH-INFO.txt` starts with:

```text
FORMAT=1
VERSION=v10
SUPER_PARTITION=9437184000
SUPER_IMAGE=9437184000
GROUP_NAME=group_basic
GROUP_MAX=<liblp group maximum: 9,432,989,696>
PARTITION_COUNT=5
PARTITION system 7374635008
PARTITION system_ext 357564416
PARTITION product 399507456
PARTITION vendor 1235238912
PARTITION odm 1048576
```

## What is not in the zip

The zip does not contain images for `vbmeta`, `metadata`, `userdata`, `bootloader`, `recovery`, `modem`, `misc`, `persist`, `EFS` or `param`. It does not write those partitions.

## Install in TWRP

See [docs/INSTALL.md](../docs/INSTALL.md) for the full guide with recovery steps and [docs/FLASH-PLAN.md](../docs/FLASH-PLAN.md) for the boot-fix details. The short procedure is:

1. Check the file size, SHA-256 and MD5 against the release fields and `docs/ZIP.txt`. Stop if a value is missing or differs.
2. Copy `OriginOS7-S20.zip` to a microSD card or USB stick, or copy it again after `Format Data`. Keep a second copy on the PC.
3. Boot TWRP with `Volume Up` and `Power`.
4. Optional: use `Backup` to save `Boot` and `Dtbo` to the microSD card or USB stick.
5. Use `Wipe` > `Format Data`, type `yes` and confirm. Wait for `Done`. Format Data erases internal storage, so keep the zip on the microSD card or USB stick, or copy it again after this step.
6. Use `Install`, select `OriginOS7-S20.zip`, then swipe to confirm.
7. Check the log. The installer must accept `SM-G980F` or `SM-G981B`, back up `boot` and `dtbo`, pass `check-super.sh`, write `super.img`, read it back, write `boot.img` and `dtbo.img`, and read both back. Stop on any `REFUSED` line.
8. Use `Reboot` > `System`.

## Checks before publication

The 5.8 GiB zip was never written locally (3.3 GiB free on the project disk), so its checks were replayed in streaming directly against the GoFile copy and on a sparse mirror:

- **Streaming re-read from GoFile:** size 5 815 333 069 and Content-Range OK; full-zip SHA-256 `5c5a87a3...` and MD5 `f6ffdc1b...` OK; 13 entries with names, ZIP64 offsets/sizes/CRC, local headers OK; CRC and decompressed SHA-256 of every entry OK.
- **Unchanged entries equal v9:** `super.img` 9 437 184 000 B SHA-256 `c56e22a0...` CRC `0a7d2e80`, `dtbo.img` 1 115 448 B SHA-256 `7200573f...` CRC `7acf8e68`, `updater-script` `fae8ef21...`, directories. `boot.img` == `89fbedd6...`. Small files == repository: `update-binary` `0c23c8e2...`, `install-logical.sh` `52fb3e74...`, `check-super.sh` `07fa3701...` with `EXPECTED=9437184000`, `images.sha256` `5480a33f...`, `FLASH-INFO.txt` `abe8ba13...`. `sh -n` passed for both shell scripts.
- **Preflight controls run:** `check_table` (liblp metadata of the 16 MiB `super.img` prefix: five partitions in `group_basic`, group maximum 9,432,989,696 B, 64.00 MiB tail margin), `check_boot` (header v2, fstab, EROFS kernel cmdline) and `check_installer` (FLASH-INFO etc.) all **PASS**. `lpdump` is absent; the Python liblp fallback was used.
- **Central directory:** parsed with `zipfile` and `unzip -l` on a sparse mirror of the exact layout: 13 entries, readable.
- **Not run this turn:** `audit-zip.sh --deep`, `tools/release/verify-zip.sh`, `verify-release.sh` on the full local zip (disk too small; `fsck.erofs` absent), `zip -T` on the full remote file, preflight `check_content`/`check_libs` (need full EROFS trees), EROFS re-extraction of `system`/`vendor`. The large partition payloads are the v9 bytes, whose hashes match; earlier v9 audit and `verify-release.sh` results remain recorded in the v9 release notes and reports, not re-measured here.
- **Documentation controls:** `check-sizes.sh` (without zip), `check-route.sh`, `check-third-party.sh` and local Markdown links run after the docs update.
- **GoFile:** one-file upload accepted by the API with matching size and MD5; the page copy was re-read in full and compared with the streaming build hash.

## Known gaps

- No measurement on a phone for boot after the non-SAR root-switch fix, display, touch, Wi-Fi, Bluetooth, mobile data, calls, sound, cameras or fingerprint. The ROM has never booted on an S20 and has not been tested at runtime. The boot fix is supported by the pstore trace, the ramdisk/header comparison and static checks, not by a boot on a phone.
- The red `Entering fastboot mode` screen on this bootloader still needs a phone check; it is not an AVB refusal.
- Fill the result table in [docs/TESTING.md](../docs/TESTING.md) only after a real first boot. Report only what you see work.
