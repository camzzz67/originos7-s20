# Build log

Dated build record. Values and hashes are preserved as measured. Tool notes remain in French.

## 14 December 2026 — C02 withdrawn; level-4 matrix carries its level

`preflight` no longer has a control on `target-level`. A vendor at level 4 boots: the reference `y2s` does so with a system that has no level-4 matrix (`docs/STOCK-VENDOR-X1S.md` section 5). The message `Cannot find framework matrix at FCM version 4` comes from `checkDeprecation()`, which keeps only matrices whose level equals the vendor level (`VintfObject.cpp:1009`); an empty `level` is filled later inside `combine()` (`CompatibilityMatrix.cpp:348`).

`hw/vintf/compatibility_matrix.4.xml` had no `level` attribute, so that check never saw it. It now declares `level="4"` and no `<hal>`. `ci/portprops.sh` refuses the file when the attribute is absent or different. The preflight fixtures carry `target-level="4"` in the good zip and in the tree, so a control that gates on the level shows up.

## 13 December 2026 — Run 49100078247: 18 PASS, 2 FAIL, 4 WARN

| Control | Verdict | Reason |
|---|---|---|
| Z08 | FAIL | Preflight hashed the wrong bytes for `system`, `system_ext`, `product` and `odm` |
| C03 | FAIL | `vendor/build.prop` had no `ro.vendor.api_level` |
| C04 | PASS | Flat tree fixed it: `work/ptree` |
| C05, C07, C08, C12 | WARN | See below |

Audit: `VERDICT: PASS - 35 check(s) passed, 6 warning(s)`.

### Z08: reader wrong, image correct

Reading each partition at the offset `lpmake` uses gave the hash in `images.sha256` for all five partitions.

Cause: `LpMetadataExtent` is packed (`metadata_format.h`):

```
0: u64 num_sectors   8: u32 target_type   12: u64 target_data   20: u32 target_source
```

`parse_metadata()` read `target_data` at offset **16**, which is `target_source` plus the next entry. Every `start` came out 0, so the scan hashed the first bytes of `super.img` for four partitions.

Fix: read at offset 12. Checked on a real `super.img` made by `lpmake` 10.0.0 in this workspace: `system` start 1 048 576, `system_ext` 9 437 184, `product` 10 485 760, `vendor` 13 631 488, `odm` 15 728 640; each partition's bytes match its file.

The fixtures wrote the same padded, wrong layout, so `selftest.sh` agreed with the bug. Fixed in `make-fixtures.py`, with a new case "extent layout" that hashes bytes at the start the reader found and compares them with the fixture. `bash tools/preflight/selftest.sh` → 17 ok, 0 failed.

### Apps the owner wants

`ci/build9.sh` removed `BBKAppStore` and `VivoThemeRes` after the KEEP list of stages 6 and 7 protected them. It now reads the same KEEP list and no longer names them. `ci/debloat.txt` no longer names `VivoMusic`, `VivoThemes`, `VivoEasyShare`, `VivoAppStore` and `BBKCloud`: stage 4 runs before stage 6, so its list removed them first. `ci/build9.sh` writes `reports/apps.txt`, the list of applications the image carries, and the same lines in the run report.

### APN

`ci/build14.sh` looked for `apns-conf.xml` only in `product/`. The vivo OTA has none there. It now checks `product` and `system`, downloads the LineageOS 22.1 list as base, merges the French blocks and writes `product/etc/apns-conf.xml` before stage 7 rebuilds `product.img`. Measured in this workspace: base 618 652 bytes, output 146 blocks with `mcc="208"`, 20 `FR-` blocks.

Nothing was published: preflight refused.

## 13 December 2026 — Factory vendor and odm restored

The S20+ reference port boots with the factory Samsung Android 11 vendor (`target-level="4"`, 12 HALs all optional, no precompiled policy). The factory `x1s` vendor has the same profile and the same manifest and matrix SHA256 (`docs/STOCK-VENDOR-X1S.md` section 3). "An Android 11 vendor cannot work" was a wrong diagnosis: the EROFS write test of C03 failed, not the vendor.

`vendor` and `odm` are again the factory images of the base zip, byte for byte, with nothing removed.

- `ci/build15.sh` downloads `base-v1.0.0/OriginOS7-base-x1s.zip`, extracts `vendor.img` (1 072 431 104 bytes, SHA256 `1c08aef3…c321a2`) and `odm.img` (540 672 bytes, SHA256 `3036ebe2…c8fdad`), and stops on a byte difference.
- `ci/build16.sh` no longer builds an empty `odm.img` and no longer writes `ro.vendor.api_level`. It now holds the SELinux gate below.
- `ci/vendorprops.sh` is deleted: no EROFS rebuild remains.
- Preflight: C01, C02 and C03 are withdrawn (they named a vendor this port no longer ships), replaced by **C13**: `vendor` and `odm` in the zip must have the SHA256 values of `tools/preflight/stock-images.conf`. The selftest proves the control fires (`17 ok, 0 failed`).
- `hw/boot/05-ramdisk-fstab.sh` writes the two ramdisk changes of the reference: a `system` row in ext4 before the erofs row, `product` in `nofail`, and a `prop.default` with `ro.sf.lcd_density=600`. It rewrites every other cpio entry unchanged and keeps the kernel and dtb byte for byte.

### SELinux gate

`system/etc/selinux/mapping/30.0.cil` is absent from the vivo system (oldest mapping is `31.0.cil`) and from the factory vendor and odm. `build16` stops, names the file, and writes `reports/abort.txt`. The build does not create or copy it; provenance is the SELinux workstream.

## 13 December 2026 — 30.0 mapping in the image; sizes measured

The previous gate stopped `build16` before packing. The mapping is now part of the build.

- `ci/mapping.sh` runs before `ci/build9.sh` (which rebuilds `system.img`). It rebuilds `30.0.cil` from `hw/sepolicy/mapping/30.0.cil.b64` with `unpack.sh`, refuses any SHA256 other than `006abf97…2b58fd` for `30.0.cil` and `b4801a3a…960b77` for `30.0.compat.cil`, installs both with `install-mapping.sh --apply --tree`, and reads them back from the tree. A different byte stops the build.
- Preflight C14 reads the **packed** `system.img` beside the zip with `fsck.erofs --extract --path` and hashes the two files there. The tree is only a fallback; C14 then reports `WARN` and states that the image was not read.
- `ci/measure.sh` writes `reports/measure.txt` after image build: size of each image, sum against the S20 `super` group, 25 largest directories of each partition, what `ci/debloat.txt` removes, and duplicates inside `system`. It cuts nothing.

## 13 December 2026 — VNDK 30 apex, two cuts, three image checks

Without `com.android.vndk.v30.apex`, the factory Android 11 vendor HALs do not load and the screen stays black. The reference port carries the apex in its system image; this build carries it now.

- `ci/vndk.sh` runs `hw/vndk/fetch.sh out/` before `ci/build9.sh`, checks 114 761 728 bytes and SHA256 `af0c5575…6eb97b`, copies the file into `system/apex/` of the tree `build9` packs, and reads it back. Any other byte stops the build.
- Preflight **C15** reads `system/apex/com.android.vndk.v30.apex` from the **packed** image and compares its SHA256. The tree is only a fallback; C15 then reports `WARN`.
- `ci/build9.sh` removes `app/UpnpServer` (46 Mio) and `app/ImageEcoKit` (52 Mio) to offset the 109 Mio the apex adds. No application the owner wants is removed.
- A keep name now protects an application regardless of `CONTENT` (`ci/build6.sh`, `ci/build7.sh`). Before, a build without `.content-build` removed the protected applications.
- `ci/debloat.txt` no longer names `VivoCloudService` and `iMusic`: the owner wants the cloud service and music player.
- `ci/build7.sh` writes `ro.com.google.gmsversion 36.18.00` into `gapps.rc`, the version declared by the vivo GMS apex.
- `ci/images-check.sh` reads three checks: EROFS compression byte at offset 9296 (0 or 1 only; Artisan kernel 4.19 reads nothing else), `odm` precompiled policy hash against the system one (verdict, no change), and fstab and `prop.default` inside `boot.img` (`product nofail`, `ro.sf.lcd_density=600`).
- The workflow writes the real zip size and SHA256 into `docs/INSTALL.md`, `docs/TESTING.md` and `docs/DOWNLOAD.md` before publishing. `tools/release/verify-zip.sh` compares the zip with them and refused the previous build for that reason alone.

## 13 December 2026 — Logical installer and Play Store allowlist

**Superseded.** This entry records the per-image route of that day. The installer now writes `super.img` in one pass, table included, then `boot`, then `dtbo`. The lines below record the 2026-12-13 build.

The zip of that day carried no `super.img`. One write to the table had broken the phone earlier, and nothing read the result back.

- `assets/install-logical.sh` wrote `system`, `system_ext`, `product`, `vendor` and `odm` through `/dev/block/mapper/`. It resolved the five devices, read each real partition size, compared it with the image, wrote, read each partition back and compared the SHA256 with `images.sha256`, then zeroed the tail of `vendor` and `odm`. It left `super`, `vbmeta` and `metadata` unopened, did not run `lpmake`, and stopped with code 30 to 41 before the first write when a check failed. `boot` and `dtbo` were backed up first.
- `assets/updater-script` ran that script, aborted on a non-zero exit, then wrote `boot` and `dtbo`.
- `ci/build12.sh` put the five images and the script in the zip, refused a package containing `super.img`, and kept building `super.img` only to prove the sizes fit the `super` budget.
- `tools/audit/audit-zip.sh`, `tools/preflight/preflight.py` and `tools/release/verify-zip.sh` read both installers; rules follow the script that ships. For that zip the audit read the shipped `install-logical.sh`: `/dev/block/mapper/`, five names, refusals, read-back and tail.
- `hw/gapps/privapp-permissions-google-vending.xml` is copied into `product/etc/permissions/` before `mkfs`: 39 permissions for `com.android.vending`, including `HIDE_STATUS_BAR_NOTIFICATION`. New file name, nothing overwritten, and `ro.control_privapp_permissions` is never set to `disable`.
- `ci/build7.sh` writes `ro.com.google.gmsversion 36.18.00` into `gapps.rc` after injection, because the file arrives with GApps.

## 12 December 2026 — Early build pipeline

- Source analysis: the vivo OTA (`17.0.14.9.W10.V000L1`) is about 12 570 MB and holds an A/B `payload.bin` with `system`, `product` and `system_ext` in EROFS. ArtisanROM Aether 4.0.2 provides `vendor` (1 019 MB), `odm`, `boot` (64 MB) and `dtbo` (8 MB).
- The vivo `system` is 9 348 MB against a 9 000 MiB `super` budget. Successive rebuilt `system.img` sizes were 9 348 MB, 7 249 MB and 6 922 MB after two bloat-removal passes. The five partitions total 8 660 MiB out of 9 000 MiB.
- First pipeline: `ci/build2.sh` to `ci/build13.sh` and a GitHub Actions workflow, with EROFS extraction, bloat removal, `mkfs.erofs`, `lpmake` and zip assembly. The release `v0.1.0-pre` used four parts of 1 900 MB plus `sha256.txt` because GitHub caps a release asset at 2 GB; the single zip (about 7 GB) moved to gofile.
- SELinux label defect: the kernel mount showed every file as `u:object_r:system_file:s0`, including `bin/app_process64`, because `plat_file_contexts` paths had been rewritten without the `/system/` prefix. `build9.sh` now uses `--file-contexts` with the original paths and `--mount-point=/system`; `app_process64` gets `zygote_exec`, `toybox` gets `toolbox_exec`, `plat_file_contexts` gets `file_contexts_file`, and jars and properties get `system_file`.
- `build12.sh` lists 13 mandatory files and refuses to create the zip if one is missing or empty. `build7.sh` rebuilds `product.img` with its contexts (`product_file_contexts`, otherwise the general `system_file` rule).
