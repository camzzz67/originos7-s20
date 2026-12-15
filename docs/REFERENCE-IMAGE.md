# What the reference system really holds

Measured on 2026-12-14 on the archive of the S20+ port published by
redminote11tech, and on nothing else. Every figure of this page comes from a file
that was read; none is taken from an older chat. Where the measurement could not
reach, it is written.

## 0. The archive

| | |
|---|---|
| Link | <https://pixeldrain.com/u/Ue82KWZf> |
| Name | `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip` |
| Size | 5 920 663 078 bytes |
| SHA256 | `fa4b7f4ccb4f55ad0094588c01babb159315d6ab31ed7f9d7846a7f363cb21e1` |
| Bytes read twice | the `sha256sum` of the assembled file, and the `hash_sha256` of the pixeldrain API: identical |

Downloaded in eight parallel ranges with `curl -r`, then assembled; the hash
covers the whole file, not a range.

## 1. What the archive holds

| Path | Size | Nature |
|---|---|---|
| `images/boot.img` | 61 865 984 | `boot` image |
| `images/system.img.gz` | 4 486 410 610 | gzip of `system.img` |
| `images/vendor.img.gz` | 909 534 871 | gzip of `vendor.img` |
| `extras/apks/` | 13 APK | Play Store, Firefox, Open Camera, Fossify (phone, contacts, SMS), BBKCalculator, BBKWeather, VivoGallery |
| `extras/libs/` | the `.so` of BBKWeather and VivoGallery | |

**Correction of the brief:** the archive does **not** hold `system_ext.img` nor
`product.img`. `system_ext/` and `product/` are two **folders inside**
`system.img`. The port does not cut the system into five logical partitions; it
puts one only, plus `vendor` and `boot`.

## 2. The three images, measured

| Image | Bytes | Read |
|---|---|---|
| `system.img` | 7 585 669 120 | ext4, volume `system`, 1 851 970 blocks of 4 096 |
| `system.img`, free blocks | 5 293 blocks = 21 680 128 (20.7 MiB) | **0.29 % free**: the image is full |
| `vendor.img` | 1 054 269 440 | EROFS, LZ4, not read here (see §7) |
| `boot.img` | 61 865 984 | `boot` image of the port |

The system is therefore 7.06 GiB and 20.7 MiB only are left. A cut of 237 MiB is
not a comfort on that image: it is the only margin.

Real spread of the folders, measured by extracting the files:

| Folder | Bytes | MiB |
|---|---|---|
| `system/app` | 1 219 345 622 | 1 162.9 |
| `system/priv-app` | 802 940 445 | 765.7 |
| `system/system_ext` | 198 187 941 | 189.0 |
| `system/product` | 856 461 417 | 816.8 |
| `system/custom` | 486 293 687 | 463.8 |
| **total of the five** | **3 563 229 112** | **3 397.6** |

The 3.6 GiB and a little that are missing to reach 7.06 GiB are the framework, the
libraries, the fonts, the `apex` and the resources: nothing that can be cut.

The system holds **222 package folders** in `app`, `priv-app`, `system_ext/app`,
`system_ext/priv-app`, `product/app`, `product/priv-app`: 2 474 888 388 bytes
(2 360.2 MiB) in all.

`build.prop` says: `ro.build.version.sdk=37`, `ro.build.version.release=17`,
`ro.vivo.os.version=17.0`, `ro.vivo.os.build.display.id=OriginOS 7`.

## 3. The camera: there is no camera app

The 273 APK of the system were opened, their `AndroidManifest.xml` (binary XML)
parsed, and each `intent-filter` compared with the six camera actions.

| Action | Packages that declare it in a filter |
|---|---|
| `android.media.action.STILL_IMAGE_CAMERA` | **none** |
| `android.media.action.STILL_IMAGE_CAMERA_SECURE` | **none** |
| `android.intent.action.VIDEO_CAPTURE` | **none** |
| `android.media.action.IMAGE_CAPTURE` | no camera filter; the string appears in `AiWidgetGenerate` and `EmergencyInfo` only |

In other words:

- `/system/app/AlphaCamera` **does not exist** in that system, and no folder
  carries that name elsewhere;
- there is **no GCam**: neither `product/app/GCam`, nor package
  `com.google.android.GoogleCamera`;
- there is **no vivo photo app**: the port already removed the camera app;
- `FloatingCamera` (7.7 MiB, `priv-app`) is not a photo app: its filters are
  `BOOT_COMPLETED`, three SIM actions and
  `com.android.camera.ACTION_LIVE_EFFECT_VALID`.

Measured conclusion: on that system, a photo app added by the port takes the place
of no other one. There is no priority conflict between AlphaCamera, GCam and Open
Camera, because there is neither AlphaCamera nor GCam.

`docs/CAMERA.md` §0.4 says that `/system/app/VivoCamera` or
`/system/app/AlphaCamera` may still exist in a vivo system. The measurement of
the `y2s` system contradicts that: neither folder is there. `CAMERA.md` belongs
to another task, so it was not modified here; the contradiction is reported.

## 4. Bloat removal: what exists under the written names

`ci/fit.txt` cuts four folders out of `system`. Measurement:

| Path | In the reference system | Real size |
|---|---|---|
| `custom/app/JoviCopilot` | **present** | 237.2 MiB (248 719 966 bytes) |
| `custom/priv-app/Baidu` | missing | — |
| `custom/app/vivogame` | missing | — |
| `custom/app/IqooSecure` | missing | — |

The size of `JoviCopilot` in `ci/fit.txt` (237 MiB) is therefore right. The three
other folders do not exist in that port: its author removed them already. Absent
from an already cut port does not prove absent from the vivo OTA our tree comes
from, so those lines stay in `ci/fit.txt`: they cut nothing when the folder is
missing, and they cut when the real tree carries it.

`hw/vivo/targets/packages-off.tsv`: of eleven paths, **three exist** in that
system.

| Path | Real size |
|---|---|
| `system/app/IqooPowerSaving` | 8.5 MiB |
| `system/app/vivoDemoVideo` | 6.7 MiB |
| `system/app/com.vivo.quickpay` | 0.6 MiB |
| `system/priv-app/VivoBrowser`, `system/app/Vivo3rdAlgoService`, `VivoUnionApk`, `VivoGptAgent`, `vivogamespace`, `vivoPay`, `Goodix9916_thp_RawCheck`, `Goodix9916_thp_SensorCheck` | missing from that port |

When the browser is there, that port names it `priv-app/BrowserActivity`, not
`VivoBrowser`: the name of the application is not the name of the folder.

## 5. The 22 neutralised services

Twenty of the twenty-two `.rc` files are there, at the expected path
`/system/etc/init/<name>.rc`:

    aisealhostservice customcenter hidservice roundphone virtual_camera.hal
    anywherecontrol bbk_atrace blank_screen catselog dcdiming mediavivocodec
    misctrl netboosterd vendor.factory.hardware.vivoatcmd-service
    vendor.vivo.hardware.camera.cameralog@1.0-service
    vendor.vivo.hardware.nativecamera.provider@1.0-service vivocameraserver
    vivonrtservice vspr

Two are **missing**: `vivoperfservice.rc` and `vspflinger.rc`. The script looks
for them, does not find them, and says so: it breaks nothing by neutralising
them.

## 6. `health` and `radio`: required, not provided by the framework

| File | `android.hardware.health` | `android.hardware.radio.*` |
|---|---|---|
| `system/etc/vintf/compatibility_matrix.202504.xml` | 1 | 9 (`config`, `data`, `ims`, `ims.media`, `messaging`, `modem`, `network`, `sap`, …) |
| `system/etc/vintf/compatibility_matrix.202604.xml` | 1 | 10 (`sim` in top) |
| `system/etc/vintf/manifest.xml` (2 119 bytes) | 0 | 0 |
| `system/etc/vintf/manifest/*.xml` | 0 | 0 |

Both are therefore **required** by the compatibility matrix of the system, and
**no fragment of the framework** declares them: they must come from the `vendor`.
That is what the matrix assumed, and the measurement confirms it on the system
side.

## 7. The `vendor`, and what stays out of reach

`vendor.img` is in **EROFS** (LZ4). That machine has no `fsck.erofs`, no
`dump.erofs`, no `extract.erofs`, no `7z`, no `bsdtar`, and no right to mount an
image. So:

- **not measured**: the HIDL services `gatekeeper` and `keymaster` of the `vendor`
  of that pack, and therefore the HIDL fallback the mount of `/data` rests on;
- **not measured**: the Samsung `vendor` of ArtisanROM, which is the one the ROM
  uses. It is not in that archive; this one is the vivo `vendor`.

What is measured for `/data` therefore stops at this: the system requires
`android.hardware.health` and `android.hardware.radio` through its matrix, and
does not provide them itself.

## 8. The look, seen in the real `build.prop`

`ro.surface_flinger.supports_background_blur=1` is **already** in the `build.prop`
of the reference system: vivo enables it itself. The line of
`hw/ui/props/10-anim.prop` therefore does not add it, it confirms it, and
`ci/look.sh` writes it again with the same value.

`ro.vivo.os.version=17.0` and `ro.vivo.os.build.display.id=OriginOS 7` are the two
markers that `hw/look/apply-look.sh` asks for: on a real tree, it recognises the
system and writes the settings. In the rehearsal, the fake tree does not hold
them, and `ci/look.sh` says so (`SKIP settings (REHEARSE)`).

## 9. What that measurement does not say

- It says nothing of the five partitions of our build: our zip writes `system`,
  `system_ext`, `product`, `vendor`, `odm` from the PD2609 OTA; that port makes
  one `system` image only. The sizes of our erofs images cannot be deduced from
  those.
- It says nothing of the boot: none of those files proves that a ROM boots on an
  S20.
- It does not replace `ci/rehearse.sh`, which builds a fake tree: that rehearsal
  cannot run on that archive without root rights, the erofs tools and the source
  OTA.
