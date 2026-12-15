# The vivo services on the S20: the exact list

State on 2026-12-13. All values were read in the **real vivo image**, the OriginOS 7 OTA of 2026-09-19. "certain" means read in a file; "expected" means deduced from a measured fact.

## 1. What was read

| Object | Measured value |
|---|---|
| OTA | 13 180 678 179 bytes, `payload.bin` uncompressed at byte 61 of the zip |
| header | magic `CrAU`, version 2, manifest 36 153 B, signature 267 B, data at +36 444 |
| `system` | 9 803 005 952 B, 293 `REPLACE_ZSTD` operations of 32 MiB |
| `system_ext` | 357 175 296 B, 11 operations |
| `product` | 398 643 200 B, 12 operations |
| `odm` | 47 099 904 B, 2 operations |
| check | SHA-256 of every operation compared with the `data_sha256_hash` of the manifest |
| `system/build.prop` | SDK 37, release 17, `ro.system.build.fingerprint=vivo/PD2609/PD2609:17/CP2A.260605.016/…` |
| tool | `erofs-utils` 1.9.4 (`dump.erofs`, `fsck.erofs`) |

`odm`, `system_ext` and `product` were read in full. `system` was read in slices
(operations 0–5, 12, 26, 27, 42, 44, 52, 72, 88, 95, 101, 104, 109, 112, 113,
186–209, 218–232, 243, 273, 276, 282): the image is 9.8 GB and the machine has
no room for it. Not read: `framework.jar` (blocks outside the slices), the
Samsung `vendor` (absent from the vivo OTA) and `init_boot`.

## 2. The vivo services declared in `init`

`/system/etc/init` holds **91 `.rc` files**, all loaded at boot. **22 are vivo
services** that cannot work on the Samsung `vendor`.

| `.rc` file | Service | Class | Started without a property? |
|---|---|---|---|
| `vivocameraserver.rc` | `vivocameraserver` | main | yes, `onrestart class_restart cameraWatchdog` |
| `vspflinger.rc` | `vspflinger` | main | yes |
| `vivoperfservice.rc` | `vendor.vivoperfservice` | main | yes |
| `vivosymphonyservice.rc` | `vendor.vivosymphonyservice` | main | yes, `u:r:artd:s0` |
| `netboosterd.rc` | `netboosterd` | main | yes |
| `bbk_atrace.rc` | `bbk_atrace` | main | yes |
| `mediavivocodec.rc` | `media.vivocodec` | main | yes |
| `vendor.vivo.hardware.camera.cameralog@1.0-service.rc` | `hal_cameralog_default` | main | yes |
| `vendor.factory.hardware.vivoatcmd-service.rc` | `vivoatcmd-hal-1` | hal | yes |
| `misctrl.rc` | `misctrl` | core | yes, `oneshot` |
| `dcdiming.rc` | `dcdiming` | core | yes, by `init.svc.surfaceflinger=running` |
| `vivonrtservice.rc` | `vivo_nrt_service` | core | no: `persist.vivo.nrtservice=true` |
| `roundphone.rc` | `roundphone` | core | no: `disabled` |
| `virtual_camera.hal.rc` | `virtual_camera` | core | no: `disabled` |
| `vendor.vivo.hardware.nativecamera.provider@1.0-service.rc` | `hal_nativecamera_default` | main | no: `persist.sys.nativecamera=1` |
| `vspr.rc` | `vsp_service` | main | no: `persist.vivo.vspservice=1` |
| `aisealhostservice.rc` | `aisealhostservice` | — | no: `sys.boot_completed=1` and `service.aiseal.enable=1` |
| `hidservice.rc` | `hidservice` | — | no: `disabled` |
| `customcenter.rc` | `customcenter` | — | no: `disabled` |
| `anywherecontrol.rc` | `anywherecontrol` | main | no: `disabled` |
| `blank_screen.rc` | `blank_screen` | — | no: no `class` |
| `catselog.rc` | `catselog` | main | no: `persist.vendor.vivo.catselog=start` |

Left in place, not touched:

| File | Why |
|---|---|
| `vdfs.rc` | vivo distributed file system, tied to the share the owner keeps |
| `dmesgd.rc` | AOSP service (header "Copyright (C) 2022 The AOSP") |

`system_ext/etc/init` holds 29 MediaTek `.rc` (`aee_aed`, `mdlogger`, `thermald`,
`mobile_log_d`, `consyslogger`, `wificond`, `hwservicemanager`…). They are
services of the vivo platform, not named vivo services: out of the script, and
the owner did not ask for them.

## 3. AIDL and compatibility matrix

`/system/etc/vintf/manifest.xml` and its 16 fragments declare 25 names. The vivo
ones: `android.frameworks.vivocameraservice.service`,
`vendor.factory.hardware.vivoatcmd`, `vendor.vivo.hardware.camera.cameralog`,
`…camera.provider`, `…camera.vop`, `…camera3rd.provider`,
`…nativecamera.provider`, `…osccamera.provider`, `vivo.sensor.cwbnotify`.

Four services **register in AIDL without being declared**:

| Service | Line of the `.rc` | Declared? |
|---|---|---|
| `aisealhostservice` | `interface aidl aiseal_host` | no |
| `customcenter` | `interface aidl customcenter` | no |
| `hidservice` | `interface aidl hidservice` | no |
| `virtual_camera` | `interface aidl virtual_camera` and `…ICameraProvider/virtual/0` | no |

It is the case the porter saw on a real port: `addService` answers `LOG(FATAL)`,
`servicemanager` dies, and the display with it. **Expected here, not checked
again on the device.** `aisealhostservice` is the most dangerous: it starts at
`sys.boot_completed=1`, when `SystemUI` starts.

## 4. `addService` in the jars

Strings of the `classes*.dex` of `services.jar` (38 433 461 B, same hash as
`docs/BOOT-PATCHES.md` §4.7) and of `vivo-services.jar` (20 247 556 B).

Services registered by the vivo framework: `vivo_behavior_service`, `vivo_rrm`,
`pogokeyboard`, `vivoArtKeeperService`, `aonService`.

vivo HAL called, with no implementation on a Samsung `vendor`:
`vendor.vivo.hardware.vperf.IVPerf/default`, `…vcode.IVcode/default`,
`…bspservice.IBSPService/default`, `…vlight.IVlight/default`,
`…bbkts.IBbktsAidl/default`, `…pogokeyboard.IPogoKeyboard/default`,
`…vmediametrics.IVMediaMetrics/default`, `…vivodispcolor.IVivoDispColorAdapter/default`,
`…omnipotentservice.IOmnipotentService/default`.

Those calls fail cleanly (service missing): they do not kill `system_server`.
The `LOG(FATAL)` risk is on the side of the services that register.
`framework.jar` was not read: the list can be incomplete.

## 5. The ranking

| Class | Services | Decision |
|---|---|---|
| Needed by the vivo system | `servicemanager`, `vold`, `keystore2`, `surfaceflinger`, `zygote`, `vdfs` | keep |
| Needed by the port | `apexd`, `installd`, `netd`, `lmkd`, `logd`, `hwservicemanager` | keep |
| Useful but not blocking | `vivocameraserver`, `hal_cameralog_default`, `hal_nativecamera_default`, `vivoatcmd-hal-1` | useful when the vivo camera works; today they loop |
| Useless on a Samsung | `bbk_atrace`, `netboosterd`, `catselog`, `anywherecontrol` | neutralise |
| Harmful on a Samsung | `vspflinger`, `vsp_service`, `dcdiming`, `vivosymphonyservice`, `vivoperfservice`, `vivonrtservice`, `misctrl`, `roundphone`, `media.vivocodec`, `virtual_camera`, `aisealhostservice`, `customcenter`, `hidservice`, `blank_screen` | neutralise |

### The detail, service by service

| Service | File | Consequence seen or expected |
|---|---|---|
| `vspflinger` | `vspflinger.rc` | second vivo display flinger; the S20 is driven by `surfaceflinger` and the Samsung composer. **Expected**: black screen or flicker |
| `dcdiming` | `dcdiming.rc` | vivo screen dimming, restarted at each change of `surfaceflinger`. **Expected**: reboot loop, flicker |
| `vsp_service` | `vspr.rc` | vivo VSP render engine, with no vivo pipeline. **Expected**: failure, full log |
| `vendor.vivosymphonyservice` | `vivosymphonyservice.rc` | runs under `u:r:artd:s0`. **Expected**: SELinux refusal or immediate stop |
| `vendor.vivoperfservice` | `vivoperfservice.rc` | reads vivo performance nodes absent from the Samsung kernel. **Expected**: errors in a loop |
| `vivo_nrt_service` | `vivonrtservice.rc` | vivo NRT scheduler, vivo kernel. **Expected**: failure |
| `misctrl` | `misctrl.rc` | `class core`, `root`, reads the `misc` partition in vivo format. **Expected**: failure at the very start of the boot |
| `roundphone` | `roundphone.rc` | vivo round screen geometry; the S20 panel is flat. **Expected**: nothing useful |
| `media.vivocodec` | `mediavivocodec.rc` | vivo codecs absent from the Samsung `vendor`. **Expected**: failure at boot |
| `virtual_camera` | `virtual_camera.hal.rc` | registers two undeclared AIDL. **Expected**: `LOG(FATAL)` when started |
| `aisealhostservice` | `aisealhostservice.rc` | registers `aiseal_host`, undeclared, **at the end of the boot**. **Expected**: black screen right after the animation |
| `customcenter` | `customcenter.rc` | registers `customcenter`, undeclared. **Expected**: `LOG(FATAL)` when enabled |
| `hidservice` | `hidservice.rc` | registers `hidservice`, undeclared. **Expected**: `LOG(FATAL)` when enabled |
| `vivocameraserver` | `vivocameraserver.rc` | `onrestart class_restart cameraWatchdog`; without vivo camera HAL. **Expected**: reboot loop of the camera class |
| `hal_cameralog_default` | `vendor.vivo.hardware.camera.cameralog@1.0-service.rc` | camera log HAL, `class main`, started at each boot. **Expected**: link failure |
| `hal_nativecamera_default` | `vendor.vivo.hardware.nativecamera.provider@1.0-service.rc` | vivo native camera provider. **Expected**: failure, useless here |
| `vivoatcmd-hal-1` | `vendor.factory.hardware.vivoatcmd-service.rc` | production AT HAL, `class hal` started at boot. **Expected**: failure |
| `bbk_atrace` | `bbk_atrace.rc` | BBK `atrace` wrapper, no BBK log. **Certain**: useless |
| `netboosterd` | `netboosterd.rc` | vivo network accelerator, vivo `netd` extensions. **Expected**: useless |
| `catselog` | `catselog.rc` | logs of the vivo eSE; the eSE of the S20 is Samsung. **Expected**: failure |
| `anywherecontrol` | `anywherecontrol.rc` | vivo remote control, `disabled`. **Certain**: useless |
| `blank_screen` | `blank_screen.rc` | vivo black screen helper, without `class`. **Certain**: has no reason to stay |

The neutralisation is the same everywhere: the file is renamed `<name>.rc.off`.
`init` does not read what does not end in `.rc`. No content is cut, and
`--revert` puts the original name back. A comment line by line shifts at the
first image change; a rename, no.

## 6. The requested bloat removal

What **stays**, at the request of the owner:

| Item | Path | Measured size |
|---|---|---|
| vivo share | `system/priv-app/VivoShare` + `vdfs.rc` | 44.0 MiB |
| store | `system/app/BBKAppStore` | 90.6 MiB |
| cloud | `system/app/BBKCloud` | 59.1 MiB |
| themes | `system/app/VivoThemeRes` | 158.0 MiB |
| music | `VivoMusicWidgetMix`, `VivoMusicMixCard` | not measured |
| keyboard | `system/priv-app/JoviIme` | not measured |

What **goes** (`--with-packages`, 11 packages):

| Package | Bytes | Why |
|---|---|---|
| `VivoBrowser` | 125 689 747 | vivo browser, asked by the owner |
| `Vivo3rdAlgoService` | 29 605 547 | vivo ISP algorithms absent; loops and freezes the gallery |
| `VivoUnionApk` | 109 200 667 | BBK advertising SDK |
| `VivoGptAgent` | 204 917 778 | vivo GPT agent, Chinese cloud |
| `vivogamespace` | 47 303 037 | BBK game space |
| `vivoPay` | 22 413 893 | vivo payment |
| `com.vivo.quickpay` | 643 368 | QuickPay, behind vivo Pay |
| `IqooPowerSaving` | 8 906 951 | iQOO power saving |
| `vivoDemoVideo` | 6 880 647 | demo videos |
| `Goodix9916_thp_RawCheck` | 2 647 817 | vivo Goodix 9916 touch panel self-test |
| `Goodix9916_thp_SensorCheck` | 2 159 922 | same |
| **total** | **560 369 374** | **534.4 MiB** |

**CarLife is not in that image**, like `VivoWallet`, `VivoShop`, `VivoCommunity`,
`VivoGuide` and `VivoAIGC`: absent from `system/app`, `system/priv-app`,
`system_ext` and `product`. Nothing to remove, that is said rather than invented.
Nothing else is removed.

## 7. Counters before and after

| Counter | Before | After |
|---|---|---|
| active `.rc` files in `/system/etc/init` | 91 | 69 |
| vivo services of the list, active | 22 | 0 |
| of which started without a property | 11 | 0 |
| vivo AIDL services registered without VINTF declaration | 4 | 0 |
| vivo packages of the list present | 11 | 0 |
| bytes of the packages | 560 369 374 (534.4 MiB) | 0 |
| new files | — | 22 `.rc.off` (a few KB) |

The size gained in the image is **below** 534.4 MiB: `system.img` is compressed
in LZ4HC. The exact gain asks for two rebuilds with `mkfs.erofs -zlz4hc` and was
not measured.

## 8. The script

```sh
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --check
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --apply
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --apply --with-packages
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --revert
```

| Guarantee | How |
|---|---|
| unknown tree refused | needs `ro.build.version.sdk=37`, `ro.system.build.fingerprint=vivo/`, `system/etc/init/hw/init.rc` and `system/etc/init/vdfs.rc`. Otherwise code 3, in every mode |
| idempotent | the state is read in the `.rc.off` name and in the backup manifest; a second `--apply` answers `deja neutralise` |
| `--check` writes nothing | no write before `--apply` |
| exact rollback | `--revert` renames the `.rc.off` back and puts the packages back |
| backup | `../vivo-off-<tree>/`, refused when it is inside the tree |
| target missing | code 2, except when the script moved it already |

Test on a test tree with the real `.rc`: `--check` (24 files in the tree),
`--apply` (33 changes), second `--apply` (0 change), `--revert` (33 items put
back), unknown tree (code 3). The script was not run on the mounted image of the
phone: it is not on the machine.

## 9. What stays uncertain without a phone

| Point | Why | How to settle it |
|---|---|---|
| Are the 22 services the cause of the black screen? | `LOG(FATAL)` is the rule, not a measurement on this port; SELinux can stop the service before the registration | `adb logcat -b all`, look for `avc: denied` and "not declared" |
| Is `aisealhostservice` the first culprit? | it starts at `sys.boot_completed=1`, like `SystemUI` | boot with `service.aiseal.enable=0` and compare |
| Does the Samsung `vendor` add vivo services? | the `vendor` is not in the vivo OTA | `grep -r vivo /vendor/etc/init` on the phone |
| Is the `addService` list complete? | `framework.jar` was not read | extract `framework.jar` and search again |
| The gain in image bytes | EROFS compression not redone | `mkfs.erofs -zlz4hc` before and after |
| The 29 MediaTek `.rc` | out of the request, not treated | neutralise them one by one, with a log |
