# Injection: where each file goes, and what it needs

Read this with `inject.sh` open. The script does the copies; this file says why.

## Where the files go

| File | Destination in the tree | Mode | Owner | SELinux label |
|---|---|---|---|---|
| `framework/out/OriginOS7FingerprintOverlay.apk` | `system_ext/overlay/` | 0644 | root:root | `system_ext_file` (default) |
| `bridge/out/vendor.vivo.hardware.biometrics.fingerprint-V2.0-java.jar` | `system/framework/` (replaces the vivo jar) | 0644 | root:root | `system_file` (default) |
| `sepolicy/fingerprint_vendor.te` | **not an image file** — vendor policy source | — | — | — |
| `sepolicy/fingerprint_file_contexts` | **not an image file** — merge into `vendor_file_contexts` | — | — | — |
| `vintf/framework_compatibility_matrix_fingerprint.xml` | merged into `system/etc/vintf/compatibility_matrix.xml` | 0644 | root:root | `system_file` |
| `props/fingerprint.prop` | appended to `vendor/build.prop` | 0644 | root:root | `vendor_file` |

## Permissions

- **No `privapp-permissions` entry is needed.** Nothing here is an APK that
  asks for a signature permission. The overlay has `android:hasCode="false"`,
  and the bridge runs inside `system_server`, which already holds
  `USE_BIOMETRIC_INTERNAL`.
- If you later add an APK, it needs the vivo platform key. You do not have it.
  Do not add an APK.
- The overlay must be readable by the system: `0644`, `root:root`.

## SELinux

- The overlay APK in `system_ext/overlay` gets `system_ext_file` from the
  existing `system_ext_file_contexts`. No new rule.
- The bridge jar in `system/framework` gets `system_file`. No new rule.
- The rules in `sepolicy/fingerprint_vendor.te` are for the **HAL and the
  framework client**, not for these files. They are needed only if `avc: denied`
  appears. They must be compiled into vendor policy, which this project does not
  build. Give them to whoever builds the vendor policy, or convert them to a
  `sepolicy` patch for the Samsung vendor tree.

## VINTF

Two sides, two files:

1. **Vendor manifest** (already in the Samsung vendor): declares
   `android.hardware.biometrics.fingerprint@2.3::IBiometricsFingerprint/default`.
   Check it, do not add it.
2. **Framework compatibility matrix** (vivo system): must allow HIDL 2.3 for
   fingerprint. If it does not, `servicemanager` will not hand the HAL over.
   `inject.sh` inserts the block from `vintf/` before `</compatibility-matrix>`.

## Order of work

1. `probe.sh` on the phone. Read the report.
2. `framework/README.md` step "What to check first, on the ROM". This decides
   between option A, B and C.
3. `inject.sh --tree <dir> --overlay <apk>` (dry run, then `--apply`).
4. Only if the framework has no HIDL path: build and inject the bridge.
5. Flash, then `probe.sh` again and compare.

## What this kit does not do

- It does not build the zip.
- It does not compile SELinux policy.
- It does not sign anything with the vivo platform key.
- It does not touch `ci/`.
