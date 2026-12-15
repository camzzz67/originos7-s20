# Framework side: declare the Samsung sensor to the vivo framework

The vivo framework does not search for a fingerprint HAL. Like AOSP, it reads a framework resource and builds one sensor per entry:

```xml
frameworks/base/core/res/res/values/config.xml
    <string-array name="config_biometric_sensors">
        <item>0:2:15</item>
    </string-array>
```

Fields are `sensorId:modality:strength`. Modality `2` is `TYPE_FINGERPRINT`. Strength `15` is `BIOMETRIC_STRONG` (`0xF`).

`AuthService.onStart()` reads the array, builds one `SensorConfig` per entry, and calls `FingerprintService.registerAuthenticators(...)`. For a HIDL entry, `FingerprintSensorConfigurations.addHidlSensors()` runs and the provider binds `android.hardware.biometrics.fingerprint@2.3::IBiometricsFingerprint/default`.

The AOSP code path was read in `AuthService.java` and `FingerprintSensorConfigurations.java` on Android 17 `main`. The `hidl/` directory is still present in the fingerprint service on `main`.

If the vivo `config_biometric_sensors` has no fingerprint entry, the framework reports no sensor even when the Samsung HAL runs. This is a likely cause of a missing fingerprint on this port. It needs no code change.

## Option A: static RRO (try first)

Safe. It does not change `framework-res.apk` or re-sign a system APK.

```sh
./build-overlay.sh --android-jar <android.jar>      # aapt2, zipalign, apksigner, a JDK
# static checks, the same ones CI runs:
../verify/check-overlay.sh --android-jar <android.jar> --framework-res <tree>/framework-res.apk
# then, in the extracted tree:
cp out/OriginOS7FingerprintOverlay.apk  <tree>/system_ext/overlay/
chmod 0644 <tree>/system_ext/overlay/OriginOS7FingerprintOverlay.apk
```

`hw/fingerprint/inject/inject.sh` performs this copy.

Check on the phone:

```sh
adb shell cmd overlay list | grep originos7
adb shell dumpsys biometric | head -30
```

The overlay must show as `[x]` (enabled). If logcat reports `not overlayable` or `overlay ... is not allowed`, vivo does not mark the resource as overlayable. Use option B.

## Option B: patch `framework-res.apk`

Fallback. More invasive; it changes a signed system APK.

1. Decode: `apktool d -f -s framework-res.apk -o fr`.
2. Edit `fr/res/values/*.xml`: add the item to `config_biometric_sensors`, or create `fr/res/values/zz_fingerprint.xml` with the array from `overlay/res/values/config.xml`.
3. Rebuild: `apktool b fr -o framework-res-new.apk`.
4. Sign with the platform key of the ROM if available. Without the key, test unsigned first: `framework-res.apk` is loaded from `/system`, and a wrong or missing signature can stop boot at package scan.
5. Replace `<tree>/system/framework/framework-res.apk`. Keep a copy.

Risk: a broken `resources.arsc` causes a boot loop. Keep the original file and a working `boot`/`system` backup before flashing.

## Option C: vivo HAL path

If the vivo framework has no HIDL code path (vivo removed it), options A and B do not help. The framework then speaks only `vendor.vivo.hardware.biometrics.fingerprint`. Use the Java bridge in [`../bridge/`](../bridge/README.md).

## Check the ROM first, without the phone

One command performs both checks and names the plan:

```sh
../verify/extract-framework-res.sh --input system.img --out out/fp
python3 ../verify/read-contract.py --tree out/fp --report out/fp/contract.md
```

By hand:

```sh
# the array as vivo ships it
python3 ../verify/arsc.py --apk out/system/framework/framework-res.apk \
  --resource array/config_biometric_sensors

# does the vivo framework still contain the HIDL path?
unzip -p out/system/framework/services.jar classes.dex > /tmp/s.dex
strings /tmp/s.dex | grep -iE 'IBiometricsFingerprint|HidlToAidl|defaultHIDL'
```

- Array has a fingerprint entry and HIDL strings are present: no framework change. Continue with VINTF and SELinux.
- Array has no fingerprint entry and HIDL strings are present: use option A.
- HIDL strings are absent: use option C.

## UDFPS position

The in-display sensor also needs `config_udfps_sensor_props` (an int array: sensor id, centre X, centre Y, size) for the circle. Without it, the sensor works but the UI does not draw the prompt. Read the values from the One UI `framework-res.apk` of the same model, or measure them. Do not guess them.
