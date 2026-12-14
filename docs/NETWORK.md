# Network, data and calls

State at 2026-12-12. This document says what is certain (documented by a source
or by the AOSP code), what is probable and what remains to be checked on the
device. Nothing here is a measured result.

Related files: [`hw/ims/`](../hw/ims/README.md) for the radio, VINTF and IMS;
[`hw/network/`](../hw/network/README.md) for the APNs and the data check at first
boot.

This document answers five questions: what the data needs to work, what breaks
with a vivo framework on a Samsung vendor, how to keep the Samsung RIL, what the
calls need, and how to test on the phone.

---

## 0. Honest summary

| Point | Verdict | Why |
|---|---|---|
| Data and SMS on 4G | **probable** | The Android 17 framework keeps the HIDL `IRadio` 1.4/1.5 fallback, and the Samsung vendor exposes that interface. Two obstacles remain: the VINTF entry and the APN configuration |
| Circuit-switched (CS) calls | **probable** on 3G | The CS path goes through the same RIL. In France 2G is shut down, 3G stays until 2028-2029 |
| VoLTE | **hard**, probably no | Three things must hold at once, and two are missing: an IMS stack bound to the framework, and modem/operator support |
| VoWiFi | **unlikely as it stands** | Same IMS stack, plus the ePDG profile of the operator |
| IMEI | **probable** | The IMEI is in the modem and `/efs`, not in `system`. It is read by the RIL, not by the framework |

Uncertainty number one is not the framework: it is **what exactly the ArtisanROM
vendor holds**. Two possible cases, and they change the method:

- One UI 5 / Android 13 type vendor: **HIDL** radio `android.hardware.radio@1.4` or `@1.5`, plus the Samsung extensions;
- vendor rebuilt with A556B blobs (as LineageOS 23/24 for `x1s`): **AIDL** radio `android.hardware.radio.*-V1-ndk` at version 1 or 2.

The command that settles it is in §5, step 0 (`lshal | grep radio`). Write nothing
before running it.

---

## 0.1 The IMS work already done, and what is still missing

The `hw/ims/` folder prepared the radio side. Nothing is measured yet, but the
chain is described and the tools exist.

| Already done | File | State |
|---|---|---|
| Full diagnosis of the device | `hw/ims/probe.sh` | ready, never run |
| VINTF matrix: drop the AIDL requirement, accept HIDL | `hw/ims/vintf/` | ready |
| Candidate radio properties | `hw/ims/props/10-ims-port.prop` | none active |
| French `CarrierConfig` override | `hw/ims/carrierconfig/` | written, not compiled |
| French APNs, data only | `hw/ims/apns/apns-conf-fr.xml` | incomplete, replaced by `hw/network/apns/` |
| Numbered test plan | `hw/ims/test-plan.md` | ready |
| Plan of the `sehradiomanager` service | `hw/ims/compat/README.md` | plan only |
| Radio wiring in the boot kit | `hw/boot/04-radio-ims.sh` | simulation by default |

What was missing, and `hw/network/` brings:

1. **Complete APNs, MMS included, present before the first boot.** The old file
   held data only, left the MMS commented out and was copied by hand.
2. **One check after boot.** `check-data.sh` says whether the SIM is seen, the
   network attached, the data enabled, the APN present, the IP up and the
   internet reachable, with a cause and an action at each failure.
3. **The list of what depends on Samsung** (§4.3), to stop waiting for VoLTE
   from this port.

What is still missing, and is not written in a configuration file:

| Missing | Why | Consequence |
|---|---|---|
| Binding of the `ImsService` to the framework | the `config_ims_mmtel_package` resource is in `Telephony.apk`; the vivo package name is read on the phone | without it, no IMS stack is called |
| A usable IMS stack | the Samsung one is Samsung-signed and uses the Samsung APIs; the vivo one expects a vivo vendor | no VoLTE |
| `sehradiomanager` compiled | it compiles in a LineageOS tree, not here | degraded 5G / LTE+ icons |
| Proof that the vivo framework keeps the HIDL client | AOSP `RIL.java` keeps it, a fork may have removed it | if removed, the data does not start at all |

---

## 1. What the data needs to work

The framework never talks to the modem. It talks to a **radio HAL**. Everything
else (APN, operator, SMS) goes through that HAL.

### 1.1 The radio HAL

| Element | What the Android 17 framework expects | In the Samsung `x1s` vendor | Gap |
|---|---|---|---|
| Main radio | AIDL `android.hardware.radio.{data,messaging,modem,network,sim,voice}` version 3 to 5 for a device at FCM level 202604; `IRadioConfig` 3 to 5 | HIDL `android.hardware.radio@1.4::IRadio/slot1` and `slot2`, or AIDL V1/V2 depending on the vendor base | Version absent or too low. The framework keeps the HIDL 1.6/1.5/1.4 fallback in `RIL.java` (certain, AOSP code), so the HIDL can still serve |
| SAP | `android.hardware.radio.sap.ISap/slot1` | `android.hardware.radio@1.2::ISap/slot1` | present in HIDL |
| SIM config | `IRadioConfig/default` | `android.hardware.radio.config@1.1` (HIDL) | present, old version |
| Samsung extensions | Nothing: AOSP does not know them | `vendor.samsung.hardware.radio@2.x::ISehRadio`, `...radio.bridge@2.0::ISehBridge`, `...radio.channel@2.0::ISehChannel` (instances `imsd`, `epdgd`) | ignored by the vivo framework. Consequence: 5G icon, aggregation, IMS state and some Samsung features lost |

Sources: device manifest `exynos990-common` (LineageOS 19.1), AOSP matrices 8 /
202404 / 202504 / 202604, `frameworks/opt/telephony/RIL.java` (branch
`android17-release`).

The important point: **Android 17 did not remove the HIDL client**. `RIL.java`
tries `V1_6`, then `V1_5`, then `V1_4`, and uses AIDL only if the AIDL proxy is
present. A HIDL 1.4/1.5 vendor can therefore, in theory, drive the telephony of
OriginOS. What blocks first is administrative: the **VINTF manifest** of the
vendor and the **compatibility matrix** of the vivo system.

### 1.2 The radio properties

| Property | Role | Present in the Samsung vendor | What vivo expects |
|---|---|---|---|
| `vendor.sec.rild.libpath` | path of `libsec-ril.so`, read by `rild` | yes | nothing: it is internal to the vendor |
| `vendor.sec.rild.libpath2` | DSDS variant | depends on the model | nothing |
| `ro.vendor.epdg.support` | enables the ePDG channel (VoWiFi) | yes (`true`) | nothing |
| `ro.telephony.sim_slots.count` | number of slots known to the framework | to check | to set if the framework sees only one slot |
| `persist.radio.multisim.config` | mono/dual SIM mode | to check | `dsds` only with two SIMs |
| `ro.telephony.default_network` | preferred RAT at boot | to check | to set if the phone stays on 2G |
| `persist.dbg.volte_avail_ovr` | forces the VoLTE state (AOSP debug) | no | a test tool, not a fix |

The Samsung vendor **does not use** `ro.telephony.ril_class`: the RIL is chosen by
`vendor.sec.rild.libpath` and by the `init.*.rc` files. Copying an AOSP
`ril_class` is useless.

The real risk is elsewhere: the `build.prop` of the vivo system can set
`persist.radio.*` or `ro.telephony.*` properties of its own, which override the
vendor ones. To check with `getprop` before concluding.

### 1.3 The operator configuration

| Element | Where | Used by |
|---|---|---|
| APN list | `system/etc/apns-conf.xml`, `product/etc/apns-conf.xml` or the `TelephonyProvider` database | the vivo framework. The vivo file does not necessarily hold the French APNs |
| `CarrierConfig` | package `com.android.carrierconfig` (name to read on vivo) + its overrides | the vivo framework. The Samsung CSC values are not read |
| Samsung CSC | `/vendor/etc/csc/`, `floating_feature.xml`, `plmn_delta*.bin` | only the Samsung stack (`com.sec.imsservice`, `SecTelephony`) |
| RIL config | `/vendor/etc/init/*ril*.rc`, `secril_config_svc` | `rild`, not the framework |

Concrete consequence: with a vivo system, the French APNs and the useful
`CarrierConfig` values must be provided by us. The Samsung CSC still applies on
the modem side (bands, profiles), which is rather good news.

A missing APN shows at once: `dumpsys telephony.registry` shows
`mDataConnectionState=DISCONNECTED` and `logcat -b radio` says `apn not found`.

### 1.4 The Samsung IMS service, and an important correction

**Correction: the Samsung IMS service is not in the vendor.** On One UI it is in
the system:

| Package | Location | What it does |
|---|---|---|
| `com.sec.imsservice` | `/system/priv-app/imsservice/` | `ImsService` / MmTel implementation, `sharedUserId=android.uid.system`, Samsung signature |
| `com.sec.ims` | `ImsTelephonyService` depending on the model | Samsung IMS telephony |
| `com.sec.sve` | system | video call engine |
| `com.samsung.advp.imssettings` | system | IMS settings |

The vendor only provides the **transport**: `ISehRadio`, `ISehBridge` and the
`imsd` / `epdgd` channels of `vendor.samsung.hardware.radio.channel@2.0`.

So, in this port, **the Samsung IMS service is absent**: the system is vivo. And
even if `imsservice.apk` were copied, it would not start: it asks for the Samsung
platform signature, `android.uid.system` and `com.samsung.android.telephony.*`
APIs that the vivo framework does not have.

What vivo expects instead: **its own `ImsService`**, whose package name is to be
read on the image (`pm list packages | grep -i ims`), bound to the vivo
framework, with its `CarrierConfig` values and its IMS APN. That service talks
to the RIL through the standard interface, or through vivo extensions that do not
exist in the Samsung vendor.

### 1.5 The French APNs, present from the first boot

`TelephonyProvider` reads `apns-conf.xml` **at the first boot**, when it creates
its database. A file added afterwards is not read again: the APNs must be reset,
or the database deleted. That is why the file is prepared for the image, and not
for a command afterwards.

The ready file is [`hw/network/apns/apns-fr.xml`](../hw/network/apns/apns-fr.xml):
20 blocks, all the useful French MNCs, data **and** MMS. The values and their
source are in [`hw/network/apns/OPERATORS.md`](../hw/network/apns/OPERATORS.md);
the single source is the APN list of LineageOS 22.1,
`prebuilt/common/etc/apns-conf.xml`.

| Operator | MNC | Data APN | MMS APN | MMS centre |
|---|---|---|---|---|
| Orange | 01 | `orange` | `orange.acte` | `http://mms.orange.fr`, proxy `192.168.10.200:8080` |
| Orange | 02 | `orange.fr` | `orange.acte` | same |
| SFR | 09, 10 | `sl2sfr` | `mmssfr` | `http://mms1`, proxy `10.151.0.1:8080` |
| SFR | 11, 13 | `websfr` | `mmssfr` | same |
| Bouygues | 20 | `mmsbouygtel.com` (data and MMS) | — | `http://mms.bouyguestelecom.fr/mms/wapenc`, proxy `62.201.129.226:8080` |
| Bouygues | 21, 88 | `ebouygtel.com` | `mmsbouygtel.com` | same |
| Free | 15, 16 | `free` | `mmsfree` | `http://mms.free.fr`, no proxy in the source |

Two traps the first version of `hw/ims/apns/` contained:

- **208-11 and 208-13 do not go to `sl2sfr`** but to `websfr`. Copying `sl2sfr`
  on those two MNCs breaks the data.
- **The Orange MMS proxy is `192.168.10.200`**, not `192.168.10.106`.

Setup, before building the image:

```sh
bash hw/network/apns/build-apns-conf.sh \
  --base out/product/etc/apns-conf.xml --apply
bash hw/network/apns/build-apns-conf.sh --check out/product/etc/apns-conf.xml
```

The merge removes the blocks whose name starts with `FR-`, adds the 20 blocks and
leaves the rest intact: the vivo file carries roaming APNs that a replacement
would delete. The script refuses to write if a foreign block changes.

The vivo file may already hold French APNs. After the merge there are then
duplicates for the same MCC/MNC. The framework chooses the APN selected by the
user, otherwise the first that matches: an old vivo APN can therefore win. To
check on the device:

```sh
adb shell content query --uri content://telephony/carriers \
  --projection name:apn:mcc:mnc:type:numeric | grep 208
```

If an unusable vivo APN comes first, disable it in the APN settings, or remove
its block from the tree file.

If the phone already booted without those APNs, in order:

1. Settings > Network > SIM > APN > menu > **Reset APNs**.
2. Add the APN by hand with the values of the table.
3. As root: `rm /data/user_de/0/com.android.providers.telephony/databases/telephony.db*`,
   then reboot.

### 1.6 The vendor files the radio needs

To check present in the extracted vendor:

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

The AIDL libraries (if the vendor is recent) carry the name
`vendor.samsung.hardware.radio.{data,messaging,sim,network,modem,voice}-V1-ndk.so`.

Why each one counts: `rild` is the daemon that exposes the HAL; `libsec-ril.so`
holds the Samsung protocol; `libril_sem.so` and `libsecril-client.so` are its
dependencies; `plmn_delta*.bin` is the network table; `floating_feature.xml`
enables modem features. A missing file does not show at boot: it shows at the
first RIL call, with `CANNOT_LOAD_RIL_LIB` or `service not found`.

---

## 2. What really breaks

| Feature | What breaks | Symptom | Diagnosis |
|---|---|---|---|
| IMEI | Nothing, normally: the IMEI is in the modem and `/efs`, read by `IRadio.getDeviceIdentity` | `getImei()` returns `null`, "IMEI unknown" in About | `dumpsys telephony.registry \| grep -i imei`, `getprop ro.serialno`, `ls /efs` |
| Network registration | If the HAL does not bind, no `ServiceState` | "No service", no bars, no operator name | `dumpsys telephony.registry`, `logcat -b radio`, `lshal` |
| Operator selection | `IRadioNetwork.getAvailableNetworks` and `setNetworkSelectionMode` go through the HAL; on failure the manual search fails | The network list stays empty, the manual choice does not apply | `dumpsys phone \| grep -i network`, `logcat -b radio` |
| Data | vivo APN absent, or `DataConnection` not registered | 4G shown but no IP; "mobile network unavailable" | `dumpsys telephony.registry \| grep -i data`, `content query --uri content://telephony/carriers`, `dumpsys connectivity`, `ip addr` |
| SMS | SMSC absent from the SIM card, or `IRadioMessaging` not bound | Send fails, error code in the Messages app | `dumpsys isms`, `logcat -b radio \| grep -i sms` |
| CS calls | `IRadioVoice` not bound, or call audio route absent | The call rings but there is no sound, or it fails at once | `dumpsys telecom`, `dumpsys audio`, `logcat -b radio` |
| VoLTE calls | vivo IMS stack not registered with the modem | The call falls back to CS, or fails if no CS is left | `dumpsys telephony.registry \| grep -i ims`, `dumpsys ims` |
| 5G / LTE+ icon | `ISehRadio` extensions never called | plain 4G icon, no 5G | `dumpsys telephony.registry` (field `mNrState`) |

The commands that serve everything:

```sh
adb shell dumpsys telephony.registry        # état radio, data, appels, IMS
adb shell dumpsys phone                     # état interne du téléphone
adb shell dumpsys carrier_config            # valeurs CarrierConfig actives
adb shell dumpsys telephony.registry | grep -i -E 'imei|operator|data|ims'
adb logcat -b radio -d                      # journal RIL, le plus utile
adb shell getprop | grep -i -E 'radio|telephony|ril|ims|modem'
adb shell lshal | grep -i radio             # quelle HAL existe vraiment
```

`dumpsys telephony.registry` is the starting point: it shows the state as the
framework sees it. `logcat -b radio` shows the exchange with the modem. If the
second is empty, the HAL is not bound; if the second talks but the first does not
move, the problem is in the framework or the APN.

---

## 3. Keeping the Samsung RIL and getting it accepted by the vivo framework

Order of priority. Each step is tested alone.

### Step A — add nothing (least risk)

The Android 17 framework tries HIDL 1.6, 1.5, 1.4 before AIDL. If the vendor is
HIDL and the manifest is accepted, the telephony can start without a bridge. It
is the first test to run, and it costs only one `lshal` and one `logcat`.

### Step B — the VINTF entries

Two files, two sides:

1. **Vendor manifest**: must declare `android.hardware.radio` 1.4/1.5,
   `radio.config` 1.1 and the Samsung extensions. On a stock vendor it already
   exists in `/vendor/etc/vintf/manifest/`. The file
   [`hw/ims/vintf/device_manifest_radio.xml`](../hw/ims/vintf/device_manifest_radio.xml)
   is the reference of what must be there.
2. **Compatibility matrix of the vivo system**: it is the one that demands AIDL.
   The script [`hw/ims/vintf/patch_fcm_radio.py`](../hw/ims/vintf/patch_fcm_radio.py)
   removes the AIDL radio entries and adds the HIDL entries. It works on a copy,
   dry-run by default.

Without that step, `checkvintf` reports an incompatibility. The phone can still
boot, but `system_server` then refuses the undeclared HALs.

### Step C — SELinux and properties

`system_server` must be able to query `hal_samsung_radio`. The rules are in
[`hw/ims/sepolicy/radio_vendor.te`](../hw/ims/sepolicy/radio_vendor.te). They
are **to be added only after an `avc: denied` line** that names the type: the
exact names (`hal_samsung_radio`, `hal_samsung_radio_default`) come from the
vendor and are not checked here.

The properties go in [`hw/ims/props/10-ims-port.prop`](../hw/ims/props/10-ims-port.prop).
None is active: each line must first prove that it is read.

### Step D — the `sehradiomanager` compatibility service

The Samsung extensions are never called by an AOSP framework. LineageOS wrote a
service for that: `sehradiomanager`, in
`hardware/samsung/ril/sehradiomanager`, with a `hidden`/`vendor` profile. It is
the one that gives the signal bars, the LTE+ and 5G icons with a stock RIL.

That service **cannot be injected**: it compiles in a LineageOS 24 tree, then the
binary, its `.rc` and its manifest fragment are copied into the vendor. The plan,
the expected files and the limits are in
[`hw/ims/compat/README.md`](../hw/ims/compat/README.md).

To know: LineageOS also patches `frameworks/opt/telephony` for Samsung. Those
patches are not in OriginOS, and cannot be put there without recompiling the vivo
framework. So `sehradiomanager` alone will probably not be enough. A test is
needed before committing to it.

### Step E — the AIDL bridge (if the vendor is HIDL and B fails)

Writing an AIDL service `android.hardware.radio.data` & co. that translates to
`IRadio@1.4` is a real C++ project: seven interfaces, the callbacks, slot
handling, errors. It is not a configuration file. It is not in the scope of this
repository today. The only realistic alternative is to take a Samsung vendor that
already exposes AIDL, which does not exist for the Exynos 990.

---

## 4. The calls

### 4.1 GSM / circuit calls (CS)

A CS call asks for **neither IMS nor a VoLTE `CarrierConfig`**. It asks for:

1. a SIM registered on the network;
2. `IRadioVoice.dial` bound (same HAL as the data);
3. a call audio route: the Samsung audio HAL must route the sound to the earpiece
   and the microphone, which goes through `audio.primary` and the `voice-call`
   profile of the vendor;
4. the `telecom` service and the phone app of the vivo system.

In France, on 12 December 2026, 2G is shut down (Orange since 20 October, SFR and
Bouygues in December). **A pure GSM call is therefore no longer possible on those
networks.** What remains is the CS fallback on 3G, planned until 2028-2029 per
Arcep. Free has no 2G of its own and rents Orange's 3G.

Consequence: "at least the GSM calls" is a dated goal. On Orange, SFR and
Bouygues, a call without VoLTE will only go while 3G exists.

### 4.2 VoLTE: three conditions to meet

| Condition | Detail | State here |
|---|---|---|
| 1. An IMS stack bound to the framework | an `ImsService` APK that implements `MmTelFeature`, registered with the vivo framework, with the IMS permissions | **absent**: the Samsung stack is on the system side and does not start on vivo; the vivo stack expects a vivo vendor |
| 2. The operator configuration | `carrier_volte_available_bool`, `ims` APN, line provisioning, IMS profile of the operator | **to write**: the AOSP values for Orange, SFR, Bouygues and Free hold no IMS setting |
| 3. Modem and vendor support | `imsd` channels of `vendor.samsung.hardware.radio.channel@2.0`, CSC/NV profile of the operator in the modem | **probable**: the transport exists, the profile depends on the loaded CSC |

All three must be true at the same time. Two are missing. That is why VoLTE is
classed "hard" and not "probable".

The French CarrierConfig files are in
[`hw/ims/carrierconfig/`](../hw/ims/carrierconfig/README.md). They enable the
VoLTE availability and cut Wi-Fi calling, which is not supported. They do not
create the IMS stack: without condition 1, they change nothing visible.

### 4.3 What depends on Samsung and will not come from vivo

This section answers a simple question: what cannot be provided, even with a
perfect port on the system side?

| Feature | What it depends on | Provided by vivo? | Expected result |
|---|---|---|---|
| 4G / 4G+ data | radio HAL + APN + modem | yes, through the standard HAL | **yes** |
| SMS / MMS | `IRadioMessaging` + SMSC + MMS APN | yes | **yes** |
| Circuit call | `IRadioVoice` + 3G | yes | **yes while 3G exists** |
| IMEI | modem and `/efs`, read by the RIL | yes | **yes** |
| VoLTE (4G call) | **Samsung** IMS stack (`com.sec.imsservice`, Samsung platform signature, `com.samsung.android.telephony.*` APIs), `imsd` channels | **no** | lost |
| VoWiFi | same stack + Samsung ePDG | **no** | lost |
| Video call (ViLTE) | same IMS stack | **no** | lost |
| 5G icon, aggregation, detailed IMS state | `vendor.samsung.hardware.radio@2.x::ISehRadio` extensions | not called by AOSP | lost, unless `sehradiomanager` + framework patches |
| CSC operator profile (VoLTE/VoNR options) | `floating_feature.xml`, `plmn_delta*.bin`, read by the Samsung services | partly | the modem profiles stay, the screen options disappear |

Why VoLTE cannot come from vivo: the framework binds **one** `ImsService` by its
package name. The vivo one expects a vivo vendor; the Samsung one asks for the
Samsung platform signature and APIs that the vivo framework does not have.
Copying the Samsung APK is therefore not enough, and rewriting an IMS stack is a
project, not a file.

What is kept, plainly: **data, SMS, MMS, and 3G calls**. What is lost: **VoLTE,
VoWiFi, video call, and the 5G icons**. In France at the end of 2026, 2G is shut
down: without VoLTE, a call only goes if 3G is still there, planned until
2028-2029 per Arcep. When 3G stops on the operator network, calls will no longer
go through on this port.

That list is not an admission of failure: it is the scope. A phone with data,
SMS and 3G calls is usable every day today.

---

## 5. Test plan on the device

The full plan, with the decisions at each step, is in
[`hw/ims/test-plan.md`](../hw/ims/test-plan.md). Summary:

| Step | Key command | Decision |
|---|---|---|
| 0. Which HAL? | `lshal \| grep radio` | HIDL → path A. AIDL V1/V2 → path B. Nothing → the radio HAL is not there |
| 1. Is the RIL running? | `ps -A \| grep rild`, `logcat -b radio` | No `rild`: look at `init.*.rc` and the libraries |
| 2. Is the SIM seen? | `dumpsys telephony.registry` | No `mSimState`: `IRadioSim` HAL or VINTF |
| 3. Registration? | `dumpsys telephony.registry \| grep operator` | No operator: VINTF, SELinux, or bands |
| 4. Data? | `ip addr`, `ping 1.1.1.1` | No IP: APN, then `dumpsys connectivity` |
| 5. SMS? | real send, `logcat -b radio` | Failure: SMSC and `IRadioMessaging` |
| 6. CS call? | real call, `dumpsys telecom` | No sound: audio route, no call: `IRadioVoice` |
| 7. VoLTE? | `dumpsys telephony.registry \| grep -i ims` | `NOT_REGISTERED`: condition 1 or 3 missing |

A step only goes to "OK" after real use, not after a `dumpsys`.

### 5.1 The order at first boot, in one command

The short document to follow on the phone is
[`hw/network/FIRST-BOOT.md`](../hw/network/FIRST-BOOT.md). Its single command:

```sh
bash hw/network/check-data.sh --wifi-off
```

It chains six checks and stops at the first logical failure:

| # | Check | What it reads | If it fails, first action |
|---|---|---|---|
| 1 | SIM card | `gsm.sim.state` | test the SIM elsewhere, then `logcat -b radio` |
| 2 | Network attached | `gsm.operator.numeric`, `gsm.network.type` | `lshal \| grep radio`, manual search |
| 3 | Data enabled | `mobile_data`, airplane mode | `svc data enable` |
| 4 | APN | `content://telephony/carriers` database | §1.5, reset the APNs |
| 5 | IP address | `rmnet*` interface | `logcat -b radio \| grep -i pdp` |
| 6 | Internet | ping IP then name | `dumpsys connectivity`, private DNS |

The two tests left to do by hand: an SMS sent and received, a call with sound in
both directions. The script reads the state, it does not prove the use.

---

## 6. Certainties

| Claim | Level | Proof |
|---|---|---|
| Android 17 keeps the HIDL `IRadio` 1.4/1.5/1.6 client | **certain** | `RIL.java`, branch `android17-release` |
| The FCM 202604 matrix requires AIDL radio version 3 to 5 | **certain** | `compatibility_matrix.202604.xml` |
| The S20 Exynos exposes HIDL `IRadio` + `ISehRadio` + IMS channels | **certain** for the One UI 5 base; **to confirm** for the ArtisanROM vendor | `exynos990-common` manifest, `lshal` on the device |
| The Samsung IMS service is a system APK, not a vendor component | **certain** | Knox app list, `imsservice` manifest |
| 2G is shut down in France at the end of 2026 | **certain** | Arcep, operators |
| LineageOS adds `sehradiomanager` and telephony patches to keep the Samsung RIL | **certain** | `android_hardware_samsung` repository |
| `sehradiomanager` alone is enough on OriginOS | **to test** | framework patches absent |
| The IMEI survives the system change | **probable** | it is in the modem and `/efs` |
| The vivo APNs hold the French operators | **to test** | depends on the X500 image |
| The CarrierConfig values written here are those of the operators | **to test** | they come from AOSP and common sense, not from a Samsung dump |

---

## 7. What was written

In the repository, for this subject:

| File | Role |
|---|---|
| `docs/NETWORK.md` | this document |
| `hw/ims/README.md` | index of the folder, what is ready and what is not |
| `hw/ims/props/10-ims-port.prop` | radio properties, none active |
| `hw/ims/vintf/device_manifest_radio.xml` | what the vendor must declare, as a reference |
| `hw/ims/vintf/framework_compatibility_matrix_radio.xml` | HIDL fragment to add to the vivo matrix |
| `hw/ims/vintf/patch_fcm_radio.py` | patches the matrix: removes AIDL, adds HIDL, dry-run by default |
| `hw/ims/sepolicy/radio_vendor.te` | SELinux rules, to add only after an `avc: denied` |
| `hw/ims/sepolicy/file_contexts.add` | contexts of the added files |
| `hw/ims/carrierconfig/` | `CarrierConfig` override for Orange, SFR, Bouygues, Free |
| `hw/ims/apns/apns-conf-fr.xml` | first version of the APNs, data only. Replaced by `hw/network/apns/` |
| `hw/network/apns/apns-fr.xml` | 20 French APNs, data and MMS, one source per block |
| `hw/network/apns/OPERATORS.md` | exact values, sources, derived points |
| `hw/network/apns/build-apns-conf.sh` | merges the APNs into the image, checks, backs up |
| `hw/network/check-data.sh` | six checks in one command, cause and action |
| `hw/network/FIRST-BOOT.md` | order of verification after the first boot |
| `hw/network/selftest.sh` | tests the scripts without a phone |
| `hw/ims/compat/README.md` | plan of the `sehradiomanager` service |
| `hw/ims/probe.sh` | collects the radio state of the device into `probe-report/` |
| `hw/ims/inject/inject.sh` | injects the kit into an extracted tree, dry-run by default |
| `hw/ims/test-plan.md` | numbered test plan, with the decisions |

**Next action**: plug in the S20, boot it under OriginOS 7, then run
`bash hw/network/check-data.sh --wifi-off`. If check 1 or 2 fails, run
`hw/ims/probe.sh`: the first line to read is `lshal | grep radio`, it decides all
the rest (HIDL, AIDL, or nothing).

The APNs must be in the image **before** that boot. If the build did not merge
them, the first thing to do after the flash is the APN reset of §1.5.
