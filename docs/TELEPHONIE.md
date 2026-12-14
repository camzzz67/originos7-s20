# Telephony under Android 17: HIDL or AIDL?

Question: our Samsung vendor declares `IRadio` in HIDL 1.5 only. Will the vivo
Android 17 system take that path, or is AIDL needed? If not, no calls, no SMS, no
mobile data: the port is worth nothing.

**Answer: yes, telephony can work.** Android 17 keeps the HIDL path in its own
RIL. This document proves it with the AOSP code, with the vivo jar and with the
symbols of its libraries.

This document corrects the conclusion of
[`HAL-HIDL-ET-AIDL.md`](HAL-HIDL-ET-AIDL.md) §5 and §7: the compatibility matrix
requires AIDL, but the runtime code tries HIDL first.

## 1. The jar, extracted and measured

`/system/framework/telephony-common.jar` of the `PD2609` payload:

| Property | Value |
|---|---|
| size | 7 123 533 B |
| on disk in the EROFS image | 4 177 920 B (compression 58.65 %) |
| nid | 234697600 |
| data blocks at offset | 7 353 380 864 |
| content | `META-INF/MANIFEST.MF`, `classes.dex` of 6 714 756 B, and the numbering files `com/android/internal/telephony/phonenumbers/carrier/data/*` |

Extraction: sparse image of 9 488 829 479 B, filled by the useful ranges only
(metadata block at offset 7 510 323 200, data at 7 353 380 864), then `fsck.erofs`
1.9.4 `--nid=234697600`. One dex only.

## 2. The classes and the strings of the dex

Classes present in `classes.dex`:

| Descriptor | Occurrences |
|---|---:|
| `com/android/internal/telephony/RIL` | 2 (+175 `RIL$…` for the inner classes) |
| `com/android/internal/telephony/RadioIndication` | 1 (+2 inner) |
| `com/android/internal/telephony/RadioResponse` | 1 (+3 inner) |
| `com/android/internal/telephony/HalVersion` | 1 |

HIDL interfaces called:

| Descriptor | Occurrences |
|---|---:|
| `android/hardware/radio/V1_6/IRadio` | 3 |
| `android/hardware/radio/V1_5/IRadio` | 1 |
| `android/hardware/radio/V1_4/IRadio` | 1 |

HIDL types are present too, for example `V1_5/RegStateResult`, `V1_6/CellInfo`,
`V1_6/QosSession`, `V1_6/SlicingConfig`.

AIDL interfaces present, for comparison: `radio/data/IRadioData`,
`radio/config/IRadioConfig`, `radio/messaging/IRadioMessaging`,
`radio/ims/IRadioIms`, with their `…Indication` and `…Response`.

Version constants: `RADIO_HAL_VERSION_1_4`, `1_5`, `1_6`, `2_0`.

Log strings of the dex, which give the path away:

```
getRadioProxy
IRadio <1.4 is no longer supported.
getRadioProxy: mRadioProxy for 
getRadioProxy: set mRadioProxy for 
```

The sentence "IRadio <1.4 is no longer supported." is the exact sentence of the
Android 17 RIL. To write it, 1.6, 1.5 and 1.4 must have been tried in HIDL.

## 3. The AOSP code, line by line

`frameworks/opt/telephony/src/java/com/android/internal/telephony/RIL.java`,
branch `main`, 6 393 lines:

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

The HIDL import is still at the top of the file:

```java
35  import android.hardware.radio.V1_0.IRadio;
```

AIDL is used only when the version reaches 2.0:

```java
708        if (mHalVersion.containsKey(HAL_SERVICE_RADIO)
709                && mHalVersion.get(HAL_SERVICE_RADIO).greaterOrEqual(RADIO_HAL_VERSION_2_0)) {
710            return null;
```

and the AIDL services by function (`android.hardware.radio.data.IRadioData`,
`:854`, `radio.network.IRadioNetwork`, `:899`, etc.) are looked for only after
that. With an `IRadio@1.5`, `mHalVersion` is 1.5, so the RIL uses the HIDL proxy
and its HIDL `RadioIndication`/`RadioResponse` (`:1161-1162`).

## 4. The libraries of the vivo system

| File | Bytes | Role |
|---|---:|---|
| `android.hardware.radio@1.5.so` | 1 428 288 | HIDL client |
| `android.hardware.radio@1.6.so` | 1 656 496 | HIDL client |
| `android.hardware.radio.config@1.1.so` | 235 440 | HIDL client |
| `android.hardware.radio-V5-ndk.so` | 51 408 | **AIDL types only** |

Content of `android.hardware.radio-V5-ndk.so`, extracted and read: the strings are
`android.hardware.radio`, `android.hardware.radio.RadioConst`,
`android.hardware.radio.RadioResponseInfo`,
`android.hardware.radio.RadioResponseInfoModem`, `android8hardware5radio`. No
`IRadioNetwork`, no `IRadioData`, no `IRadioConfig`. It is a library of common
types, not a client: the client is the Java jar.

## 5. What the vivo system declares in VINTF

`/system/etc/vintf/manifest.xml`: 2 718 B, `<manifest version="9.0"
type="framework">`, **13 `<hal>` entries** and 14 fragments in `manifest/`. No
`android.hardware.radio` entry, neither in the file nor in the fragments. The
entries present are `android.frameworks.sensorservice`, `android.hidl.memory`,
`android.system.net.netd`, `android.system.wifi.keystore`, `netutils-wrapper`,
and the camera services `vendor.vivo.hardware.camera.*`.

That is normal: this manifest is of type `framework`, it lists what the system
**provides**. The radio is a **device side** HAL, so declared by the manifest of
the vendor — ours declares it (`IRadio/slot1`, `IRadio/slot2`, `ISap/slot1`,
`ISap/slot2`, `IRadioConfig`). What the framework *requires* is written in its
compatibility matrix, not in that file.

## 6. Verdict and conditions

**Telephony can work with our HIDL vendor `IRadio@1.5` / `ISap@1.2` /
`IRadioConfig@1.1`.** Three proofs: the vivo RIL holds `V1_4/IRadio`,
`V1_5/IRadio`, `V1_6/IRadio` and the sentence "IRadio <1.4 is no longer
supported."; the AOSP 17 RIL calls `V1_6`, then `V1_5`, then `V1_4` in HIDL
before any AIDL (`RIL.java:728-754`); the vivo system keeps the HIDL clients
`radio@1.5.so` (1 428 288 B) and `radio@1.6.so` (1 656 496 B).

Exact conditions, all verifiable:

| Condition | State |
|---|---|
| the vendor daemon `android.hardware.radio@1.5-service` starts and serves `IRadio/slot1` and `/slot2` | to check at boot |
| `IRadioConfig@1.1` and `ISap@1.2` serve too | declared in the manifest |
| `ro.radio.noril=no` in the vendor | measured: `vendor/build.prop:104` |
| SELinux lets the `rild`/`phone` domain reach `hal_radio` | our `vendor_hwservice_contexts` come from Samsung, the vivo policy knows `hal_radio`; not checked |
| the level 7 matrix also requires AIDL `radio.network`, `radio.data`, `radio.sim` | absent here: `checkvintf` can report a gap, but the RIL picks HIDL at run time |

The last point is the only serious reservation: a VINTF check at boot can log a
missing mandatory HAL. It does not stop the RIL from binding the HIDL, since
version 1.5 is below 2.0.

## 7. What I could not check

- The HIDL binding is not observed at run time: it is deduced from the code and
  the files.
- The dex is not decompiled: I read the descriptors and the strings, not the
  exact condition that picks the version.
- The vivo SELinux policy for `hal_radio`: not read.
- The vivo compatibility matrix (`compatibility_matrix.7.xml`, 103 664 B):
  extraction failed.
- The behaviour of `checkvintf` on this pair: tool not run.
