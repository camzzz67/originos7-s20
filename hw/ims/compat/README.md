# Compatibility package: `sehradiomanager`

This folder describes the only known bridge between a non-Samsung framework and the Samsung RIL. It is not a file to copy: it is a service to compile outside this repository.

## Problem it solves

The Samsung vendor exposes two layers:

- `android.hardware.radio@1.4/1.5::IRadio`, the standard HAL;
- `vendor.samsung.hardware.radio@2.x::ISehRadio`, `...bridge@2.0::ISehBridge`, `...channel@2.0::ISehChannel` (instances `imsd`, `epdgd`), the extensions.

AOSP never calls the extensions. Basic telephony can work, but detailed signal bars, the LTE+/5G icon, IMS state and some Samsung functions are missing. LineageOS fixed this with `sehradiomanager`, in `hardware/samsung/ril/sehradiomanager` (`LineageOS/android_hardware_samsung`).

## What it does

`sehradiomanager` is a vendor service that speaks `ISehRadio` and exposes to the framework what the standard HAL does not provide: signal state per technology, LTE+/5G indicator, extended SIM information. It exists in HIDL and AIDL variants.

## Why it probably is not enough here

LineageOS also patches `frameworks/opt/telephony` (TrebleDroid base) so telephony queries `sehradiomanager`. Those patches are not in OriginOS, and the vivo framework cannot be rebuilt in this project.

| Scenario | Expected result |
|---|---|
| Standard HAL bound, extensions ignored | data, SMS and CS calls possible; icons and IMS state degraded |
| `sehradiomanager` copied without a framework patch | no visible change: nothing queries it |
| `sehradiomanager` plus telephony patches | what LineageOS gets, but the vivo framework must be rebuilt |

Conclusion: **do not start here.** First verify that the standard HAL binds (step A of `docs/NETWORK.md`). This package matters only when data already works and the indicators are missing.

## Build plan, if needed

1. Use a LineageOS 24 tree for `x1s` (same base as the target vendor).
2. Check the exact module name in `hardware/samsung/ril/sehradiomanager/Android.bp`: it may be `sehradiomanager`, `sehradiomanager.hidl` or `sehradiomanager.aidl`.
3. Build: `m <module name>`.
4. Copy into the extracted vendor:
   - the binary into `/vendor/bin/hw/`;
   - its `.rc` file into `/vendor/etc/init/`;
   - its manifest fragment into `/vendor/etc/vintf/manifest/`.
5. Add the matching SELinux rules after an `avc: denied`.
6. Test: `lshal | grep -i sehradio`, then `dumpsys telephony.registry`.

## Not provided

- No binary: it depends on the key and policy of the LineageOS build.
- No patch for the vivo framework: it cannot be rebuilt here.
- No guarantee: the service has never run on this port.
