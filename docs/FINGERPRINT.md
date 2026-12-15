# Fingerprint on OriginOS 7 for the Galaxy S20

Status: the kit is compiled and checked on every push by
[`.github/workflows/fingerprint.yml`](../.github/workflows/fingerprint.yml):
it reads `framework-res.apk` out of a system image, decides the plan, builds the
RRO and compiles the Java bridge. The phone procedure in section 13 is what
decides the outcome. This document
gives the component list, the exact HAL contract, the known cross-vendor cases,
three plans in order of cost, and a diagnostic plan. Each claim is marked:

- **Certain** — read in a source, a file list or a build file.
- **Probable** — follows from a certain fact, not seen on this device.
- **To test** — needs the phone.

The working files are in [`hw/fingerprint/`](../hw/fingerprint/README.md).

## 1. Short answer

The port keeps the Samsung vendor layer and the Samsung bootloader. The
fingerprint trust chain lives there, not in the vivo system:

```
app -> BiometricService -> FingerprintService -> HAL -> TEE trustlet -> AuthToken
                                                              |
                                       keystore2 <- LockSettingsService
```

The trustlet signs the AuthToken with a key that it shares with KeyMint. Both
sides are Samsung code in the Samsung TEE. The vivo system does not need to
trust that trustlet; it only needs to find the HAL and pass the token to
`keystore2`.

So the vivo trustlet is not the problem to solve. It is a component we do not
need. The problem is smaller: **make the vivo framework talk to the Samsung
HAL.**

The ColorOS 16 port for this exact phone does it on the same ArtisanROM vendor
(section 4).

## 2. Components in play

### 2.1 vivo side — `system`, `system_ext`, `product` (from vivo X500)

| Component | Path or package | State |
|---|---|---|
| Biometric arbitration | `/system/framework/services.jar` → `com.android.server.biometrics.BiometricService` | Certain that it exists; **vivo fork, not compared** |
| Fingerprint service | same jar → `com.android.server.biometrics.sensors.fingerprint.FingerprintService` | Certain that it exists; fork state unknown |
| HAL discovery | same jar → `com.android.server.biometrics.AuthService` | AOSP version reads `config_biometric_sensors` |
| Sensor declaration | `/system/framework/framework-res.apk` → `config_biometric_sensors` | **The decisive file.** See section 3 |
| vivo HAL client (Java) | `/system/framework/vendor.vivo.hardware.biometrics.fingerprint-V2.0-java.jar` | **Absent** from the vivo system: measured, no such jar in `/system/framework` |
| vivo HAL service (native) | in the **vivo vendor partition**, not in this ROM | Measured: the vivo device matrix declares HIDL `3.1` and `3.0` `IBiometricsFingerprintExt/default`; the port keeps the Samsung vendor, so it is absent |
| vivo enrollment UI | vivo Settings and a vivo biometric app in `/system_ext/priv-app` or `/system/priv-app` | Package name to read on the device |
| vivo trustlet | vivo TEE | Absent. Not needed (section 1) |

### 2.2 Samsung side — `vendor`, `odm` (from ArtisanROM Aether 4.2, `x1s`)

| Component | Path | State |
|---|---|---|
| Fingerprint HAL (HIDL 2.1) | `/vendor/bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service`, 27 192 o | **Certain**, measured in the factory `vendor.img` (`vendor.samsung.hardware.biometrics.fingerprint@3.0-service.rc`, `service vendor.fps_hal`) |
| init script | `/vendor/etc/init/vendor.samsung.hardware.biometrics.fingerprint@3.0-service.rc` | **Certain**, measured |
| VINTF declaration | `vendor/etc/vintf/manifest.xml` lines 59-68: HIDL `2.1`, hwbinder, `@2.1::IBiometricsFingerprint/default`; the Samsung extension is at lines 291-300 (3.0) | **Certain**, measured |
| HAL interface lib | `/system/lib64/android.hardware.biometrics.fingerprint@2.1.so`, a `NEEDED` of the service binary | **Certain** that the binary needs it; **absent** from the vivo system, see [FINGERPRINT-FEASIBILITY.md](FINGERPRINT-FEASIBILITY.md) section 4 |
| HAL shim in the vendor | `lib/hw/fingerprint.default.so`, `lib64/hw/fingerprint.default.so` (`ss_fingerprint_*` symbols) | **Certain**, measured |
| bauth client libs | `/vendor/lib64/libbauthserver.so`, `/vendor/lib64/libbauthtzcommon.so` | Certain (exynos990 blob list) |
| TEE client | `/vendor/bin/tzdaemon`, `/vendor/bin/tzts_daemon`, `/vendor/lib64/libteecl.so`, `/vendor/etc/init/teegris_v4.rc` | Certain |
| Trustlets on disk | `/vendor/tee/<uuid>`, `/vendor/tee/driver/<uuid>` | Certain |
| Keymaster HAL | `/vendor/bin/hw/android.hardware.keymaster@4.0-service.samsung`, `/vendor/lib64/libskeymaster4device.so` | Certain (blob list) |
| Gatekeeper HAL | `/vendor/bin/hw/android.hardware.gatekeeper@1.0-service`, `/vendor/lib64/hw/gatekeeper.exynos990.so` | Certain |
| Feature declaration | `/vendor/etc/permissions/android.hardware.fingerprint.xml` | Certain (copied by the device tree) |
| Sensor test libs | `libqfp_sensortest.so` (Qualcomm ultrasonic), `libgf_in_system_lib.so`, `libegis_fp_normal_sensor_test.so`, `libsynaFpSensorTestNwd.so` | Certain |

The HAL is **HIDL 2.1, instance `default`**, not 2.3. The factory vendor
(`vendor.img` of `OriginOS7-base-x1s.zip`) declares it in
`vendor/etc/vintf/manifest.xml` as `<version>2.1</version>` on `hwbinder`, and
the service binary links `android.hardware.biometrics.fingerprint@2.1.so`.
`vendor.fps_hal` is the only service, and it links `libbauthserver`. There is no
AIDL fingerprint HAL on this vendor.

### 2.3 TEE side — TEEgris 4.1 (Samsung, in the bootloader and `tzsw`)

| Component | Identifier | State |
|---|---|---|
| Fingerprint trustlet | `00000000-0000-0000-0000-46494e474502` ("FINGER\x02"), plus `...-42494f535542` ("BIOSUB") and `...-5345435f4652` ("SEC_FR") | Certain (GlobalPlatform report for TEEgris 4.1 on Exynos 990) |
| Keymaster trustlet | `...-4b45594d5354` ("KEYMST") | Certain (same report) |
| Gatekeeper trustlet | `...-474154454b45` ("GATEKE") | Certain (same report) |
| AuthToken HMAC key | generated per boot, shared by Gatekeeper, Keymaster and the biometric trustlets | Certain (AOSP authentication docs) |
| Trustlet loading | verified at load with an RSA-2048 signature over an OEM certificate; identity is UUID + authority | Certain (same report) |

The `x1s` vendor blob list has no `FINGER` file under `/vendor/tee`. The
biometric trustlets are therefore **pre-loaded in the TEE image**, which comes
from the Samsung bootloader. The port does not replace the bootloader, so those
trustlets are still there and still Samsung-signed. **Probable**, and the probe
confirms it.

### 2.4 What decides the unlock

1. `BiometricService` picks the modality and calls `FingerprintService`.
2. `FingerprintService` opens a session on the HAL and starts authentication.
3. The HAL sends the request to the trustlet through `libbauthserver` and
   `libteecl`.
4. On a match, the trustlet builds a `HardwareAuthToken` and signs it with the
   shared HMAC key.
5. `FingerprintService` gives the token to `LockSettingsService`, which gives it
   to `keystore2`.
6. `keystore2` passes it to Keymaster, which verifies the signature and the
   timestamp, then releases the keys.

Steps 3 to 6 are Samsung code in the Samsung TEE. Steps 1 and 2 are framework
code. **Only steps 1 and 2 are cross-vendor here.**

## 3. The exact HAL contract

### 3.1 What the framework asks for

The AOSP biometric stack does not search for a fingerprint HAL. `AuthService`
reads the framework resource `config_biometric_sensors` and builds one sensor per
entry. **Certain**, read in `AuthService.java` and
`FingerprintSensorConfigurations.java` on `main` (Android 17).

Entry format: `sensorId:modality:strength`.

- modality `2` is `BiometricAuthenticator.TYPE_FINGERPRINT`
- strength `15` is `BiometricManager.Authenticators.BIOMETRIC_STRONG` (`0xF`)

So `0:2:15` declares sensor 0, fingerprint, strong. With that entry,
`FingerprintSensorConfigurations.addHidlSensors()` runs and the provider binds
`android.hardware.biometrics.fingerprint@2.1::IBiometricsFingerprint/default`
(the version the vendor serves; AOSP asks for 2.1 and casts upwards).
Without it, the framework reports **no sensor** even when the HAL runs.

The vivo framework already has that entry: its `framework-res.apk` returns
`["0:2:15", "1:8:4095"]` for `config_biometric_sensors` (resource
`0x01070035`). No overlay is needed. Measured, see
[FINGERPRINT-FEASIBILITY.md](FINGERPRINT-FEASIBILITY.md) section 3.4.

`isHidlDisabled()` is a secure setting that only exists on eng and userdebug
builds. On a user build it is always false, so the HIDL path is always tried.
**Certain.**

The `hidl/` directory is still present in the fingerprint service on `main`
(Android 17). HIDL fingerprint is deprecated, not removed. **Certain.**

### 3.2 The Samsung side of the contract

HIDL 2.1, extended by 2.2 (empty) and 2.3 (under-display helpers). **Certain**,
from the `.hal` files:

| Method | Signature |
|---|---|
| `setNotify` | `(IBiometricsFingerprintClientCallback) -> uint64_t deviceId` |
| `preEnroll` | `() -> uint64_t challenge` |
| `enroll` | `(uint8_t[69] hat, uint32_t gid, uint32_t timeoutSec) -> RequestStatus` |
| `postEnroll` | `() -> RequestStatus` |
| `getAuthenticatorId` | `() -> uint64_t` |
| `cancel` | `() -> RequestStatus` |
| `enumerate` | `() -> RequestStatus` |
| `remove` | `(uint32_t gid, uint32_t fid) -> RequestStatus` |
| `setActiveGroup` | `(uint32_t gid, string storePath) -> RequestStatus` |
| `authenticate` | `(uint64_t operationId, uint32_t gid) -> RequestStatus` |
| `isUdfps` (2.3) | `(uint32_t sensorId) -> bool` |
| `onFingerDown` (2.3) | `(uint32_t x, uint32_t y, float minor, float major)` |
| `onFingerUp` (2.3) | `()` |

Callback, 2.1 plus 2.2: `onEnrollResult`, `onAcquired`, `onAcquired_2_2`,
`onAuthenticated`, `onError`, `onRemoved`, `onEnumerate`.

In Java, HIDL enums are `int`, and `onAuthenticated` delivers
`ArrayList<Byte>`, not `byte[]`. **Certain**, verified in
`HidlToAidlCallbackConverter.java` (Android 16).

### 3.3 The gap

The vivo framework has a client for
`vendor.vivo.hardware.biometrics.fingerprint` (its Java stubs are in
`system/framework`). The phone has the Samsung HAL under the standard name.

Three cases, and only one of them needs code:

| Case | What it means | Plan |
|---|---|---|
| The vivo framework still has the HIDL path, and its `config_biometric_sensors` has no fingerprint entry | **Measured false**: the entry `0:2:15` is already there | **A** is not needed |
| The HIDL path exists and the entry exists, but the HAL is not reachable | The measured case: the library is missing, then VINTF or SELinux | **B** |
| The vivo framework has no HIDL path at all | vivo removed it | **C** |

You do not have to guess this case: `hw/fingerprint/verify/read-contract.py` reads
both files from the ROM and prints the plan, and the workflow fails with a
message when the contract is not the expected one (section 12).

## 4. Cross-vendor ports where fingerprint works

| Case | Device / SoC | Donor system | Fingerprint | Method | Source |
|---|---|---|---|---|---|
| ColorOS 16.0.5 port | Galaxy S20 / S20+ / S20 Ultra, Exynos 990 (`x1s`, `y2s`, `z3s`) | OnePlus Ace 3 Pro | **Works** (dev claim, one user confirms "FINGERPRINT FIXED!") | Same ArtisanROM vendor and kernel as this project; a KernelSU module fixes the fingerprint circle | [XDA](https://xdaforums.com/t/rom-port-16-coloros-16-0-5-port-for-galaxy-s20-series.4805175/) |
| HyperOS 4 port | Galaxy Tab S9 Wi-Fi, SM8550 | Xiaomi Pad 8 | **Works**, enroll and unlock | LineageOS vendor, odm and boot kept | [XDA](https://xdaforums.com/t/rom-17-unofficial-hyperos-4-for-galaxy-tab-s9-wi-fi-sm-x710-gts9wifi.4806879) |
| HyperOS 2/3/4 auto-porter | OnePlus 13, SM8750 | Xiaomi HyperOS | Works per the porter | OnePlus `vendor` and `odm` kept; FOD geometry props, `vendor.fingerprint.cali=1`, permission XML, SELinux property contexts | [palazik/HyperOS_OnePlus](https://github.com/palazik/HyperOS_OnePlus) |
| MIUI 10 port | OnePlus 6 / 6T, SD845 | Xiaomi MIUI | Works (rear capacitive) | Vendor kept | [XDA](https://xdaforums.com/t/rom-port-8-1-0-miui-10-global-8-11-23-07-12-18.3876413) |
| OriginOS 6 GSI | Galaxy A24, Helio G99 | vivo OriginOS 6 | Not listed as a bug, not confirmed | Samsung firmware base | [XDA](https://xdaforums.com/t/rom-originos-6-a24-ninine-new-chapter-vol-1-originos-6-gsi-port-for-samsung-galaxy-a24-sm-a245f.4800573) |

Broken, as documented: HyperOS "ProjectHyper" on S9/Note9 (Exynos 9810),
HyperOS on S20 (early build), MIUI 14 on OnePlus 7 Pro ("the kernel should be
rebuilt"), ColorOS 15 and HyperOS `super.img` swaps on OnePlus 7 Pro, OriginOS 3
on Xiaomi 12, OriginOS on S10.

What the table says:

1. **Every working case keeps the target vendor and TEE.**
2. **The donor framework talks the standard AOSP biometric interface.** No
   documented case needed a bridge or a replaced `FingerprintService`.
3. **The extra work is display and geometry, not trust.**
4. **No documented OriginOS port has fingerprint confirmed working.** The
   ColorOS 16 case on the same phone is the closest evidence.

## 5. Plan A — declare the sensor (cheapest, try first)

A static RRO that adds `0:2:15` to `config_biometric_sensors`. No code, no
re-signing of a system APK. **Measured on 2026-12-14: not needed.** The vivo
`framework-res.apk` already returns `["0:2:15", "1:8:4095"]`, and the resource
is not marked overlayable. Keep this plan for a ROM whose resource is empty.

```sh
cd hw/fingerprint/framework
./build-overlay.sh --android-jar <android.jar>
../verify/check-overlay.sh --android-jar <android.jar> \
    --framework-res <tree>/framework-res.apk   # same thing CI runs
../inject/inject.sh --tree <extracted tree> --overlay out/OriginOS7FingerprintOverlay.apk --apply
```

The check proves the APK is signed, targets `android`, is static, carries
`0:2:15`, and that the target framework marks the resource overlayable. Only the
phone can confirm that the overlay is applied.

Files: [`framework/overlay/`](../hw/fingerprint/framework/overlay/),
[`framework/build-overlay.sh`](../hw/fingerprint/framework/build-overlay.sh).

Risk: since Android 10 an overlay may only replace resources the target marks as
overlayable. If vivo does not mark `config_biometric_sensors`, the overlay is
rejected and logcat says `not overlayable`. Then patch `framework-res.apk`
instead — [`framework/README.md`](../hw/fingerprint/framework/README.md) option B.

## 6. Plan B — VINTF and SELinux

Only if the sensor entry exists and the HAL is still not reachable.

1. **VINTF.** The vivo framework matrix must allow HIDL 2.1 fingerprint. Its
   level 7 matrix asks for `2.1-3`, so the vendor's 2.1 fits. If a matrix asks
   for another version, `servicemanager` will not hand the HAL over.
   `inject.sh` inserts
   [`vintf/framework_compatibility_matrix_fingerprint.xml`](../hw/fingerprint/vintf/framework_compatibility_matrix_fingerprint.xml)
   before `</compatibility-matrix>`.
2. **SELinux.** `hal_client_domain(system_server, hal_fingerprint)` and the HAL
   rules in
   [`sepolicy/fingerprint_vendor.te`](../hw/fingerprint/sepolicy/fingerprint_vendor.te).
   Add them only after an `avc: denied` names them.
3. **Properties.** Only after the probe shows one is read. Template:
   [`props/fingerprint.prop`](../hw/fingerprint/props/fingerprint.prop).

## 7. Plan C — the bridge, and why it is the last resort

**Simplification.** In the expected case the overlay alone is enough. The vivo
system is an Android 17 framework, AOSP still ships the HIDL fingerprint client
in it, and the cross-vendor gap is the missing sensor entry, not a missing
interface. `read-contract.py` proves or disproves that from the ROM before
anyone writes code.

The bridge is needed only when that check reports **plan C**: `services.jar` has
no `IBiometricsFingerprint` and no `HidlToAidl`. Then the vivo framework speaks
only `vendor.vivo.hardware.biometrics.fingerprint`, and a Java layer that serves
that interface from the Samsung HAL is the only path.

Written, in [`hw/fingerprint/bridge/`](../hw/fingerprint/bridge/README.md):

- `SamsungHal.java` — HIDL 2.1 client, callback conversion. Hand written.
- `VivoBridge.java` — the operation mapping. Hand written.
- `BridgeCallback.java` — neutral callback between the two.
- `extract-vivo-hal.sh` — reads the vivo contract from the ROM.
- `gen-vivo-stub.py` — writes the vivo-side delegate from that contract.
- `build.sh` — compiles, dexes, and merges into the vivo jar.
- `stubs/` — API-shaped HIDL classes, for the compiler only.
- `Android.bp` — for a source build.

**Compile status**: the bridge now compiles and dexes in CI
(`verify/check-bridge.sh`), with two classpaths. When the image has the HIDL Java
jars, javac uses the real ones. When it does not, javac uses `bridge/stubs/`,
which copy the API shape. The script prints which of the two ran. The generated
delegate is compiled too, from the vivo jar of the image.

### 7.1 What to patch, exactly

1. **Find the vivo client class.** Not the interface: the class inside
   `system/framework/vendor.vivo.hardware.biometrics.fingerprint-V2.0-java.jar`
   that implements it (for example `…V2_0.VivoFingerprintClient` or
   `…V2_0.HidlVivoFingerprint`). `extract-vivo-hal.sh` lists the classes and the
   methods from the jar.
2. **Write a delegate with the same fully qualified name and the same method
   signatures.** Each body calls `VivoBridge`, which talks to the Samsung HIDL
   2.1 HAL. `gen-vivo-stub.py` writes that skeleton from the contract.
3. **Keep the vivo types.** The callback parameter stays the vivo callback class,
   and `onAuthenticated` keeps `ArrayList<Byte>` if the interface says so. The
   conversion to `byte[]` happens in the delegate, not in the framework.
4. **Replace only that class in the jar.** `build.sh` copies the vivo jar, drops
   the classes we provide, adds ours. The vivo data classes stay untouched.
5. **Do not patch `FingerprintService` in `services.jar`.** That is a dex patch on
   a signed vivo jar, and the framework's enrollment path may call vivo methods
   that are not in the AOSP shape. Replacing the client keeps the framework's own
   checks and leaves the trust chain with the Samsung trustlet.

The bridge holds no key and no template: the Samsung HAL signs the token.

**Honest limit**: the vivo interface is not public. The delegate is generated,
and the generator can only name what the ROM shows. A method with a different
name stays a `TODO` in the output. Review it before you ship it, and never
invent a signature.

## 8. Signature and permissions

- **Do not add an APK** that asks for a signature permission. vivo system apps
  are signed with vivo's platform key, which this project does not have.
- The RRO overlay has `android:hasCode="false"` and asks for nothing.
- The bridge runs inside `system_server`, which already holds
  `USE_BIOMETRIC_INTERNAL`.
- **No `privapp-permissions` entry is needed.** See
  [`inject/privapp-permissions.add`](../hw/fingerprint/inject/privapp-permissions.add).
- Root (uid 0) bypasses signature checks in `checkComponentPermission`. That is
  a test tool, not a product.

## 9. Diagnostic plan on the device

### A. Is the HAL there and running?

```sh
ls -l /vendor/bin/hw | grep -i finger
cat /vendor/etc/vintf/manifest/*fingerprint*
lshal | grep -iE 'finger|keymaster|gatekeeper'
ps -A | grep -iE 'finger|bauth'
```

### B. Does the framework see a sensor?

```sh
adb shell dumpsys biometric
adb shell dumpsys fingerprint
```

- A sensor with strength strong: plan A worked. Go to enrollment.
- No sensor, HAL in `lshal`: the framework did not register it. Check the
  `config_biometric_sensors` array, then VINTF, then SELinux.
- No sensor, no HAL: the HAL did not start. Read case C.

### C. The service starts and dies in a loop

```sh
logcat -b all -d | grep -iE 'fingerprint|bauth|biometric' | tail -200
logcat -b crash -d
dmesg | grep -iE 'avc|tee|tz'
```

Read in this order:

1. `avc: denied` — SELinux. The denial names the domain, the type and the
   permission. Add exactly that rule.
2. `teecl` or `tzdaemon` errors — the TEE client cannot open a session.
3. `service not found` or `HIDL_FETCH` — the binary is missing, has no label, or
   the manifest does not match.
4. `bauth` errors — the HAL reached the trustlet and the trustlet refused.
   Usually calibration or `persist`, not the framework.

### D. Does the trustlet answer?

```sh
adb logcat -c
# start an enrollment in Settings
adb logcat -v time | grep -iE 'finger|bauth|teecl|tzdaemon|keymaster'
```

A trustlet that answers shows a session open, `preEnroll` and `postEnroll`. A
trustlet that refuses shows a `bauth` error and no `postEnroll`.

### E. Is the key side healthy?

```sh
adb shell cmd lock_settings get-disabled
adb shell dumpsys keystore2 | head -40
adb shell logcat -d | grep -iE 'km_compat|Keymaster|keymint'
```

`keystore2` on Android 17 still wraps a legacy Keymaster 4.x HAL through
`km_compat`. **Certain**, from the AOSP code path and from an Android 17 port
that runs on a Samsung vendor with `keymaster@4.x`.

### F. What to send back

The `probe.sh` report, `logcat -b all -d`, `dmesg`, `dumpsys biometric`,
`dumpsys fingerprint`, `lshal`, and the vivo `build.prop` lines with `finger`.

## 10. Risks and unknowns

| Risk | Level | Note |
|---|---|---|
| vivo `config_biometric_sensors` has no fingerprint entry | **Measured false**: `0:2:15` is present | Plan A is not needed |
| vivo does not mark the resource overlayable | Medium | Plan A fallback: patch `framework-res.apk` |
| vivo framework has no HIDL path | Medium | Plan C |
| vivo Settings enrollment is tied to the vivo HAL | Medium | Plan C, or the AOSP enrollment path |
| UDFPS circle missing | Medium | `config_udfps_sensor_props`; the ColorOS port had the same |
| `keystore2` cannot use Keymaster 4.0 | Low | `km_compat` still exists |
| Samsung HAL needs a Knox state | Low | LineageOS runs it with a tripped bit |

Unknown, one measurement each:

1. The vivo HAL version on X500 and its method set.
2. The vivo package that owns the enrollment UI.
3. Whether the vivo framework has a second, standard HAL path.
4. The UDFPS coordinates for the S20 panel.

## 11. Next action

1. Run the fingerprint workflow with the vivo system image as `system_image`
   (section 12). It prints the plan and fails with a clear message if the
   contract is not the expected one.
2. **Plan A is measured unnecessary** (section 5). Go to the library: put
   `android.hardware.biometrics.fingerprint@2.1.so` in `system/lib64` with
   `hw/fingerprint/install-lib.sh`, then flash and run the 10 lines of
   section 13.
3. **Plan A-patch**: patch `framework-res.apk` (option B in
   [`framework/README.md`](../hw/fingerprint/framework/README.md)).
4. **Plan B**: the sensor is declared; go to VINTF and SELinux, and run
   `probe.sh` on the phone.
5. **Plan C**: the bridge is the answer; patch the vivo client class (section
   7.1).

## 12. The workflow, and what it proves

`.github/workflows/fingerprint.yml` runs on every push that touches
`hw/fingerprint/`, and on demand with an image:

| Step | Input | Result |
|---|---|---|
| extract | `system_image` (URL or path) | `framework-res.apk` and `services.jar`, read with mount, debugfs or fsck.erofs |
| contract | those two files | plan A, A-patch, B or C, in `contract.md` |
| overlay | `android.jar` + the image's framework-res | builds the RRO and checks that it would install |
| bridge | `android.jar` + the image | compiles and dexes the Java bridge |
| verdict | the contract | fails with the reason when the vivo framework has no HIDL client |

A run without an image still builds the overlay against `android.jar` and
compiles the bridge. That is the green run that keeps the code honest.

## 13. Test on the phone

1. Put the library in `system/lib64` with `hw/fingerprint/install-lib.sh --tree <tree> --apply`, flash, boot. The overlay is not needed (section 5).
2. `adb shell ls -l /system/lib64/android.hardware.biometrics.fingerprint@2.1.so` — 190 984 bytes.
3. `adb shell lshal | grep -i 'biometrics.fingerprint'` — one entry, `registered`.
4. `adb shell dumpsys biometric` — one sensor, modality fingerprint, strength strong.
5. Settings, Security, Fingerprint: add a fingerprint, lift and place 20 times; the circle must sit on the sensor.
6. Lock the phone and touch the sensor: the lock screen opens on the home screen.
7. `adb shell dumpsys fingerprint` — the enrollment and `authenticated` counters move.
8. `adb logcat -b all -d | grep -iE 'avc: denied|not overlayable|HIDL_FETCH'` — nothing for the fingerprint path.
9. If the circle is wrong: add `config_udfps_sensor_props` with measured values, do not guess.
10. Send `dumpsys biometric`, `dumpsys fingerprint`, `lshal` and that logcat.
