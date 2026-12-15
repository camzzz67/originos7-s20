# Camera: what the vivo system asks for, and what we can hope for

Question: can the S20 camera work with the vivo system and the Samsung vendor?
It is the feature the owner uses most.

**Short answer: the system still accepts a HIDL camera provider; the libraries
are what is missing.** Measured on 2026-12-15 (section 6): the vivo
`hwservicemanager` accepts the Samsung interface chain, the vivo `cameraserver`
asks both HIDL 2.4 to 2.7 and AIDL `ICameraProvider`, and the level-202604 matrix
is not enforced at boot. The vendor the zip ships is Samsung's factory Android 11
one, which serves the HIDL provider only (section 2,
[`BOOT-DIAG.md`](BOOT-DIAG.md) §19.2). Of the ten camera HIDL libraries that
stack needs, seven are in `/system/lib64` of the vivo system and three
(`android.hardware.camera.provider@2.4.so`, `@2.5.so`, `@2.6.so`) are in none of
the images we hold. Section 6 gives the one recommended way.

Measures: `/system/bin/cameraserver` and `/system/lib64` of the `PD2609`
payload, read by HTTP Range. The binary is compressed in the EROFS image; it was
extracted by `fsck.erofs` 1.9.4 (`--nid`): **4 498 312 B**.

The vendor side was read on `vendor.img` of the base package `base-v1.0.0`
(`OriginOS7-base-x1s.zip`), 1 072 431 104 B, sha256 `1c08aef3…c321a2`, the image
`ci/build15.sh` copies into the zip byte for byte; it was extracted with
`fsck.erofs` 1.7.1. Nothing was flashed.

## 0. What ships: Open Camera 1.57

The build installs **one** camera application from this kit: Open Camera, by Mark
Harman, GPLv3, which talks to the hardware through the standard Camera2 API.

| Fact | Value |
|---|---|
| Package | `net.sourceforge.opencamera` |
| Version | 1.57, `versionCode` 97 |
| Licence | GPLv3; source <https://sourceforge.net/p/opencamera/code/> |
| Publisher page | <https://f-droid.org/packages/net.sourceforge.opencamera/> |
| APK downloaded | <https://f-droid.org/repo/net.sourceforge.opencamera_97.apk> |
| Size | 5 187 066 B |
| SHA-256 of the APK | `4a9c6d8c98d536e8858bb15c15aa405124e4190a23fe641e6e53cbeb35a930d9` |
| SHA-256 of the signing certificate | `438991c968e8d308ca34078d37511c90c502d596baf9f0d0c5fbd1c9bf67df6d` |
| `minSdk` / `targetSdk` | 23 / 36 (Android 17 is SDK 37: the range passes) |
| Native code | none: pure Java, so no ABI to choose |
| Permissions requested | 8, all runtime or declared by the app |
| `privapp-permissions` allowlist | none: 0 of the 8 is `signature` or `signature|privileged` |

Where the two fingerprints come from: the signed F-Droid index (`index-v1.jar`)
gives the SHA-256 of the APK, and its signer index (`signer-index.json`) gives,
package by package, the certificate that signed the APK. Both values are pinned
in [`hw/camera/opencamera/opencamera.conf`](../hw/camera/opencamera/opencamera.conf);
[`apkcheck.py`](../hw/camera/opencamera/apkcheck.py) reads the APK again (binary
manifest, permissions, intent filters, certificate) and refuses any other file
before writing.

### 0.1 Where it goes, and when

`ci/build9.sh` calls `hw/camera/opencamera/install.sh` before the last `system`
image, so before the `mkfs.erofs` that freezes it:

- `/system/priv-app/OpenCamera/OpenCamera.apk`, `root:root`, mode 0644;
- no allowlist: the APK requests no privileged permission. `CAMERA` is a runtime
  permission; an allowlist entry would give nothing and would raise a warning at
  boot;
- the SELinux label comes from `plat_file_contexts` (`/system/priv-app(/.*)?`),
  as for the other apps;
- cost: 5.2 MB in the image. `ci/build12.sh` keeps 40 MiB free below the size of
  the `system` partition and refuses the zip beyond that.

### 0.2 The three intents, and how it is measured

`IMAGE_CAPTURE`, `STILL_IMAGE_CAMERA` and `VIDEO_CAPTURE` go to the app that
declares them. The ROM installs no `RoleManager` role, no preferred activity, no
overlay naming a camera app: the mechanism available is intent resolution. Open
Camera declares all three, at priority 0.

[`scan-intents.py`](../hw/camera/opencamera/scan-intents.py) reads the manifest of
each APK of the tree and fails the build if another package declares one of the
three intents at an equal or higher priority: in that case Android would ask the
user instead of opening a camera. The `FAIL handler:` line names the package and
the file.

The build carries **two** camera apps on purpose: GCam (`/product/app/GCam`,
package `com.samsung.android.ruler`, installed by `ci/build7.sh` line 60) and Open
Camera. Both declare the three actions at priority 0, and the signed APKs are
not modified here, so Android shows a chooser. The GCam package is the only one
named in `OC_ACCEPTED_HANDLERS` (`hw/camera/opencamera/opencamera.conf`);
`scan-intents.py` reads it with `--accept`, prints an `ACCEPTED handler:` line
and lets the build go on. Any other package is still a refusal, with the
`FAIL handler:` line. The `build9` log carries the decision: `INTENTS PASS: …
accepted co-handler(s) com.samsung.android.ruler: Android shows a chooser`.

### 0.3 What depends on the Samsung HAL, and what does not depend on vivo

- **Depends on the Samsung HAL:** everything that opens a sensor. The app calls
  the Camera2 API, `cameraserver` reaches the vendor provider, and the Samsung
  service drives the lenses. On this port the provider measured in
  [`BOOT-DIAG.md`](BOOT-DIAG.md) §19.2 is the HIDL 2.6 one, registered as
  `android.hardware.camera.provider@2.6::ICameraProvider/legacy/0` under the
  Samsung `vendor.samsung.hardware.camera.provider@4.0::ISehCameraProvider` on
  the same instance `legacy/0`. The modes (photo, video, torch), the resolutions
  and the access to the secondary lenses depend on what that provider exposes.
- **Does not depend on vivo:** the app itself. It calls no vivo service, loads no
  vivo library, and uses neither `vivocameraserver` nor
  `vendor.vivo.hardware.camera.*`.
- **The open point of §4 stays:** the vivo `cameraserver` is patched, and its
  enumeration of the standard providers is what to read in the first log
  (`tools/diag/diag.sh`, block `hals`).

### 0.4 The vivo camera app

This kit removes nothing and replaces nothing: other package, other folder, no
file of the vivo app is overwritten. When `/system/app/VivoCamera` or
`/system/app/AlphaCamera` still exists, `install.sh` writes it to the log and
leaves it alone.

What removes `VivoCamera` is the debloat by name of `ci/build6.sh` (`*vivo*`),
older than this work and unchanged here. The folder weighs 540 MiB in the tree
(`reports/last-run.md` §11, measure of 2026-12-13). Keeping it in addition to the
camera app is therefore a question of room, to be settled by the owner: it is
not an effect of this page.

## 1. What `cameraserver` requests

Linked libraries, read by `readelf -d` (selected list):

| Library | Role |
|---|---|
| `libcamera_client.so` | camera2 API, client side |
| `libcamera_metadata.so` | camera metadata |
| `libcameracompatbilityinfo.so` | vivo compatibility table |
| `camera_platform_flags_c_lib.so` | platform flags |
| `android.hardware.camera.device@3.3.so` | HIDL device client 3.3 |
| `android.hardware.camera.device@3.5.so` | HIDL device client 3.5 |
| `android.hardware.camera.device@3.6.so` | HIDL device client 3.6 |
| `android.hardware.camera.device@3.7.so` | HIDL device client 3.7 |
| `vendor.vivo.hardware.vivocameraprovider-V1-ndk.so` | vivo AIDL client |
| `vendor.vivo.hardware.camera.provider@1.0.so` | vivo HIDL client |
| `vendor.vivo.hardware.camera.vivodevice@1.0.so` | vivo HIDL client |
| `vendor.vivo.hardware.camera.vif-V1-ndk.so` | vivo AIDL client |
| `vendor.mediatek.hardware.camera.atms@1.0.so` | MediaTek client |
| `libvivocameraservice.so` | vivo code of the camera server |

So the binary is **hard-linked** to the vivo stack: it is not a setting, it is
code.

Interface strings found in the binary, with their number of occurrences:

| String | Occurrences |
|---|---:|
| `android.hardware.camera.provider@2.4` | 4 |
| `android.hardware.camera.provider@2.5` | 2 |
| `android.hardware.camera.provider@2.6` | 4 |
| `android.hardware.camera.provider@2.7` | 3 |
| `android.hardware.camera.provider.ICameraProvider` (AIDL) | 1 |
| `android.hardware.camera.provider.ICameraProviderCallback` (AIDL) | 1 |
| `android.hardware.camera.device.ICameraDevice` (AIDL) | 1 |
| `V3_7` (HIDL device version negotiation) | 5 |
| `V3_5` / `V3_4` / `V3_2` | 17 / 13 / 20 |

**Conclusion of this part: both paths are present in the client.** The binary
looks for a HIDL provider `android.hardware.camera.provider@2.4` to `2.7`, and it
also knows the AIDL `ICameraProvider`. It links the `camera.device@3.3` to `3.7`
clients directly.

## 2. What the system carries, and what the vendor serves

`/system/lib64`:

| File | Bytes |
|---|---:|
| `android.hardware.camera.device@3.7.so` | 301 608 |
| `android.hardware.camera.device@1.0.so` | 301 416 |
| `android.hardware.camera.device@3.6.so` | 268 624 |
| `android.hardware.camera.device@3.5.so` | 268 680 |
| `android.hardware.camera.device@3.4.so` | 169 112 |
| `android.hardware.camera.device@3.3.so` | 119 064 |
| `android.hardware.camera.device@3.2.so` | 235 704 |
| `android.hardware.camera.device-V4-ndk.so` (AIDL) | 185 488 |
| `android.hardware.camera.metadata@3.6.so` | 35 464 |
| `android.hardware.camera.metadata-V3-ndk.so` | 35 352 |
| `android.hardware.camera.common@1.0.so` | 35 440 |
| `android.hardware.camera.common-V1-ndk.so` | 51 808 |
| `libcamera_client.so` | 682 552 |
| `libcamera_metadata.so` | 90 704 |
| `libcamera2ndk.so` | 356 240 |
| `libcameracompatbilityinfo.so` | 35 608 |
| `libvivocameraservice.so` | 946 176 |

**No `android.hardware.camera.provider@2.x.so` in `/system/lib64`**: the client of
the provider is compiled into `cameraserver`, not into a separate library.

`/system_ext/lib64` (246 entries) carries the vivo stack:

| File | Bytes |
|---|---:|
| `vendor.vivo.hardware.camera.provider@1.0.so` | 218 552 |
| `vendor.vivo.hardware.camera.vivoreprocess@1.0.so` | 202 224 |
| `vendor.vivo.hardware.camera.vif@1.0.so` | 202 064 |
| `vendor.vivo.hardware.camera.vivodevice@1.0.so` | 152 288 |
| `vendor.vivo.hardware.camera.cameralog@1.0.so` | 152 280 |
| `vendor.vivo.hardware.nativecamera.provider@1.0.so` | 118 704 |
| `vendor.mediatek.hardware.camera.atms@1.0.so` | 102 304 |

**What the vendor the zip ships serves, measured.** Source:
[`BOOT-DIAG.md`](BOOT-DIAG.md) §19.2, read on `vendor.img` of
`OriginOS7-base-x1s.zip` (`base-v1.0.0`, 1 072 431 104 B, sha256
`1c08aef3…c321a2`), extracted with `fsck.erofs` 1.7.1. The build fingerprint of
that image is
`samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys`, SDK 30.

| Path | Bytes | sha256 |
|---|---:|---|
| `bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64` | 21 328 | `c040309023f81b1d86781644d846f2488f4e0549d6462ee791b7945c682d210b` |
| `etc/init/vendor.samsung.hardware.camera.provider@4.0-service_64.rc` | 1 679 | `90512b8da147496de1ecba1548fe2ae3265ca3b0751a06b3854b4771fd1a6462` |
| `etc/vintf/manifest/deviceManifest.xml` | 345 | `25e3002a0830b7506321f4771d5c0c95b6a999965a5a92591b35197ef31ca9c8` |
| `lib64/vendor.samsung.hardware.camera.provider@4.0.so` | 109 688 | `f96e991ab6ba5d316521f73285e7cc21050227120c011d085d71c77b6ee3b622` |
| `lib64/hw/camera.exynos990.so` | 42 976 | `5d5d6808f72b15de9c23007e28d73f1d42ffc285c47419c6cf80f11df04cb5a1` |
| `lib64/libexynoscamera3.so` | 3 122 944 | `048f6c7c640223fe43e16afa78fa47ea5e74772f93794a80eaef2b0d3a175c53` |

The declarations, quoted from the image:

- `etc/vintf/manifest.xml`, lines 79 to 88: `android.hardware.camera.provider`,
  HIDL, `hwbinder`, version **2.6**, `ICameraProvider`, instance `legacy/0`,
  fqname `@2.6::ICameraProvider/legacy/0`.
- `etc/vintf/manifest/deviceManifest.xml`, the whole file:
  `vendor.samsung.hardware.camera.provider`, HIDL, version **4.0**,
  `ISehCameraProvider`, instance `legacy/0`.
- `etc/vintf/compatibility_matrix.xml` (3 423 B): no camera entry; it requires
  `<vendor-ndk>` 30 and `<system-sdk>` 29.

The init script registers one process under four names:

```ini
service sec-camera-provider-4-0 /vendor/bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64
    interface vendor.samsung.hardware.camera.provider@4.0::ISehCameraProvider legacy/0
    interface android.hardware.camera.provider@2.6::ICameraProvider legacy/0
    interface android.hardware.camera.provider@2.5::ICameraProvider legacy/0
    interface android.hardware.camera.provider@2.4::ICameraProvider legacy/0
    class hal
    user cameraserver
    group audio camera input drmrpc system media_rw sdcard_rw media vendor_secdir
    ioprio rt 4
    capabilities SYS_NICE
    task_profiles HighPerformance CameraServiceCapacity
```

Three facts matter as much as the files:

1. **There is no AIDL camera provider in this vendor.** No camera library with a
   `-V1-ndk` suffix sits in `lib64`, no VINTF entry declares `format="aidl"` for
   the camera, and the string `ICameraProvider/internal` is absent from `bin/hw`
   and `lib64`.
2. **The camera HIDL interface libraries are in no partition of the zip, and the
   system side holds only part of them.** The Samsung camera files need ten HIDL
   camera sonames, read with `readelf -d`: `android.hardware.camera.common@1.0.so`,
   `device@1.0.so`, `device@3.2.so`, `device@3.3.so`, `device@3.4.so`,
   `device@3.5.so`, `device@3.6.so`, `provider@2.4.so`, `provider@2.5.so`,
   `provider@2.6.so`. None of the ten exists in `lib64`, `lib64/hw`, `lib64/vndk`,
   `lib/vndk`, `odm` or the five APEX of the vendor (each APEX payload is an ext4
   filesystem holding `apex_manifest.pb` and `lost+found` only). The table above
   finds seven of them in `/system/lib64` (now including `device@1.0.so`); the
   three provider libraries are in none of the sources held, and section 6
   measures what that leaves.
3. **The vendor matrix says nothing about the camera**, so the only requirement
   in play is the system one of section 1: AIDL, versions 1 to 3.

A note on the other image, kept apart. The vendor of LineageOS 24.0 `x1s` (build
20261211, 253 452 288 B, sha256 `6c2103a1…95246a`) is not in the zip, and it
serves something else: it ships
`bin/hw/android.hardware.camera.provider-service.samsung` (170 168 B) with a
311-byte fragment that declares AIDL `ICameraProvider/internal/0`, and it ships
no HIDL camera provider at all. That measurement lives in
[`BOOT-DIAG.md`](BOOT-DIAG.md) §19.2.1.

The shipped vendor carries `lib64/hw/camera.exynos990.so` with sha256
`5d5d6808…c4b5a1`. That hash is the one printed for the LineageOS image in
`BOOT-DIAG.md` §19.2.1. `lib64/libexynoscamera3.so` has the same size in both
records, 3 122 944 B, and a different hash: `048f6c7c…` here, `7108166d…` there.

## 3. The provider vivo expects

Declarations of the vivo system:

| Where | What is declared |
|---|---|
| `/system/etc/vintf/manifest.xml` (2 718 B) | `vendor.vivo.hardware.camera.provider` HIDL `@1.0::IVivoCameraProvider/default`, `camera.vop`, `camera3rd.provider`, `nativecamera.provider`, `osccamera.provider`, `cameralog` |
| `/system/etc/init/cameraserver.rc` | `service cameraserver /system/bin/cameraserver`, AIDL interface `android.frameworks.cameraservice.service.ICameraService/default` |
| `/system/etc/init/vivocameraserver.rc` | `service vivocameraserver /system/bin/vivocameraserver`, AIDL interface `android.frameworks.vivocameraservice.service.IVivoCameraService/default` |
| `/system/etc/init/vendor.vivo.hardware.nativecamera.provider@1.0-service.rc` | `/system/bin/hw/vendor.vivo.hardware.nativecamera.provider@1.0-service`, `disabled`, started by `persist.sys.nativecamera=1` |
| `/system/etc/init/virtual_camera.hal.rc` | `android.hardware.camera.provider.ICameraProvider/virtual/0` (AIDL) |
| `/system/etc/init/vendor.vivo.hardware.camera.cameralog@1.0-service.rc` | service `hal_cameralog_default` |

Two facts follow:

1. The vivo name is **hard-wired**: `cameraserver` cannot start without
   `vendor.vivo.hardware.camera.provider@1.0.so` (`NEEDED` link). It is not a
   configuration file to fix.
2. The **service** of that provider, on a vivo phone, is in the vivo vendor
   partition. Our vendor is the Samsung one: it holds neither
   `vendor.vivo.hardware.camera.provider@1.0-service`, nor
   `vendor.vivo.hardware.camera.vif`, nor `vivodevice` on the service side.

Good news: the client libraries are in `system_ext/lib64`, so `cameraserver`
**starts**; it is the discovery of the vivo provider that will fail, and the
HIDL 2.6 provider of §2 is what it can find instead.

## 4. Verdict and conditions

**Measured on the system side in §6: a HIDL provider is acceptable.** The matrix
asks AIDL only and is not enforced at boot; `hwservicemanager` accepts the
Samsung interface chain; `cameraserver` asks both. No run-time value exists yet;
the other rows stay forecasts, as in [`BOOT-DIAG.md`](BOOT-DIAG.md) §19.3.

| Path | Forecast | Reason |
|---|---|---|
| vivo provider (`IVivoCameraProvider`) | will not work | service absent from the Samsung vendor, client hard-linked |
| HIDL provider 2.6, `legacy/0` | **accepted by the system, not proven on a phone** | the vendor declares it (§2); the vivo `hwservicemanager` accepts the chain and `cameraserver` asks for it; the blocker is the three missing libraries (§6) |
| AIDL provider `ICameraProvider/internal/0` | not served | no AIDL camera provider in the shipped vendor (§2) |
| vivo photo app | will not work | it waits for `vivocameraserver` and the vivo services |

Conditions for the standard path to work, each one measurable:

1. `bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64` starts as
   `sec-camera-provider-4-0` and registers
   `@2.6::ICameraProvider/legacy/0` and `ISehCameraProvider/legacy/0`. To read:
   `service list | grep -i camera` (`BOOT-DIAG.md` §19.5).
2. SELinux lets `cameraserver` reach `hal_camera_default`, and the vendor service
   domain open `/dev/video*`. The vendor policy of the shipped image already puts
   both domains in `halclientdomain`; what the vivo platform policy grants is not
   read here, and the fix is a policy rule, not an app.
3. The vivo `cameraserver` enumerates a HIDL 2.6 provider when its own provider
   is missing. That is the unproven point: the code is patched, and `dumpsys
   media.camera` answers it.
4. The HIDL camera interface libraries the provider needs
   (`android.hardware.camera.provider@2.4.so`, `camera.device@3.x.so`) are
   present on the system side. Not measured here: the vendor partition does not
   hold them (§2).
5. An app exists that talks to the provider: Open Camera (§0) is in the build,
   GCam is there as a co-handler.

The `y2s` reference port has the same limit: same vivo system, same kind of
Samsung vendor, and its author never mentions the camera. The only nearby clue
is the ColorOS 16 port of another author, which lists "Camera" as working —
another ROM, another author.

## 5. Possible fix by file

**There is no file to add for the provider itself.** It exists on the vendor
side (§2). What is missing is libraries, and they go into the vendor partition,
not into an XML dropped into an image; section 6 gives the list, the source and
the path.

Leads to test, with no guarantee:

- Property `persist.sys.nativecamera=1`: it starts
  `/system/bin/hw/vendor.vivo.hardware.nativecamera.provider@1.0-service`,
  present in the vivo system. To set in `vendor/build.prop` or by `setprop` at
  boot. It is a "native" vivo provider, not the main provider; it can serve as a
  test.
- Do not remove `system_ext/lib64/vendor.vivo.hardware.camera.*.so`: without
  them, `cameraserver` does not even load.
- The vendor `sepolicy` rule that lets `cameraserver` join `hal_camera_default`,
  and the vendor service domain open `/dev/video*`. It compiles in a vendor tree;
  it does not go into a repacked image.

---

## 6. Where the libraries are, whether the system accepts a HIDL provider, and the one way

Short version, measured on 2026-12-15 on the `PD2609` payload (`system` and
`system_ext`), the `y2s` package and the LineageOS `vendor.img`:

- **The system side accepts a HIDL camera provider.** `hwservicemanager` of the
  vivo system accepts the Samsung interface chain (§6.3), `cameraserver` asks
  HIDL and AIDL, and the level-202604 matrix is not enforced at boot.
- **Libraries stop it.** Of the ten HIDL camera libraries the Samsung stack
  needs, seven are in `/system/lib64` of the vivo system; the three provider
  libraries (`android.hardware.camera.provider@2.4.so`, `@2.5.so`, `@2.6.so`)
  are in none of the sources held.
- **One way: the HIDL path.** The ten libraries belong in `/vendor/lib64` of the
  vendor image, not in the system (the vendor linker namespace cannot read
  `/system/lib64`). Section 6.4 gives the files, the sources and the checks.

### 6.1 The libraries, source by source

List read with `readelf -d` on the Samsung camera files
(`bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64`,
`lib64/vendor.samsung.hardware.camera.provider@4.0.so`,
`...provider@4.0-legacy.so`, `...device@5.0.so`): ten AOSP HIDL camera sonames
are needed: `android.hardware.camera.common@1.0.so`, `device@1.0.so`,
`device@3.2.so`, `device@3.3.so`, `device@3.4.so`, `device@3.5.so`,
`device@3.6.so`, `provider@2.4.so`, `provider@2.5.so`, `provider@2.6.so`.
The eight of the question are the service's own list (`common@1.0`,
`device@1.0`, `device@3.2` to `3.6`, `provider@2.4`); the two Samsung provider
libraries link `provider@2.5` and `provider@2.6` in turn.

**Source 1: vendor of LineageOS 24.0 `x1s`** (`vendor.img`, 253 452 288 B, sha256
`6c2103a1…95246a`): **0 of 10**. `lib64` carries only AIDL libraries
(`android.hardware.camera.common-V1-ndk.so`, `device-V1-ndk.so`,
`metadata-V1-ndk.so`, `provider-V1-ndk.so`), `camera.device-impl.samsung.so` and
the `libexynoscamera*` files; `lib64/hw` carries `camera.exynos990.so`;
`bin/hw/android.hardware.camera.provider-service.samsung` declares AIDL
`ICameraProvider/internal/0` in its fragment. No `@1.0`, no `@3.2` to `@3.6`,
no `provider@2.x`.

**Source 2: the `y2s` package** (`pixeldrain` `Ue82KWZf`, 5 920 663 078 B, 98
entries, read by HTTP Range): it carries **both a vendor and a system**.

| Entry | Stored | Image after decompression | Bytes | sha256 | Type |
|---|---:|---|---:|---|---|
| `images/boot.img` | 61 865 984 | — | 61 865 984 | not measured | boot image |
| `images/vendor.img.gz` | 909 534 871 | `vendor.img` | 1 054 269 440 | `d4197d655515061b02d5382c1cadcf8dcd957d74872d3189b08f96b176724244` | EROFS |
| `images/system.img.gz` | 4 486 410 610 | `system.img` | 7 585 669 120 | `cefc0bc2d4e80fea75eda075b1f3156909bfb29fbf03484e7dc87d9281a55db0` | ext4 |

The rest is `extras/` (an `OpenCamera.apk`, 4 973 923 B stored, and VivoGallery
libraries). There is no `super`, no `product`, no `system_ext`, no `odm` image in
the package.

- `y2s` **vendor** (`vendor.img`, sha256
  `d4197d655515061b02d5382c1cadcf8dcd957d74872d3189b08f96b176724244`): the same
  Samsung vendor as the `x1s` zip: same provider library
  (`vendor.samsung.hardware.camera.provider@4.0.so`, sha256 `f96e991a…`), same
  manifest (`@2.6::ICameraProvider/legacy/0`, `ISehCameraProvider@4.0/legacy/0`),
  **0 of 10**.
- `y2s` **system** (`system.img`, ext4, system-as-root, sha256
  `cefc0bc2d4e80fea75eda075b1f3156909bfb29fbf03484e7dc87d9281a55db0`):
  `/system/lib64` carries **7 of 10** (table below, different build from the
  `x1s` OTA: other sizes, other hashes), `/system/lib` the 32-bit twins, and no
  `provider@2.x` anywhere. `/system/etc/vintf/compatibility_matrix.202604.xml`
  (23 111 B, sha256 `2ce785af…d67fb13`) has the same camera entry as the `x1s`
  system; `/system/etc/vintf/manifest.xml` (2 119 B, sha256 `a767793e…5c5e341`)
  names no camera HAL. `/vendor`, `/product`, `/system_ext` are empty folders in
  this image.

**Source 3: the `x1s` OTA** (`PD2609`, zip 13 180 678 179 B, `payload.bin`
12 971 539 606 B; `system` 9 803 005 952 B EROFS, `system_ext` 357 175 296 B
EROFS): `system/lib64` carries **7 of 10**;
`system_ext/lib64` carries **0 of 10** (only the vivo stack:
`vendor.vivo.hardware.camera.provider@1.0.so`,
`nativecamera.provider@1.0.so`, `vivodevice`, `vop`, `vif`, `cameralog`).

Found in the `x1s` OTA, `/system/lib64/` (all ELF64, Machine AArch64; same seven
names exist in `/system/lib`, 32-bit, not loaded by the 64-bit service):

| File | Bytes | sha256 | Descriptor (`strings -m1`) |
|---|---:|---|---|
| `android.hardware.camera.common@1.0.so` | 35 440 | `029110cc4fa95a63ebcb1b5d71a8a113502dd9e99dfa148fbbf772dada026ee0` | types library, no `ICamera*` descriptor |
| `android.hardware.camera.device@1.0.so` | 301 416 | `ced71658f0efa0c6df6baed4753b92b434ef81f5d5bc6b2f1b86b2e617f841f3` | `android.hardware.camera.device@1.0::ICameraDevice` |
| `android.hardware.camera.device@3.2.so` | 235 704 | `7b8e531d4fad24566fd87ee4183e3af0f5d0e6d6e50332975b14b873037b7090` | `android.hardware.camera.device@3.2::ICameraDevice` |
| `android.hardware.camera.device@3.3.so` | 119 064 | `7bf429267b216ff7504deda02b22f83593f3dfa3afeae59ffaefadece054df8c` | `android.hardware.camera.device@3.3::ICameraDeviceSession` |
| `android.hardware.camera.device@3.4.so` | 169 112 | `947992b1c860cc3c67c23bed74d87542566b5ba33ef2d5c5ac79e83888729883` | `@3.4::ICameraDeviceCallback`, `@3.4::ICameraDeviceSession` |
| `android.hardware.camera.device@3.5.so` | 268 680 | `e36614ae014a60d9b85f3ee1aa113321fc077ed45cd69efcaf640f35bb95dc1a` | `@3.5::ICameraDevice`, `::ICameraDeviceCallback`, `::ICameraDeviceSession` |
| `android.hardware.camera.device@3.6.so` | 268 624 | `aed0d34b83544e114787c55dad4294ea2b953620d7aec7edf5d95a7e8512fa48` | `@3.6::ICameraDevice`, `::ICameraDeviceSession`, `::ICameraOfflineSession` |

The same directory also holds `device@3.7.so` (301 608 B), `metadata@3.2` to
`@3.6`, the NDK AIDL libraries and the metadata ones;
`android.hardware.camera.provider@2.4.so`, `@2.5.so` and `@2.6.so` are absent
from `/system/lib64`, `/system/lib` and `/system_ext/lib64`.

Found in the `y2s` system, `/system/lib64/` (ELF64, AArch64):

| File | Bytes | sha256 | Descriptor |
|---|---:|---|---|
| `android.hardware.camera.common@1.0.so` | 51 912 | `fd01447f3e2499ebd9e9f8a1657c35f573be17b993329e004c60872e108dce75` | types library |
| `android.hardware.camera.device@1.0.so` | 386 424 | `b46d7df5a331503abf40993415464b514c881a4675287edde2822885d9c2b22f` | `@1.0::ICameraDevice` |
| `android.hardware.camera.device@3.2.so` | 287 424 | `c91e057fbbcca80366793bc68c84916ae88d40553559ac41eb53cae9216e2e49` | `@3.2::ICameraDevice` |
| `android.hardware.camera.device@3.3.so` | 136 584 | `0c45c9a57fb61f417fe027badb24b45472ba29a350d47fdaf79653d406f63fbf` | `@3.3::ICameraDeviceSession` |
| `android.hardware.camera.device@3.4.so` | 203 400 | `5a6d41fa2c0a75062fbd6c33ca8fda845d534407646e0ea35abada0860ce684e` | `@3.4::ICameraDeviceCallback`, `@3.4::ICameraDeviceSession` |
| `android.hardware.camera.device@3.5.so` | 336 848 | `0c1f9e0b628e8385e1ab8d8a79fc29c7b0bf497b95237e6ba87d2ae6983333c0` | `@3.5::ICameraDevice`, `::ICameraDeviceCallback`, `::ICameraDeviceSession` |
| `android.hardware.camera.device@3.6.so` | 320 320 | `7bd20c1b3d9909730f305af717e2b4490a65ea71e84b66fb2cb0519489561d4a` | `@3.6::ICameraDevice`, `::ICameraDeviceSession`, `::ICameraOfflineSession` |

**The three provider libraries are in none of the six trees searched**:
`x1s` zip vendor, `y2s` vendor, `y2s` system, `x1s` OTA system, `x1s` OTA
system_ext, LineageOS vendor. Their names are
`android.hardware.camera.provider@2.4.so`, `@2.5.so`, `@2.6.so`. On a device
that ships the Android 11 AOSP camera stack they are interface libraries
(`Bn`/`Bp` code generated from `hardware/interfaces/camera/provider/2.4`, `2.5`
and `2.6`, Apache-2.0); no copy exists in what we hold.

### 6.2 Are the found files compatible with the Samsung camera binary?

For the seven: **yes, on versions and on symbols, measured with `nm -D`.**

- Same major versions: `android.hardware.camera.device` 1.0 and 3.2 to 3.6,
  `android.hardware.camera.common` 1.0; the HIDL ABI of a major version is fixed.
- Undefined symbols of the four Samsung camera files (service, provider 4.0,
  provider 4.0-legacy, device 5.0): 530 in total. 53 belong to
  `android.hardware.camera.provider` 2.x (`V2_4::ICameraProvider`,
  `V2_5::ICameraProvider`, `V2_6::ICameraProvider`); 211 belong to
  `camera.device` or `camera.common`; 266 are other libraries (libhidlbase,
  libbase, the Samsung device classes and so on).
- Of the 211 device/common symbols, **202 are AOSP symbols and all 202 are
  exported by the seven libraries above**; the 9 others are Samsung's own classes
  (`SehCameraDevice`, `SehLegacyCameraProviderImpl`) delivered by the vendor
  libraries.
- The 53 provider 2.x symbols are covered by **0 of the seven**, as expected:
  they are the content of `provider@2.4.so`, `@2.5.so` and `@2.6.so`. The
  symbol test of those three libraries is therefore not possible from the
  files at hand; it becomes a check once they are built (§6.4).

The `y2s` copies (AArch64, other hashes) were not symbol-tested against the
Samsung files; the `x1s` OTA copies are the ones tested above and the ones
named in the plan.

### 6.3 The system side: matrix, `hwservicemanager`, `cameraserver`

**The matrix, level-202604.** Read in
`system/etc/vintf/compatibility_matrix.202604.xml` (23 115 B, sha256
`f0a63152d682d8584de5d5d56714886ae661f02bf88c696ea28be2bccf5f9346`), lines 181
to 188, the whole camera entry:

```xml
<hal format="aidl" updatable-via-apex="true">
    <name>android.hardware.camera.provider</name>
    <version>1-4</version>
    <interface>
        <name>ICameraProvider</name>
        <regex-instance>[^/]+/[0-9]+</regex-instance>
    </interface>
</hal>
```

It asks an **AIDL** `ICameraProvider` versions 1 to 4, with any instance of the
form `name/number`; it names no HIDL camera provider. The `y2s` system has the
same entry. It is a framework compatibility matrix: in libvintf it is compared
to the *device* manifest by `checkvintf`; `VintfObject::checkCompatibility`
fails when a required matrix HAL is missing from the device manifest. The
`updatable-via-apex="true"` attribute is parsed into `MatrixHal::updatableViaApex`
and merged, and no check reads it (`grep -rn updatableViaApex` in
`system/libvintf`, `main`): a Samsung vendor manifest with no AIDL camera
provider would **not** pass that check.

But nothing runs that check on this system: no `checkvintf` binary in
`/system`, `/system/bin`, `/system_ext` (`find` on both trees), no `vintf`
string in the vivo `init` (3 876 048 B), and no line in any `.rc` of
`/system/etc/init` or `/system_ext/etc/init` calls it (only a comment in
`cppreopts.rc`). `/product` was not extracted, so a tool placed there is not
excluded, but no system-side script calls it. **So the matrix refuses neither at
boot nor at registration; the only runtime gate for a HIDL service is
`hwservicemanager`.**

**`hwservicemanager` accepts the Samsung registration.**
`/system/system_ext/bin/hwservicemanager`, 136 760 B, sha256
`ccab06c03a8fad963d727aefbaee5a57cee528c2719a45a3c38560e953ea0ab3`; it carries
the messages of the VINTF check and of SELinux:
`is in the VINTF manifest, but its superclass `, ` is not. Refusing to register.`,
`No match for interface %s in hwservice_contexts`.

- It starts: its `main` first asks `getTransport` for
  `android.hidl.manager@1.2::IServiceManager/default` and stops with
  `HIDL is not supported on this device so hwservicemanager is not needed` when
  absent (AOSP `service.cpp` lines 149 to 163).
  `/system/system_ext/etc/vintf/manifest.xml` (755 B, sha256 `691dd448…`) declares
  `android.hidl.manager` `@1.2::IServiceManager/default` and `android.hidl.token`
  `@1.0::ITokenManager/default`; the gate passes.
- It labels: `AccessControl::canAdd` uses `FQName::package() + "::" + name`,
  which drops the version. `vendor_hwservice_contexts` of the vendor, line 4:
  `vendor.samsung.hardware.camera.provider::ISehCameraProvider → hal_camera_hwservice`;
  vivo `plat_hwservice_contexts`, line 25:
  `android.hardware.camera.provider::ICameraProvider → hal_camera_hwservice`.
  vivo `plat_sepolicy.cil` line 34337:
  `(allow hal_camera_server hal_camera_hwservice (hwservice_manager (add find)))`.
- It checks the interface chain. The Samsung service registers the name
  **`legacy/0`**: in the disassembly of `main`, the short string built at
  `0x30e8` to `0x310c` is `legacy/0` (length byte 0x10, bytes `6c 65 67 61 63
  79 2f 30`), passed in `x0` to `ISehCameraProvider::registerAsService` at
  `0x3110`. The chain of the object is `ISehCameraProvider@4.0`,
  `ICameraProvider@2.6`, `@2.5`, `@2.4`, `IBase` (all four descriptor symbols
  are in `vendor.samsung.hardware.camera.provider@4.0.so`). The AOSP rule
  (`ServiceManager::addImpl`): if the leaf `childFqName/name` is found by
  `getTransport` in the framework or device manifest, every parent must be
  found too, or the service is refused. Leaf
  `vendor.samsung.hardware.camera.provider@4.0::ISehCameraProvider/legacy/0` is
  in the device manifest (`etc/vintf/manifest/deviceManifest.xml`, 345 B,
  sha256 `25e3002a…f31ca9c8`). Each parent is looked up in the framework and
  device manifests with `HalManifest::getHidlTransport` →
  `forEachInstanceOfInterface` → `forEachInstanceOfVersion`, whose test is
  `manifestInstance.version().minorAtLeast(expectVersion)`
  (`include/vintf/HalGroup.h` lines 125 to 141, `HalManifest.cpp` lines 288 to
  317): a manifest entry of version 2.6 satisfies queries for 2.6, 2.5 and 2.4.
  The single `<version>2.6</version>` entry of the vendor
  (`etc/vintf/manifest.xml` lines 80 to 88) therefore covers the three parents,
  all three `getTransport` calls answer HWBINDER, and the registration is
  accepted. No refusal message is possible for this chain.

**`cameraserver` asks for both.** `/system/bin/cameraserver`, 4 498 312 B, sha256
`425dc3bfba8eed5ea89c79c66ae6717ee99e5879ea386797229d4525f986cf4a`:

- HIDL: the client is compiled in (`HIDL::ICameraProvider::*`, descriptors
  `android.hardware.camera.provider@2.4::ICameraProvider` to `@2.7`,
  `android.hardware.camera.device@3.3.so` to `@3.7.so` in `NEEDED`), with the
  AOSP `CameraProviderManager` messages (`addHidlProviderLocked`,
  `%s: HIDL Camera provider HAL '%s' is not actually available`). AOSP `main`
  lists providers with `listManifestByInterface` on the `@2.4::ICameraProvider`
  descriptor (`CameraProviderManager.cpp` lines 118 to 150); the answer comes
  from the device and framework VINTF manifests (`Vintf.cpp` `getInstances`), so
  the vendor's `@2.6/legacy/0` entry makes `legacy/0` a candidate and the service
  is looked up by `getService`.
- AIDL: `android.hardware.camera.provider.ICameraProvider`, and the instances
  `internal/0`, `internal/1`, `vendorVcf/0`, `virtual/0` (in `cameraserver` and
  `libvivocameraservice.so`, 946 176 B); `cameraserver.rc` declares only the AIDL
  interface `android.frameworks.cameraservice.service.ICameraService/default`.

**Answer to the question: yes, the vivo system can still receive a HIDL camera
provider.** The matrix is not read at boot, `hwservicemanager` accepts the
Samsung chain, and `cameraserver` looks for HIDL providers by the device
manifest. What decides is not a refusal, it is the three missing libraries.

### 6.4 The one recommended way

**Keep the HIDL 2.6 provider and put the ten libraries in `/vendor/lib64` of the
vendor image.** Nothing else is to be changed in the system; no framework
manifest entry is needed (`cameraserver` reads the device manifest); no AIDL
bridge is to be written while this path is not measured on a phone.

Why the vendor partition: the service runs in a vendor domain, and the linker
configuration generated at boot gives the vendor default namespace the search
paths `/odm/${LIB}`, `/vendor/${LIB}`, `/vendor/${LIB}/hw`, `/vendor/${LIB}/egl`
and the permitted paths `/odm`, `/vendor`, `/system/vendor` only (AOSP
`system/linkerconfig`, `contents/namespace/vendordefault.cc`, `main`).
`/system/lib64` is not reachable from it; the seven files measured there would
not be found by the Samsung service even if they stay in the system.

| Files in `/vendor/lib64/` | Source | Licence |
|---|---|---|
| `android.hardware.camera.common@1.0.so`, `device@1.0.so`, `device@3.2.so`, `device@3.3.so`, `device@3.4.so`, `device@3.5.so`, `device@3.6.so` | the seven files of the `x1s` OTA `/system/lib64` (bytes and sha256 in §6.1), pinned in `hw/camera/prebuilt/SHA256SUMS`; AOSP `hardware/interfaces/camera` code built by vivo | Apache-2.0 |
| `android.hardware.camera.provider@2.4.so`, `provider@2.5.so`, `provider@2.6.so` | build of AOSP `hardware/interfaces/camera/provider/2.4`, `2.5`, `2.6` (branch `android11-release`, the branch of the vendor's SDK 30); interface library only, no `-impl`, no default service | Apache-2.0 |

The seven are not copied into this repository: the build already extracts the
vivo system to `work/vivo/root/system`, and `hw/camera/install-vendor.sh` reads
them there, checks the pins, and copies them into the vendor tree. The three
provider libraries have no such source: no image held contains the 64-bit
copies, so they are built from AOSP with `hw/camera/prebuilt/build-provider.sh`.

Per file: owner `root:root`, mode `0644`. SELinux: the existing
`vendor_file_contexts` covers `/vendor/lib64`, so the label stays `vendor_file`;
the composed policy already grants the camera service its rules (§6.6), so no
policy rule is added. No property, no manifest line, no init service change.

**How to verify without a phone, once the ten files are built:**

1. Library closure: `readelf -d` on the four Samsung camera files lists the ten
   sonames; each file exists in the new vendor `lib64` with the requested name,
   and `readelf -h` says `AArch64`.
2. Symbol closure: `nm -D --undefined-only` on the same four files, filtered to
   `camera`: the 202 device/common symbols and the 53 provider 2.x symbols are
   all in `nm -D --defined-only` of the ten new libraries; zero missing.
3. Interface versions: `strings` on `provider@2.4.so`, `@2.5.so`, `@2.6.so` shows
   `android.hardware.camera.provider@2.4::ICameraProvider`,
   `@2.5::ICameraProvider`, `@2.6::ICameraProvider` and the matching
   `ICameraProviderCallback`; the device HAL (`device@5.0.so`) keeps asking for
   3.2 to 3.6, as before.
4. VINTF and labels: the device manifest still has
   `@2.6::ICameraProvider/legacy/0` and `ISehCameraProvider@4.0/legacy/0`; the
   `getTransport` queries of §6.3 all answer HWBINDER because 2.6 is at least
   2.4 and 2.5; the two `hwservice_contexts` entries and the `allow
   hal_camera_server` rule of §6.3 are unchanged.

**On the phone, later** (not done here, nothing was flashed or rebuilt):
`service list | grep -i camera` should list
`android.hardware.camera.provider@2.4/2.5/2.6/2.7::ICameraProvider/legacy/0`
and `vendor.samsung.hardware.camera.provider@4.0::ISehCameraProvider/legacy/0`;
`dumpsys media.camera` should show the Samsung sensors; `logcat` should show no
`Refusing to register`, no `No match for interface`, no
`HIDL Camera provider HAL 'legacy/0' is not actually available`.

**What could still fail after that, and is not measured here:** SELinux is now
read in §6.6: the composed policy already allows the service domain, its
`hwservice_manager` registration, `/dev/video*`, `vendor_file`, ION/dma-buf and
the vendor camera properties; the one residual is the runtime label of
`/dev/ion`. The kernel side of `libexynoscamera3.so` is read from the binary in
§6.8, but whether the vivo kernel provides those drivers and ioctls remains
unmeasured without a phone; the vivo `cameraserver` binding and its AIDL
hooks also remain unmeasured. If the on-phone test fails on one of these, the
AIDL bridge of section 4 stays the fallback and is not a small job.

**State: the files and the gate are in place; the three provider libraries are
not built.** No image was rebuilt, nothing was flashed. The next section says
what the build does now and what was measured without a phone.

### 6.5 What the build does now

Files added:

| Path | Role |
|---|---|
| `hw/camera/prebuilt/REQUIRED` | the ten sonames |
| `hw/camera/prebuilt/SHA256SUMS` | the pins: `<sha256>  <bytes>  <soname>`; the seven lines are present, the three provider lines are to be added after the build |
| `hw/camera/prebuilt/PROVENANCE.md` | source, size, hash, interface and licence of each file |
| `hw/camera/prebuilt/build-provider.sh` | the AOSP recipe for the three provider libraries |
| `hw/camera/prebuilt/vendor/lib64/` | where the three provider libraries go |
| `hw/camera/install-vendor.sh` | the build hook in two modes (default non-blocking, `CAMERA_STRICT=1` strict): checks the ten, copies them into `vendor/lib64` when all ten conform, runs the closure check, repacks `vendor.img` |
| `tools/verify/check-camera-closure.sh` | `readelf -d` on the camera service and the ten libraries; fails on a missing `NEEDED` soname |

The check is wired into `tools/verify/all.sh` through its case
`tools/verify/cases/tools_verify_check-camera-closure.sh`: the harness skips a
script under `tools/verify/` that has no case, and this case builds fake
ELF64/AArch64 trees and drives the real check through PASS, MISSING and FAIL.
`install-vendor.sh --check` is discovered too; in the default mode it exits 0
while the three provider libraries are absent and says not installed; with
`CAMERA_STRICT=1` it exits 2.

The hook is wired in `.github/workflows/build.yml` after `ci/build15.sh` and
before `ci/build16.sh` and `ci/build12.sh`, with `|| exit 1`. It has two modes:

| Mode | Ten pins and files conform | Any pin or file missing, or not conforming |
|---|---|---|
| default (non-blocking) | installs the ten, checks closure, repacks `vendor.img`, exit 0 | installs **nothing** (never seven alone), leaves `vendor.img` unchanged, writes `camera: not installed — provider pins missing` to `out/camera-not-installed` for `ci/build12.sh`, exit 0 |
| `CAMERA_STRICT=1` | installs the ten, checks closure, repacks `vendor.img`, exit 0 | keeps the refusal: `REFUSED: N of the ten camera libraries are missing or do not match.`, exit 11 (build) or 2 (`--check`) |

In both modes, once all ten conform, the install refuses when a name already
exists in `vendor/lib64` or `vendor/lib64/hw`, when the closure check fails, or
when the new image is bigger than the vendor partition (1 072 431 104 bytes).
In the default mode the skip leaves `out/vendor.img` as `ci/build15.sh` copied
it, so the zip can still be built without the camera libraries. `ci/build12.sh`
reads `out/camera-not-installed` and writes the same line in `images.sha256`
(the manifest of the zip), in `FLASH-INFO.txt` and in `reports/last-run.md`.
The release will use `CAMERA_STRICT=1` once the three provider libraries exist.

**Measured without a phone:**

- `install-vendor.sh --check` on the `x1s` OTA (`work/ota/sy/system`, seven pins):
  seven of ten `OK` (size, SHA-256, ELF64/AArch64, `SONAME`), three `MISSING pin`.
  Default mode exits 0 and prints `NOT INSTALLED: camera: not installed — provider
  pins missing`; `CAMERA_STRICT=1` exits 2 with `REFUSED: 3 of the ten camera
  libraries are missing or do not match.`
- Default build mode (no `--check`) on the same tree: exit 0, writes
  `out/camera-not-installed` containing exactly `camera: not installed — provider
  pins missing`, and `sha256sum /tmp/vend/img/vendor.img` is unchanged. With
  `CAMERA_STRICT=1` the same run exits 11.
- Existing case `tools/verify/cases/tools_verify_check-camera-closure.sh`, extended
  to drive `install-vendor.sh --check` on fake trees: ten present exits 0 in both
  modes (`CHECK: PASS`); seven present exits 0 in default mode (`CHECK: NOT
  INSTALLED`, status line) and exits 2 with `CAMERA_STRICT=1` (`REFUSED: 3 of
  the ten camera libraries`). The case prints `RESULT: PASS`.
- `check-camera-closure.sh --check`: three missing, exit 2.
- Tree mode on the factory vendor tree with the seven copied in: 8 files,
  104 `NEEDED`, 103 resolved, 4 missing (the service's `provider@2.4` and the
  three files), exit 1. The seven close all their own dependencies.
- With three stand-in ELF64 files in place of the provider libraries (a test
  fixture, not the real libraries) and ten pins in a temporary prebuilt folder:
  11 files, 137 `NEEDED`, 137 resolved, 0 missing; the repacked image is
  1 051 979 776 bytes, 20 451 328 bytes below the partition limit, exit 0, and
  a stale status file is removed. This proves the hook mechanics, not the
  provider code.
- Symbol closure (§6.2): 202 device and common symbols, 201 covered by the
  seven and 1 by `vendor/lib64/camera.device@1.0-impl.so`; 53 provider symbols,
  0 covered by the seven, all 53 to come from the three provider libraries.
- Interface versions: the seven export `@1.0`, `@3.2`, `@3.3`, `@3.4`, `@3.5`
  and `@3.6`; the device manifest asks `@2.6::ICameraProvider`, which the three
  provider libraries export.
- Collisions: none of the ten names exists in the factory vendor `lib64` or
  `lib64/hw`.

**What remains:** build the three provider libraries on a PC with an AOSP 11
tree (`bash hw/camera/prebuilt/build-provider.sh --aosp /path/to/aosp`), add the
three lines it prints to `SHA256SUMS`, run the hook with `CAMERA_STRICT=1`, then
flash and check `service list | grep -i camera`, `dumpsys media.camera`, `logcat`
and `/dev/video*`. The SELinux policy and `libexynoscamera3.so` are read in §6.6
to §6.8; the runtime behavior of the vivo kernel, the `/dev/ion` label and the
vivo `cameraserver` binding still remain unmeasured without a phone.
This page does not say that the camera works.

### 6.6 SELinux of the camera service, measured from the two policies

Source: factory vendor tree `/tmp/cleanvendor` (extracted from `vendor.img`,
sha256 `1c08aef3…c321a2`) and vivo system tree `work/ota/sy/system`. The
composed policy was read as CIL text; it was not compiled with `secilc` here.
The older `hw/camera/sepolicy/camera-aidl.cil` targets the LineageOS AIDL
provider, not the shipped Samsung HIDL 2.6 vendor, and is not used.

- **Domain:** `vendor_file_contexts` lines 97-98 label
  `/(vendor|system/vendor)/bin/hw/vendor\.samsung\.hardware\.camera\.provider@4\.[0-9]-service(_64)?`
  as `hal_camera_default_exec`. `vendor_sepolicy.cil` line 3397 transitions
  `init_30_0 hal_camera_default_exec` to `hal_camera_default`; line 3394 allows
  the entrypoint. The service therefore runs in `hal_camera_default`.
- **Platform attribute bridge:** `vendor_sepolicy.cil` lines 836-837 put
  `hal_camera_default` in `hal_camera` and `hal_camera_server`. The vivo
  platform rules written for those attributes therefore apply to it.
- **Binder:** `cameraserver` is in `hal_camera_client` (`plat_sepolicy.cil` line
  1026); `plat_sepolicy.cil` lines 34292 to 34317 allow binder `call transfer`,
  `transfer` and fd use both ways between `hal_camera_client` and
  `hal_camera_server`. `vendor_sepolicy.cil` lines 8409-8410 allow
  `hal_camera_default` ↔ `hwservicemanager`; lines 4431-4433 allow
  `servicemanager`; line 4408 allows `vndbinder`; line 4134 allows `cameraserver`
  to signal the domain. Granted.
- **HIDL registration:** `vendor_hwservice_contexts` line 4 maps
  `vendor.samsung.hardware.camera.provider::ISehCameraProvider` and
  `plat_hwservice_contexts` line 25 maps
  `android.hardware.camera.provider::ICameraProvider` to `hal_camera_hwservice`.
  `plat_sepolicy.cil` lines 34337 and 34342 allow
  `hal_camera_server` to `add`/`find` `hal_camera_hwservice` and to `add`
  `hidl_base_hwservice`. Granted.
- **`/dev/video*`:** `plat_file_contexts` line 183 labels `/dev/video[0-9]*` as
  `video_device`; `vendor_file_contexts` line 530 labels `/dev/v4l-subdev[0-9]*`
  as `video_device`. `plat_sepolicy.cil` lines 34382 and 34387 allow
  `hal_camera` `dir` and `chr_file` access to `video_device` (ioctl, read, write,
  getattr, lock, append, map, open, watch); lines 34377 and 34392 add `device`
  directory and `camera_device` `chr_file`. Because `hal_camera` contains
  `hal_camera_default`, this is granted; **no rule is needed**.
- **`vendor_file`:** `plat_file_contexts` line 386 labels `/(vendor|system/vendor)(/.*)?`
  as `vendor_file`. `plat_sepolicy.cil` line 85555 defines `base_typeattr_241`
  as `(and (domain) (not (coredomain)))`; lines 24502, 24507 and 24512 allow
  that set to read/search `vendor_file_type` directories and read, map and
  execute `vendor_file`. `hal_camera_default` is a vendor domain and is not
  `coredomain`, so loading the ten libraries is granted.
- **Camera properties:** `libexynoscamera3.so` strings contain
  `persist.vendor.camera.adjustfps`, `persist.vendor.camera.eeprom.reload`,
  `persist.vendor.sys.camera.preview` and `vendor.hal.camera.multicam.config`.
  `vendor_property_contexts` lines 176, 179 and 180 map those prefixes to
  `vendor_camera_prop`; `vendor_sepolicy.cil` lines 8394-8395 and 14535-14537
  allow `hal_camera_default` to set and read it. It also has read/write
  `sec_camera_prop` (lines 4406-4407), read `vendor_sec_camera_prop` (line
  8436), and read `vendor_camera_motor_prop` (line 8390). The string
  `vendor.system.camera.debug.cameraRunningInfo` matches no vendor property
  context; its label is not measured. Platform `camera_config_prop`
  (`camera.*`, `ro.camera.*`) is readable only by `coredomain`
  (`plat_sepolicy.cil` line 21800), not by this vendor domain; no measured
  binary string asks for those exact properties.
- **ION, dma-buf and ``/dev/caminfo``:** `vendor_sepolicy.cil` line 14522 allows
  `hal_camera_default ion_device_30_0` (`ioctl read open`), line 14506 allows
  `vendor_bufcon_device` (`ioctl read write open`), and lines 8417-8420 allow
  `caminfo_device` and `caminfo_sec2lsi_device` (`chr_file` plus ioctl range
  `0xfb01-0xfb02`). `plat_sepolicy.cil` line 34397 allows
  `hal_camera dmabuf_system_heap_device` (ioctl, read, getattr, lock, map, open,
  watch). `/dev/dmabuf_container` is `vendor_bufcon_device`
  (`vendor_file_contexts` line 1154), `/dev/caminfo` is `caminfo_device` (line
  964). Granted.
- **Residual, not measurable without a phone:** `libion_exynos.so` opens
  `/dev/ion` (`strings`: `open /dev/ion failed`, `/dev/ion`). Neither vivo
  `plat_file_contexts` nor factory `vendor_file_contexts` has a `/dev/ion`
  line; `plat_file_contexts` line 54 labels unmatched `/dev` nodes as `device`
  (`/dev(/.*)? -> device`), and the only `ion_device` line is `/dev/ionfd2phys`
  (`vendor_file_contexts` line 1038). If the vivo kernel exposes `/dev/ion`, its
  label is probably `device`, so the existing allow on `ion_device_30_0` would
  not apply. The clean fix is a runtime file-contexts line
  `/dev/ion u:object_r:ion_device:s0`, not a broad allow on `device`; the
  existence and label of `/dev/ion` stay unmeasured without a phone.

`docs/selinux/port-minimal.cil` was created as the current minimal port
fragment (the requested path did not exist before). **It adds no active allow
rule:** every permission measured above is already granted by the composed
policy. The file lists each finding with its source and keeps the conditional
rules (`device` if `/dev/ion` is unlabelled, `camera_config_prop` only after a
named denial, extra ION `write/map` only after a named denial) commented out.
What cannot be measured without a phone: the runtime labels of `/dev/ion`,
`/dev/dmabuf_container`, `/dev/video*`, `/dev/caminfo`, whether the vivo kernel
exposes those nodes at all, and the actual `avc: denied` log of a boot.

### 6.7 What the vivo `cameraserver` really asks, and what to declare in `vendor/etc/vintf/manifest.xml`

Measured on `work/ota/sy/system/bin/cameraserver`, 4 498 312 bytes, sha256
`425dc3bfba8eed5ea89c79c66ae6717ee99e5879ea386797229d4525f986cf4a`:

- **HIDL strings and versions:** `android.hardware.camera.provider@2.4` (4
  occurrences), `@2.5` (2), `@2.6` (4), `@2.7` (3); descriptors
  `@2.4::ICameraProvider`, `@2.5::ICameraProvider`, `@2.6::ICameraProvider`,
  `@2.7::ICameraProvider` and matching `ICameraProviderCallback`s. `NEEDED`
  includes `android.hardware.camera.device@1.0`, `@3.2`, `@3.3`, `@3.4`,
  `@3.5`, `@3.6` and `@3.7`, `android.hardware.camera.common@1.0` and
  `libhidlbase.so`. The binary carries the HIDL path
  (`tryToInitAndAddHidlProvidersLocked`, `addHidlProviderLocked`, `HIDL Camera
  provider HAL '%s' is not actually available`).
- **AIDL strings:** `android.hardware.camera.provider.ICameraProvider`,
  `ICameraProviderCallback`, and the instance strings `internal/0`, `internal/1`,
  `vendorVcf/0`, `virtual/0`; it carries the AIDL path
  (`tryToAddAidlProvidersLocked`, `addAidlProviderLocked`, `AIDL Camera provider
  HAL '%s' is not actually available`). So the binary knows both paths; it does
  not hard-require an AIDL provider to exist.
- **Manifest vivo, around line 181:** that is
  `work/ota/sy/system/etc/vintf/compatibility_matrix.202604.xml` lines 181-188,
  a framework compatibility matrix entry `<hal format="aidl"
  updatable-via-apex="true"><name>android.hardware.camera.provider</name>
  <version>1-4</version><interface><name>ICameraProvider</name>
  <regex-instance>[^/]+/[0-9]+</regex-instance></interface></hal>`. It asks an
  AIDL provider versions 1 to 4; it names no HIDL provider. The vivo framework
  `manifest.xml` (lines 43-47) declares only the vivo HIDL provider
  `vendor.vivo.hardware.camera.provider@1.0::IVivoCameraProvider/default`; no
  AIDL `android.hardware.camera.provider` entry exists in the vivo framework
  manifest or in its `manifest/` fragments. No `checkvintf` binary and no init
  call to it were found in the vivo system or system_ext (§6.3), so this matrix
  is not enforced at boot; it is a compatibility matrix, not a runtime gate.
- **Our vendor manifest:** factory `vendor/etc/vintf/manifest.xml` lines 79-88
  already declare HIDL `android.hardware.camera.provider`, transport `hwbinder`,
  version `2.6`, `ICameraProvider`, instance `legacy/0`. Factory
  `vendor/etc/vintf/manifest/deviceManifest.xml` declares HIDL
  `vendor.samsung.hardware.camera.provider@4.0::ISehCameraProvider/legacy/0`.
  Nothing in the build rewrites these entries.

**Conclusion:** keep the two HIDL declarations already present (2.6
`ICameraProvider/legacy/0` and Samsung `ISehCameraProvider/legacy/0`). The HIDL
2.6 entry is sufficient for `cameraserver`'s HIDL path: `hwservicemanager`
accepts the Samsung chain because 2.6 is at least 2.4 and 2.5 (§6.3), and the
HIDL lookup reads the device manifest. **Do not add an AIDL manifest entry by
itself:** no AIDL camera provider service exists in our vendor, and a manifest
line cannot make one visible; only a real AIDL `ICameraProvider` service would
need an AIDL declaration (versions 1-4, instance regex as in the matrix). The
matrix entry is not enforced at boot; if a strict `checkvintf` were ever run it
would report the missing AIDL HAL, but that tool does not run here. What remains
unmeasured without a phone: whether the vivo `cameraserver` actually binds the
HIDL 2.6 provider at boot.

### 6.8 `libexynoscamera3.so`: `NEEDED` resolution and kernel requests

File measured: factory vendor `lib64/libexynoscamera3.so`, ELF64 AArch64,
3 122 944 bytes, sha256
`048f6c7c640223fe43e16afa78fa47ea5e74772f93794a80eaef2b0d3a175c53`.

**`NEEDED`: 30 sonames, all on paper in the three trees.**

| Tree measured | Count | Sonames |
|---|---:|---|
| factory vendor `/tmp/cleanvendor/lib64` (`vendor.img` 1c08aef3…c321a2) | 16 | `libexynosutils.so`, `libhwjpeg.so`, `libexynosv4l2.so`, `libion_exynos.so`, `libcsc.so`, `libGrallocMapperCamera.so`, `libhwjsqz.so`, `libsecnativefeature.so`, `libuniplugin.so`, `libsensorlistener.so`, `libuniapi.so`, `libSEF.quram.so`, `libsecril-client.so`, `vendor.samsung.hardware.thermal@1.0.so`, `libexynoscamera_vpl_plugin.so`, `libexynoscamera_plugin.so` |
| vivo system `work/ota/sy/system/lib64` | 11 | `libutils.so`, `libcutils.so`, `liblog.so`, `libui.so`, `libcamera_metadata.so`, `libutilscallstack.so`, `libsync.so`, `android.hardware.graphics.allocator@2.0.so`, `android.hardware.graphics.mapper@2.0.so`, `libhidlbase.so`, `libc++.so` |
| bionic runtime through `work/ota/sy/system/lib64` symlinks | 3 | `libc.so`, `libm.so`, `libdl.so` -> `/apex/com.android.runtime/lib64/bionic/` |

The vivo OTA vendor directory (`work/ota/sy/vendor`) is empty in this
extraction, so no `NEEDED` was measured there; `work/ota/se/lib64`
(system_ext) carries none of the 30. The `y2s` vendor image is the same Samsung
vendor (§6.1), not a vivo vendor. All 30 names exist in at least one of the
factory vendor, vivo system or bionic paths; 0 of 30 is unresolved from those
trees. That is a file-presence result, not proof that the runtime linker
namespace loads every one of them.

**What the binary asks from the kernel.** Direct undefined symbols in
`libexynoscamera3.so` (`nm -D --undefined-only`):

- ION: `exynos_ion_open`, `exynos_ion_alloc`, `exynos_ion_close`,
  `exynos_ion_sync_fd`; generic `ioctl`, `mmap`, `munmap`, `open`/`__open_2`,
  `close`.
- V4L2: `exynos_v4l2_open`, `close`, `reqbufs`, `qbuf`, `dqbuf`, `prepare`,
  `streamon`, `streamoff`, `s_fmt`, `s_ctrl`, `g_ctrl`, `s_ext_ctrl`, `s_crop`,
  `s_input`, `s_parm`.
- Sync/fence: `sync_wait@LIBSYNC`, `android::Fence::wait`, `dma_buf_merge`.
- Device strings: `/dev/video` and `/dev/caminfo`.

The open calls go through its `NEEDED` libraries: `libion_exynos.so` contains
`/dev/ion`, `/dev/dmabuf_container`, `ion_alloc_legacy`, `ion_alloc_modern`,
`ion_query_heaps` and the heap names `ion-exynos`, `ion_system_heap`,
`camera_heap`, `secure_camera_heap`, `vendor_system_heap` and others;
`libexynosv4l2.so` contains `/dev/video%d`, `/dev/v4l-subdev%d` and the
`VIDIOC_*` strings (`REQBUFS`, `QBUF`, `DQBUF`, `PREPARE_BUF`, `STREAMON`,
`STREAMOFF`, `S_FMT`, `S_CTRL`, `G_CTRL`, `S_EXT_CTRLS`, `S_CROP`, `S_INPUT`,
`S_PARM`, `SUBDEV_*`, `QUERYCAP`, `QUERYBUF`, `TRY_FMT`, `ENUM_FMT`).
`libhwjpeg.so`, `libhwjsqz.so`, `libcsc.so` and `libGrallocMapperCamera.so`
add the JPEG/JSQZ/scaler/gralloc paths. SELinux grants `/dev/video*`,
`/dev/v4l-subdev*`, `/dev/caminfo`, `/dev/dmabuf_container` and
`dmabuf_system_heap_device` (§6.6); `/dev/ion` is the residual label gap of
§6.6.

**What cannot be verified from the binary, and no conclusion on the vivo
kernel:** whether the vivo kernel is built with ION (`CONFIG_ION`/Exynos ION),
whether `/dev/ion` exists and its runtime label, whether `/dev/dmabuf_container`
and `/dev/video*`/`/dev/v4l-subdev*` exist with the Exynos IS/CSIS drivers and
media topology, whether the ioctl/control ABI (`V4L2_CID_IS_*`, `ion_alloc_*
`, `dmabuf_container_*`) matches this Android 11 vendor library, whether
`libsync` fence waits and the hardware blocks behind JPEG/JSQZ/CSC/gralloc
work, and whether the vendor calibration/firmware files exist. The binary
proves what this library tries to open and call; it proves nothing about the
vivo kernel. This page does not say that the camera works.

### 6.9 One capture script for the phone: what to run and how to read it

When the three provider libraries exist and a build is on the phone, one
read-only script collects the proof needed to decide whether the camera service
is bound, refused by SELinux, or absent. It runs on the PC with the S20 in adb,
in Android or in TWRP when the system does not boot:

```sh
sh tools/device/camera-capture.sh
# with several devices:
sh tools/device/camera-capture.sh --serial R58M
# then copy the report to the PC (the script prints this exact line):
adb pull /sdcard/camera-report/<date> ./camera-report
```

It writes only `/sdcard/camera-report/<date>/` on the phone; no partition, no
system file and no setting is changed, and nothing is flashed. The folder holds
`SUMMARY.txt`, `libraries.tsv`, `selinux-denials.txt` and `raw/`:

| File | What it holds |
|---|---|
| `SUMMARY.txt` | the three answers (YES, NO or UNKNOWN) with their proof, plus the device state and the commands that did not exist on the phone |
| `libraries.tsv` | the ten libraries of `/vendor/lib64`: state, bytes, sha256, pin expected, match |
| `selinux-denials.txt` | every camera-related `avc: denied` line found in the collected logcat and dmesg, with its source file |
| `raw/service-list.txt` | `service list \| grep -i camera` |
| `raw/dumpsys-media-camera.txt`, `raw/dumpsys-media-camera-a.txt` | `dumpsys media.camera`, and `-a` when that option exists on the build |
| `raw/getprop-camera.txt`, `raw/getprop-ro-boot.txt` | properties with `camera` or `vendor.camera`, and `ro.boot.*` for the hardware |
| `raw/ls-dev.txt` | `ls -lZ` of `/dev/video*`, `/dev/v4l-subdev*`, `/dev/ion`, `/dev/dmabuf_container`, `/dev/caminfo`; an absent node is written `ABSENT:` |
| `raw/dmesg-camera.txt` | `dmesg` lines with `csis`, `fimc`, `isp`, `csid`, `camera` or `ion` |
| `raw/logcat-camera.txt` | `logcat -d -b all` lines with `camera`, `avc: denied`, `hwservicemanager` or `cameraserver` |
| `raw/vendor-libraries.txt` | the on-phone size and sha256 probe of the ten sonames in `/vendor/lib64` |
| `raw/vendor-bin.txt` | `ls -lZ` of the Samsung camera service in `/vendor/bin` |
| `raw/getenforce.txt`, `raw/proc-cmdline.txt`, `raw/uname.txt` | enforcement mode, kernel command line, kernel release |

On TWRP many Android commands do not exist. The script records
`COMMAND_MISSING: <name>` in the raw file and lists it under "COMMANDS NOT
AVAILABLE ON THIS DEVICE" in `SUMMARY.txt`; the answers that depend only on
files under `/vendor` can still be read. Answers that need a missing command
are `UNKNOWN`, never a false `NO`.

**What the three answers mean.**

1. **Seven pinned libraries in place.** `libraries.tsv` compares each of the
   seven common/device libraries with its line in
   `hw/camera/prebuilt/SHA256SUMS` (bytes and sha256). YES means all seven are
   present in `/vendor/lib64` and match the pins. NO means one is absent, has
   another size or hash, or its hash could not be read. The three provider
   libraries are listed in the same table; they show `no-pin` while their pins
   are not in `SHA256SUMS`, and their own presence is reported in the proof.
2. **Camera service registered with `hwservicemanager`.** YES means
   `service list` has a camera provider line (`android.hardware.camera.provider`
   or `vendor.samsung.hardware.camera.provider`), or the logcat has a
   `hwservicemanager` registration line for a camera provider. NO means the
   service list has only `media.camera` / `media.camera.proxy` or no provider
   line, with no registration in the log. UNKNOWN means both `service` and
   `logcat` are unavailable (TWRP).
3. **SELinux denials for the camera.** YES means `selinux-denials.txt` has at
   least one `avc: denied` line tied to the camera (`camera`, `hal_camera`,
   `video_device`, `ion_device`, `caminfo`, `v4l_subdev`, `dmabuf`, or a camera
   property type). NO means the collected logcat/dmesg have none. UNKNOWN means
   both `logcat` and `dmesg` are unavailable.

**Decision table.**

| Evidence | Meaning | Next action |
|---|---|---|
| `ANSWER 1 : NO`, soname `absent` | the vendor image does not hold this library | redo the vendor image with the ten libraries (`CAMERA_STRICT=1` refuses a partial set); do not expect the service to load |
| `ANSWER 1 : NO`, `mismatch` | the file in `/vendor/lib64` is not the pinned one | check the build hook and `SHA256SUMS`; replace the image, do not edit the phone |
| `libraries.tsv` shows `provider@2.x` `no-pin` | the three provider pins are absent from `SHA256SUMS` | build them with `hw/camera/prebuilt/build-provider.sh` and add their three pins before evaluating further |
| `ANSWER 2 : YES` | `hwservicemanager` or `service list` sees a camera provider | keep the HIDL 2.6 path; read `dumpsys media.camera` and `raw/ls-dev.txt` next |
| `ANSWER 2 : NO` and `ANSWER 3 : YES` | SELinux refuses an access needed by the camera service | read the quoted line in `selinux-denials.txt`, fix only that source/label in `docs/selinux/port-minimal.cil` or the file contexts, rebuild, capture again |
| `ANSWER 2 : NO` and `ANSWER 3 : NO` | no provider is registered and no denial explains it | read `raw/dmesg-camera.txt`, `raw/logcat-camera.txt` and `/vendor/bin` line: the service did not start or the provider libraries failed to load; check the init service and `provider@2.x` pins |
| `ANSWER 2 : UNKNOWN` in TWRP | the system is not running, so registration cannot be read | capture in Android when it boots; the TWRP report still gives the file and library state |
| `raw/ls-dev.txt` has `ABSENT: /dev/video*` or `ABSENT: /dev/ion` | the node is not exposed by the running kernel | this is a kernel/driver question; do not change SELinux for a node that does not exist |
| `raw/dumpsys-media-camera.txt` lists camera devices | the camera service answers with devices | this is one more proof of binding; an image capture is still the next measurement and is not proven by this report |
| `COMMAND_MISSING: logcat` or `dmesg` | the command does not exist on the phone as launched | use the report as partial; run again in Android when possible |

When all three answers are `YES`, `YES`, `NO` and the device nodes are present,
the report shows that the service is bound and not refused; it does not say
that the camera works. The remaining measurements on the phone are an app
request, a JPEG or video file in `proof/`, and the check of `/dev/ion` and the
Exynos kernel nodes described in §6.6 and §6.8.

# Annex: GCam LMC8.4 on the S20 (x1s)

State at 2026-12-12. This annex describes the setup and the checks to run. It
does not say that the camera works.

Files: [`hw/camera/`](../hw/camera/README.md), in particular
[`EXPECTED.md`](../hw/camera/EXPECTED.md), the settings file
[`LMC8.4_R15_S20.xml`](../hw/camera/gcam/configs/LMC8.4_R15_S20.xml) and the
checker [`verify-camera.py`](../hw/camera/verify/verify-camera.py).

The detailed analysis of the vivo path, of the Samsung HAL and of the
restrictions is kept in the Git history of this file:
<https://github.com/camzzz67/originos7-s20/commits/main/docs/CAMERA.md>.

## A.0 At first start: import the XML by hand

**LMC8.4 does not apply a settings file by itself.** The first boot copies the
file to `/sdcard/LMC8.4/LMC8.4_R15_S20.xml`, but the app does not read it. The
gesture must be done once:

1. Open GCam.
2. Double-tap the empty area between the shutter and the gallery. On some
   builds, press and hold that area.
3. Choose `LMC8.4_R15_S20.xml`, then `Import` (or `Restore`). The app restarts.
4. Check the zoom row: it must show `0.6x`, `1x` and `3x`.

If the row shows only `1x`, the identifiers are wrong or ID 52 is hidden by the
provider. Without that step, the app is installed but the settings are not
applied. It is not automatable without modifying the APK.

Before the import, check that the file is there:

```bash
adb shell ls -l /sdcard/LMC8.4/
adb shell sha256sum /sdcard/LMC8.4/LMC8.4_R15_S20.xml
sha256sum hw/camera/gcam/configs/LMC8.4_R15_S20.xml
```

The two fingerprints must be equal. If the file is missing, read
`adb logcat -s GCamBoot` and `adb shell cat /sdcard/LMC8.4/.gcam-first-boot.log`.

## A.1 Where GCam reads its settings

LMC8.4 reads **`/sdcard/LMC8.4/`**, at the root of the internal storage. It is
not `/sdcard/GCam/Configs/`: that folder belongs to the older Arnova ports. The
path is in the APK (`/LMC8.4/`, `/storage/emulated/0/LMC8.4/`) and on the Hasli
R15 configs page.

The file is a `SharedPreferences` dump: `<map>`, then
`<string name="pref_...">value</string>`. Each key is checked against the APK by
`apkcheck.py`; a typo makes the installation fail.

## A.2 What `install.sh` installs

The installer checks the APK (size, SHA256, package), then installs:

| Source | Destination in `product` |
|---|---|
| `cache/LMC8.4_R15_ruler.apk` | `/product/app/GCam/LMC8.4_R15_ruler.apk` |
| `configs/LMC8.4_R15_S20.xml` | `/product/etc/gcam/LMC8.4_R15_S20.xml` |
| `product/bin/gcam-first-boot.sh` | `/product/bin/gcam-first-boot.sh` |
| `product/etc/init/gcam-first-boot.rc` | `/product/etc/init/gcam-first-boot.rc` |

Modes 0644 for the data files, 0755 for the script, owner `0:0`. The installer
fails if a file, a fingerprint or a key is missing.

The first-boot service copies the XML from `/product/etc/gcam/` to
`/sdcard/LMC8.4/`, after `sys.boot_completed=1`. It is idempotent.

## A.3 The exact line for the build chat

`ci/build7.sh` already calls `install.sh` before the `mkfs.erofs` of product.
The SELinux policy still has to be compiled. Give these lines to the build chat:

```bash
P="$W/vivo/root/product"; [ -d "$P/app" ] || P="$P/product"
sudo bash hw/camera/gcam/install.sh --product "$P" --download

# Politique vendor : le .te est dans hw/camera/gcam/sepolicy/gcam_config.te
# Le compiler dans vendor_sepolicy, puis vérifier les labels :
ls -Z "$P/app/GCam/LMC8.4_R15_ruler.apk" \
     "$P/etc/gcam/LMC8.4_R15_S20.xml" \
     "$P/bin/gcam-first-boot.sh" \
     "$P/etc/init/gcam-first-boot.rc"
```

Without the compilation of `hw/camera/gcam/sepolicy/gcam_config.te` into the
vendor policy, init refuses the first-boot service. The init copy stays
possible, and `verify-camera.py --push-config` can push the file over adb. It is
the only missing wiring.

## A.4 What is expected, what stays uncertain

| Feature | Expected | Uncertain |
|---|---|---|
| Main | 12 MP photo, HDR+ | sharpness, exposure |
| Ultra wide | photo through ID 2 | real field of view |
| Telephoto | photo through ID 52, or 3x by cropping | ID 52 may be hidden |
| Front | 10 MP photo, ID 1 | high risk on this vendor |
| Torch | LED on and off | depends on the HAL |
| Video | 1080p30, 4K30 | 4K60 and stabilisation |

Full detail: [`hw/camera/EXPECTED.md`](../hw/camera/EXPECTED.md).

## A.5 Check on the phone

```bash
adb devices
adb shell getprop sys.boot_completed
adb shell pm list packages | grep ruler
adb shell dumpsys media.camera | head -40
python3 hw/camera/verify/verify-camera.py --capture all
```

The checker writes `camera-report/<date>/`: IDs, focal lengths, resolutions, list
of the lenses, and one JPEG per lens in `proof/`. A photo counts only if a JPEG
newer than the marker appears, is pulled to the PC, is larger than 50 kB, and has
a readable JPEG size.

Then, by hand:

1. Torch: turn it on and off from the quick settings.
2. Video: 10 s in 1080p30 and 10 s in 4K30, then read the files.
3. Telephoto: compare the `3x` photo with the main one by eye. A `3x` button does
   not prove that the optic was used.

## A.6 Limits

- The XML import is manual; the first boot cannot do it.
- ID 52 may be hidden; the 3x may be a crop.
- The front camera may be missing.
- 4K60 and stabilisation are not guaranteed.
- The torch depends on the HAL.
