# Build log

One line per step, so a later run does not start from zero. English, like the
rest of the repository. The user notes are in French.

## 14 December 2026 - C02 is withdrawn, and the level-4 matrix carries its level

`preflight` has no control on `target-level` any more, and the pages say why. A
vendor at level 4 boots: the reference `y2s` does it with a system that has no
level-4 matrix (`docs/STOCK-VENDOR-X1S.md` 5). The message `Cannot find
framework matrix at FCM version 4` comes from `checkDeprecation()`, which keeps
only the matrices whose level equals the vendor level (`VintfObject.cpp:1009`);
an empty `level` is filled in later, inside `combine()`
(`CompatibilityMatrix.cpp:348`).

`hw/vintf/compatibility_matrix.4.xml` had no `level` attribute, so that check
never saw it. It now declares `level="4"` and no `<hal>`, and
`ci/portprops.sh` refuses the file when the attribute is absent or different.
The preflight fixtures carry `target-level="4"` in the good zip and in the
tree, so a control that gates on the level shows up.

## 13 December 2026

### Run 49100078247: 18 PASS, 2 FAIL, 4 WARN

| Control | Verdict | Reason |
|---|---|---|
| Z08 | FAIL | preflight hashed the wrong bytes for system, system_ext, product and odm |
| C03 | FAIL | `vendor/build.prop` had no `ro.vendor.api_level` |
| C04 | PASS | the flat tree fixed it: `work/ptree` |
| C05, C07, C08, C12 | WARN | see below |

Audit: `VERDICT: PASS - 35 check(s) passed, 6 warning(s)`.

### Z08: the reader was wrong, the image was right

Proof that the image was right: reading each partition at the offset lpmake uses
gave the hash in `images.sha256` for all five partitions.

Cause: `LpMetadataExtent` is packed (`metadata_format.h`):

    0: u64 num_sectors   8: u32 target_type   12: u64 target_data   20: u32 target_source

`parse_metadata()` read `target_data` at offset **16**, which is
`target_source` plus the next entry. Every `start` came out 0, so the scan
hashed the first bytes of `super.img` for four partitions.

Fixed: read at 12. Checked on a real `super.img` made by `lpmake` 10.0.0 in this
workspace: system start 1 048 576, system_ext 9 437 184, product 10 485 760,
vendor 13 631 488, odm 15 728 640, and each partition's bytes match its file.

The fixtures wrote the same padded, wrong layout, so `selftest.sh` agreed with
the bug. Fixed in `make-fixtures.py`, plus a new case, "extent layout", which
hashes the bytes at the start the reader found and compares them with what the
fixture wrote. `bash tools/preflight/selftest.sh` -> 17 ok, 0 failed.

### Apps the owner wants

`ci/build9.sh` removed `BBKAppStore` and `VivoThemeRes` after the KEEP list of
stages 6 and 7 had protected them. It now reads the same KEEP list, and its list
no longer names them. `ci/debloat.txt` no longer names VivoMusic, VivoThemes,
VivoEasyShare, VivoAppStore and BBKCloud: stage 4 runs before stage 6, so its
list removed them first. `ci/build9.sh` writes `reports/apps.txt`, the list of
what the image carries, and the same lines in the run report.

### APN

`ci/build14.sh` looked for `apns-conf.xml` in `product/` only. The vivo OTA has
none there. It now looks in product and system, then downloads the LineageOS
22.1 list as the base, merges the French blocks and writes
`product/etc/apns-conf.xml` before stage 7 rebuilds product.img. Measured in this
workspace: base 618 652 bytes, output 146 blocks with `mcc="208"`, 20 FR- blocks.

Nothing was published: the preflight said no.

## 2026-12-13 - factory vendor and odm come back

The S20+ reference port boots with the factory Samsung Android 11 vendor
(`target-level="4"`, 12 HAL all optional, no precompiled policy). Our factory
x1s vendor has the same profile and the same manifest and matrix sha256
(`docs/STOCK-VENDOR-X1S.md` 3). "An Android 11 vendor cannot work" was a wrong
diagnosis: it was the EROFS write test of C03 that failed, not the vendor.

So `vendor` and `odm` are the factory images of the base zip again, byte for
byte, and nothing is removed from them.

- `ci/build15.sh` downloads `base-v1.0.0/OriginOS7-base-x1s.zip`, extracts
  `vendor.img` (1 072 431 104 bytes, sha256 `1c08aef3…c321a2`) and `odm.img`
  (540 672 bytes, sha256 `3036ebe2…c8fdad`), and stops when a byte differs.
- `ci/build16.sh` no longer builds an empty `odm.img` and no longer writes
  `ro.vendor.api_level`. It now holds the SELinux gate below.
- `ci/vendorprops.sh` is deleted: there is no EROFS rebuild any more.
- Preflight: C01, C02 and C03 are withdrawn (they named a vendor that this port
  no longer ships), replaced by **C13**: `vendor` and `odm` in the zip must
  have the sha256 values of `tools/preflight/stock-images.conf`. The selftest
  proves the control fires (`17 ok, 0 failed`).
- `hw/boot/05-ramdisk-fstab.sh` writes the two ramdisk changes of the reference:
  a `system` row in ext4 before the erofs one, `product` in `nofail`, and a
  `prop.default` with `ro.sf.lcd_density=600`. It rewrites every other cpio
  entry as it was and keeps the kernel and dtb byte for byte.

### The SELinux gate

`system/etc/selinux/mapping/30.0.cil` is absent from the vivo system (oldest
mapping is `31.0.cil`) and absent from the factory vendor and odm. `build16`
stops, names the file, and writes `reports/abort.txt`. The build does not create
it and does not copy one: its provenance is the SELinux workstream.

## 2026-12-13 - the 30.0 mapping goes into the image, and the sizes are measured

The gate of the last run did its job: `build16` stopped, nothing was packed.
Now the mapping is part of the build.

- `ci/mapping.sh` runs before `ci/build9.sh` (the stage that rebuilds
  `system.img`): it rebuilds `30.0.cil` from `hw/sepolicy/mapping/30.0.cil.b64`
  with `unpack.sh`, refuses any other sha256 than
  `006abf97…2b58fd` for `30.0.cil` and `b4801a3a…960b77` for
  `30.0.compat.cil`, installs both with `install-mapping.sh --apply --tree`, and
  reads them back from the tree. A different byte stops the build.
- Preflight C14 reads the **packed** `system.img` beside the zip with
  `fsck.erofs --extract --path` and hashes the two files there. The tree is only
  a fallback, and then C14 reports `WARN` and says the image was not read.
- `ci/measure.sh` writes `reports/measure.txt` after the images are built: the
  size of each image, the sum against the super group of the S20, the 25
  largest directories of each partition, what `ci/debloat.txt` really removes,
  and the duplicates inside `system`. It cuts nothing.

## 2026-12-13 - the VNDK 30 apex, two cuts, and three image checks

Without `com.android.vndk.v30.apex` the HALs of the factory Android 11 vendor do
not load: the screen stays black. The reference port carries the apex in its
system image; so does this build now.

- `ci/vndk.sh` runs `hw/vndk/fetch.sh out/` before `ci/build9.sh`, checks
  114 761 728 bytes and sha256 `af0c5575…6eb97b`, copies the file into
  `system/apex/` of the tree build9 packs, and reads it back. Any other byte
  stops the build.
- Preflight **C15** reads `system/apex/com.android.vndk.v30.apex` from the
  **packed** image and compares its sha256. The tree is only a fallback, and C15
  then reports `WARN`.
- `ci/build9.sh` removes `app/UpnpServer` (46 Mio) and `app/ImageEcoKit`
  (52 Mio) to pay for the 109 Mio the apex adds. No application the owner wants
  is removed.
- A keep name now protects an application whatever `CONTENT` says
  (`ci/build6.sh`, `ci/build7.sh`): before, a build without `.content-build`
  removed the very apps the list protects.
- `ci/debloat.txt` no longer names `VivoCloudService` and `iMusic`: the owner
  wants the cloud service and the music player.
- `ci/build7.sh` writes `ro.com.google.gmsversion 36.18.00` into `gapps.rc`, the
  version the vivo GMS apex declares.
- `ci/images-check.sh` reads three things the build could not show before: the
  EROFS compression byte at offset 9296 (0 or 1 only, the Artisan kernel 4.19
  reads nothing else), the odm precompiled policy hash against the system one
  (a verdict, no change), and the fstab and prop.default inside the produced
  `boot.img` (`product nofail`, `ro.sf.lcd_density=600`).
- The workflow writes the real zip size and SHA256 into `docs/INSTALL.md`,
  `docs/TESTING.md` and `docs/DOWNLOAD.md` before publishing:
  `tools/release/verify-zip.sh` compares the zip with them and refused the last
  build for that reason alone.

## 2026-12-13 - the logical installer, and the Play Store allowlist

**Superseded.** This entry records the per-image route of that day. The
installer now writes `super.img` in one pass, table included, then `boot`, then
`dtbo`; the lines below stay as the record of the 2026-12-13 build.

The zip of that day carried no `super.img`. One write to the table had broken
the phone earlier, and nothing read the result back.

- `assets/install-logical.sh` wrote `system`, `system_ext`, `product`, `vendor`
  and `odm` through `/dev/block/mapper/`. It resolved the five devices first,
  read each real partition size, compared it with the image, wrote, read every
  partition back and compared the sha256 with `images.sha256`, then zeroed the
  tail of `vendor` and `odm`. It left `super`, `vbmeta` and `metadata` unopened,
  did not run `lpmake`, and stopped with code 30 to 41 before the first write
  when one check failed. `boot` and `dtbo` were backed up first.
- `assets/updater-script` ran that script, aborted on a non-zero exit, then
  wrote `boot` and `dtbo`.
- `ci/build12.sh` put the five images and the script in the zip, refused a
  package that held `super.img`, and kept building `super.img` only to prove
  the sizes fit inside the super budget.
- `tools/audit/audit-zip.sh`, `tools/preflight/preflight.py` and
  `tools/release/verify-zip.sh` read both installers: the rules follow the
  script that ships. For that zip the audit read the shipped
  `install-logical.sh` itself: `/dev/block/mapper/`, the five names, the
  refusals, the read-back, the tail.
- `hw/gapps/privapp-permissions-google-vending.xml` is copied into
  `product/etc/permissions/` before the mkfs: 39 permissions for
  `com.android.vending`, `HIDE_STATUS_BAR_NOTIFICATION` among them. A new file
  name, nothing is overwritten, and `ro.control_privapp_permissions` is never
  set to `disable`.
- `ci/build7.sh` writes `ro.com.google.gmsversion 36.18.00` into `gapps.rc`
  after the injection, because the file arrives with the GApps.
