# `verify/`: check the kit without a phone

Scripts in this folder, all run by `.github/workflows/fingerprint.yml`. Python 3 only; the SDK supplies `aapt2`, `apksigner` and `d8`.

| Script | Input | What it answers |
|---|---|---|
| `extract-framework-res.sh` | a system image (ext4, erofs, sparse, or a zip) | where `framework-res.apk` and `services.jar` are |
| `read-contract.py` | those two files | which plan: A, A-patch, B or C (see `docs/FINGERPRINT.md` section 3.3) |
| `check-overlay.sh` | `android.jar`, and the image's framework-res | does the RRO build, and would it install on that framework |
| `check-bridge.sh` | `android.jar`, optionally the image | does the Java bridge compile and dex |
| `arsc.py` | any APK | one resource, its values, and its overlayable status |

## Usage

```sh
# 1. the two files, out of an image
./extract-framework-res.sh --input system.img --out out/fp

# 2. the plan
python3 read-contract.py --tree out/fp --report out/fp/contract.md

# 3. the overlay, checked against that framework
./check-overlay.sh --android-jar "$ANDROID_JAR" --framework-res out/fp/framework-res.apk

# 4. the bridge
./check-bridge.sh --android-jar "$ANDROID_JAR" --tree out/fp
```

## Meaning of "would install"

`check-overlay.sh` proves: a valid signed package with no permission, target `android`, `isStatic=true`, the array `0:2:15` inside, the target framework has the resource, and the target marks it overlayable. It cannot prove that a device accepts it. The final check is `cmd overlay list` on the phone (docs section 13).

## arsc.py

No aapt2 is needed to read a target. It parses `resources.arsc` directly: string pools, type chunks, simple and complex entries, and the overlayable chunk (`0x0204`) with its policy chunks (`0x0205`), whose resource ids decide whether a static overlay is allowed.

```sh
python3 arsc.py --apk framework-res.apk --resource array/config_biometric_sensors
python3 arsc.py --apk framework-res.apk --resource array/config_biometric_sensors --field overlayable
```

## Limits

- `super.img` is not split. Dump the system partition first (`payload-dumper-go -p system`), then pass `system.img`.
- f2fs images are not read directly. Mount one with sudo, or convert it.
- The HIDL contract check is a raw byte search of `classes*.dex`. A name that survives R8 is a match; a renamed one is not. That is enough for `IBiometricsFingerprint`, which the framework must keep for the HAL to bind.
