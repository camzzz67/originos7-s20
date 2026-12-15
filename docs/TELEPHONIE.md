# Telephony under Android 17: HIDL or AIDL?

The Samsung vendor declares `IRadio` in HIDL 1.5 only. The question is whether the vivo Android 17 system accepts that path or requires AIDL. Without telephony, the port has no calls, no SMS and no mobile data.

**Answer: telephony can work.** Android 17 keeps the HIDL path in its RIL. The evidence is the AOSP code, the vivo jar and the symbols of its libraries.

This page corrects [`HAL-HIDL-ET-AIDL.md`](HAL-HIDL-ET-AIDL.md) §5 and §7: the compatibility matrix requires AIDL, but the runtime code tries HIDL first.

## 1. The jar, extracted and measured

`/system/framework/telephony-common.jar` of the `PD2609` payload:

| Property | Value |
|---|---|
| size | 7 123 533 B |
| on disk in the EROFS image | 4 177 920 B (compression 58.65 %) |
| nid | 234697600 |
| data blocks at offset | 7 353 380 864 |
| content | `META-INF/MANIFEST.MF`, `classes.dex` of 6 714 756 B, and the numbering files `com/android/internal/telephony/phonenumbers/carrier/data/*` |

Extraction: a sparse image of 9 488 829 479 B filled with the useful ranges only (metadata block at offset 7 510 323 200, data at 7 353 380 864), then `fsck.erofs` 1.9.4 `--nid=234697600`. One dex only.

## 2. Classes and strings in the dex

Classes in `classes.dex`:

| Descriptor | Occurrences |
|---|---:|
| `com/android/internal/telephony/RIL` | 2 (+175 `RIL$…` inner classes) |
| `com/android/internal/telephony/RadioIndication` | 1 (+2 inner) |
| `com/android/internal/telephony/RadioResponse` | 1 (+3 inner) |
| `com/android/internal/telephony/HalVersion` | 1 |

HIDL interfaces called:

| Descriptor | Occurrences |
|---|---:|
| `android/hardware/radio/V1_6/IRadio` | 3 |
| `android/hardware/radio/V1_5/IRadio` | 1 |
| `android/hardware/radio/V1_4/IRadio` | 1 |

HIDL types are present too, for example `V1_5/RegStateResult`, `V1_6/CellInfo`, `V1_6/QosSession` and `V1_6/SlicingConfig`.

AIDL interfaces present for comparison: `radio/data/IRadioData`, `radio/config/IRadioConfig`, `radio/messaging/IRadioMessaging`, `radio/ims/IRadioIms`, with their `…Indication` and `…Response` types.

Version constants: `RADIO_HAL_VERSION_1_4`, `1_5`, `1_6`, `2_0`.

Log strings in the dex:

```
getRadioProxy
IRadio <1.4 is no longer supported.
getRadioProxy: mRadioProxy for 
getRadioProxy: set mRadioProxy for 
```

`IRadio <1.4 is no longer supported.` is the exact sentence of the Android 17 RIL. The code reaches it after trying HIDL 1.6, 1.5 and 1.4.

## 3. AOSP code, line by line

`frameworks/opt/telephony/src/java/com/android/internal/telephony/RIL.java`, branch `main`, 6 393 lines:

```java
728        mRadioProxy = android.hardware.radio.V1_6.IRadio.getService(
729                HIDL_SERVICE_NAME[mPhoneId], true);
730        mHalVersion.put(HAL_SERVICE_RADIO, RADIO_HAL_VERSION_1_6);
...
736            mRadioProxy = android.hardware.radio.V1_5.IRadio.getService(
737                    HIDL_SERVICE_NAME[mPhoneId], true);
738            mHalVersion.put(HAL_SERVICE_RADIO, RADIO_HAL_VERSION_1_5);
...
745            mRadioProxy = android.hardware.radio.V1_4.IRadio.getService(
746                    HIDL_SERVICE_NAME[mPhoneId], true);
747            mHalVersion.put(HAL_SERVICE_RADIO, RADIO_HAL_VERSION_1_4);
...
753        if (mRadioProxy == null) {
754            riljLoge("IRadio <1.4 is no longer supported.");
```

The HIDL import remains at the top of the file:

```java
35  import android.hardware.radio.V1_0.IRadio;
```

AIDL is used only when the version reaches 2.0:

```java
708        if (mHalVersion.containsKey(HAL_SERVICE_RADIO)
709                && mHalVersion.get(HAL_SERVICE_RADIO).greaterOrEqual(RADIO_HAL_VERSION_2_0)) {
710            return null;
```

AIDL services by function (`android.hardware.radio.data.IRadioData` at `:854`, `radio.network.IRadioNetwork` at `:899`, etc.) are searched only after that. With `IRadio@1.5`, `mHalVersion` is 1.5, so the RIL uses the HIDL proxy and its HIDL `RadioIndication`/`RadioResponse` at `:1161-1162`.

## 4. Libraries of the vivo system

| File | Bytes | Role |
|---|---:|---|
| `android.hardware.radio@1.5.so` | 1 428 288 | HIDL client |
| `android.hardware.radio@1.6.so` | 1 656 496 | HIDL client |
| `android.hardware.radio.config@1.1.so` | 235 440 | HIDL client |
| `android.hardware.radio-V5-ndk.so` | 51 408 | AIDL types only |

`android.hardware.radio-V5-ndk.so` contains the strings `android.hardware.radio`, `android.hardware.radio.RadioConst`, `android.hardware.radio.RadioResponseInfo`, `android.hardware.radio.RadioResponseInfoModem` and `android8hardware5radio`. It contains no `IRadioNetwork`, `IRadioData` or `IRadioConfig`. It is a common-types library, not a client; the client is the Java jar.

## 5. What the vivo system declares in VINTF

`/system/etc/vintf/manifest.xml`: 2 718 B, `<manifest version="9.0" type="framework">`, 13 `<hal>` entries and 14 fragments in `manifest/`. No `android.hardware.radio` entry appears in the file or its fragments. The entries present are `android.frameworks.sensorservice`, `android.hidl.memory`, `android.system.net.netd`, `android.system.wifi.keystore`, `netutils-wrapper`, and the camera services `vendor.vivo.hardware.camera.*`.

This is normal: a `framework` manifest lists what the system provides. The radio is a device-side HAL declared by the vendor manifest. The Samsung vendor declares it (`IRadio/slot1`, `IRadio/slot2`, `ISap/slot1`, `ISap/slot2`, `IRadioConfig`). The framework requirements are in its compatibility matrix, not in this file.

## 6. Verdict and conditions

Telephony can work with the HIDL vendor `IRadio@1.5` / `ISap@1.2` / `IRadioConfig@1.1`.

Three proofs:

- The vivo RIL contains `V1_4/IRadio`, `V1_5/IRadio`, `V1_6/IRadio` and the sentence `IRadio <1.4 is no longer supported.`.
- The AOSP 17 RIL calls `V1_6`, then `V1_5`, then `V1_4` in HIDL before any AIDL (`RIL.java:728-754`).
- The vivo system keeps the HIDL clients `radio@1.5.so` (1 428 288 B) and `radio@1.6.so` (1 656 496 B).

Conditions:

| Condition | State |
|---|---|
| the vendor daemon `android.hardware.radio@1.5-service` starts and serves `IRadio/slot1` and `/slot2` | to check at boot |
| `IRadioConfig@1.1` and `ISap@1.2` serve too | declared in the manifest |
| `ro.radio.noril=no` in the vendor | measured: `vendor/build.prop:104` |
| SELinux lets the `rild`/`phone` domain reach `hal_radio` | the `vendor_hwservice_contexts` come from Samsung; the vivo policy knows `hal_radio`; not checked |
| the level 7 matrix also requires AIDL `radio.network`, `radio.data`, `radio.sim` | absent here: `checkvintf` can report a gap, but the RIL picks HIDL at run time |

The last point is the main reservation. A VINTF check at boot can log a missing mandatory HAL. It does not stop the RIL from binding the HIDL, because version 1.5 is below 2.0.

## 7. What is not checked

- The HIDL binding is not observed at run time; it is deduced from code and files.
- The dex is not decompiled. The descriptors and strings were read, not the exact condition that selects the version.
- The vivo SELinux policy for `hal_radio` was not read.
- Extraction failed for the vivo compatibility matrix (`compatibility_matrix.7.xml`, 103 664 B).
- `checkvintf` was not run on this pair.
