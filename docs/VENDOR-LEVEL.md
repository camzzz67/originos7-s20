# Vendor level: the real values

Measurements of 2026-12-12. Every value below comes from the images of the
release, not from a file name or a firmware sheet. The images were read by HTTP
range requests: the ROM zip was not downloaded in full.

## 0. What was read, and the proof that it is the right vendor

| Release | File | Size | Role |
|---|---|---|---|
| `v0.1.0-pre` | `OriginOS7-S20.zip.part00` … `part03` | 7 607 841 539 bytes | ROM zip, contains `super.img` |
| `v0.1.0-pre` | `super.img` (in the zip) | 9 382 658 048 bytes, deflate | dynamic image, 5 partitions |
| `base-v1.0.0` | `OriginOS7-base-x1s.zip` | 938 658 219 bytes | contains `vendor.img` and `odm.img` |
| `base-v1.0.0` | `vendor.img` | 1 072 431 104 bytes | EROFS, `blkszbits` 12 |
| `base-v1.0.0` | `odm.img` | 540 672 bytes | EROFS |

`super.img` carries 5 partitions (LP metadata, 512 byte sectors): `system`
7 258 865 664, `system_ext` 357 175 296, `product` 391 098 368, `vendor`
1 072 431 104 (physical extent 8 009 023 488 → 9 081 454 592), `odm` 540 672.

These are the sizes of the **partition table** of `rom-v1`, not the ones of the
images the build produces: at the run of 2026-12-13, `system.img` is
7 313 661 952 bytes and `product.img` 587 452 416. Both therefore exceed their
partition, and `ci/images-fit.sh` refuses that zip. The detail image by image,
with the source and the markers: [IMAGES.md](IMAGES.md).

The `vendor` read in `super.img` and the one of `base-v1.0.0` are the same file:

| Image | SHA256 | Declared in |
|---|---|---|
| `vendor.img` | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` | `images.sha256` of the ROM zip **and** of the base zip |
| `odm.img` | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` | same |

Both releases therefore ship the same vendor and the same odm. The rest of the
measurements below come from that vendor (both paths give the same byte).

## 1. `vendor/build.prop`

Exact lines, numbered as in the file:

```
  3  ro.product.first_api_level=29
  4  ro.vendor.build.security_patch=2025-03-01
 12  ro.vendor.build.date=Thu Feb 27 09:56:40 KST 2025
 14  ro.vendor.build.fingerprint=samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys
 15  ro.vendor.build.id=RP1A.200720.012
 18  ro.vendor.build.version.incremental=G981BXXSNHYB1
 19  ro.vendor.build.version.release=11
 20  ro.vendor.build.version.release_or_codename=11
 21  ro.vendor.build.version.sdk=30
 24  ro.product.vendor.device=x1s
```

| Property asked | Line | Raw value |
|---|---|---|
| `ro.vendor.build.version.sdk` | 21 | `30` |
| `ro.vendor.build.version.release` | 19 | `11` |
| `ro.vendor.build.id` | 15 | `RP1A.200720.012` |
| `ro.vendor.build.fingerprint` | 14 | `samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys` |
| `ro.vendor.product.device` | — | **absent** from the file (only line 24 exists: `ro.product.vendor.device=x1s`) |
| `ro.vendor.api_level` | — | **absent** from the file, also absent from `vendor/default.prop` and from `odm/etc/build.prop` |

`grep -rn "ro.vendor.product.device\|ro.vendor.api_level\|ro.board.api_level"` on
the whole extracted vendor and odm returns nothing.

**The two measurements reconcile.** The vendor declares itself Android 11 /
SDK 30, with an Android 11 `build.id` (`RP1A.200720.012`). Only the name, the
build date and the patch take the Samsung PDA of March 2025 (`G981BXXSNHYB1`,
`2025-03-01`). A Samsung Android 13 vendor would carry a `TP1A…` `build.id` and
`sdk=33`. The search that says "`G981BXXSNHYB1` = Android 13 / SDK 33" describes
the stock firmware; it does not describe this vendor partition. The chat that
read Android 11 / SDK 30 was right on the value, and the search is right on the
original firmware of the PDA.

## 2. `vendor/etc/vintf/manifest.xml`

Exact line:

```
 26  <manifest version="2.0" type="device" target-level="4">
```

`target-level` = **4** (that is, Android 10).

HALs in this file: 48 entries, of which 47 HIDL and 1 AIDL. The repeated
versions (`6.0` twice) and the header that lists `manifest.xml` twenty times
come from the merge of the fragments; that is in the file, as it is.

| HAL (declared name) | Format | Version | Transport |
|---|---|---|---|
| android.hardware.audio | HIDL | 6.0 | hwbinder |
| android.hardware.audio.effect | HIDL | 6.0 | hwbinder |
| android.hardware.biometrics.face | HIDL | 1.0 | hwbinder |
| android.hardware.biometrics.fingerprint | HIDL | 2.1 | hwbinder |
| android.hardware.bluetooth | HIDL | 1.0 | hwbinder |
| android.hardware.camera.provider | HIDL | 2.6 | hwbinder |
| android.hardware.configstore | HIDL | 1.1 | hwbinder |
| android.hardware.drm | HIDL | 1.0 (fqname 1.3) | hwbinder |
| android.hardware.gatekeeper | HIDL | 1.0 | hwbinder |
| android.hardware.gnss | HIDL | 2.1, 1.1 | hwbinder |
| android.hardware.graphics.allocator | HIDL | 2.0 | hwbinder |
| android.hardware.graphics.composer | HIDL | 2.3 | hwbinder |
| android.hardware.graphics.mapper | HIDL | 2.1 | passthrough |
| android.hardware.health | HIDL | 2.0 | hwbinder |
| android.hardware.keymaster | HIDL | 4.0 | hwbinder |
| android.hardware.media.omx | HIDL | 1.0 | hwbinder |
| android.hardware.memtrack | HIDL | 1.0 | hwbinder |
| android.hardware.neuralnetworks | HIDL | 1.3 | hwbinder |
| android.hardware.renderscript | HIDL | 1.0 | passthrough |
| android.hardware.secure_element | HIDL | 1.2 | hwbinder |
| android.hardware.soundtrigger | HIDL | 2.0 | hwbinder |
| android.hardware.thermal | HIDL | 1.0, 2.0 | hwbinder |
| vendor.samsung.hardware.audio | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.biometrics.face | HIDL | 3.0, 2.0 | hwbinder |
| vendor.samsung.hardware.biometrics.fingerprint | HIDL | 3.0 | hwbinder |
| vendor.samsung.hardware.bluetooth | HIDL | 2.0 | hwbinder |
| vendor.samsung.hardware.bluetooth.a2dp | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.bluetooth.a2dpsink | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.bluetooth.audio | HIDL | 2.1 | hwbinder |
| vendor.samsung.hardware.gnss | HIDL | 2.1 | hwbinder |
| vendor.samsung.hardware.miscpower | HIDL | 2.0 | hwbinder |
| vendor.samsung.hardware.security.drk | HIDL | 2.0 | hwbinder |
| vendor.samsung.hardware.security.sem | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.security.skpm | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.security.wsm | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.snap | AIDL | — (fqname `ISehSnap/default`, `ISehSnap/secsnap`) | — |
| vendor.samsung.hardware.sysinput | HIDL | 1.3 | hwbinder |
| vendor.samsung.hardware.tlc.blockchain | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.tlc.payment | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.tlc.ucm | HIDL | 2.0 | hwbinder |
| vendor.samsung.hardware.vibrator | HIDL | 2.2 | hwbinder |
| vendor.samsung.hardware.wifi.supplicant | HIDL | 3.1 | hwbinder |
| vendor.samsung_slsi.hardware.ExynosA2DPOffload | HIDL | 3.0 | hwbinder |
| vendor.samsung_slsi.hardware.ExynosHWCServiceTW | HIDL | 1.0 | hwbinder |
| vendor.samsung_slsi.hardware.configstore | HIDL | 1.0 | hwbinder |
| vendor.samsung_slsi.hardware.eden_runtime | HIDL | 1.0 | hwbinder |
| vendor.samsung_slsi.hardware.epic | HIDL | 1.0 | hwbinder |
| vendor.samsung_slsi.hardware.geoTransService | HIDL | 1.0 | hwbinder |

## 3. Fragments and vendor compatibility matrix

`vendor/etc/vintf/manifest/` holds 35 files, 44 HAL entries: 38 HIDL and
6 AIDL. No fragment carries a `target-level`.

| Fragment | HAL declared |
|---|---|
| `android.hardware.cas@1.2-service-lazy.xml` | android.hardware.cas 1.2, HIDL hwbinder |
| `android.hardware.dumpstate@1.1-service-lazy.xml` | android.hardware.dumpstate 1.1, HIDL hwbinder |
| `android.hardware.health@2.1-samsung.xml` | android.hardware.health (fqname `@2.1::IHealth/default`), HIDL hwbinder; vendor.samsung.hardware.health 2.0, HIDL hwbinder |
| `android.hardware.sensors@2.0-multihal.xml` | android.hardware.sensors 2.0, HIDL hwbinder |
| `android.hardware.usb@1.3-service.coral.xml` | android.hardware.usb 1.3, HIDL hwbinder |
| `android.hardware.wifi.hostapd.xml` | android.hardware.wifi.hostapd 1.2, HIDL hwbinder |
| `android.hardware.wifi@1.0-service.xml` | android.hardware.wifi 1.4, HIDL hwbinder |
| `deviceManifest.xml` | vendor.samsung.hardware.camera.provider 4.0, HIDL hwbinder |
| `engmode_manifest.xml` | vendor.samsung.hardware.security.engmode 1.0, HIDL hwbinder |
| `hyper-default-sec.xml` | vendor.samsung.hardware.hyper, AIDL (`ISehHyPer/default`) |
| `lights-default-sec.xml` | android.hardware.light, AIDL (`ILights/default`) |
| `manifest.xml` | android.hardware.wifi.supplicant 1.3, HIDL hwbinder |
| `manifest_android.hardware.drm@1.3-service.clearkey.xml` | android.hardware.drm 1.3 (`ICryptoFactory`, `IDrmFactory` clearkey), HIDL hwbinder |
| `manifest_android.hardware.drm@1.3-service.widevine.xml` | android.hardware.drm 1.3 (widevine), HIDL hwbinder |
| `manifest_vendor.samsung.hardware.security.widevine.keyprov@1.0-service.xml` | vendor.samsung.hardware.security.widevine.keyprov 1.0, HIDL hwbinder |
| `mppserver.xml` | vendor.samsung.hardware.media.mpp, AIDL (`ISehMppStore/default`) |
| `power-samsung.xml` | android.hardware.power, AIDL (`IPower/default`) |
| `sec.android.hardware.nfc@1.2-service.xml` | android.hardware.nfc 1.2; vendor.samsung.hardware.nfc 2.0, HIDL hwbinder |
| `sec_c2_manifest_default.xml` | android.hardware.media.c2 1.0, HIDL hwbinder |
| `vaultkeeper_manifest.xml` | vendor.samsung.hardware.security.vaultkeeper 2.0, HIDL hwbinder |
| `vendor.samsung.hardware.authfw@1.0-manifest.xml` | vendor.samsung.hardware.authfw 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.hqm@1.0-manifest.xml` | vendor.samsung.hardware.hqm 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.radio.exclude.slsi.xml` | vendor.samsung_slsi.hardware.radio, HIDL hwbinder |
| `vendor.samsung.hardware.radio_manifest_2_30.xml` | android.hardware.radio.deprecated; android.hardware.radio 1.5 (`slot1`, `slot2`) and 1.2 `ISap`; android.hardware.radio.config 1.1, HIDL hwbinder |
| `vendor.samsung.hardware.security.hdcp.wifidisplay-default.xml` | vendor.samsung.hardware.security.hdcp.wifidisplay, AIDL |
| `vendor.samsung.hardware.sehradio_manifest_2_30.xml` | vendor.samsung.hardware.radio 2.2; .radio.channel 2.0; .radio.bridge 2.0, HIDL hwbinder |
| `vendor.samsung.hardware.thermal@1.0-manifest.xml` | android.hardware.thermal 1.0/2.0; vendor.samsung.hardware.thermal 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.tlc.ddar@1.0-manifest.xml` | vendor.samsung.hardware.tlc.ddar 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.tlc.hdm@1.1-manifest.xml` | vendor.samsung.hardware.tlc.hdm 1.1, HIDL hwbinder |
| `vendor.samsung.hardware.tlc.iccc@1.0-manifest.xml` | vendor.samsung.hardware.tlc.iccc 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.tlc.snap@1.0-manifest.xml` | vendor.samsung.hardware.tlc.snap 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.vibrator-default.xml` | android.hardware.vibrator, AIDL (`IVibrator/default`) |
| `vendor.samsung.hardware.wifi.hostapd.xml` | vendor.samsung.hardware.wifi.hostapd 3.0, HIDL hwbinder |
| `vendor.samsung.hardware.wifi@2.0-service.xml` | vendor.samsung.hardware.wifi 2.3, HIDL hwbinder |
| `vendor.samsung_slsi.hardware.ofi@2.1-service.xml` | vendor.samsung_slsi.hardware.ofi 2.1, HIDL hwbinder |

`vendor/etc/vintf/compatibility_matrix.xml` (the device side matrix):

```
<compatibility-matrix version="2.0" type="device">
```

- no `target-level` attribute on the root;
- `<vendor-ndk><version>30</version></vendor-ndk>`;
- `<system-sdk><version>29</version></system-sdk>`;
- 12 HALs, all `optional="true"`, of which 11 HIDL and 1 AIDL
  (`vendor.samsung.frameworks.codecsolution`).

`odm` has no VINTF file: `find odm_out -path '*vintf*'` returns nothing.

## 4. What an Android 17 system requires

- `target-level` of Android 17: **202604** (`C = 202604` in
  `system/libvintf/include/vintf/Level.h`, branch `android17-release`).
- Matching matrix: `compatibility_matrix.202604.xml`, root
  `level="202604" type="framework"`: 92 HALs, **0 HIDL**, 90 required.
- The Android 17 system image ships the matrices `7`, `8`, `202404`, `202504`,
  `202604` (`compatibility_matrices/Android.bp`). None carries level 4. That is
  a rule of `checkvintf`, not a condition for booting: see point 1.
- A device that ships with Android 17 must declare `202604`. An updated device
  keeps its level, but a matrix must exist for that level.

Comparison with this vendor:

1. `target-level="4"`: Android 17 no longer ships a matrix for that level.
   `checkvintf` fails with `Cannot find framework matrix at FCM version 4`. The
   message comes from `checkDeprecation()`, which keeps only the matrices whose
   level is **equal** to the one of the `vendor`
   (`system/libvintf/VintfObject.cpp:1009-1016`); a matrix with no `level`
   attribute is filled only afterwards, in `CompatibilityMatrix::combine()`
   (`CompatibilityMatrix.cpp:348-352`). So this is not a boot check:
   `REFERENCE-VENDOR-VINTF.md` section 6 measures a port that boots with this
   very level 4, and its system has no level 4 matrix (`STOCK-VENDOR-X1S.md`
   section 5). The port ships `hw/vintf/compatibility_matrix.4.xml`, an empty
   matrix with `level="4"`: it asks nothing of the `vendor` and makes the pair
   consistent for the checker. The `vendor` keeps its real value.
2. If the level were raised to `202604` without touching the HALs: the `202604`
   matrix contains no HIDL, so **the 47 HIDL entries of `manifest.xml` and the
   38 HIDL entries of the fragments are refused** (audio 6.0, audio.effect 6.0,
   camera.provider 2.6, keymaster 4.0, health 2.0, graphics.allocator 2.0,
   graphics.composer 2.3, graphics.mapper 2.1 passthrough, drm, gatekeeper,
   gnss, nfc, radio, sensors, thermal, usb, wifi, soundtrigger, memtrack,
   neuralnetworks…).
3. The required AIDL replacements are missing: `android.hardware.audio.core`,
   `android.hardware.bluetooth`, `android.hardware.camera.provider`,
   `android.hardware.graphics.composer3`, `android.hardware.graphics.allocator`,
   `android.hardware.security.keymint`, `android.hardware.health`,
   `android.hardware.sensors`, `android.hardware.wifi`, `android.hardware.radio.*`,
   `android.hardware.power.stats`, and the native `mapper` 5.0 HAL.
4. Only three AOSP HALs already in AIDL pass the format gate:
   `android.hardware.power`, `android.hardware.light`,
   `android.hardware.vibrator`. None declares a version, so the version required
   by the matrix cannot be confirmed.
5. `ro.vendor.api_level` is absent: the vendor declares no vendor API level,
   while an Android 17 device must have one.

## 5. Conclusion

**No, the base is not compliant with an Android 17 system**: it declares itself
Android 11 / SDK 30 with `target-level="4"`, while the Android 17 level is
202604 and 7 is the oldest shipped matrix. That is a compliance verdict, not a
boot one: no component of the boot reads that level (the level 4 reference
boots), and only `checkvintf` uses it. The boot is decided on the HALs and on
their link (see `VENDOR-GAPS.md` section 10 and `HAL-HIDL-ET-AIDL.md`).

What is missing: a vendor rebuilt at level 202604 with its AOSP HALs in AIDL
(audio, bluetooth, camera, composer3, allocator + mapper 5.0, keymint, health,
sensors, wifi, radio, power.stats), and the `ro.vendor.api_level` property.
