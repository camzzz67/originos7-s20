# Camera: what the vivo system asks for, and what we can hope for

Question: can the S20 camera work with the vivo system and the Samsung vendor?
It is the feature the owner uses most.

**Short answer: unknown, and the standard path is the only one with a chance.**
The vivo `cameraserver` is modified: it is hard-linked to vivo libraries whose
service lives in the vivo vendor partition, which we do not have. That same
binary still knows both provider worlds, HIDL 2.4 to 2.7 and AIDL
`ICameraProvider`. And the vendor of this port serves the AIDL one: measured in
[`BOOT-DIAG.md`](BOOT-DIAG.md) §19.2, it declares
`android.hardware.camera.provider.ICameraProvider/internal/0` and ships **no**
HIDL camera provider. On paper the pair matches; nothing is proven at run time.

Measures: `/system/bin/cameraserver` and `/system/lib64` of the `PD2609`
payload, read by HTTP Range. The binary is compressed in the EROFS image; it was
extracted by `fsck.erofs` 1.9.4 (`--nid`): **4 498 312 B**.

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
  [`BOOT-DIAG.md`](BOOT-DIAG.md) §19.2 is the AIDL one, registered as
  `android.hardware.camera.provider.ICameraProvider/internal/0`, not a HIDL one.
  The modes (photo, video, torch), the resolutions and the access to the
  secondary lenses depend on what that provider exposes.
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

**What the vendor of this port serves, measured.** Source:
[`BOOT-DIAG.md`](BOOT-DIAG.md) §19.2, read on `vendor.img` of LineageOS 24.0
`x1s` (build 20261211, 253 452 288 B, sha256 `6c2103a1…95246a`) extracted with
`fsck.erofs` 1.7.1:

| Path | Bytes | sha256 |
|---|---:|---|
| `bin/hw/android.hardware.camera.provider-service.samsung` | 170 168 | `80d08f03bc1d18996fc0ab0ff8d8105be0207175624c0f02efe95f977261634a` |
| `etc/init/android.hardware.camera.provider-service.samsung.rc` | 347 | not hashed: init script |
| `etc/vintf/manifest/android.hardware.camera.provider-service.samsung.xml` | 311 | `893494c6ce8266be07671eb7303e696ad736c87f52e33d8a2724dc5131d6ee3c` |
| `lib64/android.hardware.camera.provider-V1-ndk.so` | 65 136 | `d6794535216ad7f48797c4565206711ae3c4bb7fa3364470b896ad333407f787` |
| `lib64/camera.device-impl.samsung.so` | 227 232 | `784313e7ff89243439cf5703054cb1f3197fc787691177d291fd8da219fb9c29` |
| `lib64/libexynoscamera3.so` | 3 122 944 | `7108166d289a4695a3a7bdcc4139dba0754689a24dadc3e2985b1b1efed4d23e` |
| `lib64/hw/camera.exynos990.so` | 42 976 | `5d5d6808f72b15de9c23007e28d73f1d42ffc285c47419c6cf80f11df04cb5a1` |

The fragment is the whole camera declaration:

```xml
<manifest version="9.0" type="device">
    <hal format="aidl">
        <name>android.hardware.camera.provider</name>
        <fqname>ICameraProvider/internal/0</fqname>
    </hal>
</manifest>
```

The init script starts it as `vendor.camera.provider`, `class hal`, `user
cameraserver`, `group audio camera input drmrpc usb`, `capabilities SYS_NICE`,
with `interface aidl
android.hardware.camera.provider.ICameraProvider/internal/0`.

Two absences matter as much as the files: **there is no HIDL camera provider**
in this vendor (no `bin/hw/android.hardware.camera.provider@2.4-service`, no
`@2.5`, no `vendor.samsung.hardware.camera.provider@4.0`), and **the camera entry
lives in the fragment only**: `etc/vintf/manifest.xml` (2 624 B) holds 0 camera
entries and `etc/vintf/compatibility_matrix.xml` (2 343 B) asks nothing about
the camera.

So the pair matches on paper: the system matrix wants AIDL `ICameraProvider`
version 1 to 3 at an instance shaped `<name>/<id>`, and the vendor serves AIDL
`ICameraProvider` version 1 at `internal/0`. The instance matches the regex and
version 1 is inside 1 to 3. The HIDL 2.6 entry this page used to announce is not
in this vendor at all.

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
standard provider of §2 is what it can find instead.

## 4. Verdict and conditions

**Unknown.** Reading files gave a paper match on the standard path; no run-time
value exists yet. This is the verdict of [`BOOT-DIAG.md`](BOOT-DIAG.md) §19.3, and
this page follows it.

| Path | Forecast | Reason |
|---|---|---|
| vivo provider (`IVivoCameraProvider`) | will not work | service absent from the Samsung vendor, client hard-linked |
| AIDL provider `ICameraProvider/internal/0` | **possible, not proven** | the vendor declares and serves it at version 1 (§2, `BOOT-DIAG.md` §19.2); the system matrix asks AIDL 1 to 3 |
| vivo photo app | will not work | it waits for `vivocameraserver` and the vivo services |
| HIDL provider 2.4 to 2.7 | no provider on the vendor side | the client knows that range (§1), but this vendor ships no HIDL camera binary |

Conditions for the standard path to work, each one measurable:

1. `bin/hw/android.hardware.camera.provider-service.samsung` starts as
   `vendor.camera.provider` and registers `ICameraProvider/internal/0`. To read:
   `service list | grep -i camera` (`BOOT-DIAG.md` §19.5).
2. SELinux lets `cameraserver` reach `hal_camera_default`, and the vendor service
   domain open `/dev/video*`. The fix is a vendor policy rule, not an app.
3. The vivo `cameraserver` enumerates AIDL providers when its own provider is
   missing. That is the unproven point: the code is patched, and `dumpsys
   media.camera` answers it.
4. A client built with the AIDL device client V4 accepts a server that
   implements V1. Not measurable without the phone.
5. An app exists that talks to the provider: Open Camera (§0) is in the build,
   GCam is there as a co-handler.

The `y2s` reference port has the same limit: same vivo system, same kind of
Samsung vendor, and its author never mentions the camera. The only nearby clue
is the ColorOS 16 port of another author, which lists "Camera" as working —
another ROM, another author.

## 5. Possible fix by file

**There is no file to add for the provider itself.** It exists on the vendor
side (§2). What can still be missing is a policy rule and a version match, and
neither is a XML dropped into an image.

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
