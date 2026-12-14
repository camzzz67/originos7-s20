## 17. `health` and `radio`: what the system asks for, what the vendor serves, and whether boot stops

State: 14 December 2026. This section settles the last probable blocker. It
cites the framework source by file and line, and it corrects row 16 of 11.2.

### 17.1 What the vivo system expects

The framework manifest of the vivo system declares **no** `health` and **no**
`radio` entry (`system/etc/vintf/manifest.xml`, 2 718 bytes, 13 `<hal>`, and
none of them these two). That is normal: a framework manifest lists what the
system **serves**. What it **requires** is in its compatibility matrix, and
`docs/REFERENCE-IMAGE.md` section 6 measured those files:

| File of the vivo system | `health` entries | `radio` entries |
|---|---:|---:|
| `system/etc/vintf/compatibility_matrix.202504.xml` | 1 | 9 |
| `system/etc/vintf/compatibility_matrix.202604.xml` | 1 | 10 |

The content of level 202604 is AOSP's, `hardware/interfaces/compatibility_matrices/compatibility_matrix.202604.xml`.
Read there, the entries are:

```xml
<hal format="aidl">
    <name>android.hardware.health</name>
    <version>3-4</version>
    <interface><name>IHealth</name><instance>default</instance></interface>
</hal>
<hal format="aidl">
    <name>android.hardware.health.storage</name>
    <version>1</version>
    <interface><name>IStorage</name><instance>default</instance></interface>
</hal>
```

and for the radio, ten entries, all `format="aidl"`: `radio.config`
`IRadioConfig/default` 3-4; `radio.data` `IRadioData`, `radio.messaging`
`IRadioMessaging`, `radio.modem` `IRadioModem`, `radio.network`
`IRadioNetwork`, `radio.sim` `IRadioSim`, `radio.voice` `IRadioVoice`, all 3-4
with `slot1`, `slot2`, `slot3`; `radio.sap` `ISap` 1 with the same three
instances; `radio.ims` `IRadioIms` 2-3 and `radio.ims.media` `IImsMedia` 2-3.

**Zero HIDL entry.** Level 202604 requires AIDL only, and that is the whole
difference with this vendor: `docs/VENDOR-LEVEL.md` section 4 counted 92 HAL in
that matrix, 0 HIDL. So the system asks for AIDL names that the vendor does not
have, and the vendor declares HIDL names that the matrix does not list.

That mismatch is a `checkvintf` matter, not a boot gate: row 17 of 11.2 stands
(`init` does not link `libvintf`, no `checkvintf` runs at boot). What decides
the boot is the **client code** in the framework, and that code accepts HIDL.

### 17.2 What the factory `x1s` vendor serves

| Item | Measurement | Source |
|---|---|---|
| `android.hardware.health` 2.0, HIDL, hwbinder | declared in `vendor/etc/vintf/manifest.xml` | `docs/VENDOR-LEVEL.md` section 2 |
| `android.hardware.health` fqname `@2.1::IHealth/default` | declared in `vendor/etc/vintf/manifest/android.hardware.health@2.1-samsung.xml`, with `vendor.samsung.hardware.health` 2.0 | `docs/VENDOR-LEVEL.md` section 3 |
| health service unit | `vendor/etc/init/android.hardware.health@2.1-service-samsung.rc` | `docs/VENDOR-INIT.md`, line 194 |
| `android.hardware.radio` 1.5, `IRadio/slot1` and `/slot2` | `vendor/etc/vintf/manifest/vendor.samsung.hardware.radio_manifest_2_30.xml` | `docs/VENDOR-LEVEL.md` section 3 |
| `android.hardware.radio` 1.2, `ISap/slot1`, `/slot2`; `radio.config` 1.1 | same fragment | same |
| radio binary | `vendor/bin/hw/rild` **present** in the LineageOS `x1s` vendor (253 452 288 bytes, sha256 `6c2103a1…`) | `docs/VENDOR-GAPS.md` section 5 |
| radio binary in **this build's** vendor | `no rild in the vendor image` | `reports/preflight.txt`, line C12 |

The last two rows disagree, and they are about two different images: C13 of the
same report says the vendor in the zip is the factory one (1 072 431 104 bytes,
sha256 `1c08aef3…`), while the `rild` sighting is on the LineageOS vendor. So
in the build as it stands, the radio is declared and not implemented. That is
measurable in one place: the file list of the vendor image, `vendor/bin/hw/`,
which holds no `rild`.

### 17.3 Does a missing AIDL `health` keep `system_server` from starting?

No. The framework has a HIDL path, and it is used when the AIDL one fails. The
chain, read in `frameworks/base`, branch `main`:

| File | Line | What happens |
|---|---:|---|
| `services/core/java/com/android/server/BatteryService.java` | 485 | `onStart()` calls `registerHealthCallback()` |
| same | 516 | `registerHealthCallback()` begins |
| same | 520 | `mHealthServiceWrapper = HealthServiceWrapper.create(this::update)` |
| `.../health/HealthServiceWrapper.java` | 127 | tries `new HealthServiceWrapperAidl(...)` |
| `.../health/HealthServiceWrapperAidl.java` | 74-84 | `waitForDeclaredService` returns null, `NoSuchElementException` |
| `.../health/HealthServiceWrapper.java` | 128-132 | catches it, builds `HealthServiceWrapperHidl` instead |
| `.../health/HealthServiceWrapperHidl.java` | 49 | `INSTANCE_VENDOR = "default"` |
| same | 264-265 | `android.hardware.health.V2_0.IHealth.getService("default", true)` |
| same | 205-212 | throws `NoSuchElementException` only when no HIDL service answers |
| `services/java/com/android/server/SystemServiceManager.java` | 281-283 | wraps the exception in `RuntimeException("Failed to start service …")` |
| `services/java/com/android/server/SystemServer.java` | 1429 | `startService(BatteryService.class)`, inside `startCoreServices` |
| same | 975-987 | `startCoreServices` runs inside `try`; `catch (Throwable ex)` logs and **rethrows** |

Two outcomes, and only two:

1. A HIDL `android.hardware.health@2.1::IHealth/default` answers:
   `HealthServiceWrapper.create` succeeds on the second branch. `BatteryService`
   starts, `/sys/class/power_supply` is read through the HAL, the gauge shows.
   **No AIDL needed.**
2. No `IHealth` at all, AIDL or HIDL: `NoSuchElementException` leaves
   `onStart()`, `SystemServiceManager` wraps it, `SystemServer` rethrows it out
   of `run()`, the process dies, zygote starts it again. This is a boot loop,
   not a black-screen detail.

`BatteryService` also waits at most 1 000 ms for the first update
(`HEALTH_HAL_WAIT_MS`, line 133), so a slow service delays the boot by one
second, never more.

Row 16 of 11.2 said "no HIDL path, AIDL only". That is wrong for this
framework, and 17.3 replaces it: there **is** a HIDL path, at
`HealthServiceWrapper.java:131`.

The remaining unknown is not the code but the vivo build: the fallback needs
`android.hardware.health-V2.0-java` on the `system_server` classpath. The vivo
framework keeps the HIDL radio classes (`docs/TELEPHONIE.md` section 5 read
`V1_4`/`V1_5`/`V1_6` in its RIL), so a HIDL-carrying framework is likely, and
it is not measured. One command decides it on the device:
`ls /system/framework | grep health`.

### 17.4 The smallest correction, if the device says the service is absent

Measure first, then choose. On the phone, with the port booted enough for `adb`:

```sh
adb shell lshal | grep -E 'health|radio'      # is the service registered?
adb shell logcat -d | grep -iE 'health:|hwservicemanager' | head -40
```

| Result | Meaning | Correction |
|---|---|---|
| `@2.1::IHealth/default` listed | the HAL is there | nothing to write. Battery works; the cause of a black screen is elsewhere |
| nothing for health | the service did not start | read the `init` log for `android.hardware.health@2.1-service-samsung`, then fix that unit, not the framework |
| `E HealthService: cannot register callback` | neither AIDL nor HIDL answered | add the AIDL service below |

The AIDL service, when it is really needed, is AOSP's own
`hardware/interfaces/health/aidl/default` (`android.hardware.health-service.example`).
It is C++ source, it reads `/sys/class/power_supply/*` directly, and it needs
no binary that we do not have:

- binary: `system_ext/bin/hw/android.hardware.health-service.example`
- init: `system_ext/etc/init/android.hardware.health-service.example.rc`
  (`service vendor.health /system_ext/bin/hw/…`, `class hal`,
  `user system`, `group system`)
- VINTF: `system_ext/etc/vintf/manifest/android.hardware.health-service.example.xml`
  with `<hal format="aidl"><name>android.hardware.health</name>`
  `<version>1</version><interface><name>IHealth</name><instance>default</instance></interface>`
- SELinux: `hal_health` execute label on the binary, and
  `hal_health_service` as its service type
- images to rebuild: `system_ext` only, then `super`

The service would answer `IHealth/default` at version 1 where the matrix asks
3-4. The framework does not check the version on this path
(`waitForDeclaredService(IHealth.DESCRIPTOR + "/default")`), so the gauge works;
a hand-run `checkvintf` would still report the version. Cost: one binary of a
few hundred kilobytes in `system_ext`.

Do not start with this. With a vendor that declares `@2.1::IHealth/default` and
a framework that has the HIDL fallback, the cheapest correct answer is to make
the existing service start.

### 17.5 `radio`: calls and data, not the boot

Same reading, for the radio (`frameworks/opt/telephony`, branch `main`,
`src/java/com/android/internal/telephony/RIL.java`, 6 393 lines):

| Line | What happens |
|---|---|
| 728 | `android.hardware.radio.V1_6.IRadio.getService(name, true)` |
| 736 | on failure, `V1_5.IRadio.getService` |
| 745 | on failure, `V1_4.IRadio.getService` |
| 753-754 | all three failed: `riljLoge("IRadio <1.4 is no longer supported.")` and the proxy stays null |

Nothing is thrown. A null proxy disables the radio commands of that slot; the
phone object, the telephony stack and the boot continue. The AIDL per-function
services are only tried when the HAL version is at least 2.0 (lines 708-710),
so the HIDL 1.5 of this vendor is the path the framework takes.

Consequence with the current build: the vendor declares `IRadio/slot1` and
`/slot2` and holds no `rild`, so no service registers, the RIL stays on the
null proxy, and there is **no call and no mobile data**. The boot is not
blocked, and the SIM, the network scan and the settings page follow the same
proxy: they report "radio unavailable".

Correction: the radio needs no system change and no proxy code. It needs a
vendor that runs `rild` with its libraries (`libsec-ril.so`, `cbd`,
`secril_config_svc`), which the LineageOS `x1s` vendor has and the factory one
in this build does not. `docs/NETWORK.md` sections 3 and 4 give the two routes;
the HIDL route needs no framework work because `RIL.java:736` already asks for
1.5.

### 17.6 What this section proves, and what it does not

Proved, by file and line: the framework accepts HIDL health, so an AIDL
`health` service is not required for the battery; only the total absence of
`IHealth` turns `BatteryService` into a fatal `system_server` error; a missing
radio HAL logs one line and costs calls and data, not the boot.

Not proved here: that the vivo framework carries
`android.hardware.health-V2.0-java`; that the factory vendor's health unit
starts on this kernel; that the vendor `bin/hw` really lacks `rild` (the
preflight report says so, the LineageOS listing says otherwise for a different
image). Three commands of 17.4 and 17.5's first row settle all three on the
phone.

