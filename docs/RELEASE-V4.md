# Release v4: the zip published from the green run

This page records one file: the zip of 2026-12-15 that carries the build boot
image and the rebuilt `super.img`. It carries no promise about a phone.

**Defect:** this zip cannot install. It carries the ArtisanROM edify
`update-binary` instead of our shell installer, so TWRP fails in `/tmp` with
`unzip: failed to extract super.img: I/O error`. Nothing was written. See
[DEFECT-V4-INSTALLER.md](DEFECT-V4-INSTALLER.md). The release stays in place;
the fix ships in v5.

Release page: <https://github.com/camzzz67/originos7-s20/releases/tag/v4>

## 1. The file

| | |
|---|---|
| Name | `OriginOS7-S20.zip` |
| Size | 7 459 472 349 bytes (6.95 GiB) |
| SHA256 | `08ff3bd76917cf9ba0632281da4271fbec96dd0b0ce625bb9a0242cec35283cc` |
| MD5 | `d57533ccc507f7793d268d3b59255720` |
| Link | <https://gofile.io/d/Al1asg9Z> |

The file is over 2 GiB, so it is not a GitHub release asset. The release page
carries the link, the SHA256 and the MD5, and the small files of the release
(`sha256.txt`, `sizes.txt`, `boot-stock.img`, `boot-magisk-v31.1.img`, the four
manager APKs).

## 2. What is inside

The zip holds 13 entries, 9 436 066 102 bytes uncompressed:

| Entry | Bytes |
|---|---|
| `super.img` | 9 382 658 048 |
| `boot.img` | 44 994 560 |
| `dtbo.img` | 8 388 608 |
| `install-logical.sh` | 8 587 |
| `check-super.sh` | 1 356 |
| `images.sha256` | 305 |
| `FLASH-INFO.txt` | 1 567 |
| `META-INF/com/google/android/update-binary` | 9 140 |
| `META-INF/com/google/android/updater-script` | 3 931 |

The three images and the partitions of `super.img`:

| Image | Bytes | SHA256 |
|---|---|---|
| `super.img` (zip) | 9 382 658 048 | `e83589b14fc52ddd670522cc5b645d667769eec28c49807b2d08930e72f124e2` |
| `boot.img` (zip) | 44 994 560 | `a2b42d10a308cd720b14b54949575ddb5e9dd786a05e38f81a873e28bf1e24ff` |
| `dtbo.img` (zip) | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` |
| `system` (in super) | 6 886 363 136 | `53da9318350fa277e3c9da31230fade9f71360ae55c165a2398c0ca9321d8134` |
| `system_ext` (in super) | 351 412 224 | `0958be6c6e0fd72ae56393741a35d5f924b7d3b5546a69bca34529f56c61560c` |
| `product` (in super) | 588 525 568 | `28b3fb298511b7f1f001ca17f6a252aef3aab4b60322e12b92dc6a48bd4b963f` |
| `vendor` (in super) | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` |
| `odm` (in super) | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` |
| `vendor_dlkm` (in super) | 4 096 | `62fb958801f1379afbc2c1c3de7e676f01428de0fbb7ecc8f9f1c24d0e70f97e` |

`super.img` has 52 MiB free on the 9 437 184 000-byte partition. The installer
writes the six logical partitions through `/dev/block/mapper/`, then `boot` and
`dtbo`, after saving both to `/sdcard/OriginOS7-backup/`.

## 3. What changed since v3

- The zip went from 9 436 060 681 bytes to 7 459 472 349 bytes. `super.img`
  was rebuilt: `system` went from 5 524 684 800 to 6 886 363 136 bytes and
  carries the SELinux mapping `30.0.cil` and `30.0.compat.cil` and the VNDK 30
  apex, all read back from the packed image.
- `boot.img` went from `3521f615...` to `a2b42d10...` (same 44 994 560 bytes).
  It is the kernel boot of `kernel/boot-source-pinned.txt` with the ramdisk
  edit of `hw/boot/05-ramdisk-fstab.sh`: only `fstab.exynos990` and
  `prop.default` changed; `kernel`, `second`, `recovery_dtbo` and `dtb` are
  byte for byte the source boot. `kernel/boot-pinned.txt` is `a2b42d10...`.
  Control 5b (`tools/verify/check-boot-edit.py`) proves the diff and rebuilds
  the same SHA256 from the source boot.
- `vendor` and `odm` are the factory `x1s` images, unchanged.
  `dtbo.img` is unchanged (`fe86294d...`).
- The release holds eight files: `sha256.txt` (the zip and six assets),
  `sizes.txt`, `boot-stock.img` (`a2b42d10...`), `boot-magisk-v31.1.img`
  (`6bd7d705b85e629329bbc0f72f793ca2eaa9f54253b3110b5fe0fe2bf588b4b4`, 45 051 904
  bytes) and four manager APKs: `Magisk-v31.1.apk`, `KernelSU_Next_v3.4.2_33355-release.apk`,
  `ReSukiSU_v4.2.0-rc3_35171-arm64-v8a-release.apk`, `APatch_11307_6ccd02f_HEAD-release-signed.apk`.

## 4. What was checked

- `bash tools/verify/check-zip.sh`: `ZIP: OK`, 7 sections. `super.img` holds
  the six logical partitions, the boot pin is `a2b42d10...`, and
  `/etc/selinux/mapping/30.0.cil` and `/apex/com.android.vndk.v30.apex` were
  read from `system.img` with `dump.erofs`.
- `python3 tools/verify/check-boot-edit.py`: `BOOT EDIT: OK`. Source boot
  `3521f615...`, zip boot `a2b42d10...`, kernel/second/recovery_dtbo/dtb
  identical, 13 ramdisk entries in the same order with 11 byte-identical, only
  `fstab.exynos990` and `prop.default` changed, rebuilt SHA256 matches.
- `bash tools/audit/audit-zip.sh --deep`: `VERDICT: PASS - 36 check(s) passed,
  2 warning(s)`.
- `bash tools/preflight/preflight.sh`: `PRÊT À FLASHER`, 20 PASS, 0 FAIL,
  4 WARN (C07, C08, C12, C05, all non-blocking). C14 PASS (both mapping files
  in the packed image, sha256 for sha256), C15 PASS (VNDK 30 apex in the
  packed image), C16 PASS (the boot fstab mounts `system_ext` and `product` in
  `nofail`, first stage).
- `bash tools/release/verify-zip.sh`: `VERIFY: PASS` against `docs/ZIP.txt`.
- Gofile: the upload response gives the same MD5 `d57533cc...` and the same
  size 7 459 472 349 as the local zip; the page answers HTTP 200.
- `bash tools/release/check-release.sh --link .../releases/tag/v4`: `CHECK: OK`
  for all eight assets (listed in `sha256.txt`, sizes agree with `sizes.txt`,
  server digests match, ranged reads work).

## 5. What was not checked

- No phone was used. Nothing on this page says that the ROM boots, that the
  display turns on or that a flash succeeds.
- The zip was not downloaded again from gofile and hashed end to end in this
  release check: the upload API checked its MD5 and size against the local
  file, and the page was read (HTTP 200). The SHA256 above is the local zip.
- The radio: the factory vendor has no `rild` (`C12`, non-blocking).

## 6. How to check it yourself

```sh
sha256sum OriginOS7-S20.zip          # 08ff3bd7...
md5sum OriginOS7-S20.zip             # d57533cc...
curl -fsSL https://github.com/camzzz67/originos7-s20/releases/download/v4/sha256.txt
sh tools/docs/check-sizes.sh OriginOS7-S20.zip
bash tools/verify/check-zip.sh OriginOS7-S20.zip --system-img system.img
```

The full build report is `reports/last-run.md` of run 24 (build check) and run
25 (publish). The build record is [BUILD-REPRODUCIBILITY.md](BUILD-REPRODUCIBILITY.md).
