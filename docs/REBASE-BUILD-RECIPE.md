# Rebase build: ColorOS 16.0.5 base with OriginOS 7 `system` and `product`

This page is the build recipe for the x1s rebase decided in
[`REBASE-COLOROS.md`](REBASE-COLOROS.md): the boot, vendor and recovery layer of
the ColorOS 16.0.5 port, with the OriginOS 7 (vivo X500 `PD2609`) `system` and
`product` trees, the minimal `system_ext` runtime, and the R1 library set. It
closes risk R1 ([`HIDL-LIBS.md`](HIDL-LIBS.md)) in executable form:

- the 48 libraries are described by `assets/hidl-libs.manifest.tsv`;
- `tools/device/stage-hidl-libs.sh` verifies every size and SHA-256 and stages
  the files in a system tree;
- this document gives the remaining build, SELinux, packing, `super`, zip and
  audit steps.

No phone was used and nothing was flashed, built as `super.img`, or built as a
zip while preparing this page. The tests that were actually run, and the
commands that could not be run, are listed in section 6.

## 1. Inputs, identities and fixed decisions

All numbers below are the measured values from [`REBASE-AUDIT.md`](REBASE-AUDIT.md),
[`BOOT-PATH.md`](BOOT-PATH.md) and [`HIDL-LIBS.md`](HIDL-LIBS.md). Do not replace
them with a different archive without measuring it again.

| Input | Identity | Use in this build |
|---|---|---|
| ColorOS 16.0.5 `x1s` zip | 5,897,736,122 B, SHA-256 `e1658acf0902eda732a50a5c2bba67985c79a486d855aca2b5144f3a4b295a19` | `boot.img`, `dtbo.img`, `vendor.img`, `odm.img` only. The ColorOS `system` and `product` streams are not shipped. |
| ColorOS `boot.img` | 44,861,440 B, SHA-256 `84215db885b54efb412ae14f6c8e2520681f3c73ebfa30cd5a877f4cae7fd570`; header v2, kernel 4.19.325 | Base boot chain. Its ramdisk `fstab.exynos990` needs the `/system_ext` and `/product` changes of section 4.5. |
| ColorOS `dtbo.img` | 1,115,448 B, SHA-256 `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` | Kept byte for byte. Fits the 8,388,608 B partition. |
| ColorOS `vendor.img` | 1,232,957,440 B, SHA-256 `8a9d390bc4550cab45fafe32d6710c6eca81240683da4a9394c59f2e5c5d7849` | Samsung Android 11 vendor (VNDK 30, `plat_sepolicy_vers=30.0`). Rebuilt only after the section 4.6 policy edit. |
| ColorOS `odm.img` | 8,192 B, SHA-256 `0ee8d003cba53cc6177aed6a8504f29bd58f1c9d6fa839bc401861e1eed7c81b` | Kept byte for byte. |
| vivo OTA zip | 13,180,678,179 B; `payload.bin` 12,971,539,606 B | `system`, `product` and `system_ext` only. The vivo boot images, vendor, dlkm and `odm` are not used. |
| vivo `system` image | 9,803,005,952 B, SHA-256 `63764f191d1fa43021f262375019478eb30da596ebadb94cf8b3bb05dbad62d3` | Debloated to the section 2 budget, then rebuilt. |
| vivo `product` image | 398,643,200 B, SHA-256 `a27190ef81d845c4f196c59241950530cfaa16f8b91b0aca138449415098617c` | Rebuilt with labels; no ColorOS product and no 560 MiB product. |
| vivo `system_ext` image | 357,175,296 B, SHA-256 `5b60383b102257b080bb2acabd0ca552ac8b0452489351912fa512950337f902` | Source of the two minimal files only. The stock image is 5.4-format EROFS and must not be shipped. |
| R1 libraries | 48 files, 11,044,792 B raw (45 arm64, 3 arm) | Staged into `system` with the manifest and script in this change. |
| VNDK 30 APEX | 114,761,728 B, SHA-256 `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b` | Injected into `system/apex/` before packing. |
| SELinux mapping | `30.0.cil` 123,876 B, SHA-256 `006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd`; `30.0.compat.cil` 2,759 B, SHA-256 `b4801a3a99cfa52c22f557eb4ee5814d49eb1a1e0a568933ca9e6910f0960b77` | Install the pinned pair from `hw/sepolicy/mapping/` into `system/etc/selinux/mapping/`. |

Fixed decisions:

- Keep the ColorOS `boot` chain (kernel 4.19.325) and `dtbo`; do not use vivo
  boot images.
- Keep the target table to five partitions: `system`, `system_ext`, `product`,
  `vendor`, `odm`. Do not add `my_product`, `mi_ext`, `system_dlkm`,
  `vendor_dlkm` or `odm_dlkm`.
- Do not copy the stock `genfs_labels_version.txt` into the vendor tree: it
  enables the measured genfs conflict (risk R4 in `docs/BOOT-PATH.md`).
- The mapping tested in `docs/BOOT-PATH.md` is the repository pair (123,876 B
  and 2,759 B above). The ColorOS `system` carried a 126,395 B
  `mapping/30.0.cil`, but that image was deleted before it could be re-measured;
  use the pinned pair and record any change before the first boot.
- The 48 SHA-256 values in the manifest are the R1 measurements. The source
  images were deleted after R1, so they are not recomputed here; a builder that
  downloads the files must check them against the manifest.

## 2. Target `super` layout and margins

### 2.1 Target `group_basic` table

This is the table from [`REBASE-AUDIT.md`](REBASE-AUDIT.md) section 4. It is
non-A/B (no `_a`/`_b`), and every capacity is 1 MiB aligned.

| Partition | Group | Capacity (B) | Capacity (MiB) | Capacity check |
|---|---|---:|---:|---|
| `system` | `group_basic` | 7,374,635,008 | 7,033 | Raw vivo 9,803,005,952 B must shrink by at least 2,428,370,944 B (24.77%). |
| `system_ext` | `group_basic` | 357,564,416 | 341 | Minimal image is 61,440 B as measured in `BOOT-PATH.md`; the full stock image fits the capacity but is not used. |
| `product` | `group_basic` | 399,507,456 | 381 | Raw vivo 398,643,200 B fits (864,256 B headroom). |
| `vendor` | `group_basic` | 1,233,125,376 | 1,176 | ColorOS 1,232,957,440 B fits (167,936 B headroom). |
| `odm` | `group_basic` | 1,048,576 | 1 | ColorOS 8,192 B fits. |
| **total** | | **9,365,880,832** | **8,932** | Group margin: 67,108,864 B (64 MiB); `super` margin: 71,303,168 B (68 MiB). |

Device `super` is 9,437,184,000 B (9,000 MiB). The group maximum is
9,432,989,696 B (8,996 MiB), leaving the 4 MiB Samsung gap. `lpmake`
must receive `--device super:9437184000`, not the group maximum.

The build gate is stricter than the table capacities: the sum of the five
images must be at most **9,382,658,048 B** (`9,437,184,000 - 54,525,952`, the
device less the 52 MiB policy margin; the same value is also
`9,432,989,696 - 48 MiB`). Every individual image must be at most its capacity
in the table above.

### 2.2 R1 margin with the 48 libraries

The required R1 figure uses the already measured `BOOT-PATH.md` images:

| Item | Bytes |
|---|---:|
| `system` (measured rebuilt vivo image) | 7,313,661,952 |
| `product` (the existing 560 MiB build, conservative) | 587,452,416 |
| `vendor` | 1,232,957,440 |
| `odm` | 8,192 |
| four-partition sum | 9,134,080,000 |
| minimal `system_ext` image | 61,440 |
| free under the CI ceiling before the libraries | 248,516,608 |
| 48 libraries, raw upper bound | 11,044,792 |
| **remaining `super` margin with the 48 libraries** | **237,471,816** |

After adding the raw 11,044,792 B to `system`, `system` is 7,324,706,744 B,
leaving **49,928,264 B** under the 7,374,635,008 B capacity. The raw library
sum is a worst case: `mkfs.erofs` compresses the files, so the real image growth
is at most that value.

Two qualifications must be checked explicitly by the build:

1. The 587,452,416 B product used in the R1 margin exceeds the target
   `product` capacity (399,507,456 B). Do not ship that product with the
   `group_basic` table. With the raw vivo product 398,643,200 B and the same
   `system`, `vendor`, `odm` and minimal `system_ext`, the remaining `super`
   margin is **426,281,032 B**. The R1 figure 237,471,816 B is the required
   conservative figure; the build must compute the real margin from the images
   it actually packs.
2. If the VNDK 30 APEX payload is verified to supply the 47 VNDK names, the
   optional minimal injection adds only `liboemcrypto.so` (54,712 B), leaving
   `super` margin 248,461,896 B. The default in this recipe is the full 48-file
   stage.

## 3. Environment and disk budget

Required tools on the build runner:

- `erofs-utils` **1.8.1**, built with SELinux support. Run `bash ci/erofs-pin.sh`
  first; it builds the pinned 1.8.1 tarball (SHA-256
  `5dbf7b492f7682462b97a77121d43ca7609cd90e65f8c96931aefc820a6f0da3`), checks
  `mkfs.erofs --version` is 1.8.1 and `--file-contexts` exists, and checks a
  probe image has `feature_incompat 00000000`. `erofs-utils` 1.9 ignores
  `-E legacy-compress` and sets `feature_incompat = 0x1` (LZ4_0PADDING), which
  the 4.19 kernel cannot mount.
- `lpmake`, `lpdump`/`lpdumps`, `fsck.erofs`, `dump.erofs`, `brotli`,
  `sdat2img`/`sdat2img.py`, `payload-dumper-go`, `zip`/`unzip`, `python3`.
- `ADB`/`fastboot` are not needed for this document's offline checks.

**Disk budget: 10 GiB of intermediate files per chat.** This is the working cap
for chat-owned files under `work/` (downloads, extracts, staging copies,
temporary images). The final images and zip under `out/` are deliverables and
are tracked separately. The raw inputs exceed 10 GiB by themselves (ColorOS zip
5.90 GB, vivo OTA 13.18 GB, extracted vivo system tree 13.76 GB apparent
bytes); never download them in a 10 GiB chat. A full build runner must check free
space before starting (the repository build requires tens of GiB; see
`docs/BUILD.md`), and must delete source archives, payloads and duplicate trees
after their measurements.

Checks and cleanup used throughout:

```sh
df -BG .
du -sh work out
# After a measurement, delete archives, streams, raw images and duplicate
# trees. Keep manifests, reports, hashes and the one vendor original needed
# for the return path. Do not delete out/ deliverables before the zip audit.
rm -rf work/dl work/cos/*.new.dat work/cos/*.new.dat.br work/ota/payload.bin
```

For this research turn, no source archive or partition image was downloaded;
only small text metadata and test fixtures were written.

## 4. Build procedure

Set paths once. The nesting in `system` and `product` matches the existing
scripts: some extracted trees have a `system/` or `product/` directory inside
the partition root.

```sh
W=${WORK:-$PWD/work}
O=${OUT:-$PWD/out}
R=${REPORTS:-$PWD/reports}
COS_ZIP=${COS_ZIP:-work/dl/ColorOS-16.0.5-x1s.zip}
OTA_ZIP=${OTA_ZIP:-work/dl/OriginOS7-PD2609.zip}
mkdir -p "$W" "$O" "$R"

S="$W/rebase/system";  [ -d "$S/system/priv-app" ] && S="$S/system"
P="$W/rebase/product"; [ -d "$P/product/app" ]    && P="$P/product"
V="$W/rebase/vendor"
M="$W/rebase/system_ext_min"
L="$W/rebase/libs"
```

### 4.1 Extract and verify the ColorOS hardware layer

Stream only the four entries needed. Extract `boot.img` and `dtbo.img` directly
with `unzip`; convert the vendor and odm brotli streams with `brotli` and
`sdat2img`. The ColorOS system and product streams must not be extracted.

```sh
mkdir -p "$W/cos" "$W/base"
unzip -o "$COS_ZIP" boot.img dtbo.img 'vendor.*' 'odm.*' -d "$W/cos"
brotli -d -f -o "$W/cos/vendor.new.dat" "$W/cos/vendor.new.dat.br"
python3 "${SDAT2IMG:-sdat2img.py}" "$W/cos/vendor.transfer.list" \
  "$W/cos/vendor.new.dat" "$O/vendor.img"
brotli -d -f -o "$W/cos/odm.new.dat" "$W/cos/odm.new.dat.br"
python3 "${SDAT2IMG:-sdat2img.py}" "$W/cos/odm.transfer.list" \
  "$W/cos/odm.new.dat" "$O/odm.img"
truncate -s 1232957440 "$O/vendor.img"
truncate -s 8192 "$O/odm.img"
cp "$W/cos/boot.img" "$W/base/boot.img"
cp "$W/cos/dtbo.img" "$W/base/dtbo.img"

stat -c '%s %n' "$O/vendor.img" "$O/odm.img" "$W/base/boot.img" "$W/base/dtbo.img"
sha256sum "$O/vendor.img" "$O/odm.img" "$W/base/boot.img" "$W/base/dtbo.img"
```

The required identities are the table in section 1: vendor `8a9d390b...`,
odm `0ee8d003...`, boot `84215db8...`, dtbo `7200573f...`. Delete
`vendor.new.dat.br`, `vendor.new.dat`, `odm.new.dat.br`, `odm.new.dat` and the
ColorOS zip after the hashes are recorded; retain `$W/base/boot.img` and
`$W/base/dtbo.img` (or `$W/base/vendor.img` as the original vendor fallback).

Extract the vendor tree for the policy edit and rebuild; the original image
stays at `$W/base/vendor.img`:

```sh
cp "$O/vendor.img" "$W/base/vendor.img"
mkdir -p "$V"
fsck.erofs --extract="$V" "$W/base/vendor.img" >/dev/null
```

`fsck.erofs --extract` drops xattrs; labels are written again by
`mkfs.erofs --file-contexts` in section 4.7, not copied from the extraction.

### 4.2 Extract the vivo partitions

On a build runner with enough space (not inside a 10 GiB chat), extract only
`system`, `product` and `system_ext`:

```sh
payload-dumper-go -p system,product,system_ext -o "$W/vivo-images" "$OTA_ZIP"
sha256sum "$W/vivo-images/system.img" "$W/vivo-images/product.img" \
  "$W/vivo-images/system_ext.img"
# expected: 63764f19..., a27190ef..., 5b60383b...
mkdir -p "$W/rebase/system" "$W/rebase/product" "$W/rebase/system_ext"
fsck.erofs --extract="$W/rebase/system" "$W/vivo-images/system.img" >/dev/null
fsck.erofs --extract="$W/rebase/product" "$W/vivo-images/product.img" >/dev/null
fsck.erofs --extract="$W/rebase/system_ext" "$W/vivo-images/system_ext.img" >/dev/null
```

After verification, delete the vivo OTA, `payload.bin` and partition images.
The full stock `system_ext` tree is needed only to copy the two files in
section 4.4; delete it immediately after copying.

### 4.3 Debloat `system`

The raw vivo system image is 9,803,005,952 B; the `system` capacity is
7,374,635,008 B. The image must shrink by at least:

```
9,803,005,952 - 7,374,635,008 = 2,428,370,944 B  (24.77 %)
```

Use the measured cut list in [`DEBLOAT.md`](DEBLOAT.md): **92 paths,
5,857,681,343 B** removed from the 13,761,051,806 B extracted tree, leaving
7,903,370,463 B of tree. Rebuilt as EROFS with the legacy LZ4HC options, that
tree produced the measured **7,313,661,952 B** `system.img` (6,974 MiB), leaving
60,973,056 B under the 7,374,635,008 B capacity. Keep the "do not delete"
entries of `DEBLOAT.md` (`custom/app/BBKMusic`, `priv-app/VivoShare`, fonts,
hardware packages replaced rather than deleted). Do not use `ci/debloat.txt`
unchanged: `DEBLOAT.md` records that it removes `VivoEasyShare` and `BBKCloud`
against those rules.

Record the before/after tree sizes and the removed-byte sum in the build report:

```sh
before=$(du -sb "$S" | cut -f1)     # measured baseline: 13761051806
# remove the 92 measured paths from docs/DEBLOAT.md here
after=$(du -sb "$S" | cut -f1)      # expected with that list: 7903370463
echo "tree before=$before after=$after removed=$((before - after))"
```

Any different cut is acceptable only if the packed `system.img` is at most
7,374,635,008 B and the five-image sum passes the 9,382,658,048 B limit.

### 4.4 Add the compatibility files and stage the 48 libraries

1. **SELinux mapping.** Install the pinned 30.0 mapping into `system`:

   ```sh
   mkdir -p "$S/etc/selinux/mapping"
   sh hw/sepolicy/mapping/unpack.sh /tmp/30.0.cil
   cp /tmp/30.0.cil "$S/etc/selinux/mapping/30.0.cil"
   cp hw/sepolicy/mapping/30.0.compat.cil "$S/etc/selinux/mapping/30.0.compat.cil"
   sha256sum "$S/etc/selinux/mapping/30.0.cil" "$S/etc/selinux/mapping/30.0.compat.cil"
   # expected: 006abf97...b58fd and b4801a3a...0960b77
   rm -f /tmp/30.0.cil
   ```

   `bash ci/mapping.sh` is the automated form when the tree is
   `$W/vivo/root/system`; it verifies the same two digests.

2. **VNDK 30 APEX.** Put the pinned file at `$S/apex/`:

   ```sh
   mkdir -p "$S/apex" "$W/vndk"
   [ -s "$W/vndk/com.android.vndk.v30.apex" ] || sh hw/vndk/fetch.sh "$W/vndk"
   cp "$W/vndk/com.android.vndk.v30.apex" "$S/apex/com.android.vndk.v30.apex"
   stat -c '%s' "$S/apex/com.android.vndk.v30.apex"      # 114761728
   sha256sum "$S/apex/com.android.vndk.v30.apex"         # af0c5575...6eb97b
   ```

   `hw/vndk/fetch.sh` downloads and deletes a 4.5 GiB reference image and uses
   about 12 GiB temporarily; run it only on a build runner, never in a 10 GiB
   chat. Skip the fetch when the pinned file is already present.

3. **The 48 R1 libraries.** Build a staging directory `$L/lib64` and `$L/lib`
   from the measured sources: 24 Samsung `system` libraries (Samsung
   `G981BXXSNHYB1` `system.img`), 1 Samsung vendor library (`liboemcrypto.so`
   from `vendor.img`), 7 LineageOS 24 `x1s` vendor libraries and 16 AOSP VNDK 30
   prebuilts. The manifest rows carry the precise size, digest, URL and
   licence. The 16 AOSP files are small and can be fetched individually from
   the pinned Gitiles commit (`?format=TEXT` is base64; decode before hashing):

   ```sh
   mkdir -p "$L/lib64" "$L/lib"
   awk -F '\t' '!/^#/ && $6=="AOSP VNDK 30" {print $1"\t"$4"\t"$5"\t"$7}' \
     assets/hidl-libs.manifest.tsv |
   while IFS=$'\t' read -r name size sha url; do
     curl -fsSL "$url" | base64 -d > "$L/lib64/$name"
     printf '%s  %s\n' "$sha" "$L/lib64/$name" | sha256sum -c -
   done
   ```

   The Samsung and LineageOS files are extracted from the same source images
   documented in `HIDL-LIBS.md` (keep only the 48 named files, delete the
   extracted images afterwards). Do not copy all files from those archives.

   Stage and verify the full manifest. The script validates every row and every
   source, refuses any size or digest difference, does not copy anything on a
   failure, and is idempotent:

   ```sh
   bash tools/device/stage-hidl-libs.sh \
     --tree "$S" --source "$L" \
     --manifest assets/hidl-libs.manifest.tsv \
     --report "$R/hidl-libs-stage.txt"
   grep '^# summary:' "$R/hidl-libs-stage.txt"
   ```

   The expected line is `rows=48 ok=48 unchanged=0 failed=0 skipped=0
   expected_rows=48 exit=0` on the first run and `ok=0 unchanged=48` on a rerun.
   The destination must contain no pre-existing different file: the script stops
   with `FAIL destination conflict` instead of overwriting. `stage-hidl-libs.sh`
   copies all 48 files; the optional minimal mode of `HIDL-LIBS.md` (only
   `liboemcrypto.so` if the APEX payload is verified) is not a separate manifest
   and is not required.

4. **Minimal `system_ext` tree.** Copy the two measured files from the stock
   `system_ext` tree and discard that tree:

   ```sh
   rm -rf "$M"; mkdir -p "$M/bin" "$M/etc/init"
   cp "$W/rebase/system_ext/bin/hwservicemanager" "$M/bin/"
   cp "$W/rebase/system_ext/etc/init/hwservicemanager.rc" "$M/etc/init/"
   chmod 0755 "$M/bin/hwservicemanager"; chmod 0644 "$M/etc/init/hwservicemanager.rc"
   stat -c '%s %n' "$M/bin/hwservicemanager" "$M/etc/init/hwservicemanager.rc"
   # 136760 and 497 bytes; raw total 137257
   rm -rf "$W/rebase/system_ext"
   ```

   The functional minimum is exactly these two files. Do not copy
   `system_ext_sepolicy.cil` or `system_ext_file_contexts` into `system`; if
   the 11-file policy-consistent variant is chosen instead, keep its CIL and
   contexts together as described in `BOOT-PATH.md` section 2.5 (measured
   image 237,568 B).

### 4.5 Patch the ColorOS boot ramdisk for `/system_ext` and `/product`

The ColorOS first-stage `fstab.exynos990` mounts `system`, `product`,
`vendor` and `odm`; it has no `system_ext` row. Without a `/system_ext` mount,
`/system/bin/hwservicemanager` (a symlink to
`/system/system_ext/bin/hwservicemanager`) does not resolve and the HIDL
services cannot start.

The required fstab differences are minimal:

- add:
  `system_ext  /system_ext  erofs  ro  nofail,logical,first_stage_mount`
- make the existing `/product` row carry `nofail` in its fs_mgr flags;
- keep the existing `system`, `vendor` and `odm` rows;
- do **not** add `my_product`, `mi_ext` or `vendor_dlkm`: the target table has
  none of them.

Use the existing ramdisk tools for the edit and inspect the result. Note that
the current `hw/boot/lib/ramdisk_edit.py` also adds a `vendor_dlkm` row and a
`prop.default` density value (from the reference port); adapt those two
behaviours for this five-partition target so the output does not wait on a
missing `vendor_dlkm` partition:

```sh
python3 hw/boot/lib/ramdisk_edit.py \
  --boot "$W/base/boot.img" --ref hw/ref/fstab.exynos990.s20plus \
  --out "$O/boot.img" --diff "$R/boot-ramdisk.diff"
python3 tools/verify/boot-fstab.py "$O/boot.img" > "$R/boot-fstab.txt"
grep -E '(/system_ext|/product|vendor_dlkm)' "$R/boot-fstab.txt"
```

If using `hw/boot/05-ramdisk-fstab.sh --boot "$W/base/boot.img" --apply --out
"$O/boot.img"`, review its output with the same `boot-fstab.py` command. The
result must keep boot header v2, board name `SRPSI19A018KU`, the ColorOS kernel
and ramdisk except the intended files, and size ≤ 61,865,984 B. Record its
SHA-256. This step was not executed in this turn because the ColorOS boot image
is not present; do not ship a boot image without the `/system_ext` and
`/product nofail` rows.

### 4.6 Apply the 60 targeted `typepermissive` statements and prepare removal

Only vendor HAL domains are made permissive during the first boot. The platform,
`init`, `vendor_init`, `hwservicemanager`, `vndservicemanager`, `vold`, `zygote`,
`system_server` and app domains stay enforcing. The exact 60 domains:

```text
hal_audio_default
hal_authfw_default
hal_blockchain_default
hal_bluetooth_default
hal_camera_default
hal_cas_default
hal_configstore_default
hal_ddar_default
hal_drk_default
hal_drm_default
hal_dumpstate_default
hal_engmode_default
hal_face_default
hal_fingerprint_default
hal_gatekeeper_default
hal_geotrans_default
hal_gnss_default
hal_graphics_allocator_default
hal_graphics_composer_default
hal_hdcp_default
hal_hdm_default
hal_health_default
hal_hqm_default
hal_hyper_default
hal_iccc_default
hal_keymaster_default
hal_light_default
hal_memtrack_default
hal_mpp_default
hal_neuralnetworks_eden_drv_default
hal_nfc_default
hal_ofi_default
hal_payment_default
hal_power_default
hal_proca_default
hal_sec_inputdev_default
hal_secure_element_default
hal_securesnap_default
hal_sem_default
hal_sensors_default
hal_skpm_default
hal_snapsec_default
hal_thermal_default
hal_ucmtlc_default
hal_usb_default
hal_vendor_configstore_default
hal_vendor_eden_runtime_default
hal_vendor_epic_service_default
hal_vendor_hwcservice_default
hal_vibrator_default
hal_wifi_default
hal_wifi_hostapd_default
hal_wifi_supplicant_default
hal_wsm_default
hal_wvkprov_default
hermesd
mediacodec
rild
snap_hidl
wvkprov
```

The script's `auto` mode finds 0 domains on the real ColorOS CIL, so pass the
60 names explicitly. Use tree mode, not `--img`: the image mode has a default
maximum of 1,072,431,104 B (below the 1,232,957,440 B ColorOS vendor) and its
rebuild command does not include `-E legacy-compress`. Save the list in a
shell variable:

```sh
mapfile -t DOMAINS <<'EOF'
hal_audio_default
hal_authfw_default
hal_blockchain_default
hal_bluetooth_default
hal_camera_default
hal_cas_default
hal_configstore_default
hal_ddar_default
hal_drk_default
hal_drm_default
hal_dumpstate_default
hal_engmode_default
hal_face_default
hal_fingerprint_default
hal_gatekeeper_default
hal_geotrans_default
hal_gnss_default
hal_graphics_allocator_default
hal_graphics_composer_default
hal_hdcp_default
hal_hdm_default
hal_health_default
hal_hqm_default
hal_hyper_default
hal_iccc_default
hal_keymaster_default
hal_light_default
hal_memtrack_default
hal_mpp_default
hal_neuralnetworks_eden_drv_default
hal_nfc_default
hal_ofi_default
hal_payment_default
hal_power_default
hal_proca_default
hal_sec_inputdev_default
hal_secure_element_default
hal_securesnap_default
hal_sem_default
hal_sensors_default
hal_skpm_default
hal_snapsec_default
hal_thermal_default
hal_ucmtlc_default
hal_usb_default
hal_vendor_configstore_default
hal_vendor_eden_runtime_default
hal_vendor_epic_service_default
hal_vendor_hwcservice_default
hal_vibrator_default
hal_wifi_default
hal_wifi_hostapd_default
hal_wifi_supplicant_default
hal_wsm_default
hal_wvkprov_default
hermesd
mediacodec
rild
snap_hidl
wvkprov
EOF
DOMAIN_ARGS=(); for d in "${DOMAINS[@]}"; do DOMAIN_ARGS+=(--domain "$d"); done

sh hw/sepolicy/02-vendor-permissive.sh \
  --tree "$V" --cil-dir "$V/etc/selinux" --check "${DOMAIN_ARGS[@]}"
sh hw/sepolicy/02-vendor-permissive.sh \
  --tree "$V" --cil-dir "$V/etc/selinux" --apply "${DOMAIN_ARGS[@]}"
grep -c '^(typepermissive ' "$V/etc/selinux/vendor_sepolicy.cil"   # 60
sha256sum "$V/etc/selinux/vendor_sepolicy.cil"
# measured on the real ColorOS tree in BOOT-PATH.md: e4a7e658...657fd2
```

Before packing `vendor.img`, keep the revert copy outside the tree so it is not
shipped: move `$V/etc/selinux/vendor_sepolicy.cil.orig` to
`$W/vendor_sepolicy.cil.orig` (put it back at the `.orig` path before running
`--revert`). The measured real-tree values from `BOOT-PATH.md` are 1,470,557 B
before and 1,473,020 B after, with 0 and 60 statements respectively; the CIL
compiles against the vivo SDK 37 platform policy with the injected 30.0 mapping.

After the first boot:

1. Capture the actual refusals while the phone boots:

   ```sh
   sh hw/sepolicy/03-collect-denials.sh --wait 240 --out "$R/selinux-1"
   ```

2. Generate candidate allow rules, review every rule, and keep the narrow ones
   only (one rule, one boot, one collection; never paste a broad target or a
   boot-path rule without review):

   ```sh
   python3 hw/sepolicy/04-gen-allow.py \
     --input "$R/selinux-1/denials.raw" --out "$R/selinux-1/rules"
   ```

3. Add only the tested allow rules to the vendor policy, then remove the
   permissive block and verify the return path:

   ```sh
   cp "$W/vendor_sepolicy.cil.orig" "$V/etc/selinux/vendor_sepolicy.cil.orig"
   sh hw/sepolicy/02-vendor-permissive.sh \
     --tree "$V" --cil-dir "$V/etc/selinux" --revert
   ! grep -q '^(typepermissive ' "$V/etc/selinux/vendor_sepolicy.cil"
   sha256sum "$V/etc/selinux/vendor_sepolicy.cil"
   # without added allow rules this is the original 6e4715a9...49c9dae
   ```

   If allow rules were added, record the new CIL digest and still require zero
   `typepermissive` statements. Rebuild `vendor.img` with the legacy EROFS
   command of section 4.7 and verify the final zip does not contain the
   permissive block. Never ship the first-boot permissive CIL.

### 4.7 Build the five EROFS images with 1.8.1 `legacy-compress`

First ensure the tool is the pinned 1.8.1:

```sh
bash ci/erofs-pin.sh
mkfs.erofs --version        # must report 1.8.1; --help must include --file-contexts
```

Use `-zlz4hc,12 -E legacy-compress` on every rebuilt image. `legacy-compress`
disables inplace decompression and compacted indexes so the image uses data
layout 1 and `feature_incompat = 0`, which the 4.19.325 ColorOS kernel can
mount. `erofs-utils` 1.8.1 is the pinned version; 1.9 would ignore the flag and
set `feature_incompat = 0x1`.

```sh
mkdir -p "$O"
# system, product and vendor are root-owned trees; run these as root/sudo.
mkfs.erofs -zlz4hc,12 -E legacy-compress -T 0 --mount-point=/system \
  --file-contexts="$S/etc/selinux/plat_file_contexts" \
  "$O/system.img" "$S"

# product contexts: use the extracted product_file_contexts, or remap
# plat_file_contexts to /product exactly as ci/build7.sh does if it is absent.
mkfs.erofs -zlz4hc,12 -E legacy-compress -T 0 --mount-point=/product \
  --file-contexts="$P/etc/selinux/product_file_contexts" \
  "$O/product.img" "$P"

# vendor after the policy edit of section 4.6 (see the .orig caution there).
mkfs.erofs -zlz4hc,12 -E legacy-compress -T 0 --mount-point=/vendor \
  --file-contexts="$V/etc/selinux/vendor_file_contexts" \
  "$O/vendor.img" "$V"

# minimal system_ext: 2 files, 137257 B raw.
mkfs.erofs -zlz4hc,12 -E legacy-compress --mount-point=/system_ext --all-root \
  -T 0 --file-contexts="$S/etc/selinux/plat_file_contexts" \
  "$O/system_ext.img" "$M"
```

`odm.img` stays the original 8,192 B file; `boot.img` is the patched boot of
section 4.5; `dtbo.img` stays the original 1,115,448 B file.

Verify the image format and labels. The superblock magic is at offset 1024;
`feature_incompat` is at offset 1024+80. All rebuilt images must have
`e2e1f5e0` and `00000000`:

```sh
python3 - "$O/system.img" "$O/product.img" "$O/vendor.img" "$O/system_ext.img" <<'PY'
import struct, sys
for p in sys.argv[1:]:
    with open(p, "rb") as f:
        f.seek(1024); magic = f.read(4)
        f.seek(1024 + 80); incompat = struct.unpack("<I", f.read(4))[0]
    print(p, "magic=" + magic.hex(), "feature_incompat=%08x" % incompat)
    assert magic == b"\xe2\xe1\xf5\xe0", p
    assert incompat == 0, p
PY
for p in system product vendor system_ext; do
  fsck.erofs "$O/$p.img" || exit 1
done
```

If the kernel config is available, also run
`bash tools/erofs-compat/check-system-erofs.sh "$O/system.img"` (and the same
with `$O/product.img`); the 4.19 guard must report OK.

The measured `BOOT-PATH.md` minimal `system_ext` is **61,440 B** with
`mkfs.erofs 1.7.1 -zlz4hc,12 --mount-point=/system_ext --all-root
--file-contexts=<plat_file_contexts> -T 0` (without `legacy-compress`), label
present. Adding `-E legacy-compress` with the local 1.7.1 fixture produced
65,536 B (one extra 4 KiB block); either size fits the 357,564,416 B capacity.
The final 1.8.1 build must record its measured size and SHA-256.

Size gates, run before `lpmake`:

```sh
check_cap() { sz=$(stat -c%s "$2"); cap=$3; echo "$1 $sz <= $cap";
  [ "$sz" -le "$cap" ] || { echo "FAIL: $1 $sz > $cap"; exit 1; }; }
check_cap system     "$O/system.img"     7374635008
check_cap system_ext "$O/system_ext.img" 357564416
check_cap product    "$O/product.img"    399507456
check_cap vendor     "$O/vendor.img"     1233125376
check_cap odm        "$O/odm.img"       1048576
check_cap boot       "$O/boot.img"       61865984
check_cap dtbo       "$O/dtbo.img"       8388608
sum=$(( $(stat -c%s "$O/system.img") + $(stat -c%s "$O/system_ext.img") \
      + $(stat -c%s "$O/product.img") + $(stat -c%s "$O/vendor.img") \
      + $(stat -c%s "$O/odm.img") ))
echo "five-image sum=$sum limit=9382658048"
[ "$sum" -le 9382658048 ] || { echo "FAIL: super budget exceeded"; exit 1; }
```

### 4.8 Assemble `super.img` with `lpmake`

The table uses the capacities of section 2.1, not the actual image sizes. Pad
copies in `$W/pad-super` to the declared partition sizes after checking that
each image is not larger than its capacity; `lpmake` reads exactly the declared
bytes. Then read the table back.

```sh
PAD="$W/pad-super"
rm -rf "$PAD"; mkdir -p "$PAD"
declare -A CAP=(
  [system]=7374635008 [system_ext]=357564416 [product]=399507456
  [vendor]=1233125376 [odm]=1048576
)
ARGS=()
for p in system system_ext product vendor odm; do
  sz=$(stat -c%s "$O/$p.img")
  [ "$sz" -le "${CAP[$p]}" ] || { echo "FAIL: $p $sz > ${CAP[$p]}"; exit 1; }
  cp --sparse=always "$O/$p.img" "$PAD/$p.img"
  truncate -s "${CAP[$p]}" "$PAD/$p.img"
  ARGS+=(--partition "$p:readonly:${CAP[$p]}:group_basic"
         --image "$p=$PAD/$p.img")
done
lpmake --device super:9437184000 --metadata-size 65536 --metadata-slots 2 \
  --super-name super --group group_basic:9432989696 \
  "${ARGS[@]}" --output "$O/super.img"
lpdump "$O/super.img" | tee "$R/super-table.txt"
stat -c '%s' "$O/super.img"
```

`lpmake --device super` must receive `9437184000`; the group maximum
`9432989696` is only the `--group` value. `lpmake` may write the full device
size with zero tail; if its output is larger than 9,382,658,048 B, verify from
`lpdump` that every extent ends before 9,382,658,048 B and only then
`truncate -s 9382658048 "$O/super.img"` (the CI margin is 52 MiB under the
device). Never cut an extent. Delete `$PAD` after the table is verified.

**Current CI difference to resolve before using its scripts unchanged.**
At branch head `d9eb3046`, `ci/make-super.sh` builds a six-partition table
(`system`, `system_ext`, `product`, `vendor`, `odm`, `vendor_dlkm`) in group
`main` with partition sizes taken from the actual images rounded to 1 MiB,
device 9,437,184,000 and margin 52 MiB; `ci/build12.sh` expects that
`super.img` and the six-partition zip route. That is not the five-partition
`group_basic` table of this recipe. Either adapt `ci/make-super.sh` and
`ci/build12.sh` to the table above, or use the `lpmake` command and the zip
recipe below and record the decision. Do not let the old script silently add
`vendor_dlkm` or replace capacities with actual sizes.

### 4.9 Zip and audit

Use the shell-installer zip with one `super.img`; this is the route that writes
the new five-partition table from a ColorOS phone. `install-logical.sh` checks
the real size of `/dev/block/by-name/super`, writes `super.img` in one pass,
and reads it back; `check-super.sh` runs before the write. The zip must not
contain the five separate images in this route.

Staging entries (use hard links for the large images so no byte of image is
copied twice on the intermediate disk):

```sh
PKG="$W/pkg"; Z="$O/OriginOS7-S20.zip"
rm -rf "$PKG" "$Z"; mkdir -p "$PKG/META-INF/com/google/android"
ln "$O/super.img" "$O/boot.img" "$O/dtbo.img" "$PKG/"
cp assets/install-logical.sh "$PKG/install-logical.sh"
sed "s/^EXPECTED=.*/EXPECTED=$(stat -c%s "$O/super.img")/" \
  assets/check-super.sh > "$PKG/check-super.sh"
cp assets/update-binary "$PKG/META-INF/com/google/android/update-binary"
chmod 0755 "$PKG/META-INF/com/google/android/update-binary"
cp assets/updater-script.shell "$PKG/META-INF/com/google/android/updater-script"

# images.sha256: SHA256, size, name; install-logical.sh and audit both read it.
for f in super.img boot.img dtbo.img; do
  printf '%s  %s  %s\n' "$(sha256sum "$O/$f" | cut -d' ' -f1)" \
    "$(stat -c%s "$O/$f")" "$f"
done > "$PKG/images.sha256"
{
  echo "super $(stat -c%s "$O/super.img") bytes"
  echo "boot $(stat -c%s "$O/boot.img") bytes"
  echo "dtbo $(stat -c%s "$O/dtbo.img") bytes"
} > "$PKG/FLASH-INFO.txt"

( cd "$PKG" && zip -r -6 "$Z" \
    super.img boot.img dtbo.img install-logical.sh check-super.sh \
    images.sha256 FLASH-INFO.txt META-INF )
ls -l "$Z"; sha256sum "$Z"
```

Run the offline checks on the resulting zip:

```sh
bash tools/audit/audit-zip.sh "$Z" --deep | tee "$R/audit-zip.txt"
grep -q '^VERDICT: PASS' "$R/audit-zip.txt"
python3 tools/preflight/check-boot-fstab.py "$Z"    # C16: system_ext + product nofail
bash tools/verify/check-zip.sh "$Z"                 # if present on the branch
```

The audit must end with `VERDICT: PASS` and no `[REFUS]` line. Its `--deep`
pass streams `super.img` once to hash it and to measure the zero tail; it
requires a raw (not sparse) super image with liblp magic at offset 4096. The
zip command above, the `lpmake` command, and `audit-zip.sh --deep` on a real zip
were not executed while preparing this document: building `super.img` and a zip
was out of scope, and no source images are present in the research chat.

## 5. Order of gates and records

Record in `reports/last-run.md` (or a rebase report) at each gate:

1. Input SHA-256 values and extracted-image sizes (ColorOS and vivo).
2. Tree before/after debloat and removed-byte sum; packed `system.img` size,
   `system_ext.img` size and SHA-256.
3. Mapping 30.0 pair digests; VNDK APEX size and digest.
4. `hidl-libs-stage.txt` with `rows=48`, `failed=0`, and SHA-256 of each staged
   file (the manifest digest is the check).
5. `vendor_sepolicy.cil` before/after apply, statement count 60; after first
   boot, revert result, zero statements, final CIL digest and allow rules.
6. boot fstab proof (`tools/verify/boot-fstab.py`): `/system_ext` erofs nofail,
   `/product` nofail, no `vendor_dlkm` row; boot size ≤ 61,865,984 B.
7. Each rebuilt image's feature bytes `e2e1f5e0` / `00000000`, `fsck.erofs`
   exit 0, and the five-image capacity and 9,382,658,048 B total gate.
8. `super-table.txt` from `lpdump`; `super.img` size, SHA-256, and margin.
9. Zip size/SHA-256; `audit-zip.txt` ending `VERDICT: PASS`; C16 result; any
   warning and its reason.

## 6. Verification status

### Executed on fixtures in this change

- `bash -n tools/device/stage-hidl-libs.sh` passes. On a temporary fixture with
  two dummy files (one `arm64` → `/system/lib64`, one `arm` → `/system/lib`):
  first run exit 0 with 2 `OK` and mode 0644; second run exit 0 with 2
  `UNCHANGED`; a same-size byte change in one source gave exit 1 with
  `FAIL ... sha256 mismatch` and `SKIP` for the other row, and no file was copied
  into the fresh tree. A size change also gave exit 1 and no copy.
- `sh -n hw/sepolicy/02-vendor-permissive.sh` and `bash -n
  tools/audit/audit-zip.sh` pass. On a fixture `vendor_sepolicy.cil` declaring
  only the 60 names, the exact 60-domain `--tree --cil-dir --apply` command
  wrote 60 `(typepermissive ...)` lines (exit 0); `--revert` restored the
  pre-run SHA-256 (exit 0) and left 0 statements. The real ColorOS-tree
  measurement (0 → 60, 1,470,557 → 1,473,020 B, SHA-256
  `6e4715a9...` → `e4a7e658...`, exact revert) is the measurement recorded in
  `docs/BOOT-PATH.md`.
- EROFS commands were run with the local **mkfs.erofs 1.7.1** (not 1.8.1) on a
  fixture `/system` tree and on the existing minimal `system_ext` tree, using
  the exact option shape `-zlz4hc,12 -E legacy-compress --mount-point=...
  --file-contexts=... -T 0`: both exit 0, magic `e2e1f5e0`, `feature_incompat
  00000000`, `fsck.erofs` exit 0. The minimal `system_ext` fixture measured
  65,536 B with `-E legacy-compress`; `dump.erofs` showed the Xattr data
  (60 bytes for `bin/hwservicemanager`, 16 for the rc file). The 61,440 B value
  in `BOOT-PATH.md` was measured without `-E legacy-compress`; the exact 1.8.1
  result must be recorded by the build.
- Fixture artifacts were in `work/fixtures/` and were removed after the tests.

### Not executed here

- `mkfs.erofs 1.8.1` exact and `ci/erofs-pin.sh`: 1.8.1 is not installed in
  this workspace; the local EROFS test used 1.7.1. `ci/erofs-pin.sh` builds it
  on the build runner and verifies the probe.
- Downloading or extracting the real ColorOS or vivo images, extracting the 48
  real library files, rebuilding the real `system`/`product`/`vendor` images,
  applying the boot fstab edit to the real ColorOS `boot.img`, and checking
  real SELinux labels by mounting the final images.
- `lpmake`/`lpdump`: not installed locally, and building `super.img` is
  forbidden for this turn. The command is specified but not run.
- Creating the zip, running `tools/audit/audit-zip.sh --deep` on it, and running
  `tools/preflight/check-boot-fstab.py` or `tools/verify/check-zip.sh` on a real
  zip: forbidden for this turn because no images and no zip are built.
- Any phone operation: no flash, no boot, no first-boot denial collection and no
  `typepermissive` removal on a device. The actual 1.8.1 image sizes, real
  SELinux compile on the device, VINTF behavior and boot result remain open.
