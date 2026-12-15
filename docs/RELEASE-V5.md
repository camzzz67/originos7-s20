# Release v5: the zip with our own installer

This page records one file: the zip of 2026-12-15 that ships `assets/update-binary`
in place of the ArtisanROM installer. It carries no promise about a phone.

Release page: <https://github.com/camzzz67/originos7-s20/releases/tag/v5>

## 1. The file

| | |
|---|---|
| Name | `OriginOS7-S20.zip` |
| Size | 7 459 471 036 bytes (6.95 GiB) |
| SHA256 | `68f08e2df380d9497f41a894a533e65007edb96a5277f3c16a9e56ae2021eee5` |
| MD5 | `a5e5a0dfaa785c3603971845c696a817` |
| Link | <https://gofile.io/d/L7BmcX4S> |

The file is over 2 GiB, so it is not a GitHub release asset. The release page
carries the link, the SHA256 and the MD5, and eight small assets:
`sha256.txt`, `sizes.txt`, `boot-stock.img` (44 994 560 bytes, `a2b42d10...`),
`boot-magisk-v31.1.img` (45 051 904 bytes,
`6bd7d705b85e629329bbc0f72f793ca2eaa9f54253b3110b5fe0fe2bf588b4b4`) and the
four manager APKs (`Magisk-v31.1.apk`, `KernelSU_Next_v3.4.2_33355-release.apk`,
`ReSukiSU_v4.2.0-rc3_35171-arm64-v8a-release.apk`,
`APatch_11307_6ccd02f_HEAD-release-signed.apk`).

## 2. What is inside

The zip holds 13 entries, 9 436 063 096 bytes uncompressed:

| Entry | Bytes |
|---|---|
| `super.img` | 9 382 658 048 |
| `boot.img` | 44 994 560 |
| `dtbo.img` | 8 388 608 |
| `install-logical.sh` | 8 587 |
| `check-super.sh` | 1 356 |
| `images.sha256` | 305 |
| `FLASH-INFO.txt` | 1 567 |
| `META-INF/com/google/android/update-binary` | 6 134 |
| `META-INF/com/google/android/updater-script` | 3 931 |

The three images and the partitions of `super.img`:

| Image | Bytes | SHA256 |
|---|---|---|
| `super.img` (zip) | 9 382 658 048 | `46e9bc48011ad6f6e839ea15409b5f021613409ed4ff7b9255010771244592dc` |
| `boot.img` (zip) | 44 994 560 | `a2b42d10a308cd720b14b54949575ddb5e9dd786a05e38f81a873e28bf1e24ff` |
| `dtbo.img` (zip) | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` |
| `system` (in super) | 6 886 363 136 | `90b4d01221f644de65342da4fdd92a06f6b220261748260efb527903b0354342` |
| `system_ext` (in super) | 351 412 224 | `290db5f7a224534210a5deee335b4d7e56d6779e9be479023c33bbe0986b6e18` |
| `product` (in super) | 588 525 568 | `e99390617af8b61d981f5a546a3b7890cf95ddf3b71b5c9ae548ccee7ccba49f` |
| `vendor` (in super) | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` |
| `odm` (in super) | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` |
| `vendor_dlkm` (in super) | 4 096 | `eb24d0dbbb8854c938f35aa02192cf14f2d2f95d8972cd5243050a5433c6c3ca` |

`super.img` has 52 MiB free on the 9 437 184 000-byte partition. The installer
writes the six logical partitions through `/dev/block/mapper/`, then `boot` and
`dtbo`, after saving both to `/sdcard/OriginOS7-backup/`.

## 3. What changed since v4

- The installer of the zip is now `assets/update-binary`: 6 134 bytes, first
  line `#!/sbin/sh`, a shell script that calls `install-logical.sh` and writes
  `super.img` to the super partition in one pass from the zip. `ci/build12.sh`
  takes it from `assets/update-binary`, runs `chmod 0755` and `sh -n` on it, and
  no longer reads the ArtisanROM zip.
- v4 carried the ArtisanROM edify `update-binary` (9 140 bytes), which
  decompresses the whole zip in `/tmp` and fails on `super.img` (9 382 658 048
  bytes) with `unzip: failed to extract super.img: I/O error`. Nothing was
  written. The v4 release stays in place; see [DEFECT-V4-INSTALLER.md](DEFECT-V4-INSTALLER.md).
- The zip went from 7 459 472 349 to 7 459 471 036 bytes. The images were
  rebuilt from the same sources: sizes and boot are unchanged (`a2b42d10...`),
  `dtbo.img` is unchanged (`fe86294d...`), `vendor` and `odm` are the factory
  images, and the SHA256 of `super.img` and of the rebuilt partitions differ
  from v4 (system `90b4d012...`, system_ext `290db5f7...`, product
  `e9939061...`, vendor_dlkm `eb24d0db...`).
- The release holds the same eight files as v4: `sha256.txt`, `sizes.txt`,
  `boot-stock.img`, `boot-magisk-v31.1.img` and the four manager APKs.

## 4. What was checked

- Build before the zip was written (`ci/build12.sh`): `update-binary` 6 134
  bytes, first line `#!/sbin/sh`, calls `install-logical.sh`, under 10 000
  bytes, `sh -n` passes; `updater-script` has no `package_extract_file` for
  `super.img`.
- `bash tools/verify/check-zip.sh`: `ZIP: OK`, 8 sections. Section 8 checks
  the installer read from the zip: `update-binary` starts with `#!/sbin/sh`,
  calls `install-logical.sh`, is 6 134 bytes (under 10 000), and
  `updater-script` has no `package_extract_file` for `super.img`. Section 7
  reads the six logical partitions of `super.img`; section 5 reads the pinned
  boot `a2b42d10...`; sections 2 and 4 read `30.0.cil` and the VNDK 30 apex
  from `system.img` with `dump.erofs`.
- `python3 tools/verify/check-boot-edit.py`: `BOOT EDIT: OK`. Source boot
  `3521f615...`, zip boot `a2b42d10...`, only `fstab.exynos990` and
  `prop.default` changed, rebuilt SHA256 matches.
- `bash tools/audit/audit-zip.sh --deep`: `VERDICT: PASS - 36 check(s) passed,
  2 warning(s)`.
- `bash tools/preflight/preflight.sh`: `PRÊT À FLASHER`, 20 PASS, 0 FAIL,
  4 WARN (C07, C08, C12, C05, non-blocking). C14, C15 and C16 PASS.
- `bash tools/release/verify-zip.sh`: `VERIFY: PASS`. It also prints the four
  installer checks: `update-binary` starts with `#!/sbin/sh`, calls
  `install-logical.sh`, is 6 134 bytes under 10 000, and `updater-script` has
  no `package_extract_file` for `super.img`.
- Gofile: the upload response gives the same MD5 `a5e5a0df...` and the same
  size 7 459 471 036 as the local zip; the page answers HTTP 200.
- `bash tools/release/check-release.sh --link .../releases/tag/v5`: `CHECK: OK`
  for all eight assets.

## 5. What was not checked

- No phone was used. Nothing on this page says that the ROM boots, that the
  display turns on or that a flash succeeds.
- The zip was not downloaded again from gofile and hashed end to end in this
  release check: the upload API checked its MD5 and size against the local
  file, and the page was read (HTTP 200). The SHA256 above is the local zip.
- The radio: the factory vendor has no `rild` (`C12`, non-blocking).

## 6. How to check it yourself

```sh
sha256sum OriginOS7-S20.zip          # 68f08e2d...
md5sum OriginOS7-S20.zip             # a5e5a0df...
curl -fsSL https://github.com/camzzz67/originos7-s20/releases/download/v5/sha256.txt
sh tools/docs/check-sizes.sh OriginOS7-S20.zip
bash tools/verify/check-zip.sh OriginOS7-S20.zip --system-img system.img
```

The full build report is `reports/last-run.md` of run 49597013066 (run 26).
The installer defect and its fix are in [DEFECT-V4-INSTALLER.md](DEFECT-V4-INSTALLER.md).
