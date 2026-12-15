# Boot certainty: measured facts, and what this build still misses

Status: 2026-12-14, second pass. No image from this repository has booted on an
SM-G981B. Nothing in this page changes that fact. This version replaces the
first ranking with measurements taken from the release `v3` zip itself.

## 0. What was measured, and how

The `v3` zip is 9 436 060 681 bytes. It is not a GitHub release asset; its
release page gives a link and a SHA256. The file was read in place with HTTP
range requests, never downloaded whole, and never written to a phone or to a
partition.

| Step | What was read | Result |
|---|---|---|
| 1 | ZIP64 central directory at byte 9 436 059 958 | 9 entries; `super.img` is stored (method 0), data at byte 18 666, 9 382 658 048 bytes. The zip is `zip -0`. |
| 2 | `super.img`, first 4 MiB | liblp geometry at 4 096, metadata at 12 288, version 10.0, table checksum valid. `system`: start 1 048 576, size 5 524 946 944. |
| 3 | The `system` byte range, 5 524 946 944 bytes | EROFS, magic `e2e1f5e0` at 1 024; SHA256 `56aafaa21fa0c0c5dece695a43bdc8ac53d6a9e0c0a5e00a47beedfa44b97b3f`. |
| 4 | `/apex` of that image | 36 entries. **No `com.android.vndk.*`. 0 matches for `vndk`.** |
| 5 | The `boot.img` of the zip, 44 994 560 bytes | Header v2, page 2 048; SHA256 `3521f615…` — the pin. Ramdisk 693 594 bytes, 12 entries, `init` and `fstab.exynos990`; no `prop.default`. |
| 6 | `/etc/selinux/mapping` of the same image | `202404`, `202504`, `202604`, `31.0` to `34.0`. **No `30.0.cil` and no `30.0.compat.cil`.** |
| 7 | The `vendor.img` of `base-v1.0.0` | EROFS; `/etc/selinux/vendor_sepolicy.cil` 1 470 342 bytes, sha256 `2575ead5…`. |

Tools: `fsck.erofs` 1.7.1 and `dump.erofs` from the Ubuntu package, plus
Python 3 and `readelf`. No build was run.

## 1. Sources

| # | Source | Date | Device | System | Vendor | Claim |
|---|---|---|---|---|---|---|
| S1 | [ColorOS 16.0.5 port for Galaxy S20 series](https://xdaforums.com/t/rom-port-16-coloros-16-0-5-port-for-galaxy-s20-series.4805175) | 2026-10-15 | `x1s`, `y2s`, `z3s` | ColorOS 16.0.5, base OnePlus Ace 3 Pro, Android 16 | ArtisanROM vendor and kernel; vendor API level not stated | Author and users report boots. Not verified here. |
| S2 | [OriginOS 5 port for Galaxy A50](https://xdaforums.com/t/rom-beta-a50-originos-5-android-15-port.4796857) | 2026-08-01 | SM-A505x | OriginOS 5, Android 15 | Samsung A50 vendor; API level not stated | Author and users report boots. |
| S3 | [OriginOS 5 for Galaxy A21s](https://xdaforums.com/t/shared-originos-5-0-for-samsung-galaxy-a21s.4796748) | 2026-07-31 | SM-A217x | OriginOS 5; Android version not stated | Not stated; a vivo repartitioner, Atlas kernel and vbmeta disabler are required | Lists "Permissiver" as a requirement. |
| S4 | [OriginOS 6 GSI port for Galaxy A24](https://xdaforums.com/t/rom-originos-6-a24-ninine-new-chapter-vol-1-originos-6-gsi-port-for-samsung-galaxy-a24-sm-a245f.4800573) | 2026-09-04 | SM-A245F | OriginOS 6, Android 16 | Stock `A245FXXS9DYG1` | Confirmed by author; patched vbmeta required. |
| S5 | [Running AOSP 17 on a Galaxy A53](https://gist.github.com/josephspurrier/63596ccb610df093683b22e2563c6abf) | 2026-09-14 | SM-A536E | AOSP 17, `CP2A.260605.012`, SDK 37 | Samsung Android 12, API 31 | Boots enforcing after three byte patches. Self-published. |
| S6 | [DOOGEE S55 root-cause report](https://github.com/GodsQuantum/doogee-s55-android-11/blob/main/docs/ROOT-CAUSE-HEALTHD-VENDOR-2026-10.md) | 2026-10-10 | DOOGEE S55 | Android 11 GSI | Oreo vendor, VNDK 26 | Enforcing against an old vendor after linker repairs. |
| S7 | `y2s` reference port, this repository | 2026-12-07 | `y2s` | OriginOS 7, Android 17 | Factory `G986BXXSNHYB1`, Android 11, VNDK 30 | Published as booting; no boot log supplied. |

## 2. Two hard gates are absent from the `v3` system: the 30.0 mapping and the VNDK APEX

### 2.1 The SELinux mapping for the factory vendor is absent

The `vendor` declares `plat_sepolicy_vers.txt` = `30.0`. Android 17 `init`
builds `/system/etc/selinux/mapping/30.0.cil` before it calls `secilc` and
stops with `Unable to open SELinux policy` when the file is missing. In the
`v3` system image, `etc/selinux/mapping` holds:

```
202404.cil  202404.compat.cil  202504.cil  202504.compat.cil
202604.cil  31.0.cil  31.0.compat.cil  32.0.cil  32.0.compat.cil
33.0.cil  33.0.compat.cil  34.0.cil  34.0.compat.cil
```

`30.0.cil` is **ABSENT**, and so is `30.0.compat.cil`. The `system_ext`
mapping directory holds the same versions and no 30.0 either. This is the
first cause in the boot chain: without it, `init` does not reach the second
stage. The file exists in the current build tree (`hw/sepolicy/mapping/`,
123 876 bytes, sha256 `006abf97…2b58fd`) and the build installs it, but the
packed `v3` `system` predates that stage.

### 2.2 The VNDK 30 APEX is absent

**No. It is absent.**

Evidence, in the order it was read:

1. `super.img` in the zip is 9 382 658 048 bytes, the SHA256 of the release
   page (`35b917fd…`), stored uncompressed.
2. Its liblp table names `system` at byte 1 048 576 of `super`, size
   5 524 946 944. That range was copied out and checked: EROFS, SHA256
   `56aafaa2…`.
3. `/apex` in that image holds **36** entries: `adbd`, `adservices`,
   `apex.cts.shim`, `appsearch`, `art`, `bt`, `configinfrastructure`,
   `conscrypt`, `crashrecovery`, `devicelock`, `extservices`, `healthfitness`,
   `i18n`, `ipsec`, `media`, `media.swcodec`, `mediaprovider`,
   `neuralnetworks`, `npumanager`, `ondevicepersonalization`, `os.statsd`,
   `permission`, `profiling`, `resolv`, `rkpd`, `runtime`, `scheduling`,
   `sdkext`, `telephonycore`, `tethering`, `tzdata`, `uprobestats`, `uwb`,
   `virt`, `webapp`, `wifi`.
4. There is no `com.android.vndk.v30.apex`, no v31 to v34, and no `vndk`
   string in any file name of `/apex`. A file that is absent has no size and
   no SHA256 to report.

Why `ci/vndk.sh` is not visible in this zip:

- `docs/RELEASE-V3.md` §3 and §5 say the zip replaces only `boot.img`,
  `images.sha256` and `FLASH-INFO.txt`, and that `super.img` "was not rebuilt:
  it is the image of the first build".
- The `system` partition here is 5 524 946 944 bytes. The build that ran the
  VNDK stage produced a `system` image of 7 313 661 952 bytes
  (`reports/last-run.md` §17). Two different images: the APEX was added to the
  later one, not to the one packed in `v3`.
- The `ci-report` preflight line `PASS C15` was produced at 21:01 on the newer
  `out/OriginOS7-S20.zip`, after the `v3` upload. It is not a statement about
  the `v3` bytes.

Consequence: the `v3` zip has never contained the VNDK 30 APEX or the 30.0
mapping. The stages are correct in the current build tree; the published zip
predates them.

## 3. Point 4: `libhidlbase`, `libhwbinder`, and `hwservicemanager`

Measured in the same `system` image and in `vendor.img` of `base-v1.0.0`.

| File | Partition | Bytes | SHA256 | SONAME |
|---|---|---|---|---|
| `lib64/libhidlbase.so` | `system` | 710 992 | `651ff47305a2554c44962cb6fe1a442b4595ea0a45cea0082036fb44adb1cee5` | `libhidlbase.so` |
| `lib64/libhwbinder.so` | `system` | 35 336 | `b73a5e3724b8b05d8a3b7ea968fb9e0c216f751230a5c04785f0211b27367114` | `libhwbinder.so` |
| `lib64/libhidlbase.so` | `system_ext` | — | — | **ABSENT** (244 entries, none is this one) |
| `lib64/libhwbinder.so` | `system_ext` | — | — | **ABSENT** |
| `lib64/libhidlbase.so` | `vendor` | — | — | **ABSENT** |
| `lib64/libhwbinder.so` | `vendor` | 10 824 | `d286de72a01d95c552cb699a6e0bcc50b953ff0cd744635ce614353f260e60cc` | `libhwbinder.so` |

`hwservicemanager` is **not** in `/system/bin` as a file. It is a symlink:

```
/system/bin/hwservicemanager -> /system/system_ext/bin/hwservicemanager
```

The real binary is in the `system_ext` image:

| File | Bytes | SHA256 | NEEDED (first entries) |
|---|---|---|---|
| `system_ext/bin/hwservicemanager` | 136 760 | `ccab06c03a8fad963d727aefbaee5a57cee528c2719a45a3c38560e953ea0ab3` | `libhidlbase.so`, `libbase.so`, `libutils.so`, `libcutils.so`, `libvintf.so`, `libcrypto.so`, `android.hidl.token@1.0.so` |

The runtime dependencies of `libhidlbase.so` are all present in
`/system/lib64`: `libbase.so` (235 016), `libcutils.so` (118 744),
`libutils.so` (168 816), `libvndksupport.so` (51 512), `libc++.so` (1 152 760).

Vendor HALs link the system copy by SONAME. Examples:

- `vendor/bin/hw/android.hardware.health@2.1-service-samsung` NEEDED
  `libhidlbase.so`, `libbase.so`, `libcutils.so`, `libutils.so`,
  `liblog.so`, plus `android.hardware.health@2.1.so`.
- `vendor/bin/hw/android.hardware.graphics.composer@2.3-service` NEEDED
  `libhidlbase.so`, `libbinder.so`, `libfmq.so`, `libhardware.so`,
  `libhwc2on1adapter.so`, and composer 2.1 to 2.3.

Does the A53 case apply here?

**Not as a general fix, and not as the same failure.** The A53 gist needed to
point one Samsung daemon (`multiclientd`) at the firmware's old `libhidlbase`
because that daemon could not find its HIDL service. In this image:

- the `vendor` partition has **no** `libhidlbase.so` of its own, so no vendor
  daemon carries a private copy to redirect;
- the only `libhidlbase.so` is the Android 17 one in `/system/lib64`, and its
  strings still name `/system/bin/hwservicemanager`,
  `/system/system_ext/bin/hwservicemanager` and
  "Cannot list all services without hwservicemanager". It has not dropped the
  hwservicemanager path.

So an `LD_LIBRARY_PATH` shim of the A53 kind has no target here, and should not
be added. The real defect is elsewhere and is measured in §4.

## 4. New measured finding: `system_ext` is not mounted by the `v3` fstab

The `v3` `boot.img` ramdisk carries this `fstab.exynos990` (2 917 bytes):

```
system   /system   erofs   ro wait,logical,first_stage_mount
system   /system   ext4    ro wait,logical,first_stage_mount
system   /system   f2fs    ro wait,logical,first_stage_mount
product  /product  erofs   ro wait,logical,first_stage_mount
product  /product  ext4    ro wait,logical,first_stage_mount
product  /product  f2fs    ro wait,logical,first_stage_mount
vendor   /vendor   erofs   ro wait,logical,first_stage_mount
odm      /odm      erofs   ro wait,logical,first_stage_mount
```

There is **no `system_ext` row**, and `product` is `wait`, not `nofail`.
`prop.default` is absent, so there is no `ro.sf.lcd_density=600` either.

This matters because every `hwservicemanager` in this ROM is in the
`system_ext` image. `fs_mgr` mounts what the fstab lists; a partition without a
row is not mounted. The symlink target is `/system/system_ext/bin/...`; neither
`/system_ext` nor `/system/system_ext` is mounted by these rows.

The current build's fstab stage is not the cause. `.github/workflows/build.yml`
runs `hw/boot/05-ramdisk-fstab.sh` on the pinned image and adds a `system_ext`
row and `product nofail`. The packed `v3` `boot.img` has SHA256 `3521f615…`,
the pin itself, and its ramdisk shows none of those edits. The zip therefore
does not carry the fstab work described in the build log.

## 5. Point 1: is a permissive first boot possible here?

**Not with the artifacts as they stand, and not by a property.**

How the mode is chosen, measured:

1. The `v3` `boot.img` cmdline is
   `androidboot.hardware=exynos990 loop.max_part=7`. It has **no** SELinux
   flag.
2. Android 17 `system/core/init/selinux.cpp` (`android17-release`) reads the
   mode from the kernel cmdline or bootconfig:
   `GetKernelCmdline("androidboot.selinux", &value) && value == "permissive"`
   (lines 105-108). The `v3` image uses header v2 and has no bootconfig.
3. A property cannot change the mode later: `init` loads the policy before the
   property service exists, and only a policy `typepermissive` statement or a
   root `setenforce 0` can change it afterwards. Neither is available before
   the first boot.

`hw/sepolicy/02-vendor-permissive.sh` was run read-only on the real vendor
tree:

```
cil          : vendor/etc/selinux/vendor_sepolicy.cil
cil bytes    : 1470342
state        : no permissive block
--- 1. domains
WARN  no domain found. The vendor CIL declares no domain of its own: pass --domain NAME
```

So the script, in its automatic mode, would append **nothing**: Samsung's
vendor CIL declares no `domain` type of its own; the HAL domains are declared
by the platform policy. Marking a vendor HAL permissive needs explicit
`--domain` names plus the platform CIL files for the name check, and then a
rebuilt `vendor.img`. It would still leave `system_server` and `zygote`
enforcing.

Decision:

- **Full permissive** needs a new `boot.img` with the exact cmdline flag
  `androidboot.selinux=permissive` added to the header cmdline field (512
  bytes at offset 64, currently holding the two flags above). This was not
  built, by instruction.
- **Vendor-only permissive** needs a rebuilt `vendor.img` with explicit
  `(typepermissive …)` statements for chosen HAL domains. This was not built
  either.
- Permissive would not fix §4 or §2. It is not the first lever any more.

## 6. Comparison, updated with measurements

| Item | Measured state of `v3` | Missing | Applicable |
|---|---|---|---|
| SELinux mapping `30.0.cil` | **Absent** from `etc/selinux/mapping`; only 31.0 and newer | The 123 876-byte file (sha `006abf97…`) | Yes. `init` stops without it. |
| VNDK 30 APEX | **Absent**; `/apex` holds 36 files, 0 with `vndk` | The 114 761 728-byte APEX (sha `af0c5575…`) | Yes. Vendor HALs cannot link without it. |
| `libhidlbase` / `libhwbinder` | Present in `/system/lib64`, SONAME exact; absent in `system_ext/lib64`; `vendor` has only `libhwbinder.so` | Nothing | The A53 shim does not apply. |
| `hwservicemanager` | Real binary only in `system_ext/bin`; `/system/bin` is a symlink | A mounted `system_ext` (and a path the symlink can reach) | Yes. Top blocker after the mapping. |
| `system_ext` mount | No fstab row at all | A `system_ext` row, and `product nofail` | Yes. |
| `product` | `wait`, not `nofail` | `nofail` | Yes, small. |
| `prop.default` | Absent | Density 600 | Cosmetic for boot, not a gate. |
| Permissive | Cmdline has no flag; auto domain list empty | New `boot.img` or rebuilt `vendor.img` | Not available now. |
| VINTF level 4 | Unchanged | Nothing | Not a gate (S5, S7). |
| Framework patches | Not applied | Two patches | Post-boot only. |

## 7. Short list, ranked by the measurements

### 1. Install the 30.0 SELinux mapping in the packed `system`

- **Without it:** Android 17 `init` asks for
  `/system/etc/selinux/mapping/30.0.cil`, does not find it, and stops with
  `Unable to open SELinux policy`. No second stage, no `logcat`, no display.
  This is the first failure in the chain, before every other item.
- **How to check:** list `etc/selinux/mapping` of the packed `system.img`, or
  read the file with `fsck.erofs`. Measured here: absent.
- **Cost:** add the file already kept in `hw/sepolicy/mapping/` and rebuild
  `super.img`. `ci/mapping.sh` already does this on the current tree; the `v3`
  zip predates it.

### 2. Mount `system_ext` in the boot fstab

- **Without it:** `hwservicemanager` is unreachable, because the only copy is
  in the `system_ext` image and the `/system/bin` entry is a symlink. Every
  HIDL HAL of the vendor then fails to find its manager, and the display HAL
  is among them. The 244 libraries of `system_ext/lib64` are also absent.
- **How to check:** `adb shell ls -l /system_ext /system/system_ext` and
  `ls -l /system/bin/hwservicemanager`; before a flash, read the ramdisk
  fstab. `tools/device/read-images.sh` does not cover the fstab; the check is
  the `fstab.exynos990` read shown in §4.
- **Cost:** one `system_ext` row in the ramdisk fstab, plus a decision on the
  mount point the symlink names. It needs a new `boot.img`. Not done here.

### 3. Put the VNDK 30 APEX in the packed `system`

- **Without it:** the vendor HALs (health, composer, audio, radio) cannot
  resolve `libhidlbase.so` in the vendor namespace: the file exists in
  `/system/lib64`, but the VNDK APEX is what exposes it to vendor binaries.
  The framework can start and then lose service after service.
- **How to check:** `/apex` listing (done: absent), or preflight C15 on the
  packed image. Note: C15 PASS applies to the newer build, not to `v3`.
- **Cost:** rebuild `super.img`. The file and its SHA256 are already pinned in
  `ci/vndk.sh`.

### 4. `product` in `nofail`

- **Without it:** the first stage waits for `/product`; a failed or slow mount
  stalls before the second stage. `product` is 392 167 424 bytes here.
- **How to check:** the fstab row, read above.
- **Cost:** one flag, in the same ramdisk edit as item 2.

### 5. Permissive first boot

- **Without it:** a runtime denial in a critical vendor domain can stop a
  service. With it, the same denial is logged and ignored, but nothing else is
  fixed.
- **How to check:** `getenforce`, `dmesg | grep avc` after a boot attempt.
- **Cost:** high now: a new `boot.img` (`androidboot.selinux=permissive`) or a
  rebuilt `vendor.img` with explicit domains. Both are blocked by the current
  artifacts and by the no-build rule.

### 6. Framework byte patches

- **Without them:** a soft reboot after the animation, or a stuck vibration.
- **Cost:** low, but after `sys.boot_completed=1`. They cannot fix items 1-3.

## 8. What not to add

- **The A53 `libhidlbase` shim.** Measured: the vendor has no second
  `libhidlbase`, and the system copy still names `hwservicemanager`.
- **A VINTF matrix for level 4.** S5 and S7 boot without one.
- **VNDK 31 to 34.** This vendor declares VNDK 30.
- **A host-built precompiled policy.** `init` compiles; the `odm` precompiled
  hash differs and is rejected.
- **SELinux rules copied from another device.** Only our own `dmesg` rules
  belong in `hw/core/sepolicy/`.

## 9. Limits

- One release (`v3`, 9 436 060 681 bytes, SHA256 `1778061b…`) was read. A
  future zip can differ, and this page must be re-measured against it.
- The fstab conclusion assumes `fs_mgr` mounts only what the fstab lists. That
  is its contract; it was not observed on a phone.
- The vendor's HIDL clients were inspected with `readelf`, not run. The link
  failure without a VNDK is inferred from the VNDK contract, not from a boot.
- No phone was used. No `boot.img`, `super.img`, zip or partition was written
  or rebuilt. The ranking is an order of measured causes, not a promise.
## 10. The gate for a finished zip

Sections 2 and 4 measured two defects in the `v3` package that no check of that
time looked for: the `30.0.cil` mapping and the VNDK 30 APEX were absent, and
the fstab had no `system_ext` row. `tools/verify/check-zip.sh` is the gate that
reads a finished zip for them.

```
bash tools/verify/check-zip.sh ROM.zip [WORKDIR] [--system-img FILE]
```

It never flashes and never writes outside `WORKDIR`, a temporary directory by
default.

What it reads, and how:

| Check | Source in the zip | How it reads it |
|---|---|---|
| the three images are there | `unzip -l` | member list only |
| each image fits its partition | `unzip -l` | size from the listing, nothing decompressed |
| `super.img` fits the logical group | `unzip -l` | same |
| the SELinux mapping is in the system | `system.img`, or `--system-img` | `dump.erofs --ls`, or a name search in the bytes |
| the fstab mounts every partition | `boot.img` | ramdisk gzip cpio walked by `tools/verify/boot-fstab.py` |
| the VNDK APEX is in the system | same system image | same as the mapping |
| `boot.img` is ours | `boot.img` | bytes and sha256 against the pin |
| `FLASH-INFO.txt` tells the truth | `FLASH-INFO.txt`, `check-vendor.sh` | announced size against the real size |
| the super table is mountable | `super.img` | `tools/verify/check-super.sh`, section 11 |

Every value comes from one place of the repository, none is written in the
script:

- `tools/audit/devices.conf`: `super`, `group`, `boot`, `dtbo`, `vendor`, `odm`;
- `kernel/boot-pinned.txt`: the bytes and the sha256 of our `boot.img`;
- `hw/sepolicy/mapping/`: the mapping files the system must carry, and from
  their version the VNDK APEX name (`com.android.vndk.v30.apex`).

Exit codes: 0 good, 1 bad usage or a missing input, 2 a partition is missing,
3 a size is over its limit, 4 the SELinux mapping is absent, 5 the fstab is
incomplete, 6 the VNDK APEX is absent, 7 `boot.img` is not the pinned one,
8 `FLASH-INFO.txt` or `check-vendor.sh` disagrees with the images, 9 the
super table cannot be mounted or a logical partition is absent.

### 10.1 What the gate does not prove

- No real zip was read: the release `v3` is 9 436 060 681 bytes and is not in
  this repository. The proof is `tools/verify/cases/tools_verify_check-zip.sh`,
  which builds small fake zips with the same paths and checks: a good one, one
  without the mapping, one with another `boot.img`, one with a wrong
  `FLASH-INFO.txt`, one without `dtbo.img`. A zip that carries `super.img` only
  keeps the system image inside super, so the mapping and the APEX need
  `--system-img` with the system image that went into super.
- With `dump.erofs` (erofs-utils) the two directory listings are exact. Without
  it, the gate searches the image bytes for the names and says so; a real EROFS
  image needs the tool for a firm answer.
- The fstab is the one in the boot ramdisk, which is what `fs_mgr` reads
  (`vendor` and `system` use the same file through first stage mount). No phone
  was used, and the gate says nothing about a boot.
## 11. The super table, read without a phone

`super.img` is the one write of the ROM install, and until now nothing here read
it. `tools/verify/check-super.sh SUPER.IMG` does: it opens the image, reads the
liblp metadata and prints what a mount would find. It never writes the image,
never flashes, and never expands a sparse one.

```
bash tools/verify/check-super.sh ROM/super.img [--expect a,b,c] [--head BYTES]
```

What it reads, all of it from the metadata area:

| Line | Meaning |
|---|---|
| `device` | the size of the image, or of the prefix given by `--head` |
| `metadata version` | the liblp version, the header size, the tables size, and whether the primary or the backup copy was used |
| `metadata max size`, slots, logical block | the geometry, read from both copies, which must agree |
| `partitions`, `extents`, `groups`, `block devices` | the four tables of the slot |
| `block device super` | the device size and the first logical sector |
| `group main` | the group maximum, and the bytes the partitions use in it |
| `partition` | name, size in bytes, group, first sector, attributes: `readonly`, `slot-suffixed`, `updated`, `disabled` |

Then the verdict. It reports a `PROBLEM` line for every defect that would stop a
mount: a partition the caller expects but the table does not hold, a group whose
partitions are bigger than its maximum, an extent that runs past the device, two
partitions on the same sectors, a metadata copy that fails its checksum. It
falls back to the backup copy of the slot before it gives up.

Exit codes: 0 consistent, 1 bad usage, 2 the header or the metadata cannot be
read, 3 an expected partition is absent, 4 a size or a range does not fit,
5 the sparse format is not one this reader supports.

`tools/verify/check-zip.sh` calls it on the `super.img` of a finished zip (check
7, exit code 9): the six logical partitions of this device must be there, and a
zip whose super has no `system_ext` is refused.

### 11.1 What was proved, and with what

- The structures are the ones of `system/core/fs_mgr/liblp`, metadata major
  version 10: geometry at 4096 and 8192, slots at 12288, the four tables, and
  the sha256 checksums of the geometry, the header and the tables.
- A real `lpmake` (AOSP 15 build, `Rprop/aosp15_partition_tools`) wrote an 8 MiB
  image with the six partitions; the reader printed the six sizes and sectors
  the tool wrote, and its own `lp-read.py` agrees with it.
- A real sparse image from `lpmake -S` was read through its chunk map: the two
  partitions it holds were listed, and the four absent ones were reported. No
  sparse file was expanded on disk.
- The test images of `tools/verify/fixtures/make-super.py` are written by hand,
  not by `lpmake`, because a CI runner has no liblp tools. To show that this is
  still the real format, the hand-written image was given to the real
  `lpunpack` of AOSP 15: it extracted all six partitions at 262 144 bytes each.
- The damaged images are refused: no `system_ext` (3), `vendor` on the first
  sector of `system` (4), header checksum broken in both copies (2), sparse
  version 2 (5).

### 11.2 What the tool does not prove

- No real 9 GiB `super.img` was read here: the release image is not in this
  repository. On a large zip the gate reads only the first 4 MiB of the member,
  which is where the metadata lives; the device-size comparison is then skipped
  and the tool says so.
- A consistent table is not a boot. The reader says what `fs_mgr` would find,
  not that the images inside mount, and no phone was used.
- The checksum of a partition image is not checked here; the gate does that
  separately for `boot.img`, and `images.sha256` covers the rest.
