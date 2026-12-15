# What the reference system really holds

Measured on 2026-12-14 from the S20+ port archive published by redminote11tech. Every figure on this page comes from a file read during that measurement. Measurements that could not be made are stated as missing.

## 0. The archive

| | |
|---|---|
| Link | <https://pixeldrain.com/u/Ue82KWZf> |
| Name | `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip` |
| Size | 5 920 663 078 bytes |
| SHA256 | `fa4b7f4ccb4f55ad0094588c01babb159315d6ab31ed7f9d7846a7f363cb21e1` |
| Bytes read twice | `sha256sum` of the assembled file and `hash_sha256` from the pixeldrain API: identical |

The archive was downloaded in eight parallel ranges with `curl -r`, then assembled. The hash covers the whole file, not a range.

## 1. What the archive holds

| Path | Size | Nature |
|---|---:|---|
| `images/boot.img` | 61 865 984 | `boot` image |
| `images/system.img.gz` | 4 486 410 610 | gzip of `system.img` |
| `images/vendor.img.gz` | 909 534 871 | gzip of `vendor.img` |
| `extras/apks/` | 13 APK | Play Store, Firefox, Open Camera, Fossify (phone, contacts, SMS), BBKCalculator, BBKWeather, VivoGallery |
| `extras/libs/` | the `.so` of BBKWeather and VivoGallery | |

**Correction of the brief:** the archive holds neither `system_ext.img` nor `product.img`. `system_ext/` and `product/` are two **folders inside** `system.img`. The port uses one system partition plus `vendor` and `boot`, not five logical partitions.

## 2. The three images, measured

| Image | Bytes | Read result |
|---|---:|---|
| `system.img` | 7 585 669 120 | ext4, volume `system`, 1 851 970 blocks of 4 096 |
| `system.img`, free blocks | 5 293 blocks = 21 680 128 (20.7 MiB) | **0.29 % free**: the image is full |
| `vendor.img` | 1 054 269 440 | EROFS, LZ4, not read here (see §7) |
| `boot.img` | 61 865 984 | `boot` image of the port |

The system is 7.06 GiB with only 20.7 MiB free. A 237 MiB cut is the only margin on that image.

Real spread of the folders, measured by extracting the files:

| Folder | Bytes | MiB |
|---|---:|---:|
| `system/app` | 1 219 345 622 | 1 162.9 |
| `system/priv-app` | 802 940 445 | 765.7 |
| `system/system_ext` | 198 187 941 | 189.0 |
| `system/product` | 856 461 417 | 816.8 |
| `system/custom` | 486 293 687 | 463.8 |
| **total of the five** | **3 563 229 112** | **3 397.6** |

The remaining ~3.6 GiB up to 7.06 GiB is the framework, libraries, fonts, `apex` and resources: data that cannot be cut.

The system holds **222 package folders** in `app`, `priv-app`, `system_ext/app`, `system_ext/priv-app`, `product/app` and `product/priv-app`: 2 474 888 388 bytes (2 360.2 MiB) in total.

`build.prop` reports `ro.build.version.sdk=37`, `ro.build.version.release=17`, `ro.vivo.os.version=17.0`, `ro.vivo.os.build.display.id=OriginOS 7`.

## 3. The camera: there is no camera app

The system's 273 APKs were opened, their `AndroidManifest.xml` (binary XML) parsed, and each `intent-filter` checked against six camera actions.

| Action | Packages declaring it in a filter |
|---|---|
| `android.media.action.STILL_IMAGE_CAMERA` | **none** |
| `android.media.action.STILL_IMAGE_CAMERA_SECURE` | **none** |
| `android.intent.action.VIDEO_CAPTURE` | **none** |
| `android.media.action.IMAGE_CAPTURE` | no camera filter; the string appears only in `AiWidgetGenerate` and `EmergencyInfo` |

Consequences:

- `/system/app/AlphaCamera` **does not exist** in that system, and no folder has that name elsewhere;
- there is **no GCam**: neither `product/app/GCam` nor package `com.google.android.GoogleCamera`;
- there is **no vivo photo app**: the port already removed the camera app;
- `FloatingCamera` (7.7 MiB, `priv-app`) is not a photo app: its filters are `BOOT_COMPLETED`, three SIM actions and `com.android.camera.ACTION_LIVE_EFFECT_VALID`.

Measured conclusion: on that system, a photo app added by the port replaces no other app. There is no priority conflict between AlphaCamera, GCam and Open Camera because neither AlphaCamera nor GCam is present.

`docs/CAMERA.md` §0.4 says `/system/app/VivoCamera` or `/system/app/AlphaCamera` may still exist in a vivo system. The `y2s` measurement contradicts that: neither folder is present. `CAMERA.md` belongs to another task and was not changed here; the contradiction remains recorded on this page.

## 4. Bloat removal: what exists under the written names

`ci/fit.txt` cuts four folders from `system`. Measurement:

| Path | In the reference system | Real size |
|---|---|---|
| `custom/app/JoviCopilot` | **present** | 237.2 MiB (248 719 966 bytes) |
| `custom/priv-app/Baidu` | missing | — |
| `custom/app/vivogame` | missing | — |
| `custom/app/IqooSecure` | missing | — |

The size of `JoviCopilot` in `ci/fit.txt` (237 MiB) is correct. The other three folders are absent from that port because its author removed them. Absence from an already-cut port does not prove absence from the vivo OTA our tree uses, so those lines stay in `ci/fit.txt`: they cut nothing when the folder is missing and cut when the real tree carries it.

`hw/vivo/targets/packages-off.tsv`: three of eleven paths exist in that system.

| Path | Real size |
|---|---|
| `system/app/IqooPowerSaving` | 8.5 MiB |
| `system/app/vivoDemoVideo` | 6.7 MiB |
| `system/app/com.vivo.quickpay` | 0.6 MiB |
| `system/priv-app/VivoBrowser`, `system/app/Vivo3rdAlgoService`, `VivoUnionApk`, `VivoGptAgent`, `vivogamespace`, `vivoPay`, `Goodix9916_thp_RawCheck`, `Goodix9916_thp_SensorCheck` | missing from that port |

Where the browser is present, that port names it `priv-app/BrowserActivity`, not `VivoBrowser`: the application name is not the folder name.

## 5. The 22 neutralised services

Twenty of the twenty-two `.rc` files exist at the expected path `/system/etc/init/<name>.rc`:

    aisealhostservice customcenter hidservice roundphone virtual_camera.hal
    anywherecontrol bbk_atrace blank_screen catselog dcdiming mediavivocodec
    misctrl netboosterd vendor.factory.hardware.vivoatcmd-service
    vendor.vivo.hardware.camera.cameralog@1.0-service
    vendor.vivo.hardware.nativecamera.provider@1.0-service vivocameraserver
    vivonrtservice vspr

Two are **missing**: `vivoperfservice.rc` and `vspflinger.rc`. The script looks for them, reports them missing, and breaks nothing by neutralising them.

## 6. `health` and `radio`: required, not provided by the framework

| File | `android.hardware.health` | `android.hardware.radio.*` |
|---|---:|---:|
| `system/etc/vintf/compatibility_matrix.202504.xml` | 1 | 9 (`config`, `data`, `ims`, `ims.media`, `messaging`, `modem`, `network`, `sap`, …) |
| `system/etc/vintf/compatibility_matrix.202604.xml` | 1 | 10 (`sim` in top) |
| `system/etc/vintf/manifest.xml` (2 119 bytes) | 0 | 0 |
| `system/etc/vintf/manifest/*.xml` | 0 | 0 |

The system compatibility matrix therefore **requires** both, and **no framework fragment** declares them: they must come from the `vendor`.

## 7. The `vendor`, and what stays out of reach

`vendor.img` is **EROFS** (LZ4). The writing machine had no `fsck.erofs`, `dump.erofs`, `extract.erofs`, `7z` or `bsdtar`, and could not mount an image. Not measured:

- the `gatekeeper` and `keymaster` HIDL services of that pack's `vendor`, and therefore the HIDL fallback the `/data` mount depends on;
- the Samsung `vendor` of ArtisanROM, which the ROM uses. That archive does not contain it; it contains the vivo `vendor` of the reference port.

The measurement of `/data` therefore stops at this: the system requires `android.hardware.health` and `android.hardware.radio` in its matrix and does not provide them itself.

## 8. The look, seen in the real `build.prop`

`ro.surface_flinger.supports_background_blur=1` is **already** in the reference `build.prop`: vivo enables it. The line in `hw/ui/props/10-anim.prop` confirms it; `ci/look.sh` writes it again with the same value.

`ro.vivo.os.version=17.0` and `ro.vivo.os.build.display.id=OriginOS 7` are the two markers `hw/look/apply-look.sh` checks. On a real tree, the script recognises the system and writes the settings. In the rehearsal, the fake tree lacks them and `ci/look.sh` reports `SKIP settings (REHEARSE)`.

## 9. What that measurement does not say

- It says nothing about the five partitions of this build: our zip writes `system`, `system_ext`, `product`, `vendor` and `odm` from the PD2609 OTA; that port builds one `system` image. The sizes of our EROFS images cannot be inferred from it.
- It says nothing about boot: none of those files proves that a ROM boots on an S20.
- It does not replace `ci/rehearse.sh`, which builds a fake tree. That rehearsal cannot run on the archive without root rights, the EROFS tools and the source OTA.
