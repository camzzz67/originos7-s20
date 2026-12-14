# Boot certainty: what working ports do, and what this build still misses

Status: 2026-12-14. No image from this repository has booted on an SM-G981B.
Nothing in this page changes that fact. It compares this build with public ports
that their authors and users report as booting, and keeps only the differences
that can be checked in this repository.

Two rules apply to every line below. A public report is a report, not a proof:
where the source is a forum post, the page says so. A missing item is named
only when a tool or a file in this repository can show whether it is missing.

## 1. Sources

| # | Source | Date | Device | System | Vendor | Claim |
|---|---|---|---|---|---|---|
| S1 | [ColorOS 16.0.5 port for Galaxy S20 series](https://xdaforums.com/t/rom-port-16-coloros-16-0-5-port-for-galaxy-s20-series.4805175) | 2026-10-15, edited 2026-10-28 | `x1s`, `y2s`, `z3s` (SM-G98xB) | ColorOS 16.0.5, base OnePlus Ace 3 Pro (`corvette`), Android 16 | ArtisanROM vendor and kernel; the thread does not state the vendor API level | Author: "It boots". Users report `x1s` and `y2s` boots in the thread. Not independently verified here. |
| S2 | [OriginOS 5 port for Galaxy A50](https://xdaforums.com/t/rom-beta-a50-originos-5-android-15-port.4796857) | 2026-08-01 | SM-A505F/FN/FM/GN/G/U/W, Exynos 9610 | OriginOS 5, Android 15 / SDK 35 | Samsung A50 vendor; the thread does not state its API level | Author publishes it as a port that boots; users report boots and list bugs. |
| S3 | [OriginOS 5 for Galaxy A21s](https://xdaforums.com/t/shared-originos-5-0-for-samsung-galaxy-a21s.4796748) | 2026-07-31 | SM-A217x | OriginOS 5; the thread does not state the Android version | Not stated: the thread requires a vivo repartitioner, the Atlas kernel and a vbmeta disabler | Author lists "Permissiver (from HyperOS, it works)" as a requirement. Semi-daily driver, RILD and camera broken. |
| S4 | [OriginOS 6 GSI port for Galaxy A24](https://xdaforums.com/t/rom-originos-6-a24-ninine-new-chapter-vol-1-originos-6-gsi-port-for-samsung-galaxy-a24-sm-a245f.4800573) | 2026-09-04 | SM-A245F confirmed | OriginOS 6, Android 16 | Stock A245F base firmware `A245FXXS9DYG1` | Author: confirmed on SM-A245F, patched vbmeta required. This vendor is newer than ours. |
| S5 | [Running AOSP 17 on a Galaxy A53](https://gist.github.com/josephspurrier/63596ccb610df093683b22e2563c6abf) | 2026-09-14 | SM-A536E | AOSP 17, `CP2A.260605.012`, SDK 37 | Samsung vendor `SP1A.210812.016`, Android 12, API 31, untouched | Author: `system-a17-min.img` "boots Enforcing with zero `permissive=1` denials"; three size-preserving byte patches are the whole code change. Self-published, not independently verified here. |
| S6 | [DOOGEE S55 root-cause report](https://github.com/GodsQuantum/doogee-s55-android-11/blob/main/docs/ROOT-CAUSE-HEALTHD-VENDOR-2026-10.md) | 2026-10-10 | DOOGEE S55 | Android 11 / LineageOS 18.1 GSI, later crDroid 11 | Oreo vendor, VNDK 26 | Author: the GSI runs with enforcing SELinux against the old vendor after linker and namespace repairs. Distant hardware, but a recent system on a much older vendor. |
| S7 | `y2s` reference port, this repository ([REFERENCE-PORT-S20PLUS.md](REFERENCE-PORT-S20PLUS.md)) | 2026-12-07 | `y2s` (SM-G986B) | OriginOS 7, Android 17 | Factory Samsung `G986BXXSNHYB1`, Android 11, VNDK 30 | Published as booting by its porter. No boot log, no `logcat`, no `pstore` was supplied. Measured here byte by byte. |

The strongest comparison is **S1**: an Android 16 system with an OnePlus base,
on an Exynos 990 S20, with a Samsung vendor of the same generation as ours. It
is not OriginOS, but the hardware, the vendor and the boot chain are the same.
**S5** is the strongest technical report: it names every patch and the vendor
API level.

## 2. What the sources do beyond this build

### 2.1 SELinux

| Source | What it says | What it means here |
|---|---|---|
| S3 | Permissiver is a listed requirement. | At least one vivo system on an older Samsung vendor only reached a usable state with SELinux permissive. This is the only source that states a permissive requirement outright. |
| S5 | Boots **enforcing**. One byte of `plat_sepolicy.cil` is changed: a colliding `genfscon` line becomes a CIL comment. | On that device the enforcing policy needed one collision fix, not a permissive mode. Our policy compile is measured and succeeds against the vivo platform with `mapping/30.0.cil` ([STOCK-VENDOR-X1S.md](STOCK-VENDOR-X1S.md) §4.1), so that specific collision is not present in our inputs. |
| S1, S2, S4 | No SELinux mode stated. | These pages cannot be used to argue for or against permissive. |
| S7 | Port keeps the factory vendor policy, no permissive flag in `cmdline`, no precompiled policy loaded. | Same structure as ours. The port is published as booting, but no log proves it. |

Our state: `init` compiles the policy on the device. `mapping/30.0.cil`
(123 876 bytes, sha256 `006abf97…2b58fd`) and `30.0.compat.cil` are installed by
`ci/mapping.sh`; `reports/last-run.md` §21b records both files in the tree. The
`odm` precompiled policy is rejected by hash, so it is never loaded.

Our gap: runtime denials are not addressed. `hw/sepolicy/02-vendor-permissive.sh`
exists and can mark vendor domains permissive in `vendor_sepolicy.cil`, but
`.github/workflows/build.yml` does not call it. The shipped image is enforcing.

### 2.2 APEX and VNDK

| Source | Detail |
|---|---|
| S5 | The AOSP 17 GSI ships its own VNDK APEX set; the vendor is left untouched at API 31. |
| S1 | Android 16 system on the S20 vendor. The thread does not enumerate APEX. The fact that it boots implies the VNDK its vendor needs is present, but the mechanism is not documented there. |
| S7 | Reference system carries five VNDK APEX: v30, v31, v32, v33, v34. Measured in [STOCK-VENDOR-X1S.md](STOCK-VENDOR-X1S.md) §7. |
| S3 | A-only, system-as-root device; its vendor generation differs, so its APEX layout does not transfer. |

Our state: the vivo system has 36 APEX and **no** `com.android.vndk.*`.
`ci/vndk.sh` fetches `com.android.vndk.v30.apex` (114 761 728 bytes, sha256
`af0c5575…6eb97b`) and places it in `/system/apex` before `ci/build9.sh` packs
the image. Only v30 is added; the vendor declares `<vendor-ndk><version>30</version>`
and `ro.vndk.version=30`, so v30 is the one its 48 HALs need. The last recorded
run shows the fetch starting (§16b); it does not record the read-back. Preflight
**C15** reads the APEX from the packed image and compares the sha256, so a
missing or altered file should fail preflight, not boot.

### 2.3 `init`: system against vendor

S7 is the measured answer for this device family: the port keeps the Samsung
Android 11 `init` in the boot ramdisk (`cbc52ccc…`, API 30) and the vivo
`/system/bin/init` in the system image. There is no `init.rc` in the ramdisk;
the ramdisk holds `init`, `fstab.exynos990` and `prop.default` only
([REFERENCE-PORT-S20PLUS.md](REFERENCE-PORT-S20PLUS.md) §3). S5 likewise keeps
the Samsung boot chain and changes only the system image.

Our state: the same structure. `ci/build16.sh` takes the ArtisanROM `boot.img`
and `dtbo.img`, `hw/boot/05-ramdisk-fstab.sh` edits the ramdisk, and the flat
tree carries `system/bin/init` from the vivo system.

Consequence: the "replace `system/bin/init` and both `libfs_mgr` with the `x1s`
copies" plan in [BOOT-PATCHES.md](BOOT-PATCHES.md) §3 is **not supported by any
source above**. S7 boots with the vivo system `init`; replacing it would mix an
Android 11 private library with an Android 17 second stage, which AOSP documents
as unstable. This item moves from "probable fix" to "do not do without a log
that names it".

### 2.4 `fstab`

S7 changes exactly two rows of the ArtisanROM fstab: adds `system /system ext4`
before the `erofs` row, and sets `product` to `nofail`. It does not ship
`system_ext`, and its `product` is optional.

Our state: both changes are applied by `hw/boot/05-ramdisk-fstab.sh`, called
from `.github/workflows/build.yml`. `ci/images-check.sh` §3 reopens the produced
`boot.img` and fails when the `ext4` row is missing, when `product` is not
`nofail`, or when `prop.default` lacks `ro.sf.lcd_density=600`.

Remaining difference: we write a 357 175 296-byte `system_ext` (measured in
`reports/last-run.md` §17) but the fstab has no `system_ext` row. S7 does not
write one either, so this is not a proven boot gate; it is an unused partition.
The choice is to mount it or to merge it, not to leave it written and unmounted.

### 2.5 `framework.jar` and `services.jar`

| Source | Detail |
|---|---|
| S2 | "A fair amount of framework-level surgery" is claimed, without file or method names. Not reusable. |
| S1 | Credits "boot patches and build tools" to a third party. The patches are not published in the thread. Not reusable. |
| S5 | No framework patch is used for boot; the three boot edits are in vbmeta and `plat_sepolicy.cil`, plus `/efs`. |

Our state: [BOOT-PATCHES.md](BOOT-PATCHES.md) §1 lists two byte-level patches
(`LogicalDisplayMapper.updateLogicalDisplaysLocked()` → `return-void`, and
`PrebakedSegment.getEffectId()` → `0`). The tools are present in `hw/boot/`, but
the build does not run them. Both targets act after the display stack is up:
they cannot turn a black screen into a boot. They stay post-boot work.

### 2.6 `hwservicemanager`, `health`, `radio`, `SurfaceFlinger`

| Item | Source | Finding | Our state |
|---|---|---|---|
| HIDL lookup under Android 17 | S5 | A17 `libhidlbase` routes HIDL lookups through the AIDL servicemanager; one Samsung daemon (`multiclientd`) needed its old `libhidlbase` through `LD_LIBRARY_PATH`. | `hwservicemanager` is present. No vendor daemon has been shown to fail this way; this is a check, not a patch. |
| `health` | S5, S7 | A17's framework matrix requires AIDL `health`; the Samsung vendor serves HIDL 2.0/2.1. | Boot does not wait for `health`; `BatteryService` degrades. Not a first-boot gate. |
| `radio` | S5, S7 | A17's matrix keeps only HIDL `ISap`; Samsung `IRadio` 1.5 is not declared. | No telephony, no IMS. Not a first-boot gate. |
| `SurfaceFlinger` / composer | S7, [AFFICHAGE-HIDL.md](AFFICHAGE-HIDL.md) | AOSP `main` still creates `HidlComposer` when no AIDL composer is declared; the S20 vendor declares HIDL `composer@2.3`. | Accepted path exists. With VNDK 30 present, the composer HAL can link; without it, no display. |
| `vendor_init`, `neverallow`, `property_contexts` | none | No source names a `vendor_init` or `neverallow` change as a boot fix. | Policy compile is measured to succeed. Adding rules before a denial log exists would be guessing. |

## 3. Point-by-point comparison

| Item | In this build | Missing | Applicable to us |
|---|---|---|---|
| SELinux mapping `30.0.cil` + `.compat.cil` | Installed by `ci/mapping.sh`, recorded in `reports/last-run.md` §21b | Nothing | Yes, done. Without it `init` stops with `Unable to open SELinux policy`. |
| Precompiled `odm` policy | Rejected by hash, `init` compiles | Nothing | Yes, done. No need to delete the file: it is never accepted. |
| Policy compile against the vivo platform | Measured success, 1 534 334-byte output with the real mapping | Runtime denials after load | Yes. Compile is not the same as run. |
| Permissive at first boot | Script exists, **not called by the build** | Enforcing in the shipped image | Yes. S3 is the direct precedent. |
| VNDK 30 APEX | `ci/vndk.sh` + preflight C15 | Read-back not recorded in the last run | Yes. Without it the vendor HALs do not link. |
| VNDK 31–34 APEX | Not added | Not needed by a VNDK 30 vendor | No. Copying them adds signed files with no user. |
| `system/bin/init` replacement | Not done | Nothing | No. S7 contradicts it. |
| `fstab` `system ext4` + `product nofail` | Applied by `05-ramdisk-fstab.sh`, checked by `images-check.sh` | Nothing | Yes, done. |
| `system_ext` mount | 357 MiB written, no fstab row | Mount or merge decision | Partly. Not a proven gate; S7 ships none. |
| Framework byte patches | Tools only, not applied | Two patches | Post-boot only. |
| vivo services cut at boot | 18 services, 9 packages ([VIVO-BOOT-MIN.md](VIVO-BOOT-MIN.md)) | Nothing | Yes, done. |
| HIDL client path for Samsung daemons | Not checked | Evidence, then a shim if needed | Only if a log names it. |
| `health` AIDL | Not provided | Out of reach without a vendor rebuild | No. Not a gate. |
| `radio` AIDL | Not provided | Out of reach | No. Not a gate. |
| VINTF `target-level` 4 | Left as is | Nothing | No. S7 and S5 both boot with a vendor far below the framework level. |

## 4. Short list, ranked by real chance of a first boot

### 1. Boot permissive, at least for vendor domains

- **Without it:** `init` loads a complete enforcing policy built from a 2021
  Samsung vendor policy and a 2026 vivo platform policy. The first denial in a
  `critical` service or in a vendor HAL that `system_server` waits for stops the
  boot. There is no `logcat` before `init` finishes, so the failure looks like a
  black screen.
- **Why first:** it is the only difference for which a public port of the same
  family states a requirement (S3), and it is reversible.
- **How to check:** `adb shell getenforce` after a boot attempt; `dmesg | grep
  avc` in TWRP; count `permissive=0` lines. The boot diagnostic already
  classifies several denials as blocking ([BOOT-DIAG.md](BOOT-DIAG.md)).
- **Cost:** one stage in `build.yml` calling the existing
  `hw/sepolicy/02-vendor-permissive.sh --img` on the vendor image, plus a
  preflight that reads the marker back. Low. The kernel `cmdline`
  `androidboot.selinux=permissive` would cover the platform domains too, but it
  needs a `boot.img` rebuild and is therefore a separate, larger change.

### 2. VNDK 30 APEX present in the packed `system.img`

- **Without it:** the 48 vendor HALs do not link. No composer, no audio, no
  sensors. The framework can start and then die service by service; the screen
  stays black.
- **How to check:** preflight C15, or
  `fsck.erofs --extract --path=/system/apex/com.android.vndk.v30.apex` and
  `sha256sum` against `af0c5575…6eb97b`. The last run logs the fetch but not the
  read-back.
- **Cost:** already written. Only the verification result is missing. Low.

### 3. `system_ext` mounted, or merged into `system`

- **Without it:** 357 MiB of permissions, init scripts and apps are present but
  unreachable. The visible effect is missing permissions and services that
  never start, not a guaranteed black screen.
- **Why not higher:** S7 ships no `system_ext` and is published as booting; the
  framework survives its absence on this device family.
- **How to check:** `adb shell ls /system_ext` and `dumpsys package` after a
  boot; before that, confirm the fstab has no row (it does not).
- **Cost:** one fstab row in the ramdisk edit, or a merge in `ci/build9.sh`.
  Medium, because a wrong merge changes paths the vivo framework expects.

### 4. HIDL client path for Samsung vendor daemons

- **Without it:** the specific failure seen in S5 is a Samsung daemon that
  cannot find its HIDL service because A17's `libhidlbase` asks the AIDL
  servicemanager. On our vendor the same pattern would hit `imsd`,
  `multiclientd` or a Samsung radio bridge, not the core HALs.
- **How to check:** search the vendor binaries for `ISeh` service names, then
  `lshal` after a boot. No patch before that.
- **Cost:** low if needed (an `LD_LIBRARY_PATH` shim or a private copy of the
  matching `libhidlbase`), zero if not.

### 5. Framework byte patches (`services.jar`, `framework.jar`)

- **Without them:** a soft reboot after the boot animation, or a vibration that
  never stops. Not a black screen.
- **How to check:** only after `sys.boot_completed=1`.
- **Cost:** low (`hw/boot/03-framework-smali.sh` exists), but it must not be
  mixed into the first-boot change set: it would hide the real result.

### 6. `health` and `radio`

- **Without them:** no battery reporting, no calls, no mobile data. The system
  can still reach `boot_completed`.
- **Cost:** high and out of scope for a first boot: it needs an AIDL vendor HAL
  or a compatibility layer, not a file copy.

## 5. What not to add

- **A VINTF matrix for level 4.** S7 has none and is published as booting; S5
  leaves the vendor at API 31 and boots AOSP 17. The level is a check, not a
  gate.
- **The five VNDK APEX of the reference.** Only v30 matches this vendor.
- **The `x1s` `init` and `libfs_mgr` in the system image.** S7 keeps the vivo
  `init`; the proposed transplant mixes private libraries across API levels.
- **A precompiled policy.** `init` rejects the `odm` one by hash and compiles;
  a host-built policy cannot be proven to match the phone's `secilc` and `-c`
  value.
- **SELinux rules copied from a log of another device.** Only rules derived from
  our own `dmesg` belong in `hw/core/sepolicy/`.

## 6. Limits of this comparison

- S1, S2, S3, S4 and S7 are forum or repository claims. None was checked on a
  phone here; S7 in particular has no boot log.
- S1 is the closest configuration (Android 16, Exynos 990, Samsung vendor) but
  its thread does not name the vendor API level or the boot patches.
- S5 is the most detailed, but it is a self-published gist and its device is a
  Galaxy A53 with an Android 12 vendor, one API level above ours.
- No public source was found for an OriginOS 7 (Android 17 / SDK 37) system on
  an Android 11 vendor. Our configuration is therefore one step beyond every
  source in this table, not equal to one.
- The ranking is an order of verification cost and precedent, not a prediction.
  The first item to try is the one that is cheapest to reverse and has a
  published precedent; it is not a promise that the phone will boot.
