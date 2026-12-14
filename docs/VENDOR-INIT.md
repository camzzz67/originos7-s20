# What the Android 17 `init` does with the Android 11 `vendor` scripts

Question: can the `.rc` of the factory `vendor` of the `x1s` (Android 11,
unchanged) stop the phone from booting under an Android 17 `init`?

**Answer: no.** None of the 23 commands used has disappeared from `init`
between Android 11 and Android 17 (measured, §2), and a refused `setprop` never
makes an action fail: `do_setprop` calls `SetProperty` then always returns
success (`builtins.cpp:707-719`). The refused properties (§3) cost settings,
not the boot. The `y2s` reference confirms it: same Android 11 factory
`vendor`, Android 17 system, and it boots
([`REFERENCE-VENDOR-VINTF.md`](REFERENCE-VENDOR-VINTF.md), §0).

## 0. How the `vendor` was read

`vendor.img` (1 072 431 104 B) and `odm.img` (540 672 B) are extracted from the
zip of release `base-v1.0.0` (`OriginOS7-base-x1s.zip`, 938 658 370 B,
downloaded in 20 s). Both images are **EROFS**, not ext4: `debugfs` refuses
them.

`dump.erofs` is not installed and we do not have root rights. The read was
therefore done with `fsck.erofs` 1.7.1 (Alpine package), started by the `musl`
loader extracted next to it:

```
/tmp/apkr/lib/ld-musl-x86_64.so.1 --library-path /tmp/apkr/usr/lib:/tmp/apkr/lib \
  /tmp/apkr/usr/bin/fsck.erofs --extract=/tmp/vx img/vendor.img
```

Result: 1.4 GiB extracted in **3.6 s**. The files read here are the real bytes of
the image, not a reconstruction.

## 1. The `.rc` files of the `vendor` and the `odm`

All are in `vendor/etc/init`. The other places looked at are empty:

| Place | `.rc` files |
|---|---|
| `vendor/etc/init` | **89** |
| `vendor/etc/init/hw` | 0 |
| `vendor/bin/hw` | 0 |
| `odm/etc/init` | 0 |
| whole `odm` | 0 |

Total: **144 569 B** of scripts. Outside `etc/init`, one file of the same family
only: `vendor/ueventd.rc` (13 567 B), which does not address `init`.

The 89 files, with their size in bytes:

| Bytes | File |
|---:|---|
| 406 | `android.hardware.audio.service.rc` |
| 371 | `android.hardware.bluetooth@1.0-service.rc` |
| 413 | `android.hardware.cas@1.2-service-lazy.rc` |
| 302 | `android.hardware.configstore@1.1-service.rc` |
| 311 | `android.hardware.drm@1.0-service.rc` |
| 705 | `android.hardware.drm@1.3-service.clearkey.rc` |
| 1048 | `android.hardware.drm@1.3-service.widevine.rc` |
| 305 | `android.hardware.dumpstate@1.1-service-lazy.rc` |
| 274 | `android.hardware.gatekeeper@1.0-service.rc` |
| 380 | `android.hardware.graphics.allocator@2.0-service.rc` |
| 285 | `android.hardware.graphics.composer@2.3-service.rc` |
| 194 | `android.hardware.health@2.1-service-samsung.rc` |
| 481 | `android.hardware.keymaster@4.0-service.rc` |
| 163 | `android.hardware.keymaster@4.0_strongbox-service.rc` |
| 232 | `android.hardware.media.omx@1.0-service.rc` |
| 195 | `android.hardware.memtrack@1.0-service.rc` |
| 159 | `android.hardware.neuralnetworks@1.3-service.eden-drv.rc` |
| 148 | `android.hardware.secure_element@1.2-service.rc` |
| 279 | `android.hardware.sensors@2.0-service-multihal.rc` |
| 872 | `android.hardware.usb@1.3-service.coral.rc` |
| 920 | `android.hardware.wifi.supplicant-service.rc` |
| 448 | `android.hardware.wifi@1.0-service.rc` |
| 200 | `argos.rc` |
| 751 | `boringssl_self_test.rc` |
| 58 | `camera.unihal.rc` |
| 169 | `cass.rc` |
| 200 | `emservice.rc` |
| 1588 | `fingerprint_common.rc` |
| 807 | `hostapd.android.rc` |
| 236 | `hyper-default-sec.rc` |
| 1315 | `init.baseband.rc` |
| **59859** | `init.exynos990.rc` |
| **26893** | `init.exynos990.usb.rc` |
| 1588 | `init.fingerprint.rc` |
| 2113 | `init.gps.rc` |
| 943 | `init.nfc.samsung.rc` |
| 94 | `init.ramplus.rc` |
| 392 | `init.recovery.exynos990.rc` |
| 3851 | `init.rilmcpsd.rc` |
| 441 | `init.vendor.onebinary.rc` |
| 737 | `init.vendor.rilchip.rc` |
| 948 | `init.vendor.rilcommon.rc` |
| 823 | `init.vendor.sysfw.rc` |
| 146 | `lights-default-sec.rc` |
| 395 | `mppserver_ros.rc` |
| 286 | `pa_daemon_teegris.rc` |
| 256 | `power-default-sec.rc` |
| 221 | `samsung.software.media.c2@1.0-service.rc` |
| 458 | `sec.android.hardware.nfc@1.2-service.rc` |
| 1558 | `snap_utility.rc` |
| 1378 | `snaplite_utility.rc` |
| 665 | `teegris_v4.rc` |
| 411 | `vaultkeeper_common.rc` |
| 235 | `vendor.samsung.hardware.authfw@1.0-service.rc` |
| 334 | `vendor.samsung.hardware.biometrics.face@3.0-service.rc` |
| 335 | `vendor.samsung.hardware.biometrics.fingerprint@3.0-service.rc` |
| 1679 | `vendor.samsung.hardware.camera.provider@4.0-service_64.rc` |
| 133 | `vendor.samsung.hardware.gnss@2.1-service.rc` |
| 205 | `vendor.samsung.hardware.hqm@1.0-service.rc` |
| 134 | `vendor.samsung.hardware.miscpower@2.0-service.rc` |
| 152 | `vendor.samsung.hardware.securesnap-default.rc` |
| 435 | `vendor.samsung.hardware.security.drk@2.0-service.rc` |
| 138 | `vendor.samsung.hardware.security.engmode@1.0-service.rc` |
| 140 | `vendor.samsung.hardware.security.hdcp.wifidisplay-default.rc` |
| 224 | `vendor.samsung.hardware.security.sem@1.0-service.rc` |
| 228 | `vendor.samsung.hardware.security.skpm@1.0-service.rc` |
| 297 | `vendor.samsung.hardware.security.widevine.keyprov@1.0-service.rc` |
| 143 | `vendor.samsung.hardware.snap-default.rc` |
| 8526 | `vendor.samsung.hardware.sysinput@1.3-service.rc` |
| 393 | `vendor.samsung.hardware.thermal@1.0-service.rc` |
| 306 | `vendor.samsung.hardware.tlc.blockchain@1.0-service.rc` |
| 454 | `vendor.samsung.hardware.tlc.ddar@1.0-service.rc` |
| 457 | `vendor.samsung.hardware.tlc.hdm@1.1-service.rc` |
| 218 | `vendor.samsung.hardware.tlc.iccc@1.0-service.rc` |
| 291 | `vendor.samsung.hardware.tlc.payment@1.0-service.rc` |
| 220 | `vendor.samsung.hardware.tlc.snap@1.0-service.rc` |
| 213 | `vendor.samsung.hardware.tlc.ucm@2.0-service.rc` |
| 4233 | `vendor.samsung.hardware.vibrator-default.rc` |
| 437 | `vendor.samsung.hardware.wifi@2.0-service.rc` |
| 158 | `vendor.samsung_slsi.hardware.ExynosHWCServiceTW@1.0-service.rc` |
| 150 | `vendor.samsung_slsi.hardware.configstore@1.0-service.rc` |
| 317 | `vendor.samsung_slsi.hardware.eden_runtime@1.0-service.rc` |
| 129 | `vendor.samsung_slsi.hardware.epic@1.0-service.rc` |
| 183 | `vendor.samsung_slsi.hardware.geoTransService@1.0-service.rc` |
| 134 | `vendor.samsung_slsi.hardware.ofi@2.1-service.rc` |
| 301 | `vndservicemanager.rc` |
| 2440 | `wifi.rc` |
| 1291 | `wifi_brcm.rc` |
| 235 | `wsm-service.rc` |

## 2. The commands used, against `init` 17

23 distinct commands, counted on the 89 files:

| Command | Times | In `init` 17 (`builtins.cpp`) |
|---|---:|---|
| `chown` | 933 | yes, `:1289` |
| `write` | 324 | yes, `:1345` |
| `chmod` | 219 | yes, `:1288` |
| `setprop` | 147 | yes, `:1332` |
| `mkdir` | 135 | yes, `:1315` |
| `symlink` | 57 | yes, `:1339` |
| `start` | 45 | yes, `:1334` |
| `mount` | 11 | yes, `:1321` |
| `restart` | 9 | yes, `:1327` |
| `rm` | 6 | yes, `:1330` |
| `copy` | 5 | yes, `:1294` |
| `wait_for_prop` | 5 | yes, `:1344` |
| `restorecon` | 4 | yes, `:1328` |
| `exec_start` | 4 | yes, `:1300` |
| `wait` | 4 | yes, `:1343` |
| `restorecon_recursive` | 4 | yes, `:1329` |
| `stop` | 4 | yes, `:1335` |
| `mount_all` | 2 | yes, `:1320` |
| `exec` | 2 | yes, `:1298` |
| `rmdir` | 2 | yes, `:1331` |
| `export` | 1 | yes, `:1301` |
| `setrlimit` | 1 | yes, `:1333` |
| `class_start` | 1 | yes, `:1292` |
| `swapon_all` | 1 | yes, `:1336` |

**No command used by the `vendor` is unknown to `init` 17.**

Measure of the difference between the two tables, extracted from the two
`init/builtins.cpp` files (tag `android-11.0.0_r48` against `main`):

| Removed since Android 11 | Added since Android 11 |
|---|---|
| `class_reset_post_data` | `copy_per_line` |
| `class_start_post_data` | `load_exports` |
| `remount_userdata` | `swapoff` |

The three removed ones are used by none of the 89 files. The 54 entries of the
Android 11 table and those of Android 17 were compared name by name, not by eye.

Three commands keep their name but change scope:

- `mount` / `mount_all`: `builtins.cpp:1316-1319` still carries the comment
  "TODO: Do mount operations in vendor_init". A mount started by a `vendor`
  script is filtered by SELinux (`vendor_init`), not by the command table.
- `setprop`: since Android 12, `init` also checks the **type** of the property
  (`CheckType`, `prop.cpp:537-541`). A value outside the type is refused even when
  SELinux allows it.
- `chown`, `chmod`, `write`, `restorecon`: recognised, but subject to the
  permissions of `vendor_init`. The policy of the `vendor` (Android 11) grants
  them; it is the one that acts.

## 3. The `setprop`: 147 lines, 45 names

No `setprop` can bring `init` down: `do_setprop` (`builtins.cpp:707-719`)
ignores the result of `SetProperty`. A refusal writes a line in `logcat` and the
action goes on.

A `setprop` is refused for three reasons, in this order:

1. **the name is taken already** — `ro.*` is written once only
   (`prop.cpp:405-409`, "Read-only property was already set");
2. **no SELinux context** — `CheckMacPerms` returns false when the property has
   no entry in `property_contexts` (`prop.cpp:169-173`);
3. **SELinux refuses** — `vendor_init` has no `set_prop` on the type of the
   property (`prop.cpp:527-533`, "SELinux permission check failed").

The types cited come from the resolution of the two context files:
`system/sepolicy/private/property_contexts` of AOSP `main` (platform) and
`vendor/etc/selinux/vendor_property_contexts` of the `x1s` (11 508 B, Android
11). The permissions come from two places: the explicit list of AOSP `main`
(`vendor_init.te:272-312`) and the policy of the `vendor` itself
(`vendor_sepolicy.cil`, 30 types granted to `vendor_init`).

### 3.1 What passes

| Property(ies) | File:line | Type | Permission |
|---|---|---|---|
| `sys.usb.config`, `sys.usb.state`, `sys.usb.configfs` | `init.exynos990.usb.rc:43,84…561`, `init.exynos990.usb.rc:42,72`, `init.recovery.exynos990.rc:7,8` | `usb_control_prop` | AOSP `main` |
| `sys.usb.ffs.ready` | `init.exynos990.usb.rc:78` | `ffs_control_prop` | AOSP `main` |
| `log.tag.*` (40 lines) | `snap_utility.rc:26-47`, `snaplite_utility.rc:19-40` | `log_prop` | AOSP `main` |
| `persist.radio.multisim.config` | `init.baseband.rc:28,31` | `radio_control_prop` | AOSP `main` |
| `vold.post_fs_data_done` | `init.exynos990.rc:405` | `vold_post_fs_data_prop` | AOSP `main` |
| `ro.bt.bdaddr_path` | `init.exynos990.rc:828` | `exported_bluetooth_prop` | AOSP `main` |
| `vendor.camera.unihal.enable`, `vendor.thermal.bt_completed`, `vendor.vts.native_server.on`, `persist.vendor.btcon.disable` | `camera.unihal.rc:2`, `vendor.samsung.hardware.thermal@1.0-service.rc:10,13`, `init.vendor.rilcommon.rc:14` | `vendor_default_prop` | AOSP `main` |
| `vendor.camera.ppp.erawtid`, `.nativetid`, `.erawstart`, `.nativestart` | `vendor.samsung.hardware.camera.provider@4.0-service_64.rc:17-20` | `vendor_camera_prop` | `vendor` policy |
| `persist.vendor.members.cp_sup` | `init.exynos990.rc:928` | `vendor_members_prop` | `vendor` policy |
| `vendor.TEEGRIS.loaded` | `init.exynos990.rc:387`, `teegris_v4.rc:8` | `vendor_teegris_prop` | `vendor` policy |
| `ro.vendor.nfc.feature.chipname` | `init.nfc.samsung.rc:36` | `vendor_sec_nfc_prop` | `vendor` policy |

### 3.2 What will be refused

| Property | File:line | Section | Type | Cause of the refusal |
|---|---|---|---|---|
| `wifi.interface` | `wifi.rc:54` | `boot` | `wifi_hal_prop` | no `set_prop` for `vendor_init` |
| `ro.telephony.default_network` | `init.vendor.rilcommon.rc:35` | `post-fs-data` | `telephony_config_prop` | same |
| `ro.crypto.fde_algorithm` | `init.exynos990.rc:964` | `fs` | `vold_config_prop` | same |
| `ro.crypto.fuse_sdcard` | `init.exynos990.rc:965` | `fs` | `vold_prop` | same |
| `ro.gms.dck.eligible_wcc` (29 lines) | `init.exynos990.rc:1265,1267,…,1321` | `property:sys.boot_completed=1 && property:ro.csc.countryiso_code=…` | `dck_prop` | same |
| `apexd.config.dm_create.timeout` | `init.vendor.sysfw.rc:21` | `late-init` | `apexd_config_prop` | same |
| `apexd.config.dm_delete.timeout` | `init.vendor.sysfw.rc:22` | `late-init` | `apexd_config_prop` | same |
| `apexd.config.loop_wait.attempts` | `init.vendor.sysfw.rc:23` | `late-init` | `apexd_config_prop` | same |
| `service.adb.root` | `init.recovery.exynos990.rc:6` | `late-init` | `shell_prop` | kernel type, reserved to `init` |
| `ro.debuggable` | `init.recovery.exynos990.rc:5` | `late-init` | `userdebug_or_eng_prop` | reserved type, and set already |
| `persist.rmnet.mux` | `init.exynos990.rc:992` | `fs` | *(none)* | no context entry |
| `persist.rmnet.data.enable` | `init.exynos990.rc:993` | `fs` | *(none)* | same |
| `persist.data.wda.enable` | `init.exynos990.rc:994` | `fs` | *(none)* | same |
| `persist.data.df.agg.dl_pkt` | `init.exynos990.rc:995` | `fs` | *(none)* | same |
| `persist.data.df.agg.dl_size` | `init.exynos990.rc:996` | `fs` | *(none)* | same |
| `ro.radio.noril` | `init.exynos990.rc:841` | `boot` | `telephony_config_prop` | set already: `vendor/build.prop:104` |

### 3.3 Probable consequence, property by property

| Refusal | What is missing | Service or screen concerned |
|---|---|---|
| `wifi.interface` | the name of the Wi-Fi interface | `wificond` and the framework often fall back to `wlan0`; Wi-Fi can stay in place. The most visible refusal. |
| `ro.telephony.default_network` | the default network mode | telephony: the mode stays the one of the framework (LTE by default), no loss of network |
| `ro.crypto.fde_algorithm`, `ro.crypto.fuse_sdcard` | two **FDE** encryption settings | device in FBE: no expected effect |
| `ro.gms.dck.eligible_wcc` | a GMS eligibility flag | GMS only, not the boot |
| `apexd.config.*` | three `apexd` timeouts | `apexd` keeps its default values; APEX mounting a bit slower at worst |
| `service.adb.root`, `ro.debuggable` | `adb root` in recovery | recovery only, absent from the normal boot |
| `persist.rmnet.*`, `persist.data.*` | five mobile data settings | RIL: default values, no loss of service |
| `ro.radio.noril` | nothing: the property exists already | none |

**None of those refusals concerns a service the screen or the boot depends on.**
The display, audio, sensor and radio services are started by `start` /
`exec_start` in their `.rc`, and those commands pass.

## 4. Is the boot blocked? No

Three facts, measured:

1. **No unknown command.** The 23 commands of the 89 files exist in the table
   of `init` 17 (§2). An unknown command does not kill `init` anyway: it logs
   `Unknown command` and moves to the next line.
2. **A refused `setprop` does not fail.** `builtins.cpp:707-719`:
   `SetProperty(args[1], args[2]); return {};` — the result is dropped. No
   action is interrupted, no service is stopped from starting by that path.
3. **The case was already met.** The `y2s` reference of the same work uses the
   Android 11 factory `vendor` (`G986BXXSNHYB1`) under an Android 17 system,
   and boots ([`REFERENCE-VENDOR-VINTF.md`](REFERENCE-VENDOR-VINTF.md) §0). That
   is not a proof for the `x1s`, it is a proof that the combination "`init` 17 +
   `vendor` 11" is not blocking in itself.

## 5. The least invasive fix

**No fix is needed to boot.** Keeping the 89 files as they are is the right
option: they are the bytes of Samsung, and the refusals listed in §3.2 cost
settings, not services.

If a symptom appears (Wi-Fi that does not see `wlan0`), the least invasive fix
is **one line of home policy**, not a change of the `vendor`: add
`set_prop(vendor_init, wifi_hal_prop)` in our own policy directory, next to
`mapping/30.0.cil`. Never edit `vendor.rc`: that would change the factory bytes
and break the reference `cmp`.

## 6. What I could not check

- The SELinux policy **of the vivo platform** (Android 17) was not read: the
  permissions cited come from AOSP `main`. If that platform compiles the broad
  rule `not_compatible_property` (`vendor_init.te:258-265`), the types of §3.2
  other than `shell_prop`, `userdebug_or_eng_prop` and the properties without a
  context would pass. The verdict "refused" is therefore the strict case.
- The `plat_property_contexts` of vivo was not read (7.5 GiB system image not
  downloaded). The five "no context" properties are so against AOSP `main` and
  the file of the `vendor`.
- Those scripts were not run under `init` 17: the chain is read, not executed.
- The `vendor` of `y2s` was not compared file by file with ours: the likeness is
  the one of the two references of the same project.
