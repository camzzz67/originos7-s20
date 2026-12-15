# `hw/fingerprint/` — fingerprint work for OriginOS 7 on `x1s`

This folder holds the files for the fingerprint feature. The measured
inventory of both images, and the verdict, are in
[docs/FINGERPRINT-FEASIBILITY.md](../../docs/FINGERPRINT-FEASIBILITY.md). The
planning document is [docs/FINGERPRINT.md](../../docs/FINGERPRINT.md).

**Nothing here is tested on a phone.** Nothing here is applied by the current
build. The build chat must copy these files into the image.

The overlay and the bridge are compiled and checked by
[`.github/workflows/fingerprint.yml`](../../.github/workflows/fingerprint.yml),
which takes a system image as input. Read `verify/README.md` for the four
scripts and what each one proves.

## Order of work

Three plans, cheapest first. Read `docs/FINGERPRINT.md` section 3 to choose.

| Plan | Folder | What it is |
|---|---|---|
| A | `framework/` | static RRO that declares the Samsung sensor to the vivo framework |
| B | `vintf/`, `sepolicy/`, `props/` | VINTF entry, SELinux rules, properties |
| C | `bridge/` | Java layer that serves the vivo HAL from the Samsung HAL |

## Contents

| File | What it is | Applied by |
|---|---|---|
| `measure.sh` | read-only inventory of the vendor and system images: paths, sizes, modes, SHA-256, `NEEDED` | you, on the images |
| `install-lib.sh` | fetches, verifies and puts `android.hardware.biometrics.fingerprint@2.1.so` in `system/lib64` | the build, before packaging |
| `verify/check-lib.sh` | fails when that library is absent from the tree, or is not the pinned file | the build, before packaging |
| `verify/check-needed.sh` | fails when a `NEEDED` library of the Samsung service is absent from the tree | the build, before packaging |
| `probe.sh` | read-only diagnostic, writes `/sdcard/fp-report/` | you, with `adb` |
| `verify/extract-framework-res.sh` | reads `framework-res.apk` and `services.jar` from a system image | CI, or you |
| `verify/read-contract.py` | decides plan A, A-patch, B or C from those two files | CI, or you |
| `verify/check-overlay.sh` | builds the RRO and checks that it would install | CI, or you |
| `verify/check-bridge.sh` | compiles and dexes the Java bridge | CI, or you |
| `verify/arsc.py` | reads one resource and its overlayable status from any APK | the checks |
| `bridge/stubs/` | API-shaped HIDL classes, for the compiler only | `verify/check-bridge.sh` |
| `framework/overlay/` | RRO source: `config_biometric_sensors` = `0:2:15` | `framework/build-overlay.sh` |
| `framework/build-overlay.sh` | builds and signs the RRO | you, on the build machine |
| `framework/README.md` | plan A, plan B fallback, and the two checks that choose | — |
| `bridge/java/` | `SamsungHal`, `VivoBridge`, `BridgeCallback` | `bridge/build.sh` |
| `bridge/extract-vivo-hal.sh` | reads the vivo HAL contract from the ROM | you, on the build machine |
| `bridge/gen-vivo-stub.py` | writes the vivo-side adapter from that contract | after the extractor |
| `bridge/build.sh` | compiles, dexes, merges into the vivo jar | you, on the build machine |
| `bridge/Android.bp` | same, for a source build | an AOSP tree |
| `bridge/README.md` | plan C, and its honest limits | — |
| `inject/inject.sh` | copies everything into an extracted tree, dry run by default | you |
| `inject/README.md` | destination, mode, owner, label for each file | — |
| `inject/privapp-permissions.add` | the record that no entry is needed | — |
| `inject/file_contexts.add` | labels, and why none are needed for our files | — |
| `props/fingerprint.prop` | property template, no active line yet | the build, after the probe |
| `sepolicy/fingerprint_vendor.te` | allow rules for the framework to reach the HAL | the build, only if `avc: denied` |
| `sepolicy/fingerprint_file_contexts` | labels for the HAL binary and its `.rc` | the build, only if the label is missing |
| `vintf/framework_compatibility_matrix_fingerprint.xml` | HIDL 2.1 entry for the framework matrix | the build, only if absent |

## How to use it

0. Measure the two images before anything else:

   ```sh
   sh hw/fingerprint/measure.sh --vendor work/base/vendor.img \
                                --system work/vivo/system.img
   ```

   It needs `dump.erofs` 1.8 or later, and writes nothing.

1. Put the library in the tree, then check it:

   ```sh
   sh hw/fingerprint/install-lib.sh --tree out --apply
   sh hw/fingerprint/verify/check-needed.sh --tree out
   ```

2. Run the probe on the phone, from the PC:

   ```sh
   sh tools/device/fingerprint-check.sh
   ```

   Or by hand:

   ```sh
   adb push hw/fingerprint/probe.sh /data/local/tmp/
   adb shell sh /data/local/tmp/probe.sh
   adb pull /sdcard/fp-report
   ```

3. Read `docs/FINGERPRINT.md` section 11 with the report in hand.
4. Apply only the plan the report asks for. Each folder says when.

## Rules

- Do not add an APK that asks for a signature permission. vivo system apps are
  signed with vivo's platform key.
- Do not replace `services.jar` or any vivo system app.
- Do not set a property that the probe did not show as read.
- Do not write "works" before a test on an SM-G980F or SM-G981B.
