# Download OriginOS 7 for the S20

This page records the published **v7** release. All fields come from the measured build output, `FLASH-INFO.txt` and the publication report; no value is copied from an older release.

The release record is [docs/ZIP.txt](ZIP.txt) and the publication checks are in [PUBLISH-CHECKLIST.md](PUBLISH-CHECKLIST.md).

## 0. Single link

Repository: <https://github.com/camzzz67/originos7-s20>. Repository releases carry the base (`base-v1.0.0`), the `super` table (`restore-v1.0.0`), the kernel (`kernel-boot`) and CI reports (`ci-report`), not the ROM. The ROM zip is published as one file on GoFile, at the link in section 0b.

## 0b. Published release fields (v7)

`tools/release/update-docs.sh` rewrites the link, total size and SHA256 lines at build time. The MD5 line is filled from the same measured file. These fields describe the exact zip published as v7, not an earlier build. The older v6 release is kept unchanged and carries the old installer; do not flash v6.

- Link : <https://gofile.io/d/yqkvIxkx>
- Taille totale : 5 815 308 406 bytes (5.42 GiB)
- SHA256 : `e1fc54a064222a69b9ae40e48b4fff73371ef66188066decb4dc3d274ed1d3ed`
- MD5 : `b8bcb03c02d8f90acb9ad5a2617f06a7`

The zip was rebuilt with `ci/build12.sh` from the existing `super.img` (unchanged, SHA-256 `87ae12694f814a580f8e4bcf40bf3f4b571709224a2d6045deef8d31363a39da`), unchanged `boot.img` and `dtbo.img`, the repository installer scripts (`assets/update-binary`, `assets/install-logical.sh`, `assets/check-super.sh`) and a `FORMAT=1` `FLASH-INFO.txt` generated from the real liblp table. No ROM file was added or removed.

## 0c. Contents of the ROM

- Version and tag: **v7**, `FORMAT=1`
- Base firmware and source device: Samsung Galaxy S20 `x1s` (Exynos 990, SM-G980F/SM-G981B), factory vendor/odm from firmware `G981BXXHYB1` (CSC `BOG`); system port from vivo X500 `PD2609`
- Port payload and source build: vivo OriginOS 7, Android 17, source build `17.0.14.9.W10.V000L1`
- Kernel image and SHA256: `boot.img`, 44 861 440 bytes, SHA-256 `d33f057d5b65a7847910540351011340e13c41c60ba2a28133777aaa62499c8d` (unchanged copy)
- `dtbo` source and SHA256: `dtbo.img`, 1 115 448 bytes, SHA-256 `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` (unchanged copy)
- Logical partitions in `super.img`: five partitions in `group_basic`; `system` 7 374 635 008 B, `system_ext` 357 564 416 B, `product` 399 507 456 B, `vendor` 1 235 238 912 B, `odm` 1 048 576 B. Device `super` 9 437 184 000 B, group maximum 9,432,989,696 B, `super.img` 9 437 184 000 B.
- HIDL/AIDL libraries added to `system`: 48 client libraries (45 arm64 in `/system/lib64`, 3 arm in `/system/lib`), listed in `reports/hidl-closure.md` and `work/out/publish/libs48.tsv`
- Removed packages or components: none added or removed in this rebuild; `vendor_dlkm` is not in the table
- Known gaps and untested functions: the ROM has never booted on an S20 and has not been tested at runtime; boot, display, touch, Wi-Fi, Bluetooth, mobile data, calls, sound, cameras and fingerprint are unverified

## 0d. What the zip contains and what it does not contain

Measured from `unzip -l` and the zip bytes. Every entry is present and its SHA-256 matches `images.sha256` or the repository script.

| Entry | Role | Size (bytes) | SHA-256 |
|---|---|---:|---|
| `super.img` | Whole `super` partition image with its liblp table | 9 437 184 000 | `87ae12694f814a580f8e4bcf40bf3f4b571709224a2d6045deef8d31363a39da` |
| `boot.img` | Kernel and ramdisk for the `boot` partition | 44 861 440 | `d33f057d5b65a7847910540351011340e13c41c60ba2a28133777aaa62499c8d` |
| `dtbo.img` | Device tree overlay for the `dtbo` partition | 1 115 448 | `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` |
| `META-INF/com/google/android/update-binary` | Shell installer entry point | 8 380 | `e2feb4d788f130934cf5d7047976372b086a9715cc85f1eee7b0fbfe4d08cd36` |
| `META-INF/com/google/android/updater-script` | Installer metadata file | 3 931 | `fae8ef212f0ec2d888e940b2022d35f16418506708fcc73d1064359358b47524` |
| `install-logical.sh` | Writes `super.img`, then `boot` and `dtbo` | 15 995 | `3ae02628b0866e38826d2d984a477d61f02ca5002fa90d26208db73d3d30ffe1` |
| `check-super.sh` | Checks the real `super` partition size before a write | 10 187 | `2c578d72cd454761827de00edfde4a326e31c97fe8f3d2c79afbf0a007d7fb32` |
| `images.sha256` | Size and SHA-256 of the images in the zip | 257 | `51a3fdcdaccb0b5f29d6eaa14982b4314a2d405257bb0d19ea59878cb04120cb` |
| `FLASH-INFO.txt` | Readable sizes, partition table and warnings | 2 058 | `a1fda90954a2f2667537d2a0d3dea0545d0ab742d9367b8aa9a39c153fcb4ebe` |

The zip does not contain images for `vbmeta`, `metadata`, `userdata`, `bootloader`, `recovery`, `modem`, `misc`, `persist`, `EFS` or `param`. It does not write those partitions.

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

## 5. Published checks (v7)

- Preflight strict: `8 PASS, 0 FAIL, 0 SKIP`, `VERDICT: PASS` (control 8 rejects stale installer scripts; no legacy hash whitelist)
- Zip audit `--deep`: `VERDICT: PASS - 35 check(s) passed, 2 warning(s)`
- Documentation sizes: `58 passed, 0 failed` without zip; `63 passed, 0 failed` with the zip
- Documentation route and third-party checks: OK
- Release verification: `VERIFY: PASS`
- GoFile: uploaded as one file; the page copy was downloaded and compared with the local zip (size, SHA-256, MD5)
