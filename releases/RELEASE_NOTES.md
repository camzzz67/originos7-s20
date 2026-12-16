# Origin OS 7 for S20 — v9 release notes

**State: published as v9.** All values come from the measured build output, `FLASH-INFO.txt` and the publication report. The older `v6`, `v7` and `v8` tags and releases are unchanged and are not deleted; v6 carries the old installer and must not be flashed with this guide. **v9 replaces the v8 zip: v8 attached the `sk_dup` shim to the wrong object (`libucsengine.so`); v9 attaches it directly to `wpa_supplicant` and restores `libucsengine.so` to its original bytes.**

The same release fields are on [docs/DOWNLOAD.md](../docs/DOWNLOAD.md). The checks to run before publication are in [docs/PUBLISH-CHECKLIST.md](../docs/PUBLISH-CHECKLIST.md).

## Release fields

- Version and tag: **v9**
- Release date: **2026-12-16**
- GoFile link: <https://gofile.io/d/jbwyfjgu>
- Total size: 5 815 308 933 bytes (5.42 GiB)
- SHA-256: `000a4b75645783ced8c206dfe30ec6e2cc4a3f3a6c55a872f47552ac90de35aa`
- MD5: `5de04a10b0489b42bfe3e1628f861a2f`

The ROM is one zip named `OriginOS7-S20.zip`. A zip under 2 GiB is a release asset. A larger zip is served by the GoFile link and is not split into parts. Compare the SHA-256 with the line of `sha256.txt` that names `OriginOS7-S20.zip` when that file is present. Root methods: [docs/ROOT.md](../docs/ROOT.md).

The zip was rebuilt with `ci/build12.sh` from the repository installer scripts (`assets/update-binary`, `assets/install-logical.sh`, `assets/check-super.sh`) and a `FORMAT=1` `FLASH-INFO.txt` generated from the real liblp table. The `super.img` was rebuilt (SHA-256 `c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d`) because `vendor` changed to attach the `sk_dup` shim directly to `wpa_supplicant` and to correct `FLASH-INFO.txt`; `boot.img` and `dtbo.img` were copied unchanged; the liblp table and partition sizes are unchanged.

## ROM contents

- Base firmware and source device: Samsung Galaxy S20 `x1s` (Exynos 990, SM-G980F/SM-G981B), factory vendor/odm from firmware `G981BXXHYB1` (CSC `BOG`); system port from vivo X500 `PD2609`
- Port payload and source build: vivo OriginOS 7, Android 17, source build `17.0.14.9.W10.V000L1`
- Kernel image and SHA-256: `boot.img`, 44 861 440 bytes, SHA-256 `d33f057d5b65a7847910540351011340e13c41c60ba2a28133777aaa62499c8d` (unchanged copy)
- `dtbo` source and SHA-256: `dtbo.img`, 1 115 448 bytes, SHA-256 `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` (unchanged copy)
- Logical partitions in `super.img`: five partitions in `group_basic`; `system` 7 374 635 008 B, `system_ext` 357 564 416 B, `product` 399 507 456 B, `vendor` 1 235 238 912 B, `odm` 1 048 576 B. Device `super` 9 437 184 000 B, group maximum 9,432,989,696 B, `super.img` 9 437 184 000 B.
- HIDL/AIDL libraries added to `system`: 48 client libraries (45 arm64 in `/system/lib64`, 3 arm in `/system/lib`), listed in `reports/hidl-closure.md` and `work/out/publish/libs48.tsv`
- Removed packages or components: none added or removed in this rebuild; `vendor_dlkm` is not in the table
- `sk_dup` fix in `vendor`: `vendor.img` 1 234 194 432 bytes, SHA-256 `c9b92277eeddb1b9ba6fd1f59a4f5ad4a1b7eb1c13c99f1444271530f639383e`; added `vendor/lib64/libsk_dup_compat.so` (3512 bytes, SHA-256 `53fa8ff33ff6546879be0b02ce51a966b8561234f46b66e133b42ea46b9283e2`); `vendor/lib64/libucsengine.so` unchanged (original SHA-256 `b9cc1c308003621520cd085057ecb8fd54cdc91601c0f2217fd2b7649de93dc5`); patched `vendor/bin/hw/wpa_supplicant` (2 976 200 -> 3 073 673 bytes, SHA-256 `6678615802bea91b4baaf5a183df0fa0916d0de326c1cc42f072709f92020d39`) with direct `DT_NEEDED libsk_dup_compat.so`; closure `wpa_supplicant -> libsk_dup_compat.so -> /system/lib64/libcrypto.so` (`OPENSSL_sk_dup`); 24/24 direct NEEDED resolved; `FLASH-INFO.txt` corrected (no microSD/USB backup copy claim)

Branding: `Origin OS 7 for x1s by tt:@flobrg59`.

## What is in the zip

| Entry | Role | Size (bytes) | SHA-256 |
|---|---|---:|---|
| `super.img` | Whole `super` partition image with its liblp table | 9 437 184 000 | `c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d` |
| `boot.img` | Kernel and ramdisk for the `boot` partition | 44 861 440 | `d33f057d5b65a7847910540351011340e13c41c60ba2a28133777aaa62499c8d` |
| `dtbo.img` | Device tree overlay for the `dtbo` partition | 1 115 448 | `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` |
| `META-INF/com/google/android/update-binary` | Shell installer entry point | 8 380 | `e2feb4d788f130934cf5d7047976372b086a9715cc85f1eee7b0fbfe4d08cd36` |
| `META-INF/com/google/android/updater-script` | Installer metadata file | 3 931 | `fae8ef212f0ec2d888e940b2022d35f16418506708fcc73d1064359358b47524` |
| `install-logical.sh` | Writes `super.img`, then `boot` and `dtbo` | 15 995 | `3ae02628b0866e38826d2d984a477d61f02ca5002fa90d26208db73d3d30ffe1` |
| `check-super.sh` | Checks the real `super` partition size before a write | 10 187 | `2c578d72cd454761827de00edfde4a326e31c97fe8f3d2c79afbf0a007d7fb32` |
| `images.sha256` | Size and SHA-256 of the images in the zip | 257 | `4521414715c6a4991949e47872b9e62a76d54d3afae459c0d682f02b15ce0132` |
| `FLASH-INFO.txt` | Readable sizes, partition table and warnings | 2 017 | `62ae3c9c7accf7f081c38d90284f82215bcdd6de88146f577aa93704c96dd1c1` |

`FLASH-INFO.txt` starts with:

```text
FORMAT=1
VERSION=v9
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

Run every command in [docs/PUBLISH-CHECKLIST.md](../docs/PUBLISH-CHECKLIST.md) in order. Results for this build:

- Preflight: **`8 PASS, 0 FAIL, 0 SKIP`**, **`VERDICT: PASS`**. Control 8 checks the three installer scripts in the zip against the repository (size and SHA-256, no legacy whitelist) and checks `FLASH-INFO.txt` `FORMAT=1` against the liblp table of the zip `super.img`.
- Zip audit: **`VERDICT: PASS - 35 check(s) passed, 2 warning(s)`**.
- Release verification: `verify-zip.sh` **`VERIFY: PASS`**; `verify-release.sh` on the published GoFile link: **`VERDICT: PASS`** (fsck.erofs 1.8.1 full-image extraction mode; `wpa_supplicant` 24/24 direct NEEDED resolved; `sk_dup` resolved and exported by `libsk_dup_compat.so`; HIDL closure PASS).
- Documentation controls: `check-sizes.sh` 58/0 without zip and 63/0 with zip; `check-route.sh` OK; `check-third-party.sh` OK; local Markdown links 0 broken.
- GoFile: one-file upload with size and MD5 verified by the upload API; the page copy was downloaded and compared with the local zip (size, SHA-256, MD5).

## Known gaps

- No measurement on a phone for boot, display, touch, Wi-Fi, Bluetooth, mobile data, calls, sound, cameras or fingerprint after this build. The ROM has never booted on an S20 and has not been tested at runtime. Fill the result table in [docs/TESTING.md](../docs/TESTING.md) only after a real first boot.
- Report only what you see work.
