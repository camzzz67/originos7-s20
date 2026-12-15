# Network, data and calls

Status on 2026-12-12. This page separates facts documented by a source or AOSP code, probable behaviour, and points to check on the device. No claim here is a measured device result.

Related files: [`hw/ims/`](../hw/ims/README.md) for the radio, VINTF and IMS; [`hw/network/`](../hw/network/README.md) for APNs and the first-boot data check.

## 1. Summary

| Point | Assessment | Reason |
|---|---|---|
| Data and SMS on 4G | probable | The Android 17 framework keeps the HIDL `IRadio` 1.4/1.5 fallback, and the Samsung vendor exposes that interface. Two obstacles remain: the VINTF entry and the APN configuration. |
| Circuit-switched (CS) calls | probable on 3G | CS calls use the same RIL. In France, 2G is shut down and 3G is planned to stay until 2028-2029. |
| VoLTE | hard, probably unavailable | Three conditions must hold at once; two are missing: an IMS stack bound to the framework, and modem/operator support. |
| VoWiFi | unlikely as it stands | Same IMS stack, plus the operator ePDG profile. |
| IMEI | probable | The IMEI is in the modem and `/efs`, not in `system`. The RIL reads it, not the framework. |

The main uncertainty is the content of the ArtisanROM `vendor`. Two cases change the method:

- One UI 5 / Android 13 type vendor: HIDL radio `android.hardware.radio@1.4` or `@1.5`, plus the Samsung extensions.
- Vendor rebuilt with A556B blobs (as LineageOS 23/24 for `x1s`): AIDL radio `android.hardware.radio.*-V1-ndk` at version 1 or 2.

The command `lshal | grep radio` settles this before any change (§7).

## 2. IMS work, files and gaps

`hw/ims/` prepares the radio side. No item is measured on the phone.

| Item | File | State |
|---|---|---|
| Full device diagnosis | `hw/ims/probe.sh` | ready, never run |
| VINTF matrix: drop the AIDL requirement, accept HIDL | `hw/ims/vintf/` | ready |
| Candidate radio properties | `hw/ims/props/10-ims-port.prop` | none active |
| French `CarrierConfig` override | `hw/ims/carrierconfig/` | written, not compiled |
| French APNs, data only | `hw/ims/apns/apns-conf-fr.xml` | incomplete, replaced by `hw/network/apns/` |
| Numbered test plan | `hw/ims/test-plan.md` | ready |
| Plan for the `sehradiomanager` service | `hw/ims/compat/README.md` | plan only |
| Radio wiring in the boot kit | `hw/boot/04-radio-ims.sh` | simulation by default |

`hw/network/` adds:

1. Complete APNs, including MMS, present before the first boot. The old file held data only, kept MMS commented out and was copied by hand.
2. One check after boot. `check-data.sh` reports whether the SIM is seen, the network attached, data enabled, the APN present, the IP up and the internet reachable, with a cause and an action for each failure.
3. The list of what depends on Samsung (§6.3).

Missing items that no configuration file can supply:

| Missing item | Why | Consequence |
|---|---|---|
| Binding of the `ImsService` to the framework | the `config_ims_mmtel_package` resource is in `Telephony.apk`; the vivo package name is read on the phone | no IMS stack is called |
| A usable IMS stack | the Samsung stack is Samsung-signed and uses Samsung APIs; the vivo stack expects a vivo vendor | no VoLTE |
| Compiled `sehradiomanager` | it compiles in a LineageOS tree, not here | degraded 5G / LTE+ icons |
| Proof that the vivo framework keeps the HIDL client | AOSP `RIL.java` keeps it; a fork may have removed it | if removed, data does not start |

## 3. What data needs

The framework talks to a radio HAL, not to the modem. APN, operator and SMS all go through that HAL.

### 3.1 Radio HAL

| Element | What the Android 17 framework expects | In the Samsung `x1s` vendor | Gap |
|---|---|---|---|
| Main radio | AIDL `android.hardware.radio.{data,messaging,modem,network,sim,voice}` version 3 to 5 for a device at FCM level 202604; `IRadioConfig` 3 to 5 | HIDL `android.hardware.radio@1.4::IRadio/slot1` and `slot2`, or AIDL V1/V2 depending on the vendor base | Version absent or too low. The framework keeps the HIDL 1.6/1.5/1.4 fallback in `RIL.java` (certain, AOSP code), so HIDL can still serve |
| SAP | `android.hardware.radio.sap.ISap/slot1` | `android.hardware.radio@1.2::ISap/slot1` | present in HIDL |
| SIM config | `IRadioConfig/default` | `android.hardware.radio.config@1.1` (HIDL) | present, old version |
| Samsung extensions | none: AOSP does not know them | `vendor.samsung.hardware.radio@2.x::ISehRadio`, `...radio.bridge@2.0::ISehBridge`, `...radio.channel@2.0::ISehChannel` (instances `imsd`, `epdgd`) | ignored by the vivo framework. Consequence: 5G icon, aggregation, IMS state and some Samsung features are lost |

Sources: device manifest `exynos990-common` (LineageOS 19.1), AOSP matrices 8 / 202404 / 202504 / 202604, `frameworks/opt/telephony/RIL.java` (branch `android17-release`).

Android 17 kept the HIDL client. `RIL.java` tries `V1_6`, then `V1_5`, then `V1_4`, and uses AIDL only if the AIDL proxy is present. A HIDL 1.4/1.5 vendor can therefore drive OriginOS telephony in theory. The first blockers are administrative: the vendor VINTF manifest and the vivo system compatibility matrix.

### 3.2 Radio properties

| Property | Role | Present in the Samsung vendor | What vivo expects |
|---|---|---|---|
| `vendor.sec.rild.libpath` | path of `libsec-ril.so`, read by `rild` | yes | nothing: internal to the vendor |
| `vendor.sec.rild.libpath2` | DSDS variant | depends on the model | nothing |
| `ro.vendor.epdg.support` | enables the ePDG channel (VoWiFi) | yes (`true`) | nothing |
| `ro.telephony.sim_slots.count` | number of slots known to the framework | to check | set if the framework sees only one slot |
| `persist.radio.multisim.config` | mono/dual SIM mode | to check | `dsds` only with two SIMs |
| `ro.telephony.default_network` | preferred RAT at boot | to check | set if the phone stays on 2G |
| `persist.dbg.volte_avail_ovr` | forces the VoLTE state (AOSP debug) | no | a test tool, not a fix |

The Samsung vendor does not use `ro.telephony.ril_class`. The RIL is selected through `vendor.sec.rild.libpath` and the `init.*.rc` files; an AOSP `ril_class` does nothing here.

The vivo `build.prop` can set `persist.radio.*` or `ro.telephony.*` properties that override vendor values. Check them with `getprop`.

### 3.3 Operator configuration

| Element | Where | Used by |
|---|---|---|
| APN list | `system/etc/apns-conf.xml`, `product/etc/apns-conf.xml` or the `TelephonyProvider` database | the vivo framework. The vivo file does not necessarily hold French APNs |
| `CarrierConfig` | package `com.android.carrierconfig` (name to read on vivo) + its overrides | the vivo framework. Samsung CSC values are not read |
| Samsung CSC | `/vendor/etc/csc/`, `floating_feature.xml`, `plmn_delta*.bin` | only the Samsung stack (`com.sec.imsservice`, `SecTelephony`) |
| RIL config | `/vendor/etc/init/*ril*.rc`, `secril_config_svc` | `rild`, not the framework |

With a vivo system, French APNs and useful `CarrierConfig` values must come from this project. Samsung CSC still applies on the modem side for bands and profiles.

A missing APN shows as `mDataConnectionState=DISCONNECTED` in `dumpsys telephony.registry`, with `apn not found` in `logcat -b radio`.

### 3.4 Samsung IMS service

The Samsung IMS service is not in the vendor. On One UI it is in the system:

| Package | Location | Role |
|---|---|---|
| `com.sec.imsservice` | `/system/priv-app/imsservice/` | `ImsService` / MmTel implementation, `sharedUserId=android.uid.system`, Samsung signature |
| `com.sec.ims` | `ImsTelephonyService` depending on the model | Samsung IMS telephony |
| `com.sec.sve` | system | video call engine |
| `com.samsung.advp.imssettings` | system | IMS settings |

The vendor provides only the transport: `ISehRadio`, `ISehBridge`, and the `imsd` / `epdgd` channels of `vendor.samsung.hardware.radio.channel@2.0`.

The system here is vivo, so the Samsung IMS service is absent. Copying `imsservice.apk` would not work: it requires the Samsung platform signature, `android.uid.system`, and `com.samsung.android.telephony.*` APIs absent from the vivo framework.

vivo expects its own `ImsService`, whose package name is read on the image with `pm list packages | grep -i ims`. That service is bound to the vivo framework and needs its `CarrierConfig` values and IMS APN. It talks to the RIL through the standard interface or through vivo extensions absent from the Samsung vendor.

### 3.5 French APNs from the first boot

`TelephonyProvider` reads `apns-conf.xml` at the first boot when it creates its database. A file added later is not read again unless the APNs are reset or the database is deleted. The file is therefore prepared for the image.

[`hw/network/apns/apns-fr.xml`](../hw/network/apns/apns-fr.xml) contains 20 blocks for all useful French MNCs, with data and MMS. Values and sources are in [`hw/network/apns/OPERATORS.md`](../hw/network/apns/OPERATORS.md); the single source is the APN list of LineageOS 22.1, `prebuilt/common/etc/apns-conf.xml`.

| Operator | MNC | Data APN | MMS APN | MMS centre |
|---|---|---|---|---|
| Orange | 01 | `orange` | `orange.acte` | `http://mms.orange.fr`, proxy `192.168.10.200:8080` |
| Orange | 02 | `orange.fr` | `orange.acte` | same |
| SFR | 09, 10 | `sl2sfr` | `mmssfr` | `http://mms1`, proxy `10.151.0.1:8080` |
| SFR | 11, 13 | `websfr` | `mmssfr` | same |
| Bouygues | 20 | `mmsbouygtel.com` (data and MMS) | — | `http://mms.bouyguestelecom.fr/mms/wapenc`, proxy `62.201.129.226:8080` |
| Bouygues | 21, 88 | `ebouygtel.com` | `mmsbouygtel.com` | same |
| Free | 15, 16 | `free` | `mmsfree` | `http://mms.free.fr`, no proxy in the source |

Two errors in the first `hw/ims/apns/` version:

- MNC 208-11 and 208-13 use `websfr`, not `sl2sfr`. Using `sl2sfr` on those two MNCs breaks data.
- The Orange MMS proxy is `192.168.10.200`, not `192.168.10.106`.

Setup before building the image:

```sh
bash hw/network/apns/build-apns-conf.sh \
  --base out/product/etc/apns-conf.xml --apply
bash hw/network/apns/build-apns-conf.sh --check out/product/etc/apns-conf.xml
```

The merge removes blocks whose name starts with `FR-`, adds the 20 blocks and keeps the rest: the vivo file carries roaming APNs that a replacement would delete. The script refuses to write if a foreign block changes.

The vivo file may already hold French APNs, producing duplicates for the same MCC/MNC after the merge. The framework uses the APN selected by the user, otherwise the first match, so an old vivo APN can win. Check on the device:

```sh
adb shell content query --uri content://telephony/carriers \
  --projection name:apn:mcc:mnc:type:numeric | grep 208
```

If an unusable vivo APN comes first, disable it in the APN settings or remove its block from the tree file.

If the phone already booted without those APNs:

1. Settings > Network > SIM > APN > menu > **Reset APNs**.
2. Add the APN manually with the table values.
3. As root: `rm /data/user_de/0/com.android.providers.telephony/databases/telephony.db*`, then reboot.

### 3.6 Vendor files the radio needs

Check that these exist in the extracted vendor:

```
/vendor/bin/hw/rild
/vendor/bin/cbd
/vendor/bin/hw/secril_config_svc
/vendor/lib64/libsec-ril.so
/vendor/lib64/libril_sem.so
/vendor/lib64/libsecril-client.so
/vendor/lib64/libsemnativecarrierfeature.so
/vendor/lib64/vendor.samsung.hardware.radio@2.*.so
/vendor/lib64/vendor.samsung.hardware.radio.bridge@2.*.so
/vendor/lib64/vendor.samsung.hardware.radio.channel@2.*.so
/vendor/etc/vintf/manifest/*radio*.xml
/vendor/etc/init/*ril*.rc
/vendor/etc/init/init.baseband.rc
/vendor/etc/plmn_delta*.bin
/vendor/etc/floating_feature.xml
```

An AIDL vendor carries `vendor.samsung.hardware.radio.{data,messaging,sim,network,modem,voice}-V1-ndk.so`.

`rild` exposes the HAL; `libsec-ril.so` holds the Samsung protocol; `libril_sem.so` and `libsecril-client.so` are its dependencies; `plmn_delta*.bin` is the network table; `floating_feature.xml` enables modem features. A missing file appears at the first RIL call as `CANNOT_LOAD_RIL_LIB` or `service not found`, not at boot.

## 4. What breaks and how to diagnose it

| Feature | What breaks | Symptom | Diagnosis |
|---|---|---|---|
| IMEI | nothing normally: the IMEI is in the modem and `/efs`, read by `IRadio.getDeviceIdentity` | `getImei()` returns `null`, "IMEI unknown" in About | `dumpsys telephony.registry \| grep -i imei`, `getprop ro.serialno`, `ls /efs` |
| Network registration | if the HAL does not bind, no `ServiceState` | "No service", no bars, no operator name | `dumpsys telephony.registry`, `logcat -b radio`, `lshal` |
| Operator selection | `IRadioNetwork.getAvailableNetworks` and `setNetworkSelectionMode` go through the HAL; failure breaks manual search | network list stays empty, manual choice does not apply | `dumpsys phone \| grep -i network`, `logcat -b radio` |
| Data | vivo APN absent, or `DataConnection` not registered | 4G shown but no IP; "mobile network unavailable" | `dumpsys telephony.registry \| grep -i data`, `content query --uri content://telephony/carriers`, `dumpsys connectivity`, `ip addr` |
| SMS | SMSC absent from the SIM card, or `IRadioMessaging` not bound | send fails, error code in the Messages app | `dumpsys isms`, `logcat -b radio \| grep -i sms` |
| CS calls | `IRadioVoice` not bound, or call audio route absent | call rings without sound, or fails at once | `dumpsys telecom`, `dumpsys audio`, `logcat -b radio` |
| VoLTE calls | vivo IMS stack not registered with the modem | call falls back to CS, or fails if no CS remains | `dumpsys telephony.registry \| grep -i ims`, `dumpsys ims` |
| 5G / LTE+ icon | `ISehRadio` extensions are never called | plain 4G icon, no 5G | `dumpsys telephony.registry` (field `mNrState`) |

Useful commands:

```sh
adb shell dumpsys telephony.registry        # radio, data, calls, IMS state
adb shell dumpsys phone                     # internal phone state
adb shell dumpsys carrier_config            # active CarrierConfig values
adb shell dumpsys telephony.registry | grep -i -E 'imei|operator|data|ims'
adb logcat -b radio -d                      # RIL log, the most useful
adb shell getprop | grep -i -E 'radio|telephony|ril|ims|modem'
adb shell lshal | grep -i radio             # which HAL really exists
```

`dumpsys telephony.registry` shows the state as the framework sees it. `logcat -b radio` shows the exchange with the modem. If the latter is empty, the HAL is not bound. If the radio log talks but the registry does not change, the problem is in the framework or the APN.

## 5. Keeping the Samsung RIL with the vivo framework

Test each option alone, in order.

### 5.1 Option A: add nothing

The Android 17 framework tries HIDL 1.6, 1.5 and 1.4 before AIDL. If the vendor uses HIDL and the manifest is accepted, telephony may start without a bridge. Test it first with `lshal` and `logcat`.

### 5.2 Option B: VINTF entries

Two files, two sides:

1. Vendor manifest: must declare `android.hardware.radio` 1.4/1.5, `radio.config` 1.1 and the Samsung extensions. A stock vendor already has this in `/vendor/etc/vintf/manifest/`. [`hw/ims/vintf/device_manifest_radio.xml`](../hw/ims/vintf/device_manifest_radio.xml) is the reference.
2. Compatibility matrix of the vivo system: this matrix requires AIDL. [`hw/ims/vintf/patch_fcm_radio.py`](../hw/ims/vintf/patch_fcm_radio.py) removes the AIDL radio entries and adds the HIDL entries. It works on a copy and uses dry-run by default.

Without this step, `checkvintf` reports an incompatibility. The phone can still boot, but `system_server` refuses the undeclared HALs.

### 5.3 Option C: SELinux and properties

`system_server` must be able to query `hal_samsung_radio`. The rules are in [`hw/ims/sepolicy/radio_vendor.te`](../hw/ims/sepolicy/radio_vendor.te). Add them only after an `avc: denied` line names the type. The exact names (`hal_samsung_radio`, `hal_samsung_radio_default`) come from the vendor and are not checked here.

Properties are in [`hw/ims/props/10-ims-port.prop`](../hw/ims/props/10-ims-port.prop). None is active. Each line must first prove that it is read.

### 5.4 Option D: `sehradiomanager` compatibility service

An AOSP framework never calls the Samsung extensions. LineageOS wrote `sehradiomanager` in `hardware/samsung/ril/sehradiomanager`, with a `hidden`/`vendor` profile, to provide signal bars, LTE+ and 5G icons with a stock RIL.

That service cannot be injected as source here. It compiles in a LineageOS 24 tree; the binary, its `.rc` file and its manifest fragment are then copied into the vendor. The plan, expected files and limits are in [`hw/ims/compat/README.md`](../hw/ims/compat/README.md).

LineageOS also patches `frameworks/opt/telephony` for Samsung. Those patches are absent from OriginOS and cannot be added without recompiling the vivo framework. `sehradiomanager` alone is probably insufficient; test it before relying on it.

### 5.5 Option E: AIDL bridge

An AIDL service `android.hardware.radio.data` & co. that translates to `IRadio@1.4` is a C++ project: seven interfaces, callbacks, slot handling and errors. It is not a configuration file and is outside the scope of this repository. The other route is a Samsung vendor that already exposes AIDL, which does not exist for the Exynos 990.

## 6. Calls

### 6.1 GSM / circuit calls (CS)

A CS call needs no IMS and no VoLTE `CarrierConfig`. It needs:

1. A SIM registered on the network.
2. `IRadioVoice.dial` bound to the same HAL as data.
3. A call audio route: the Samsung audio HAL must route sound to the earpiece and microphone through `audio.primary` and the vendor `voice-call` profile.
4. The `telecom` service and the vivo phone app.

In France, on 12 December 2026, 2G is shut down (Orange since 20 October; SFR and Bouygues in December). A pure GSM call is no longer possible on those networks. CS fallback on 3G remains, planned until 2028-2029 per Arcep. Free has no 2G network of its own and rents Orange's 3G.

On Orange, SFR and Bouygues, a call without VoLTE goes only while 3G exists.

### 6.2 VoLTE conditions

| Condition | Detail | State |
|---|---|---|
| 1. An IMS stack bound to the framework | an `ImsService` APK implementing `MmTelFeature`, registered with the vivo framework, with IMS permissions | absent: the Samsung stack is on the system side and does not start on vivo; the vivo stack expects a vivo vendor |
| 2. Operator configuration | `carrier_volte_available_bool`, `ims` APN, line provisioning, operator IMS profile | to write: AOSP values for Orange, SFR, Bouygues and Free hold no IMS setting |
| 3. Modem and vendor support | `imsd` channels of `vendor.samsung.hardware.radio.channel@2.0`, CSC/NV profile of the operator in the modem | probable: the transport exists; the profile depends on the loaded CSC |

All three conditions must hold together. Two are missing, so VoLTE is classed "hard", not "probable".

French CarrierConfig files are in [`hw/ims/carrierconfig/`](../hw/ims/carrierconfig/README.md). They enable VoLTE availability and disable Wi-Fi calling, which is unsupported. They do not create the IMS stack; without condition 1 they change nothing visible.

### 6.3 What depends on Samsung

| Feature | What it depends on | Provided by vivo? | Expected result |
|---|---|---|---|
| 4G / 4G+ data | radio HAL + APN + modem | yes, through the standard HAL | yes |
| SMS / MMS | `IRadioMessaging` + SMSC + MMS APN | yes | yes |
| Circuit call | `IRadioVoice` + 3G | yes | yes while 3G exists |
| IMEI | modem and `/efs`, read by the RIL | yes | yes |
| VoLTE (4G call) | Samsung IMS stack (`com.sec.imsservice`, Samsung platform signature, `com.samsung.android.telephony.*` APIs), `imsd` channels | no | lost |
| VoWiFi | same stack + Samsung ePDG | no | lost |
| Video call (ViLTE) | same IMS stack | no | lost |
| 5G icon, aggregation, detailed IMS state | `vendor.samsung.hardware.radio@2.x::ISehRadio` extensions | not called by AOSP | lost unless `sehradiomanager` and framework patches are added |
| CSC operator profile (VoLTE/VoNR options) | `floating_feature.xml`, `plmn_delta*.bin`, read by Samsung services | partly | modem profiles remain, screen options disappear |

The framework binds one `ImsService` by package name. The vivo one expects a vivo vendor. The Samsung one requires the Samsung platform signature and APIs absent from the vivo framework. Copying the Samsung APK is not enough, and rewriting an IMS stack is a separate project.

The retained set is data, SMS, MMS and 3G calls. The lost set is VoLTE, VoWiFi, video calls and 5G icons. In France at the end of 2026, 2G is shut down: without VoLTE, calls work only while 3G remains, planned until 2028-2029 per Arcep. When 3G stops on the operator network, calls stop working on this port.

## 7. Device tests

The full plan with decisions is in [`hw/ims/test-plan.md`](../hw/ims/test-plan.md).

| Step | Key command | Decision |
|---|---|---|
| 0. Which HAL? | `lshal \| grep radio` | HIDL → path A. AIDL V1/V2 → path B. Nothing → the radio HAL is absent |
| 1. Is the RIL running? | `ps -A \| grep rild`, `logcat -b radio` | No `rild`: inspect `init.*.rc` and the libraries |
| 2. Is the SIM seen? | `dumpsys telephony.registry` | No `mSimState`: `IRadioSim` HAL or VINTF |
| 3. Registration? | `dumpsys telephony.registry \| grep operator` | No operator: VINTF, SELinux or bands |
| 4. Data? | `ip addr`, `ping 1.1.1.1` | No IP: APN, then `dumpsys connectivity` |
| 5. SMS? | real send, `logcat -b radio` | Failure: SMSC and `IRadioMessaging` |
| 6. CS call? | real call, `dumpsys telecom` | No sound: audio route; no call: `IRadioVoice` |
| 7. VoLTE? | `dumpsys telephony.registry \| grep -i ims` | `NOT_REGISTERED`: condition 1 or 3 missing |

A step counts as passed only after real use, not after a `dumpsys` reading.

### 7.1 First-boot check

The phone-side checklist is [`hw/network/FIRST-BOOT.md`](../hw/network/FIRST-BOOT.md). Its single command:

```sh
bash hw/network/check-data.sh --wifi-off
```

The command chains six checks and stops at the first failure:

| # | Check | What it reads | First action on failure |
|---|---|---|---|
| 1 | SIM card | `gsm.sim.state` | test the SIM elsewhere, then `logcat -b radio` |
| 2 | Network attached | `gsm.operator.numeric`, `gsm.network.type` | `lshal \| grep radio`, manual search |
| 3 | Data enabled | `mobile_data`, airplane mode | `svc data enable` |
| 4 | APN | `content://telephony/carriers` database | §3.5, reset the APNs |
| 5 | IP address | `rmnet*` interface | `logcat -b radio \| grep -i pdp` |
| 6 | Internet | ping IP, then ping name | `dumpsys connectivity`, private DNS |

Two checks remain manual: send and receive an SMS, and place a call with sound in both directions. The script reads state; it does not prove use.

## 8. Facts and confidence levels

| Claim | Level | Proof |
|---|---|---|
| Android 17 keeps the HIDL `IRadio` 1.4/1.5/1.6 client | certain | `RIL.java`, branch `android17-release` |
| The FCM 202604 matrix requires AIDL radio version 3 to 5 | certain | `compatibility_matrix.202604.xml` |
| The S20 Exynos exposes HIDL `IRadio` + `ISehRadio` + IMS channels | certain for the One UI 5 base; to confirm for the ArtisanROM vendor | `exynos990-common` manifest, `lshal` on the device |
| The Samsung IMS service is a system APK, not a vendor component | certain | Knox app list, `imsservice` manifest |
| 2G is shut down in France at the end of 2026 | certain | Arcep, operators |
| LineageOS adds `sehradiomanager` and telephony patches to keep the Samsung RIL | certain | `android_hardware_samsung` repository |
| `sehradiomanager` alone is enough on OriginOS | to test | framework patches absent |
| The IMEI survives the system change | probable | it is in the modem and `/efs` |
| The vivo APNs hold the French operators | to test | depends on the X500 image |
| The CarrierConfig values here match the operators | to test | they come from AOSP and common assumptions, not from a Samsung dump |

## 9. Files

| File | Role |
|---|---|
| `docs/NETWORK.md` | this document |
| `hw/ims/README.md` | folder index, ready items and missing items |
| `hw/ims/props/10-ims-port.prop` | radio properties, none active |
| `hw/ims/vintf/device_manifest_radio.xml` | vendor declaration reference |
| `hw/ims/vintf/framework_compatibility_matrix_radio.xml` | HIDL fragment to add to the vivo matrix |
| `hw/ims/vintf/patch_fcm_radio.py` | patches the matrix: removes AIDL, adds HIDL, dry-run by default |
| `hw/ims/sepolicy/radio_vendor.te` | SELinux rules, to add only after an `avc: denied` |
| `hw/ims/sepolicy/file_contexts.add` | contexts of the added files |
| `hw/ims/carrierconfig/` | `CarrierConfig` override for Orange, SFR, Bouygues, Free |
| `hw/ims/apns/apns-conf-fr.xml` | first APNs, data only; replaced by `hw/network/apns/` |
| `hw/network/apns/apns-fr.xml` | 20 French APNs, data and MMS, one source per block |
| `hw/network/apns/OPERATORS.md` | exact values, sources and derived points |
| `hw/network/apns/build-apns-conf.sh` | merges the APNs into the image, checks, backs up |
| `hw/network/check-data.sh` | six checks in one command, cause and action |
| `hw/network/FIRST-BOOT.md` | verification order after the first boot |
| `hw/network/selftest.sh` | tests the scripts without a phone |
| `hw/ims/compat/README.md` | plan for the `sehradiomanager` service |
| `hw/ims/probe.sh` | collects radio state into `probe-report/` |
| `hw/ims/inject/inject.sh` | injects the kit into an extracted tree, dry-run by default |
| `hw/ims/test-plan.md` | numbered test plan with decisions |
