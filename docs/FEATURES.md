# What the build provides, feature by feature

This table describes what the build puts into the image and what is missing in
the files. It gives no device result: it does not announce a boot, and it does
not refuse one either.

## How to read the columns

| Column | Meaning |
|---|---|
| What the build provides | the files, services and configurations present in the images produced |
| What is missing | the missing part, or the condition the repository cannot fill alone |
| Evidence | the file or the script that establishes the line |

## Table

| Feature | What the build provides | What is missing | Evidence |
|---|---|---|---|
| Boot chain | `boot.img` built from `kernel/`, pinned hash; `dtbo` from ArtisanROM; patched `vbmeta`, check off, permissive kernel | nothing more in the repository: the permissive kernel is needed, otherwise RKP and Knox reboot the phone | `kernel/boot-pinned.txt`, `ci/build16.sh`, `docs/BOOT-PATCHES.md` |
| Wi-Fi | Samsung `vendor` with its HALs and drivers | the interface between the vivo framework and the Samsung `vendor` | `service-wifi.jar`, `docs/VNDK-APEX.md` |
| Bluetooth | same, plus the Samsung Bluetooth stack | same dependency as Wi-Fi | `libbluetooth_jni.so`, 54 `HIDL::IBluetoothHci` symbols |
| Screen | Samsung panel and `vendor`, HIDL 2.3 composer | the resolution and the density are set in `build.prop`, to compare with the panel | `docs/AFFICHAGE-HIDL.md` |
| Touch | touch driver of the `vendor` | dead zones and multi-touch are not set in the repository | `vendor/etc/fstab.exynos990` |
| USB and ADB | kernel and `vendor`, `adbd` of the vivo system | nothing: the ADB mode is also used to collect logs | `docs/DIAG.md` |
| Mobile data and calls | the Android 17 RIL, which tries HIDL `V1_6`, `V1_5`, `V1_4` before AIDL; Samsung radio stack | an `ImsService` linked to the framework and the `CarrierConfig` of the operator | `RIL.java:728-754`, `docs/TELEPHONIE.md` |
| VoLTE and Wi-Fi calls | same IMS stack | the vivo IMS waits for the vivo radio | `docs/TELEPHONIE.md` |
| Fingerprint | Samsung sensor and its secure chip in the `vendor`; Samsung HAL 2.3 | the bridge with the vivo framework: the vivo TA does not run on the Exynos TEE | `docs/FINGERPRINT.md` |
| Main camera | a `vendor` that declares `android.hardware.camera.provider` 2.6; the binary knows 2.4 to 2.7 | a third-party app, for example GCam for Exynos: the vivo app waits for its services | `docs/CAMERA.md` |
| Ultra wide and telephoto | the same lenses, exposed by the Samsung `vendor` | the exposure of the lenses hidden by Samsung | `docs/CAMERA.md` |
| vivo camera app with its modes | the app is in the image (540 MiB) | the vivo hardware and its TA: `cameraserver` is linked to `vendor.vivo.hardware.camera.provider@1.0.so` | `docs/CAMERA.md` |
| 120 Hz | FHD mode declared, Samsung `vendor` | the heat has to be measured on the device | `docs/DISPLAY.md` |
| AOD | vivo service and Samsung service in both images | one screen state for both services: they are separate | `docs/DISPLAY.md` |
| Root | four methods to choose from: Magisk and APatch patched onto the `boot.img` of the repository, KernelSU-Next and ReSukiSU built into the kernel by `kernel/build-kernel.sh ROOT_DRIVER=…` | one root at a time; taking over depends on the kernel, on Knox and on RKP, and is read in the log after the flash | `docs/ROOT.md` |
| Play Store | GApps injected into `product` before `mkfs.erofs`, with their privileged permissions | the injection must stay in `product` or `system_ext`: anywhere else, nothing reaches the phone | `docs/GAPPS-MAGISK.md` |
| 3 GHz overclock | nothing: the build does not touch the frequencies | a kernel and a supply that keep up; the kernel label announces 3016 MHz, about 2834 in reality | `docs/KERNEL.md` |

## See also

- Detailed limits: [docs/FEASIBILITY.md](FEASIBILITY.md)
- Checks the build runs: [docs/STATUS.md](STATUS.md)
- Root and GApps: [docs/ROOT-MAGISK.md](ROOT-MAGISK.md), [docs/GAPPS-MAGISK.md](GAPPS-MAGISK.md)
