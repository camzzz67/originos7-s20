
### 19.4 Which photo app to use

**Open Camera, already in the build.** It is the best choice for this port, and
the reasons come from the measurements above, not from taste.

| Fact | Value |
|---|---|
| Package | `net.sourceforge.opencamera` |
| Version | 1.57, `versionCode` 97, target SDK 36 |
| Licence | GPLv3, source at <https://sourceforge.net/p/opencamera/code/> |
| APK | 5 187 066 B, sha256 `4a9c6d8c98d536e8858bb15c15aa405124e4190a23fe641e6e53cbeb35a930d9` |
| Signer | sha256 `438991c968e8d308ca34078d37511c90c502d596baf9f0d0c5fbd1c9bf67df6d` |
| Where it lands | `system/priv-app/OpenCamera/OpenCamera.apk` |
| Who puts it there | `hw/camera/opencamera/install.sh`, called by `ci/build9.sh` |

Why it fits this port:

1. It uses the public Camera2 API only. It needs no vendor tag section, no
   `vendor.samsung.*` extension, no Samsung package name, and no vivo service.
   Everything it asks for is in the matrix match of section 19.2.
2. It is pinned: `opencamera.conf` holds the size, the sha256, the signer, the
   version, the permission list and the three intents. `apkcheck.py` refuses a
   different APK at build time, so a silent change is impossible.
3. It is free software under GPLv3, so it can stay in a ROM that redistributes
   it without a licence question.
4. It costs nothing extra: it is already in the tree, and its permissions are
   all runtime permissions, so no privapp allowlist entry is needed.

The other two options, and why they lose:

- **The vivo app:** needs `vendor.vivo.hardware.camera.provider`,
  `vivopostproc`, `vop`, `cameralog`, its vendor tag section and the vivo
  calibration files. None of it exists here, and it does not fit in the
  partition budget. It is also removed by the name filter of `ci/build6.sh`.
- **A second app for photo quality:** GCam `LMC8.4 R15` (`_ruler` variant,
  package `com.samsung.android.ruler`) is the only third-party photo app with
  published success on Exynos 990. It is closed source, it is not shipped by the
  build, and it brings its own HDR+ pipeline on top of the same Camera2 API. It
  is worth one manual install after the test, never a promise.
