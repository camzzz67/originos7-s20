# Vendor HALs under Android 17

The shipped `vendor` (Android 11, `G981BXXSNHYB1`) declares its HALs in HIDL. This page checks whether Android 17 accepts them or requires AIDL.

**Measured result:** AOSP 17 removed no HIDL package. The **framework compatibility matrix, level 7** no longer asks for HIDL for `power`, `vibrator`, `light`, `memtrack` or `health`, and for `radio` it keeps `ISap` only. It **still requires HIDL** for audio 6.0, camera 2.4-7, sensors 2.0-2.1, keymaster 4.0, gatekeeper 1.0, bluetooth 1.0-1, wifi 1.3-6, thermal 2.0, usb 1.0-3, drm 1.3-4 and cas 1.1-2.

The **vivo system** runs on the phone. Its Wi-Fi and Bluetooth modules are APEX files, extracted and measured here. The native Wi-Fi is AIDL, while its Java service also keeps the HIDL path. The earlier conclusion that "Wi-Fi will not work" was too strong: it rested on the absence of `.so` files, and a Java HIDL client needs no `.so` per interface.

Measurements:

| Object | Source | Size |
|---|---|---:|
| manifest of the `vendor` | `vendor.img` of `base-v1.0.0`, extracted by `fsck.erofs` | `manifest.xml` 17 795 B, + 35 fragments |
| declared HAL | the 36 XML files, read by `ElementTree` | **92 entries** |
| framework matrix 7 | `hardware/interfaces/compatibility_matrices/compatibility_matrix.7.xml` (branch `main`) | 799 lines |
| `/system/lib64` of the vivo system | `PD2609` payload, read by HTTP Range | 1 254 entries |
| Wi-Fi APEX | `system/apex/com.android.wifi.apex` | 53 755 904 B |
| Wi-Fi Java service | `service-wifi.jar` in that APEX | 6 521 401 B |
| Bluetooth APEX | `system/apex/com.android.bt.apex` | 41 205 760 B |
| telephony APEX | `system/apex/com.android.telephonycore.apex` | 4 296 704 B |

How the APEX were read: those files are compressed in the EROFS image of the
vivo system. A sparse image of 9 488 829 479 B was filled by the useful ranges
only, then `fsck.erofs` 1.9.4 (Alpine edge, `--path=`) extracted the file,
decompressed. The APEX is a ZIP archive whose load is `apex_payload.img`, an ext4
read by `debugfs`.

## 1. What the vendor declares

48 `<hal>` entries in `manifest.xml`, 92 in total with the fragments.

| HAL | `format` | Version | Interface | File |
|---|---|---|---|---|
| `android.hardware.audio` | hidl | 6.0 | `IDevicesFactory` | `manifest.xml` |
| `android.hardware.audio.effect` | hidl | 6.0 | `IEffectsFactory` | `manifest.xml` |
| `android.hardware.camera.provider` | hidl | 2.6 | `ICameraProvider` | `manifest.xml` |
| `android.hardware.sensors` | hidl | 2.0 | `ISensors` | `android.hardware.sensors@2.0-multihal.xml` |
| `android.hardware.keymaster` | hidl | 4.0 | `IKeymasterDevice` | `manifest.xml` |
| `android.hardware.gatekeeper` | hidl | 1.0 | `IGatekeeper` | `manifest.xml` |
| `android.hardware.radio` | hidl | 1.5 | `IRadio` `/slot1`, `/slot2` | `vendor.samsung.hardware.radio_manifest_2_30.xml` |
| `android.hardware.radio` | hidl | 1.2 | `ISap` `/slot1`, `/slot2` | same |
| `android.hardware.radio.config` | hidl | 1.1 | `IRadioConfig` | same |
| `android.hardware.bluetooth` | hidl | 1.0 | `IBluetoothHci` | `manifest.xml` |
| `android.hardware.wifi` | hidl | 1.4 | `IWifi` | `android.hardware.wifi@1.0-service.xml` |
| `android.hardware.wifi.hostapd` | hidl | 1.2 | `IHostapd` | `android.hardware.wifi.hostapd.xml` |
| `android.hardware.wifi.supplicant` | hidl | 1.3 | `ISupplicant` | `manifest.xml` |
| `android.hardware.power` | **aidl** | — | `IPower/default` | `power-samsung.xml` |
| `android.hardware.thermal` | hidl | 1.0 and 2.0 | `IThermal` | `vendor.samsung.hardware.thermal@1.0-manifest.xml` |
| `android.hardware.vibrator` | **aidl** | — | `IVibrator/default` | `vendor.samsung.hardware.vibrator-default.xml` |
| `vendor.samsung.hardware.vibrator` | hidl | 2.2 | `ISehVibrator` | `manifest.xml` |
| `android.hardware.light` | **aidl** | — | `ILights/default` | `lights-default-sec.xml` |
| `android.hardware.memtrack` | hidl | 1.0 | `IMemtrack` | `manifest.xml` |
| `android.hardware.health` | hidl | 2.0 and 2.1 | `IHealth` | `manifest.xml` + `android.hardware.health@2.1-samsung.xml` |
| `android.hardware.usb` | hidl | 1.3 | `IUsb` | `android.hardware.usb@1.3-service.coral.xml` |
| `android.hardware.drm` | hidl | 1.0, 1.3 | `IDrmFactory`, `ICryptoFactory` | `manifest.xml` + 2 fragments |
| `android.hardware.cas` | hidl | 1.2 | `IMediaCasService` | `android.hardware.cas@1.2-service-lazy.xml` |
| `android.hardware.soundtrigger` | hidl | 2.0 | `ISoundTriggerHw` | `manifest.xml` |

## 2. HAL by HAL: does the HIDL of the vendor pass?

The matrix file is
`hardware/interfaces/compatibility_matrices/compatibility_matrix.7.xml`.

| HAL | Matrix line | Verdict |
|---|---|---|
| audio | `:10-13` hidl 6.0 and 7.0-1 | accepted |
| camera.provider | `:176-178` hidl 2.4-7 | accepted |
| sensors | `:632-635` hidl 1.0, 2.0-1 | accepted |
| keymaster | `:370-373` hidl 3.0, 4.0-1 | accepted |
| gatekeeper | `:242-244` hidl 1.0 | accepted |
| radio | `:506-560` aidl; `:574-581` hidl `ISap` 1.2 only | HIDL `IRadio` removed |
| bluetooth | `:136-138` hidl 1.0-1 | accepted |
| wifi | `:768-770` hidl 1.3-6 | accepted by AOSP |
| power | `:491-493` aidl only | HIDL removed |
| thermal | `:673-675` hidl 2.0 only | accepted |
| vibrator | `:736-746` aidl only | HIDL removed |
| light | `:405-411` aidl only | HIDL removed |
| memtrack | `:444-450` aidl only | HIDL removed |
| health | `:315-321` aidl only | HIDL removed from the matrix |
| usb | `:713-715` hidl 1.0-3 | accepted |
| drm | `:223-225` hidl 1.3-4 | accepted |
| cas | `:192-194` hidl 1.1-2 | accepted |
| soundtrigger | `:641-643` hidl 2.3 | the vendor serves 2.0 |

## 3. Wi-Fi: the native part is AIDL, the Java service keeps HIDL

### 3.1 Native Wi-Fi in the APEX

`com.android.wifi.apex`, 53 755 904 B, ext4 load of 53 563 392 B. `/lib64`:

| File | Bytes |
|---|---:|
| `android.hardware.wifi.common-V2-ndk.so` | 51 584 |
| `android.hardware.wifi.supplicant-V5-ndk.so` | 681 544 |
| `android.system.wifi.mainline_supplicant-ndk.so` | 218 456 |
| `libservice-wifi-jni.so` | 35 376 |
| `libvivowifi-service.so` | 763 496 |

`/bin/wpa_supplicant_mainline`: 3 603 568 B. No `wifi@1.x.so`. Symbols
`aidl7android8hardware4wifi…supplicant` in the library and the daemon. The
**native part** is therefore AIDL only.

### 3.2 The Java part still has both paths

`/javalib` of the APEX:

| File | Bytes |
|---|---:|
| `vivo-service-wifi.jar` | 22 405 720 |
| `service-wifi.jar` | 6 521 401 |
| `framework-wifi.jar` | 1 731 865 |

`service-wifi.jar` holds `classes.dex` (6 517 844 B). Classes read in the dex:

| HIDL class | AIDL class |
|---|---|
| `WifiHalHidlImpl` | `HostapdHalAidlImpl` |
| `WifiChipHidlImpl` | `SupplicantStaIfaceHalAidlMainlineImpl` |
| `WifiStaIfaceHidlImpl` | `SupplicantStaIfaceHalAidlVendorImpl` |
| `WifiApIfaceHidlImpl` | `SupplicantStaIfaceHalAidlBase` |
| `WifiNanIfaceHidlImpl` | |
| `WifiRttControllerHidlImpl` | |
| `HostapdHalHidlImpl` | |
| `SupplicantStaIfaceHalHidlImpl` | |

Strings of the same dex, which show the choice at run time:

```
HIDL service available for the Wifi Vendor HAL.
AIDL service available for the Wifi Vendor HAL.
No HIDL or AIDL service available for the Wifi Vendor HAL.
No HIDL or AIDL service available for SupplicantStaIfaceHal.
No HIDL or AIDL service available for hostapd.
Got zero HIDL supplicant ifaces. Stopping supplicant HIDL startup.
HIDL service declared: 
AIDL service declared: 
```

The dex also holds the descriptors `android/hardware/wifi/V1_0` to `V1_6`.
`/system/framework` holds `android.hidl.base-V1.0-java.jar` (12 906 B) and
`android.hidl.manager-V1.0-java.jar` (29 978 B), and **no**
`android.hardware.wifi-V1_4-java.jar`: the Java stubs of `IWifi` are therefore
in the service itself.

### 3.3 Conditions for the HIDL fallback

1. The HIDL service of the vendor starts: `android.hardware.wifi@1.4-service`
   must run as a `vendor` daemon, and `hwservicemanager` must register it.
2. The served version must fall in the accepted range: 1.3 to 6 according to `cm7.xml:768-770`; the vendor serves 1.4.
3. SELinux must let the system Wi-Fi service domain reach `hal_wifi_default`. The shipped `vendor_hwservice_contexts` come from Samsung, and the vivo policy knows `hal_wifi`. This is plausible but unchecked.
4. The supplicant must be the right one. Vivo starts its own
   `wpa_supplicant_mainline` in AIDL; for HIDL, the binary of the vendor
   `android.hardware.wifi.supplicant@1.3-service` must serve. Two supplicants on
   the same chip is the real risk: the code warns "Got zero HIDL supplicant
   ifaces. Stopping supplicant HIDL startup".
5. The hostapd HIDL 1.2 must serve for tethering, distinct from the client
   Wi-Fi.

The binding code exists and logs the HIDL case explicitly. This is plausible, not proven.

## 4. Bluetooth, extracted and measured

`com.android.bt.apex`, 41 205 760 B, load of 41 005 056 B. Folders `app/`,
`etc/`, `javalib/`, `lib64/`. No `bin/`.

| File `/lib64` | Bytes |
|---|---:|
| `libbluetooth_jni.so` | 17 327 448 |
| `libaudioprocess.so` | 829 408 |
| `libopus_osmo.so` | 526 952 |
| `libleaudio_proprietary.so` | 417 160 |
| `liblc3.so` | 162 112 |
| `libbmr.so` | 152 752 |

No `bluetooth@1.x.so`, but **54 strings `HIDL::IBluetoothHci`** in
`libbluetooth_jni.so` (`initialize::client`, `initialize::passthrough`,
`close::server`, `getHashChain::passthrough`). The stubs are linked statically.
The stack also names `bluetooth.audio@2.0` and `@2.1`, which match the 2.1
fragments of the shipped vendor.

## 5. Telephony and mobile data

`com.android.telephonycore.apex`, 4 296 704 B, holds `etc/`, `javalib/`,
`priv-app/` only: no `lib64/`, no `bin/`.

In `/system/lib64`: `radio@1.5.so` (1 428 288), `radio@1.6.so` (1 656 496),
`radio.config@1.1.so` (235 440), and `android.hardware.radio-V5-ndk.so`
(51 408, common AIDL types). In `/system/framework`: `telephony-common.jar`
7 123 533 B — **not read**.

The AOSP matrix level 7 requires the AIDL `radio.network`, `radio.data`,
`radio.sim`, `radio.messaging`, `radio.config`, `radio.modem`
(`cm7.xml:506-560`) and keeps `ISap` only in HIDL (`:574-581`). The shipped vendor declares none of those AIDL services.

Mobile data does **not** use the Wi-Fi path. It uses the RIL, and therefore `android.hardware.radio`. The two paths are independent. If Wi-Fi fails **and** the AIDL RIL is missing, the phone has **no Internet access** over Wi-Fi or mobile data. [`TELEPHONIE.md`](TELEPHONIE.md) gives the current telephony analysis and corrects sections 5 and 7 of this page.

## 6. The `y2s` reference and Wi-Fi

Searches on XDA, Telegram, download sites, YouTube and TikTok found the following.

- **No XDA thread** for that OriginOS 7 S20/S20+ port. The S20 threads found
  cover other ROMs (ColorOS 16, ExtremeROM).
- **No YouTube video** of that author on that port.
- **No readable Telegram message**: the author writes "put in my tg ports" but
  does not publish the name of the channel. `t.me/redminote11tech` is a Russian
  channel out of scope.
- The only statements of the author are TikTok captions
  ([@redminote11.tech](https://www.tiktok.com/@redminote11.tech)):
  "OriginOS 7 ported for s20+ / Y2S, put in my tg ports" and "yes the
  ultrasonic fingerprint works". **Wi-Fi is never named**, neither good nor bad.
  The TikTok comments are behind a login.

So the reference **proves nothing about the Wi-Fi**. A ROM that boots with the
screen is not a ROM whose Wi-Fi works. The only indirect clue is the ColorOS 16
port of the same model, from another author, which lists "Wifi" and "Mobile
data" as working — different ROM and author, so not transposable.

## 7. Verdict

**Wi-Fi: uncertain.** The vivo Java service keeps the HIDL classes and the string "HIDL service available for the Wifi Vendor HAL". The Android 17 matrix requires HIDL Wi-Fi 1.3-6, and the shipped vendor serves 1.4. Unmeasured: whether the vendor service starts, whether SELinux permits it, and whether the HIDL supplicant takes over from the vivo supplicant.

**Mobile data: unlikely.** The Android 17 RIL waits for AIDL; the shipped vendor offers HIDL `IRadio@1.5` only.

If both fail, the phone has **no Internet access**. It remains an offline device; camera, screen and emergency call depend on their own stacks and the modem.

**Bluetooth: supported by the files.** The stack contains 54 `HIDL::IBluetoothHci` symbols and uses version 1.0, the same as the vendor. Runtime behavior is unmeasured.

**Other HALs:** audio 6.0, camera 2.6/3.x, sensors 2.0-2.1, keymaster 4.0, gatekeeper 1.0 and drm 1.3-1.4 have the matrix entry and client present. HIDL `memtrack@1.0` and `soundtrigger@2.0` are not served. `usb@1.3`, `cas@1.2`, `thermal@2.0` and `ISehCameraProvider@4.0` are uncertain.

## 8. Unchecked points

- Nothing was observed at run time. All other findings are read from files.
- The `classes.dex` of `service-wifi.jar` was not decompiled. Only strings and class names were read, not the exact condition of the AIDL/HIDL choice.
- The vivo SELinux policy for `hal_wifi`: not read.
- `telephony-common.jar` (7 123 533 B): not extracted, so the vivo RIL is not
  measured.
- The compatibility matrix of vivo (`compatibility_matrix.7.xml`, 103 664 B):
  extraction failed.
- The Telegram channel of the author: unknown name, so his opinion on the Wi-Fi
  stays out of reach.
