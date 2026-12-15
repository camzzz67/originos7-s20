# hw/ims: network, data and calls for the OriginOS 7 port

Everything here was prepared **without the phone**. Nothing is injected into the zip: wiring belongs to `ci/`, outside this folder. This folder contains files ready for injection into an extracted tree, plus diagnostic tools.

Read [../../docs/NETWORK.md](../../docs/NETWORK.md) first. It explains what the vivo framework expects, what the Samsung vendor provides, and what breaks.

Each expected value comes from AOSP, LineageOS or vendor files. Each step states the proof required on the device.

## Contents

| Path | Purpose | Ready to inject |
|---|---|---|
| `props/10-ims-port.prop` | radio properties; none is active | yes, but enable one by one after proof |
| `vintf/device_manifest_radio.xml` | what the vendor must declare; reference for checking | no; reference only |
| `vintf/framework_compatibility_matrix_radio.xml` | HIDL fragment to add to the vivo system matrix | yes |
| `vintf/patch_fcm_radio.py` | removes AIDL radio requirements from the matrix, adds HIDL | yes; dry run by default |
| `sepolicy/radio_vendor.te` | SELinux rules for the radio client | no; add after an `avc: denied` |
| `sepolicy/file_contexts.add` | contexts for added files | yes, if paths differ |
| `carrierconfig/` | `CarrierConfig` overlay for Orange, SFR, Bouygues, Free | yes; compile as RRO |
| `apns/apns-conf-fr.xml` | APNs for the four operators | yes, after checking on the device |
| `compat/README.md` | plan for the `sehradiomanager` service (Samsung extensions) | no; compiled outside the repository |
| `probe.sh` | collects radio state in `probe-report/` | yes; requires a device |
| `inject/inject.sh` | injects the kit into an extracted tree | yes; dry run by default |
| `test-plan.md` | numbered control plan with decisions | yes |

## Wiring (for the owner of `ci/`)

The zip does not read this folder. To make the content active:

1. **Properties.** Add the active lines of `props/10-ims-port.prop` to the vendor properties file the build already writes. None is active today; this is intentional.
2. **VINTF matrix.** Run `vintf/patch_fcm_radio.py` on `out/system/etc/vintf/compatibility_matrix.xml`. Without this step, the framework requires an AIDL radio HAL that this vendor does not have.
3. **CarrierConfig overlay.** Compile `carrierconfig/` as an RRO signed with the platform key, and preinstall it in `product/overlay/`. Read the target package on the vivo image: it may be `com.android.carrierconfig` or another name.
4. **APNs.** Compare `apns/apns-conf-fr.xml` with the vivo `apns-conf.xml`, then replace or extend it. Do not replace blindly: the vivo file may contain APNs for other countries useful for roaming.
5. **SELinux.** Compile `sepolicy/radio_vendor.te` into vendor policy only if an `avc: denied` requires it. A `.te` copied into an image does nothing.

## Limits

- It does not write an AIDL-to-HIDL bridge. That is a C++ project, not a file.
- It does not provide an IMS stack. VoLTE remains out of reach without one.
- It measures nothing. Each expected value comes from AOSP, LineageOS or the Samsung vendor, never from this device.
