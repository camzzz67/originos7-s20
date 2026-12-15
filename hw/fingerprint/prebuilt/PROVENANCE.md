# Provenance: `android.hardware.biometrics.fingerprint@2.1.so`

Record of the file that belongs at
`hw/fingerprint/prebuilt/system/lib64/android.hardware.biometrics.fingerprint@2.1.so`.

| Field | Value |
|---|---|
| File | `system/lib64/android.hardware.biometrics.fingerprint@2.1.so` |
| Size | 190 984 bytes |
| SHA-256 | `f5be5187cf0bc821f2742cdde42d53975d2894f1c438c47745c85ba4ce3c4225` |
| Licence | Apache License 2.0 |
| Modified | No. Byte for byte the file that was in the image |

## Origin

- Project: Android Open Source Project (AOSP), `hardware/interfaces/biometrics/fingerprint/2.1/`.
- Interface: HIDL 2.1 `IBiometricsFingerprint`, arm64-v8a (`SONAME` exact).
- Not a Samsung or vivo blob: it is AOSP interface code, published by Google
  under Apache 2.0.

## Image it was extracted from

- LineageOS 18.1 GSI, Android 11, arm64, A-only, built by AndyYan.
- Archive: `lineage-18.1-20240121-UNOFFICIAL-arm64_bvS.img.xz`, 584 139 940 bytes,
  SHA-256 `ee126763ee3a03518d829c9ae08204a535342c062936b3124bd0e93e623ff941`.
- URL: <https://sourceforge.net/projects/andyyan-gsi/files/lineage-18.x/lineage-18.1-20240121-UNOFFICIAL-arm64_bvS.img.xz/download>.
- Path inside the image: `/system/lib64/android.hardware.biometrics.fingerprint@2.1.so`.
- Extracted with `hw/fingerprint/fetch.sh` on 2026-12-13, and again on
  2026-12-14. The archive hash and the library hash are the ones pinned in
  `hw/fingerprint/lib64.sha256`.

## Licence

Apache License 2.0, <https://www.apache.org/licenses/LICENSE-2.0>. The AOSP
licence page is <https://source.android.com/docs/setup/about/licenses>. The
file is redistributed unmodified, with this notice, as Apache 2.0 requires.

## Check

```sh
sh hw/fingerprint/verify/check-lib.sh --tree <tree>
sha256sum hw/fingerprint/prebuilt/system/lib64/android.hardware.biometrics.fingerprint@2.1.so
```

The expected size and sha256 are in `hw/fingerprint/lib64.sha256`, the one
place both the build checks and `tools/device/fingerprint-check.sh` read.
