# Static boot review of v10 on Galaxy S20 `x1s`

Date: 2026-12-17. Scope: static review only. No zip rebuild, no phone, no flash, no partition write. The published v10 release and `docs/ZIP.txt` were not modified. This report does not claim that the ROM boots.

## 1. Verdict

- **v9 panic fixed in principle.** v10 replaces the first-stage `init` call to `SwitchRoot("/system")` with a NOP. The v9 `Unable to move mount at '/dev'` panic is therefore avoided.
- **One static blocker remains.** Android 17 second-stage `init` calls `MountExtraFilesystems()`, which mounts tmpfs on `/apex` and `/linkerconfig` and treats failure as fatal. The v10 ramdisk root has neither directory. On the AOSP 17 path, `mount()` returns `ENOENT`, `init` dies, and the kernel panics before `apexd`, `zygote` or the framework.
- **Revised full-boot probability: 0–2 %.** The range is essentially zero because the blocker is before the Android userspace. The small upper bound only covers a possible vivo-specific deviation from AOSP 17 in the vivo `init` binary, which was not disassembled here.
- **Do not rebuild the zip for this finding.** The blocker is documented here and in `docs/STATE.md`; release v10 stays unchanged.

## 2. Method and evidence

| Item | What was read |
|---|---|
| v10 `boot.img` | Read from the published GoFile archive by HTTP Range, 44 883 968 bytes, SHA-256 `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a`. Header v2, page 2048. |
| v10 ramdisk | Extracted to a temporary directory: 17 entries. Root directories are `debug_ramdisk`, `dev`, `mnt`, `proc`, `sys`; root files include `init`, `fstab.exynos990`, `prop.default` and the four root rc files. |
| v10 `init` | SHA-256 `17134fc8a1d162bf30ca692d7394b6d149426378d2954570ee01d30fa22f0b84`. Bytes at file offset `0x63888` are `1f 20 03 d5` (NOP). Restoring `e7 14 00 94` gives the original SHA-256 `cbc52cccb51c35e45936894192d6b8caf0802073b682331eb828c3f84db07032`. |
| v10 `fstab.exynos990` | Read from the extracted ramdisk. Logical rows: `system`, `product`, `vendor`, `odm`, `system_ext`; physical rows include `prism`, `optics`, `metadata`, `cache`, `userdata`, `efs`, `cpefs`, `misc`, `recovery`, `boot`, `keydata`, `keyrefuge`. No `vendor_dlkm` row. |
| v10 root rc files | `init.environ.rc` 621 B, `init.vivo.rc` 122 732 B, `init.vivo.common.rc` 10 115 B, `init.vivo.soc.rc` 5 999 B. They match `hw/boot/rootfs/*.gz`. |
| v10 `prop.default` | `ro.sf.lcd_density=600`. |
| AOSP sources | Android 11 `init.cpp`, `first_stage_init.cpp`, `first_stage_mount.cpp`, `switch_root.cpp`, `main.cpp`; Android 17 `init.cpp`, `selinux.cpp`, `mount_namespace.cpp`, `property_service.cpp`, `first_stage_mount.cpp`. |
| v10 `super.img` | Not re-extracted this pass. Its frozen SHA-256 is `c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d`, equal to v9. Partition and image facts below come from the v9/v10 build and verification records. |

Disk stayed below the 200 MB limit: the only large temporary file was the 43 MiB `boot.img`; the extracted ramdisk is about 1.5 MiB. Temporary files were removed after the review.

## 3. v9 panic mechanism

The v9 pstore trace is in `docs/FLASH-PLAN.md` §7:

```text
init: [libfs_mgr]__mount(source=/dev/block/dm-0,target=/system,type=erofs)=0: Success
init: Swapping root to '/system'
init: Unable to move mount at '/dev': No such file or directory
[init] trap before init(1) group exit, exit_code: 32512
Kernel panic - not syncing: Attempted to kill init task group! exitcode=0x00007f00
```

The mechanism, read in AOSP Android 11 `system/core/init`:

1. `FirstStageMain()` mounts tmpfs on `/dev`, `/mnt` and `/debug_ramdisk`, creates `/mnt/vendor` and `/mnt/product`, then calls `DoFirstStageMount()`.
2. `TrySwitchSystemAsRoot()` finds the `/system` row in the fstab, mounts `/system`, then calls `SwitchRoot("/system")`.
3. `SwitchRoot()` walks `/proc/mounts`, computes `new_mount_path = new_root + mount_path`, calls `mkdir(new_mount_path, 0755)`, then `mount(mount_path, new_mount_path, NULL, MS_MOVE, NULL)`.
4. The `mkdir` return value is ignored. On the read-only EROFS `system` image, `mkdir("/system/dev")` fails, and the following `MS_MOVE` of `/dev` fails with `ENOENT`. `PLOG(FATAL)` kills `init`.
5. The kernel panics because PID 1 dies.

There is no `pivot_root()` or `switch_root()` syscall in this path. AOSP 11 uses `MS_MOVE` plus `chroot()`. `/dev` is a tmpfs mounted by `FirstStageMain()`, not a `devtmpfs` mount. The v9 `system` EROFS root was flat: it had `bin`, `etc`, `apex`, `app`, `lib`, `lib64`, `vendor` and other top-level entries, but no `dev`, `proc`, `sys`, `mnt` or `system` directory. The build packed the inner `system/system` tree as the EROFS root instead of the outer system-as-root tree (`docs/FLASH-PLAN.md` §7.1).

## 4. What v10 changes, and whether it is coherent with AOSP 11

### 4.1 Measured changes in the v10 boot image

| Point | v9 `d33f057d` | v10 `89fbedd6` | Change |
|---|---:|---:|---|
| File size | 44 861 440 | 44 883 968 | +22 528 bytes |
| Ramdisk size | 692 944 | 714 934 | +21 990 bytes |
| Kernel | 43 821 072 | 43 821 072 | same bytes |
| DTB | 340 940 | 340 940 | same bytes |
| Header | v2, page 2048 | v2, page 2048 | same layout |
| `init` | `cbc52ccc...` | `17134fc8...` | one 4-byte NOP at `0x63888` |
| Root rc files | absent | four files added | `init.environ.rc`, `init.vivo.rc`, `init.vivo.common.rc`, `init.vivo.soc.rc` |
| `prop.default` | absent | `ro.sf.lcd_density=600` | added |
| fstab logical rows | `system`, `product`, `vendor`, `odm` | plus `system_ext` in `nofail`; `product` in `nofail` | five logical rows |
| Header `id` | stale `742977c2...` | recomputed `ae77aa00...` | mkbootimg SHA-1 over the five sections |

`super.img`, `dtbo.img` and `updater-script` are byte-for-byte the v9 entries. `super.img` remains `c56e22a0...`; `dtbo.img` remains `7200573f...` (`docs/FLASH-PLAN.md` §7.3, `reports/VERIFY-v10.md`).

### 4.2 Coherence with AOSP Android 11

The patch is coherent with the AOSP 11 first-stage code:

- `TrySwitchSystemAsRoot()` calls `SwitchRoot("/system")` at the patched `bl` instruction. Replacing it with a NOP leaves the function returning `true` after the `/system` mount.
- `FirstStageMain()` continues with the ramdisk root. `/system` stays mounted at `/system`, and the first-stage `init` executes `/system/bin/init selinux_setup`.
- `/dev` remains the tmpfs mounted by `FirstStageMain()`. No `MS_MOVE` of `/dev` is attempted, so the v9 `ENOENT` panic cannot occur.
- The four root rc files are now present in the ramdisk root, where the vivo Android 17 `init` expects them. The vivo `system/bin/init` is Android 17 (API 37, SHA-256 `4de76423...`) and reads `/system/etc/init/hw/init.rc`; missing imports are logged, not fatal (`docs/FLASH-PLAN.md` §7.1).

So the v10 change correctly removes the v9 first-stage panic. It does not, by itself, make the Android 17 second stage start.

## 5. Static blocker: missing `/apex` and `/linkerconfig` in the ramdisk root

The v10 first-stage `init` is Android 11. After the patched `SwitchRoot` is skipped, it executes the vivo Android 17 `/system/bin/init` with argument `selinux_setup`. The AOSP 17 flow is:

1. `SetupSelinux()` loads the SELinux policy, sets enforcement, restores contexts, then `execv("/system/bin/init", {"second_stage"})`.
2. `SecondStageMain()` calls `PropertyInit()`, then `MountExtraFilesystems()`.
3. `MountExtraFilesystems()` in AOSP 17 `system/core/init/init.cpp` is:

```cpp
static void MountExtraFilesystems() {
#define CHECKCALL(x) \
    if ((x) != 0) PLOG(FATAL) << #x " failed.";

    // /apex is used to mount APEXes
    CHECKCALL(mount("tmpfs", "/apex", "tmpfs", MS_NOEXEC | MS_NOSUID | MS_NODEV,
                    "mode=0755,uid=0,gid=0"));

    if (NeedsTwoMountNamespaces()) {
        // /bootstrap-apex is used to mount "bootstrap" APEXes.
        CHECKCALL(mount("tmpfs", "/bootstrap-apex", "tmpfs", MS_NOEXEC | MS_NOSUID | MS_NODEV,
                        "mode=0755,uid=0,gid=0"));
    }

    // /linkerconfig is used to keep generated linker configuration
    CHECKCALL(mount("tmpfs", "/linkerconfig", "tmpfs", MS_NOEXEC | MS_NOSUID | MS_NODEV,
                    "mode=0755,uid=0,gid=0"));
#undef CHECKCALL
}
```

4. AOSP 17 `init.cpp`, `mount_namespace.cpp` and `property_service.cpp` contain no `mkdir` for `/apex`, `/linkerconfig` or `/bootstrap-apex` before these mounts. `SelinuxRestoreContext()` calls `selinux_android_restorecon()` on `/apex`, `/bootstrap-apex` and `/linkerconfig`, but ignores the return value; it does not create the directories.
5. The v10 ramdisk root contains only `debug_ramdisk`, `dev`, `mnt`, `proc` and `sys` as directories. It has no `apex`, `linkerconfig` or `bootstrap-apex`.
6. Therefore `mount("tmpfs", "/apex", ...)` fails with `ENOENT`. `CHECKCALL` calls `PLOG(FATAL)`, `init` dies, and the kernel panics before `apexd`, `zygote`, `servicemanager` or the framework.

This is a static blocker against the AOSP 17 second-stage code. The vivo `system/bin/init` binary was not disassembled in this pass; the repository has no evidence that vivo added a `mkdir` for these mount points. The blocker is therefore certain for the AOSP 17 path and remains the first thing to fix before any phone test.

The blocker occurs **after** SELinux policy load and **before** APEX activation and `zygote`. It is not the SELinux compile and not the v9 root switch.

## 6. Boot-path audit matrix

State labels: **Proven** = read in the v10 files or in a measured build record; **Probable** = follows from files but not observed at runtime; **Blocking** = static stop on the AOSP path; **Unproven** = no file or phone measurement decides it.

| Step | State | Evidence and result |
|---|---|---|
| Bootloader and boot header | Proven / Probable | v10 `boot.img` is 44 883 968 B, header v2, page 2048, kernel 43 821 072 B, ramdisk 714 934 B, dtb 340 940 B, cmdline `androidboot.hardware=exynos990 loop.max_part=7`; it fits the 61 865 984 B `boot` partition. No AVB/SEANDROIDENFORCE footer. The bootloader accepting the recomputed `id` and avoiding the red fastboot screen is **Probable**, not observed. |
| First-stage fstab and partition names | Proven | v10 fstab rows: `system /system erofs ro wait,logical,first_stage_mount`; `product /product erofs ro nofail,logical,first_stage_mount`; `vendor /vendor erofs ro wait,logical,first_stage_mount`; `odm /odm erofs ro wait,logical,first_stage_mount`; `system_ext /system_ext erofs ro nofail,logical,first_stage_mount` (appended at the end). The v10 `super` table has exactly `system` 7 374 635 008 B, `system_ext` 357 564 416 B, `product` 399 507 456 B, `vendor` 1 235 238 912 B, `odm` 1 048 576 B. Names match. No `vendor_dlkm` row. |
| dm-linear and liblp geometry | Proven | Five partitions in `group_basic`; sum 9 367 994 368 B; group maximum 9 432 989 696 B; all extents linear, inside the image, no overlap; extents end at 9 370 075 136 B, leaving 64.00 MiB tail. `FLASH-INFO.txt` agrees. |
| EROFS and kernel 4.19 | Proven by build record | `system`, `system_ext` and `product` use `feature_incompat 0x0`; `vendor` and `odm` use `0x1` (`LZ4_0PADDING`). The pinned 4.19 kernel has `CONFIG_EROFS_FS=y`, `CONFIG_EROFS_FS_ZIP=y`, `CONFIG_LZ4_DECOMPRESS=y`, 4 KiB pages, and accepts the `0x1` bit inside its mask `0x3` (`docs/DIAGNOSTIC-PREMIER-BOOT.md` §7.2, `docs/IMAGES.md` §11). The v10 `super` was not re-extracted this pass; its hash equals v9. |
| First-stage `init` patch | Proven | The v10 `init` is the known Android 11 first-stage binary with `bl SwitchRoot` at `0x63888` replaced by a NOP. The v9 `SwitchRoot` panic is avoided. The first stage should reach `/system/bin/init selinux_setup`. |
| Second-stage `init` root directories | **Blocking** | AOSP 17 `MountExtraFilesystems()` fatally mounts tmpfs on `/apex` and `/linkerconfig`; `/bootstrap-apex` is also mounted if `NeedsTwoMountNamespaces()`. The v10 ramdisk root has none of these directories. `mount()` returns `ENOENT`, `PLOG(FATAL)` kills `init`, and the kernel panics before `apexd` and `zygote`. |
| SELinux v30 mapping and compile | Proven by files / Probable on device | `system/etc/selinux/mapping/30.0.cil` (123 876 B, SHA-256 `006abf97...`) and `30.0.compat.cil` (2 759 B, SHA-256 `b4801a3a...`) are in the build. The vendor CIL is 1 473 020 B with 60 `(typepermissive ...)` statements; `genfs_labels_version.txt` is absent. Host `secilc` row B (vivo platform policy + `30.0.cil` + `30.0.compat.cil` + `system_ext` + `product` + `plat_pub_versioned.cil` + `vendor_sepolicy.cil`) exits 0; row F with the 60 permissive statements also exits 0 (`docs/BOOT-PATH.md` §3). The device `secilc` compile is **Probable**, not observed. This step runs before the `/apex` blocker. |
| Critical SELinux domains | Proven / Unproven | `init`, `zygote`, `servicemanager`, `vold`, `netd`, `hwservicemanager` and `vndservicemanager` stay enforcing; only the 60 vendor HAL domains are permissive (`docs/BOOT-PATH.md` §1.3–1.4, `docs/REBASE-BUILD.md` §3.4). `bpfloader` is not mentioned anywhere in the repository; its domain and contexts cannot be proven from the files. |
| `vendor_dlkm` contexts | Proven | `vendor_dlkm` is absent from the v10 `super` table and from the v10 fstab. No `vendor_dlkm` contexts are needed; `docs/SEPOLICY-PROBE.md` §5 states that `system_dlkm` and `vendor_dlkm` have no policy of their own. |
| `/data`, f2fs, FBE, keymaster, keystore | Proven fstab / Probable risk | fstab row: `/dev/block/by-name/userdata /data f2fs ... latemount,wait,check,quota,reservedsize=128M,checkpoint=fs,length=-20480`; `/metadata` is ext4 `first_stage_mount`. The zip does not write `userdata`; the install plan requires `Format Data`. FBE depends on `keymaster@4.0`, `gatekeeper@1.0` and `keystore2`. The vendor carries keymaster 4.0 and gatekeeper 1.0 (`docs/FINGERPRINT.md` §2.2, `docs/VENDOR-LEVEL.md` §2). If keymaster or keystore2 fails, `vold` loops and nothing starts (`docs/DIAGNOSTIC-PREMIER-BOOT.md` §1). Not runtime proven. |
| VNDK 30 APEX and ABI | Proven by build record / Risk | `system/apex/com.android.vndk.v30.apex` is 114 761 728 B, SHA-256 `af0c5575...`; 48 HIDL/AIDL client libraries are staged (45 arm64 in `/system/lib64`, 3 arm in `/system/lib`); 47 of 48 are VNDK 30 names, only `liboemcrypto.so` is outside VNDK 30; 24/24 vendor executables and 367/367 `DT_NEEDED` edges resolve (`docs/BOOT-PATH.md` §2.6, `reports/hidl-closure.md`). The APEX mount depends on second-stage `init` and `apexd`, which the blocker stops earlier. Runtime `libc` symbol availability remains uncertain per `reports/hidl-closure.md` §1. |
| Vendor identity and critical HALs | Proven / Probable | The v10 `vendor.img` is 1 234 194 432 B, SHA-256 `c9b92277...`, a ColorOS 16.0.5 `x1s` vendor rebuilt with the 60 permissive domains and the `sk_dup` shim (`libsk_dup_compat.so`, patched `wpa_supplicant`). It is **not** the factory 1 072 431 104 B vendor (`1c08aef3...`), despite the release-note wording "factory vendor/odm". The vendor declares HIDL audio 6.0, camera provider 2.6, composer 2.3, mapper 2.1 passthrough, allocator 2.0, keymaster 4.0, gatekeeper 1.0, sensors 2.0, Bluetooth 1.0, Wi-Fi 1.4, DRM 1.3, radio 1.5/1.2 and the Samsung extensions (`docs/VENDOR-LEVEL.md` §2–3). |
| VINTF and framework/vendor compatibility | Proven / Probable | Vendor manifest `target-level="4"`, 48 entries; system matrices are level 7 and newer. `checkvintf` is not a boot gate on this generation (`docs/VENDOR-GAPS.md` §6, `docs/BOOT-DIAG.md` §11.2 row 17). Of 18 critical HALs, 13 have a reachable path, `health` and `radio` are lost, `vibrator` is partial, and `neuralnetworks`/`media.c2` are undecided (`docs/VENDOR-GAPS.md` §10.3). This is a framework risk, not the first static stop. |
| Display | Proven / Probable | Android 17 keeps the HIDL composer path; the vendor's composer 2.3, mapper 2.1 passthrough and allocator 2.0 are accepted (`docs/AFFICHAGE-HIDL.md`). Display still needs VNDK 30, the composer service and SELinux access. Not observed. |
| Audio and camera | Proven / Probable | Audio 6.0 and camera provider 2.6 are declared; the 48 staged libraries include camera provider 2.4–2.6. The vivo camera app is removed; Open Camera and GCam are present. Camera framework compatibility and audio routing are not runtime proven (`docs/CAMERA.md`, `docs/VENDOR-GAPS.md` §10). |
| Samsung Exynos RIL and telephony | Proven / Probable | The vivo Android 17 RIL keeps HIDL `IRadio` 1.4/1.5/1.6 fallback; the vendor declares HIDL radio 1.5/1.2 and Samsung extensions. Data and CS calls are **Probable**; VoLTE/VoWiFi are hard because the Samsung IMS service is absent and the vivo IMS stack expects vivo vendor support (`docs/TELEPHONIE.md`, `docs/NETWORK.md` §1–3). Not a boot gate. |
| Framework, `zygote`, `system_server`, UI | Unproven | No runtime measurement. This step depends on the `/apex` blocker, SELinux compile, `/data` FBE, HAL registration and framework compatibility. Full boot is not demonstrated. |

## 7. Revised probability

**Full boot of v10 on `x1s`: 0–2 %.**

Reasoning:

1. The v9 first-stage panic is fixed: the patched `init` no longer calls `SwitchRoot("/system")`.
2. The v10 ramdisk root lacks `/apex` and `/linkerconfig`. AOSP 17 second-stage `init` fatally mounts tmpfs on both before `apexd` and `zygote`. On the AOSP path this is a deterministic stop, so the probability is near zero.
3. The upper bound of 2 % only allows for a vivo-specific `init` change that creates these directories before `MountExtraFilesystems()`. No repository file shows such a change.
4. Even if that blocker were removed, the remaining gates (device SELinux compile, `/data` FBE/keymaster/keystore, HAL registration, framework compatibility) are unproven. The earlier 40–50 % figure in `docs/VENDOR-GAPS.md` §10.3 was a HAL-count estimate for a different vendor pairing and did not include this ramdisk-root mismatch.

## 8. What only a phone can settle

- Whether the bootloader accepts the v10 `boot.img` `id` without the red fastboot screen.
- The exact pstore line after v10: on the AOSP 17 path it should show the `/apex` mount failure in `MountExtraFilesystems()`, not the v9 `Unable to move mount at '/dev'`.
- Whether the vivo `/system/bin/init` differs from AOSP 17 and creates `/apex` or `/linkerconfig` itself.
- Whether the device `secilc` compiles the policy and the kernel accepts the policy version.
- Whether `/data` mounts with FBE and whether keymaster/keystore2 answer.
- Whether the vendor HALs register and whether display, audio, camera, RIL and the framework reach `sys.boot_completed=1`.
- Stability after the one-pass `super` write.

## 9. Next steps

1. **Do not rebuild or re-upload v10 for this finding.** The published v10 is unchanged.
2. For a next build, add `/apex`, `/linkerconfig` and, if `NeedsTwoMountNamespaces()` is true, `/bootstrap-apex` to the ramdisk root before packing. Re-run the same static checks on the new `boot.img` and confirm the directories exist in the cpio.
3. Re-check the rest of the Android 17 second-stage root expectations (for example `/mnt/user`, `/mnt/installer`, `/mnt/androidwritable`, which `SetupMountNamespaces()` creates with `mkdir_recursive`; those are created by init, unlike `/apex` and `/linkerconfig`).
4. Only after the blocker is fixed should a phone test be considered. If v10 is tested as-is, capture pstore and expect the failure at second-stage `MountExtraFilesystems()`.
5. Keep `docs/STATE.md` and this report as the static reference; do not claim a boot result without a phone log.
