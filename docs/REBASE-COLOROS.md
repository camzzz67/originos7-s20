# Rebuild OriginOS 7 on the ColorOS 16.0.5 base (`x1s`)

This document is the analysis and the ordered rebuild plan for moving the
OriginOS 7 port for the Galaxy S20 (`x1s`, SM-G980F / SM-G981B, Exynos 990)
onto a base that is verified to start on this phone. It defines what comes
from the ColorOS 16.0.5 port, what comes from OriginOS 7, what must be adapted,
and in which order to do the work.

No zip is built in this change. The boot result of the rebuilt port is a
matter for the device run and its logs; see
[`BOOT-LOG-KIT.md`](BOOT-LOG-KIT.md) for the capture procedure.

## 1. Decision

Use the ColorOS 16.0.5 port by MiguelBarreto7669 as the hardware, boot and
installer base, and replace its system payload with the vivo OriginOS 7
payload (`system`, `product`, `system_ext`, `mi_ext`).

The reason is measured. The v4 and v5 builds used a hardware layer that does
not start on this phone, and changing the system between v4 and v5 did not
change the boot result:

| Fact measured this week | Value |
|---|---|
| v4 flash | `super` written, read-back hash matched, EROFS partitions mounted by TWRP |
| v4 result | bootloop, return to TWRP, with the pack `boot.img` and with the stock `boot` |
| `boot.img` in v4 and v5 | unchanged; SHA-256 prefix `a2b42d10…`, header board `SRPSI19A018KU` from a SWREV 18 firmware |
| Phone firmware | `G981BXXSNHYB1`, SWREV 23 |
| TWRP | ArtisanROM 3.7.1_12 |
| `vendor` in v4/v5 | Samsung factory Android 11 |
| `system` in v4/v5 | vivo Android 17 |
| Crash logs read from TWRP | none: `/sys/fs/pstore` empty, no `last_kmsg` |

A boot image with a SWREV 18 header, unchanged between two builds, and a
vivo Android 17 system on top of a Samsung Android 11 vendor is not the stack
that the ColorOS 16.0.5 port uses. The ColorOS port is the reference that is
reported to start on `x1s` and is used as a daily driver by its author, with
SD card and OTG as the reported bugs. The rebuild therefore starts from that
base instead of changing the v4/v5 pack again.

## 2. Verified references and inputs

| Role | Source | Details |
|---|---|---|
| Primary base | ColorOS 16.0.5 port for Galaxy S20 series, by MiguelBarreto7669 | XDA thread <https://xdaforums.com/t/rom-port-16-coloros-16-0-5-port-for-galaxy-s20-series.4805175>. Base device: OnePlus Ace 3 Pro (`corvette`). Base firmware: `UKQ1.231108.001`, ColorOS 16.0.5. TWRP flashable zip. `x1s` tested by the author; reported as daily driver; reported bug: SD card and OTG. |
| Kernel source | <https://github.com/Android-Artisan/android_kernel_samsung_exynos990> | Linux 4.19 non-GKI kernel used by the base and by the current project. |
| Base vendor and kernel | Android Artisan | Credited by the ColorOS port for base `vendor` and kernel. |
| Boot patches and build tools | MysticGSI | Credited by the ColorOS port. |
| Root fixes | Alessandro_guamp | Credited by the ColorOS port for KernelSU fixes. |
| Exynos IMS fixes | komori, phhusson | Credited by the ColorOS port. |
| Debloat list | Venusidk | Credited by the ColorOS port. |
| Base testers | MiguelBarreto7669 (`x1s`), risk_b (`y2s`), SamsungS8Hype (`z3s`) | Per the XDA first post. |
| Other verified bases | BenlyROM OneUI 8.x Exynos, ArtisanROM Aether | <https://github.com/benly-binh24/BenlyROM>; <https://github.com/ArtisanROM/ArtisanROM>. Use as comparison points for vendor/boot behaviour and rollback, not as a mixed source. |
| OriginOS payload | vivo X500, OriginOS 7, Android 17, build `17.0.14.9.W10.V000L1`, model `PD2609` | OTA with `payload.bin`; current project extracts `system`, `product`, `system_ext`; the rebuild adds `mi_ext`. See [`SOURCES.md`](SOURCES.md). |

The exact URL of the ColorOS 16.0.5 zip and its hash must be recorded in the
build report when the zip is downloaded. The XDA thread hosts the 16.0.5
build on Google Drive and a fingerprint/gesture hotfix on pixeldrain; the
build is a manual port and its author says no ROM source is published. The
kernel source is the Android-Artisan repository above.

## 3. Layer ownership

### 3.1 Taken from the ColorOS 16.0.5 base

Take these as one tested combination. Do not mix one item with the v4/v5 pack
or with ArtisanROM Aether unless a later measurement replaces the whole
combination and the new hashes are recorded.

| Item | What to take | Why | Checks before use |
|---|---|---|---|
| Kernel and `boot.img` | The `boot.img` installed by the ColorOS 16.0.5 zip: kernel built from the Android-Artisan tree with the base boot patches, DTB, ramdisk, first-stage init and fstab | This is the boot chain that matches the base vendor and the base partition table | SHA-256, boot header v2, board name, kernel version, image size against the `boot` partition (61 865 984 bytes on `x1s`), ramdisk contents |
| `dtbo.img` | The `dtbo.img` installed by the ColorOS zip | Device-tree overlays for the same kernel/board revision | SHA-256, number of overlays, keep paired with `boot.img` |
| `vendor` | The `vendor` image installed by the ColorOS zip, or the exact factory `x1s` image the zip is built against when its installer leaves `vendor` untouched | Samsung hardware HALs, firmware, init scripts, fstab, VINTF fragments and SELinux policy for Exynos 990 | SHA-256, EROFS superblock or ext4 type, `build.prop` fingerprint, mount with `fsck.erofs` |
| `odm` | The `odm` image of the same base, when present | Board-specific configuration | SHA-256, contents |
| Boot patches | Every boot-time change carried by the base: ramdisk/init/fstab edits, first-stage mount logic, SELinux policy or property overrides, boot compatibility files, and the base's Exynos IMS patches | These changes make the Samsung vendor, the kernel and the donor framework agree | List each patch, its target path, and whether it is hardware/boot glue or ColorOS-only behaviour; carry only boot/hardware glue into the new build |
| Partition table | The logical partition set, group, attributes and installer logic of the ColorOS zip | The base init, fstab and installer expect this layout, including the separated `product` / `my_product` layout described in the XDA changelog | Extract and record every partition name, size, filesystem, group and slot; verify with `lpdump` and `lpmake`; keep the total inside the S20 `super` (9 437 184 000 bytes) |
| TWRP zip installer | The base `META-INF/com/google/android/update-binary` and its script/installer logic, including model guard, backup and dynamic-partition handling | This installer is known to run in TWRP on `x1s` and to install the base | Read the script; keep the base write order and read-back; adapt the payload list to the new images; keep SM-G980F / SM-G981B / `x1s` guard and `boot` + `dtbo` backup |

The base also ships system-side files (for example ColorOS framework files,
Oppo/ColorOS apps, preloaded Google apps and a KernelSU-Next app). Those are
not part of the hardware layer and are not shipped in the OriginOS rebuild.
Only files that the boot chain or a hardware HAL needs are extracted and
reapplied to the OriginOS side.

### 3.2 Taken from OriginOS 7

These come from the vivo X500 OTA, build `17.0.14.9.W10.V000L1`, and form the
system of the rebuild:

| Partition | Role | Notes |
|---|---|---|
| `system` | Android 17 framework, runtime, system services, vivo core apps | Rebuild as EROFS with `--mount-point=/system` and `--file-contexts` from the vivo tree; debloat to fit the S20 `super` budget |
| `product` | Product configuration, product apps, overlays, product contexts | Rebuild as EROFS with `--mount-point=/product` and `product_file_contexts`; keep the vivo product tree |
| `system_ext` | System extensions tightly coupled with the framework | Rebuild or reuse the vivo image; keep `system_ext_file_contexts` when rebuilt |
| `mi_ext` | OriginOS extension partition from the vivo payload | Extract it explicitly with `payload-dumper-go`; record its mount point, size and contents; add it to the super table and mount path |

The OriginOS payload keeps its Android 17 framework and vivo identity, with
the project branding and properties: `ro.product.model=S20`,
`ro.product.device=x1s`, and the branding line
`Origin OS 7 for S20 by camzzz | TikTok: flobrg59`.

### 3.3 Not shipped from the ColorOS base

- ColorOS `system`, `product`, `system_ext` and `my_product` content as the
  running system.
- Oppo/ColorOS apps, Breeno, OPPO camera app, OPPO fingerprint shim and
  ColorOS-only overlays.
- The preloaded KernelSU-Next app, Play Store or Gboard from the ColorOS zip;
  rooting and GApps are separate project layers and must be chosen
  deliberately.
- The ColorOS debloat list as-is; OriginOS uses the project's vivo debloat
  list.

## 4. What must be adapted

### 4.1 Boot chain and first-stage mount

The ColorOS base boots its own system with a ramdisk/first-stage init,
`fstab` and boot patches that match its partition layout and SELinux policy.
OriginOS brings a different framework version (Android 17) and its own
`init`, `libfs_mgr`, SELinux policy and APEX set.

- Start from the ColorOS boot chain because it is the part that starts on this
  phone with the Samsung vendor.
- Check which files the boot ramdisk loads from the system images (for
  example SELinux mapping, compatibility matrices and `fstab` entries). The
  current project already measures two files read at boot:
  `etc/selinux/mapping/30.0.cil` and
  `etc/vintf/compatibility_matrix.4.xml`. Carry the versions required by the
  ColorOS base into the OriginOS `system` / `system_ext` tree, or adjust the
  boot chain deliberately. Record which choice was made.
- Keep the first-stage `fstab` and dynamic-partition mount names in sync with
  the table actually written by the installer.
- Compare the OriginOS `init` / `libfs_mgr` / `libfs_mgr_binder` set with the
  base boot ramdisk and the project's [`BOOT-PATCHES.md`](BOOT-PATCHES.md)
  measurements before replacing any of them.

### 4.2 Partition layout, `my_product` and `mi_ext`

- Extract the ColorOS partition table first. The XDA changelog states that
  `product` and `my_product` are separated from `system` in 16.0.5, so expect
  at least a `my_product` logical partition in addition to the usual
  `system`, `system_ext`, `product`, `vendor` and `odm`.
- Add `mi_ext` from the OriginOS payload to the union of partitions and mount
  points. If the base `fstab` and init have no `mi_ext` entry, add the mount
  and the SELinux context, or place the equivalent content where OriginOS
  expects it. Record the decision.
- Decide what happens to `my_product`. Either keep a small adapted
  `my_product` partition for base hardware configuration and permissions, or
  remove the base mounts and init references to it after the ColorOS system is
  replaced. Do not leave a dangling fstab entry or a partition the installer
  does not write.
- Compute the final table with the image sizes, round to 1 MiB as the current
  build does, and verify every image is at most its partition. The `super`
  partition is 9 437 184 000 bytes on the S20; keep the metadata slots and
  group attributes consistent with the ColorOS installer. Do not assume the
  five-partition table of v4/v5 is sufficient.

### 4.3 SELinux and file contexts

- Rebuild each OriginOS EROFS image with its own `--mount-point` and
  `--file-contexts` (`plat_file_contexts`, `product_file_contexts`,
  `system_ext_file_contexts`, and the policy for `mi_ext`). Keep the `/system/`,
  `/product/`, `/system_ext/` prefixes in the context files. Verify labels by
  mounting the image and reading `security.selinux` with `getfattr`; extraction
  drops xattrs and cannot prove labels.
- Keep the ColorOS base vendor policy and any boot-time SELinux patches.
  Add rules only for hardware paths the Samsung vendor exposes; do not copy
  ColorOS app policy wholesale.
- Check that the mode the base boots with (permissive or enforcing) is kept
  or changed deliberately, and record how it is set.

### 4.4 VINTF, VNDK, APEX and framework-to-vendor interfaces

- The vivo `system` / `system_ext` manifest and compatibility matrix declare
  Android 17 HAL requirements (including AIDL radio and vivo HALs) that the
  Samsung Android 11 vendor does not provide. Adapt the OriginOS VINTF
  declarations to the Samsung vendor HALs, using the project's existing
  measurements in [`BOOT-PATCHES.md`](BOOT-PATCHES.md), [`NETWORK.md`](NETWORK.md),
  [`DISPLAY.md`](DISPLAY.md), [`FINGERPRINT.md`](FINGERPRINT.md) and
  [`CAMERA.md`](CAMERA.md).
- Keep the VNDK and APEX versions required by the boot chain and by the
  Samsung vendor HALs. Do not remove an APEX or VNDK library that the base
  `init`/`libfs_mgr` or a vendor HAL opens at boot.
- Treat any ColorOS base change that touches VINTF or VNDK as part of the
  hardware layer only if it is required for the Samsung vendor; otherwise
  leave it out.

### 4.5 Hardware glue from the ColorOS base

The ColorOS base carries fixes that are valuable for the S20 even though its
framework is replaced:

- Exynos IMS fixes (VoLTE, VoWiFi, SMS, calls, data) credited to komori and
  phhusson, and the base's APN/CarrierConfig fixes.
- Display fixes such as the 120 Hz flicker fix and brightness handling.
- Samsung fingerprint bridge and touch-panel hooks, including the
  `/system/etc/s20_fixes` files noted in the project's fingerprint analysis.
- Kernel-side root support if the kernel is kept, with the matching userspace
  choice.

Do not ship ColorOS framework code to get these functions. Extract the
specific files, properties, init hooks and permissions, classify each as
hardware glue or ColorOS-specific, and reapply the hardware glue to the
OriginOS tree or to the base `vendor`/`odm` where it belongs. Then verify each
function with the project's `hw/` tools.

### 4.6 Properties and identity

- Keep `ro.product.model=S20`, `ro.product.device=x1s`, the OriginOS build
  fingerprint and the project branding.
- Keep the Samsung vendor fingerprint and `ro.vendor.api_level` consistent
  with the base vendor; do not let ColorOS or vivo device properties overwrite
  the ones the vendor init reads.
- Keep the `super` size, partition names and boot arguments in sync between
  the build scripts, the installer and the documentation.

### 4.7 Installer

- Start from the ColorOS TWRP installer and keep its write order and
  read-back logic.
- Replace the payload list with the new images: OriginOS `system`, `product`,
  `system_ext`, `mi_ext`; base `vendor`, `odm`; base `boot.img` and
  `dtbo.img`; the `super` table matching these images.
- Keep the model guard (`SM-G980F` / `SM-G981B`, device `x1s`), backup of
  `boot` and `dtbo`, pre-write size check, and post-write SHA-256 read-back.
- Check that the installer does not erase the backup during `Format Data`;
  keep the backup on the microSD card as the ColorOS install steps do.
- Do not reuse the v4/v5 installer unchanged: it was built around the old
  five-partition table and the old boot image.

## 5. Ordered rebuild steps

The work is split so that each step has an output and a check. No step claims
a boot result.

### Step 0 — Freeze the inputs

1. Download the ColorOS 16.0.5 zip and the vivo OriginOS 7 OTA.
2. Record URL, file size, SHA-256 and download date for both in a build report.
3. Keep the ColorOS kernel source commit and the Android-Artisan kernel tree
   reference used by the base.
4. Copy the official TWRP/ArtisanROM Odin pack and the stock firmware for the
   exact model as rollback assets, outside the repository.

Output: a hashed input list.

### Step 1 — Audit the ColorOS zip

1. List the zip contents without flashing anything.
2. Extract and read `META-INF/com/google/android/update-binary`,
   `updater-script` or the shell installer, and every partition or image
   metadata file (`dynamic_partitions_op_list`, `super` metadata, `lpmake`
   inputs, `images.sha256`, `FLASH-INFO.txt`, or the base's equivalent).
3. Hash every image and extract `boot.img`, `dtbo.img`, `vendor`, `odm` (if
   present) into a work directory.
4. Write the base inventory: partition name, size, filesystem, group,
   attributes, mount point, and whether the base installer writes or keeps it.
5. List every boot patch and system file the base adds outside the standard
   partitions, with source and destination.

Output: `reports/` base inventory and hashes; the exact partition table to
reproduce.

### Step 2 — Audit the vivo payload

1. Extract `system`, `product`, `system_ext` and `mi_ext` from the vivo
   `payload.bin` with `payload-dumper-go`.
2. Record each image's size, filesystem, mount point from the vivo fstab and
   the SHA-256.
3. Check SELinux labels on the original images by kernel mount or `getfattr`
   where supported; record the context files and APEX/VNDK versions.
4. Record the vivo debloat and `mi_ext` contents relevant to mounting and
   permissions.

Output: payload inventory and sizes against the S20 `super` budget.

### Step 3 — Design the partition table and mount map

1. Build the union of the ColorOS-required logical partitions and the four
   OriginOS payload partitions.
2. Resolve `my_product` and `mi_ext` mount points and the matching `fstab` /
   init entries.
3. Use `lpmake` to build an empty table and a test `super` layout with the
   real image sizes, inside 9 437 184 000 bytes.
4. Verify with `lpdump` and `lpmake` read-back; confirm every partition name
   is unique and every image fits.

Output: final table definition, group and sizes, and a fit report.

### Step 4 — Build the OriginOS payload images

1. Apply the project's vivo debloat list to `system` and `product` to fit the
   budget; keep the ColorOS base out of the shipped payload.
2. Rebuild `system`, `product`, `system_ext` (and `mi_ext` if it must be
   rebuilt) as EROFS with `-zlz4hc`, matching mount points and the correct
   `--file-contexts`; keep the kernel's EROFS feature compatibility (see
   [`IMAGES.md`](IMAGES.md) for the `legacy-compress` finding).
3. Add the base-required boot compatibility files to the appropriate OriginOS
   partition, or patch the boot chain deliberately.
4. Apply the color/branding properties and model values.
5. Verify with `fsck.erofs`, kernel-mount label checks, APEX/VNDK presence
   checks and checksum read-back.

Output: image files with sizes and SHA-256 values, and the image check report.

### Step 5 — Assemble the new TWRP zip

1. Start from the ColorOS installer files and keep the verified write order.
2. Put in the zip: OriginOS `system`, `product`, `system_ext`, `mi_ext`
   images; base `vendor`, `odm` (as the base format requires); base `boot.img`
   and `dtbo.img`; `super` table or metadata for the new layout; model guard,
   backup and hash read-back logic.
3. Verify offline: zip structure, required members, image sizes against the
   table, image hashes, `boot.img` size against the 61 865 984-byte `boot`
   partition, model guard and installer syntax. Reuse the project's existing
   audit and preflight tools where they apply, and update them for `mi_ext`
   and the new table.
4. Record the zip size and SHA-256.

Output: one flashable zip candidate for the phone run, plus its offline
verification report. No zip is built in this change; this step is the next
implementation task.

### Step 6 — Device run and evidence collection

1. On the phone, keep the TWRP backup of `boot` and `dtbo`, the ColorOS base
   zip, the new zip and the stock firmware available.
2. Before the first candidate flash, run the base ColorOS 16.0.5 zip on the
   phone when a clean reference is needed, and capture logs with
   [`BOOT-LOG-KIT.md`](BOOT-LOG-KIT.md) to confirm the base state.
3. Flash the OriginOS candidate, boot it, and run the boot-log kit. The kit
   captures pstore/ramoops, `last_kmsg`, `dmesg` and the TWRP log around the
   reboot and stores the run in `reports/device/<RUN_ID>/`.
4. Read `MANIFEST.md` and the inventories first. Change one boot-level factor
   per attempt: partition table or mount entry, boot compatibility file,
   SELinux label or rule, VINTF declaration. Keep the ColorOS boot/dtbo/vendor
   combination fixed unless a whole replacement is tested.
5. Use the logs to decide the next change; do not infer a result from a
   silent screen.

Output: run report with hashes and the next single change.

### Step 7 — Hardware bring-up

After a candidate reaches Android and reports boot completion, validate the
S20 functions in the project's established order: display/touch/brightness,
Wi-Fi/Bluetooth, mobile data/SMS/calls/IMS, audio, camera, fingerprint, USB,
SD card/OTG. Use the existing `hw/` probes and update the function status
tables with measured results. Carry over the ColorOS base's known SD/OTG bug as
an open item until it is resolved.

## 6. Risk list and decision points

| Risk | Check | Decision point |
|---|---|---|
| OriginOS `init` / `libfs_mgr` incompatible with the Samsung vendor or ColorOS boot ramdisk | Offline symbol/ELF comparison and boot log | Keep the ColorOS boot chain and adapt system files, or test one OriginOS boot file at a time |
| Boot expects `my_product` or files that are not in OriginOS | Base fstab/init audit and boot log | Keep an adapted `my_product` or remove its mount references |
| `mi_ext` has no mount or context in the base | Base fstab and SELinux audit | Add the mount/context or relocate the content |
| OriginOS Android 17 VINTF HALs absent from Samsung Android 11 vendor | `checkvintf` / VINTF file comparison | Adapt OriginOS manifest/matrix to Samsung HALs before first boot, then refine per HAL |
| EROFS features unreadable by the base kernel | Compare image superblock with kernel `erofs_fs.h` compatibility | Rebuild with the accepted layout (`legacy-compress` when required) |
| SELinux labels lost during EROFS rebuild | Kernel mount + `getfattr` check | Fix `--mount-point` / context file paths before packaging |
| ColorOS framework dependencies inside base patches | Read every extracted base patch | Reapply only hardware/boot glue to OriginOS; drop ColorOS-only changes |
| Boot image or table mismatch | Size/hash checks before first write | Stop before writing if any check fails |
| Known base SD card / OTG bug | Device test after bring-up | Track as open item; do not mix a fix into a boot experiment |

## 7. Deliverables of this change

- This plan: `docs/REBASE-COLOROS.md`.
- The boot log capture procedure and kit:
  [`BOOT-LOG-KIT.md`](BOOT-LOG-KIT.md), `tools/device/boot-log-kit/`,
  `reports/device/README.md`.

The next implementation task is Step 1 to Step 5: audit the ColorOS zip and
the vivo payload, then build the first OriginOS-on-ColorOS zip candidate. No
zip is produced in this change.

## 8. Sources and credits

- **MiguelBarreto7669** — ColorOS 16.0.5 port for Galaxy S20 series (`x1s`,
  `y2s`, `z3s`), base OnePlus Ace 3 Pro (`corvette`), XDA thread
  <https://xdaforums.com/t/rom-port-16-coloros-16-0-5-port-for-galaxy-s20-series.4805175>.
- **Android Artisan / ArtisanROM Aether** — Exynos 990 base vendor, kernel,
  TWRP base and Odin pack. <https://github.com/Android-Artisan/android_kernel_samsung_exynos990>,
  <https://github.com/ArtisanROM/ArtisanROM>.
- **MysticGSI** — boot patches and build tools credited by the ColorOS port.
- **Alessandro_guamp** — KernelSU fixes credited by the ColorOS port.
- **komori**, **phhusson** — base Exynos IMS fixes credited by the ColorOS
  port.
- **Venusidk** — debloat list credited by the ColorOS port.
- **risk_b** (`y2s`) and **SamsungS8Hype** (`z3s`) — base testers credited
  by the ColorOS port.
- **BenlyROM** (`benly-binh24/BenlyROM`) — verified OneUI 8.x Exynos base,
  used as a comparison reference.
- **vivo** — OriginOS 7 payload from the X500 OTA, build
  `17.0.14.9.W10.V000L1`.
- **Samsung** — Galaxy S20 hardware, factory vendor/odm and stock firmware.
- **Project contributors and tools** — camzzz / Matt for the OriginOS port and
  documentation; erofs-utils, `lpmake` / `lpunpack`, `payload-dumper-go`,
  `brotli`, `sdat2img`, `mkfs.erofs`, `fsck.erofs`, `getfattr`; full
  third-party list in [`THIRD-PARTY.md`](../THIRD-PARTY.md) and
  [`CREDITS.md`](../CREDITS.md).
