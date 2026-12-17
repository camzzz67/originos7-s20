# `hw/health/`: the health HAL path for Android 17 `system_server`

## Why it matters

`BatteryService.onStart()` calls `HealthServiceWrapper.create()`. Android 17
tries AIDL `android.hardware.health.IHealth` first, then HIDL
`android.hardware.health@2.x::IHealth` through `HealthServiceWrapperHidl`.
Only the total absence of both makes `BatteryService` throw and
`system_server` restart in a loop (`docs/BOOT-DIAG.md` section 17.3).
A HIDL 2.1 service is enough; no AIDL service is required when the HIDL client
is on the `system_server` classpath.

## What is measured, and what is not

| Side | Repository evidence | Still unmeasured |
|---|---|---|
| vendor service | ColorOS 16.0.5 vendor has `bin/hw/android.hardware.health@2.1-service-samsung`, and its closure is resolved (`reports/hidl-closure.md` section 1, `docs/REBASE-BUILD.md` section 3.3). The Android 11 factory vendor declares HIDL 2.0 and 2.1 plus `@2.1::IHealth/default`, and has the 194-byte rc (`docs/VENDOR-LEVEL.md` sections 2-3, `docs/VENDOR-INIT.md` line 64). | That the ColorOS vendor tree carries the same rc/manifest text (not written in the reports); that the service starts on this kernel. |
| system client | AOSP 17 keeps the HIDL fallback (`docs/BOOT-DIAG.md` section 17.3). | Whether the vivo framework ships `/system/framework/android.hardware.health-V2.0-java.jar`; `services.jar` was not read for `HealthServiceWrapperHidl`; `framework.jar` was not read (`docs/VIVO-SERVICES.md` section 1). |

`tools/device/read-images.sh` answers the two questions on a real image
(`/system/framework/*health*.jar`, `/vendor/bin/hw/...`, its rc). It has not
been run here: the 5.8 GiB zip is not on the project disk.

## What the fix is

Run `health_fix.py` on the next extracted build tree, before packing:

```sh
# read only, prints every half
python3 hw/health/health_fix.py --tree work/rebuild --check

# add the missing vendor rc / VINTF fragment and the system HIDL jar
python3 hw/health/health_fix.py --tree work/rebuild --apply \
    --health-jar /path/to/android.hardware.health-V2.0-java.jar

# remove only what --apply created (hash-checked)
python3 hw/health/health_fix.py --tree work/rebuild --revert
```

The tool never invents a binary and never overwrites a file:

- **Vendor present, rc or VINTF missing** -> copies the two minimal templates
  in `templates/vendor/` into the vendor tree:
  - `etc/init/android.hardware.health@2.1-service-samsung.rc`:
    `service vendor.health /vendor/bin/hw/android.hardware.health@2.1-service-samsung`,
    `class hal`, `user system`, `group system`.
  - `etc/vintf/manifest/android.hardware.health@2.1-samsung.xml`: HIDL 2.0
    and 2.1, `@2.1::IHealth/default`.
  - These are `vendor` files: rebuilding `vendor.img` is required.
- **Vendor binary absent** -> the tool stops (`BLOCKED`): the binary belongs to
  the `vendor` image (ColorOS vendor or the Android 11 factory vendor); use a
  vendor that has it.
- **System HIDL jar missing** -> copies `--health-jar` to
  `/system/framework/android.hardware.health-V2.0-java.jar` (a `system` file;
  rebuild `system.img`). It verifies that the jar is a valid zip whose
  `classes*.dex` names `android/hardware/health/V2_0` or `V2_1` `IHealth`.
  The intended source is the Samsung `G981BXXSNHYB1` `system` image already
  measured for other prebuilts (`reports/hidl-closure.md` section 2), or an
  AOSP 17 prebuilt of the same HIDL Java package. Its presence in that image
  has not been measured in this repository.
  If `services.jar` does not name `HealthServiceWrapperHidl`, the tool prints
  a `NOTE`: then the vivo build has no HIDL wrapper and adding the jar is not
  enough; the alternative is a compiled AIDL health service in `system_ext`
  (AOSP `hardware/interfaces/health/aidl/default`, described in
  `docs/BOOT-DIAG.md` section 17.4). That binary is not in this repository and
  is not built here.
- The tool also reports `android.hidl.base-V1.0-java.jar` if absent from
  `/system/framework`; a HIDL Java client needs the HIDL base classes on its
  classpath.

`--check` exits 0 only when the vendor binary, rc, VINTF declaration and a
system `*health*.jar` are all present. It exits 3 when a change is needed and
2 on a bad input. No image is built or modified by this directory.
