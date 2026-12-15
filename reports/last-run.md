# Build report: last run

This page records the measured output of one build run. Each section keeps the values printed by the build tools for that run. Paths are CI runner paths.

## 1. Tools

```text
ok: lpmake
ok: lpunpack
ok: payload-dumper-go
ok: fsck.erofs
ok: mkfs.erofs
ok: brotli
ok: getfattr
```

## 2. vivo OTA

```text
- OTA: 12570 Mo
```

## 3. vivo partitions

```text
…
…
…
…
…
…
…
…
- system.img : 9348 Mo
- product.img : 380 Mo
- system_ext.img : 340 Mo
```

## 4. vivo trees

```text
ok: system extracted
ok: product extracted
ok: system_ext extracted
xattr selinux:
```

## 5. Largest folders in the vivo system tree

```text
- system extracted: 13169 Mo
- system.img     : 9348 Mo
```

## 6. ArtisanROM package

```text
- vendor: 1019 Mo, magic 5aafc287
- odm: 0 Mo, magic 35393461
- boot.img: 64 Mo
- dtbo.img: 8 Mo
getprop("ro.boot.em.model") == "SM-G980F" || getprop("ro.boot.em.model") == "SM-G981B" || abort("E3004: This package is for \"x1s\" devices; this is a \"" + getprop("ro.product.device") + "\".");
ui_print(" ");
ui_print("****************************************************");
ui_print("Welcome to ArtisanROM Aether 4.0.2 for Galaxy S20 (Exynos)!");
ui_print("ArtisanROM developed by Android Artisan @XDAforums");
ui_print("UN1CA build system coded by salvo_giangri @XDAforums");
ui_print("Special thanks to all ArtisanROM Maintainers, Contribuitors and Testers");
ui_print("****************************************************");
ui_print("One UI version: 8.5");
ui_print("Source: samsung/e2sxxx/essi:16/BP4A.251205.006/S926BXXSHDZI1:user/release-keys");
ui_print("Target: samsung/x1sxxx/x1s:13/TP1A.220624.014/G981BXXSNHYB1:user/release-keys");
ui_print("****************************************************");

# --- Start patching dynamic partitions ---

# Update dynamic partition metadata

assert(update_dynamic_partitions(package_extract_file("dynamic_partitions_op_list"), package_extract_file("unsparse_super_empty.img")));

# Patch partition system

ui_print("Patching system image unconditionally...");
show_progress(0.600000, 0);
block_image_update(map_partition("system"), package_extract_file("system.transfer.list"), "system.new.dat.br", "system.patch.dat") ||
  abort("E1001: Failed to update system image.");

# Patch partition vendor

ui_print("Patching vendor image unconditionally...");
show_progress(0.100000, 0);
block_image_update(map_partition("vendor"), package_extract_file("vendor.transfer.list"), "vendor.new.dat.br", "vendor.patch.dat") ||
  abort("E2001: Failed to update vendor image.");

# Patch partition product

ui_print("Patching product image unconditionally...");
show_progress(0.100000, 0);
block_image_update(map_partition("product"), package_extract_file("product.transfer.list"), "product.new.dat.br", "product.patch.dat") ||
  abort("E2001: Failed to update product image.");
```

## 7. Super partition budget

```text
- super group: 9000 Mo
- vivo system: 9348 Mo
- remaining: -348 Mo
FAIL: system is too large for the S20 super partition
```

## 8. GApps payload

```text
ok: GApps 519 Mo, sha256 ok
```

## 9. Run summary

```text
- date: 2026-12-15T20:53:54+00:00
- failures: 1
```

## 10. erofs-utils, the tool that writes system.img

```text
- mkfs.erofs in PATH is not the pinned 1.8.1 with --file-contexts
- building erofs-utils 1.8.1 from the pinned tarball, with selinux support
- mkfs.erofs: /usr/local/bin/mkfs.erofs, version 1.8.1, sha256 5bfaa9260e5f190c82984897fe24b78a6bbbe26dca946ed8f2a4d5b657014182
- source tarball: https://codeload.github.com/erofs/erofs-utils/tar.gz/refs/tags/v1.8.1, sha256 5dbf7b492f7682462b97a77121d43ca7609cd90e65f8c96931aefc820a6f0da3
- probe image: magic e2e1f5e0, feature_incompat 00000000
- OK: 1.8.1 writes layout 1, feature_incompat 0, with --file-contexts: what the 4.19 kernel mounts
```

## 11. Kernel of the package

```text
  - source pin: 44994560 bytes, sha256 3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652 (kernel.yml artifact boot.img (bpf111 @ 0fc53c9a5, run 49376770166, 2026-12-14))
  - kernel run: 49376770166 (last successful run of kernel.yml)
  - received: 44994560 bytes, sha256 3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652
  - fits: 16871424 bytes free in the boot partition
  - copied: /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img (sha256 3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652, unchanged)
  KERNEL_BOOT /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img 3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652
```

## 12. Debloat and rebuild

```text
- list: ci/debloat-content.txt
- removed: 0
- system.img: 9172 MiB
- budget: 9000 MiB
- left: -172 MiB
```

## 13. Patches applied to the tree

```text
- tree: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root
- system image root: vivo/root/system/system
- tree given to the system kits (holds system/): vivo/root/system
- vivo neutralize services
  verdict: ok
  active .rc files: 69 (22 of them .rc.off)
  applied: 33 change(s). Backup: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/vivo-off-system
- init: 22 neutralised .rc, 69 active .rc left, list asks 22
- boot 01 triplet: skipped, no base tree (BASE_TREE is not set)
- boot 02 vivo services
  verdict: FAIL (non-blocking)
  sudo: preserving the entire environment is not supported, '-E' is ignored
  tree: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system
  list: /home/runner/work/originos7-s20/originos7-s20/hw/boot/targets/vivo-services.tsv
  mode: apply

  [Vivo3rdAlgoService]
    not present
  error: Vivo3rdAlgoService is not in this tree at system/system/app/Vivo3rdAlgoService or system/app/Vivo3rdAlgoService, and this kit did not remove it. Check the tree.
- boot 03 display smali
  verdict: FAIL (non-blocking)
  decode: baksmali classes2.dex
  LogicalDisplayMapper: 5 candidates, none named. The patch will not guess.
  error: pass --method NAME --signature '(P)R'.
- boot 03 vibration smali
  verdict: ok
  mode:   apply
    PATCHED getEffectId()I
  installed system/framework/framework.jar
  done. Run hw/boot/verify-boot-kit.sh to check the tree.
- boot 04 radio ims
  verdict: ok
  mode: apply
    A patched APK is needed; see docs/BOOT-PATCHES.md section 4.
  done.
- fingerprint coloros-fod
  verdict: ok
  mode: apply
- display 120 Hz
  verdict: ok
  mode: apply
- polish 01 gallery
  verdict: FAIL (non-blocking)
  sudo: preserving the entire environment is not supported, '-E' is ignored
  tree: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root
  package: Vivo3rdAlgoService
  mode: apply

  error: Vivo3rdAlgoService is not in this tree at any known path, and this kit did not remove it. Check --tree.
- polish 02 vibration
  verdict: FAIL (non-blocking)
  sudo: preserving the entire environment is not supported, '-E' is ignored
  error: services.jar not found: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system/framework/services.jar
- polish 03 cutout
  verdict: FAIL (non-blocking)
  sudo: preserving the entire environment is not supported, '-E' is ignored
  tree:   /home/runner/work/originos7-s20/originos7-s20/work/vivo/root
  dest:   /product/overlay
  apk:    (built by this script)
  mode:   apply

  error: aapt2, zipalign and apksigner are needed (Android build-tools).
    Install build-tools or pass --sdk, or pass a ready APK with --apk.
- polish 04 brightness
  verdict: ok
  mode:   apply
  installed vendor/etc/displays/display_id_4633128672291735937.xml
- network apns base: from the tree (636939 bytes)
- network apns
  verdict: ok
- patches ok: 7
- patches failed: [boot 02 vivo services] [boot 03 display smali] [polish 01 gallery] [polish 02 vibration] [polish 03 cutout]
```

## 14. Vivo services, by rule

```text
  - mode: apply
  - .rc files read: 117, AOSP files never touched: 18
  - services seen: 122, neutralised: 0
  - kept by allowlist: 0
  - kept by dependency: 0
  - still active and not allowed: 0
- stage exit code: 0
- date: 2026-12-15T21:01:37+00:00
```

## 15. Apps and stronger debloat

```text
- root: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system/system
- mode: CONTENT=1
- top app:
- top priv-app:
- big dirs:
- AI folders removed:
  app/AIService: 271 MiB
  app/VisionAid: 147 MiB
  app/AIEngine: 106 MiB
  priv-app/AiAgent: 82 MiB
- pattern trim:
  kept VivoThemeRes
  kept BBKLauncher2
  kept BBKAppStore
  kept BBKThemeLite
  kept BBKCloud
  kept VivoShare
  kept JoviIme
- kept by name:
  priv-app/JoviIme: 171 MiB
  priv-app/VivoShare: 45 MiB
  app/BBKAppStore: 92 MiB
  app/BBKCloud: 64 MiB
  app/BBKThemeLite: 63 MiB
  app/VivoThemeRes: 159 MiB
  app/BBKLauncher2: 79 MiB
- before: 12333 MiB, after: 10660 MiB
- rebuilt system.img: 7373 MiB
- left for vendor/product/system_ext/odm: 1627 MiB
```

## 16. Branding

```text
- patched system/system/build.prop
- patched product/etc/build.prop
- wrote system/etc/camzzz-rom.txt
- build line: Origin OS 7 for S20 by camzzz | TikTok: flobrg59
- date: 2026-12-15T21:06:51+00:00
```

## 17. Product trim

```text
- product tree: 503 -> 503 MiB
- GCam installed: 133 MiB
  install.sh: checksum: bafd9a5737fafc2e5fd02f72e1de21e03a1ed685fadb34c61221a409c6c4af31
  install.sh: APK target: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/product/app/GCam/LMC8.4_R15_ruler.apk
  install.sh: config target: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/product/etc/gcam/LMC8.4_R15_S20.xml
  install.sh: boot target: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/product/bin/gcam-first-boot.sh
  install.sh: init rc target: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/product/etc/init/gcam-first-boot.rc
- GApps injected (profile playstore), see reports/gapps.txt
  GMS       : already present, kept: work/vivo/root/product/apex/com.google.android.gmssystem.prodvic.apex
  conflict  : GoogleServicesFramework already present with the same APK, skipped
  payload   : 104 MiB to write
  budget    : 336 MiB free in super, reserve 48 MiB -> 152 MiB needed
- vending allowlist: 39 entries, sha256 c4776b06993216883791ce1194473cde0ae9cdd44a514e4bf54db172b866c904
- gapps.rc:     setprop ro.com.google.gmsversion 36.18.00
- product contexts: plat_file_contexts remapped to /product (764 lines), mount point /product
  / u:object_r:rootfs:s0
  /adb_keys u:object_r:system_file:s0
  /build\.prop u:object_r:rootfs:s0
/tmp/product_file_contexts.mp:  line 544 has unsupported escaped character d (0x64) for literal matching, continuing using regex
/tmp/product_file_contexts.mp:  line 545 has unsupported escaped character d (0x64) for literal matching, continuing using regex
- product.img: 561 MiB
- system_ext.img: 340 MiB (from OTA, unchanged), vendor: 1019 MiB
- date: 2026-12-15T21:07:38+00:00
```

## 18. SELinux mapping for the factory vendor

```text
- tree packed by build9: vivo/root/system/system
- mapping path: vivo/root/system/system/etc/selinux/mapping
ok: /tmp/tmp.rZGp5L1Dbw/30.0.cil 123876 bytes, sha256 006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd
- source: 30.0.cil 006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd, 30.0.compat.cil b4801a3a99cfa52c22f557eb4ee5814d49eb1a1e0a568933ca9e6910f0960b77
ok: /tmp/tmp.gBrgrydbzY/30.0.cil 123876 bytes, sha256 006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd
TARGET: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system/system/etc/selinux/mapping, mapping 30.0 set
- in tree: vivo/root/system/system/etc/selinux/mapping/30.0.cil 123876 bytes, sha256 006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd
- in tree: vivo/root/system/system/etc/selinux/mapping/30.0.compat.cil 2759 bytes, sha256 b4801a3a99cfa52c22f557eb4ee5814d49eb1a1e0a568933ca9e6910f0960b77
```

## 19. VNDK 30 APEX

```text
- tree packed by build9: vivo/root/system/system
- source: /home/runner/work/originos7-s20/originos7-s20/work/vndk/com.android.vndk.v30.apex 114761728 bytes, sha256 af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b
- in tree: vivo/root/system/system/apex/com.android.vndk.v30.apex 114761728 bytes, sha256 af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b
- free in super before packing: see ci/build12.sh; this file adds 109 Mio
```

## 20. Port properties and the level-4 matrix

```text
- tree: vivo/root/system/system
- hw/core/props/10-core-port.prop: 2 properties written
- hw/core/props/20-usb-debug.prop: 3 properties written
- hw/core/props/30-usb-release.prop: 3 properties written
- ro.sf.lcd_density set to 600
- ro.product.first_api_level absent, written 29
- check ro.hw_timeout_multiplier: 10
- check ro.sf.lcd_density: 600
- check ro.product.first_api_level: 29
- matrix: vivo/root/system/system/etc/vintf/compatibility_matrix.4.xml (1561 bytes, type=framework, level=4)
- date: 2026-12-15T21:07:40+00:00
```

## 21. Look profile

```text
- replaced ro.surface_flinger.supports_background_blur
- added debug.renderengine.blur_algorithm
- profile lines applied to system/system/build.prop: 2
  ok ro.surface_flinger.supports_background_blur=1
  ok debug.renderengine.blur_algorithm=kawase2
  sudo: preserving the entire environment is not supported, '-E' is ignored
  tree:  /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system
  base:  vivo OriginOS (17.0), device x1s, model S20, Android 17 (API 37)
    [kept]    system/build.prop  ro.surface_flinger.supports_background_blur = 1
    [kept]    system/build.prop  debug.renderengine.blur_algorithm = kawase2
  warning: no data/system/users/0/settings_global.xml: the four global keys are not applied to this tree
  warning: no data/system/users/0/settings_system.xml: the two refresh-rate bounds are not applied to this tree

  apply: 0 key(s) written, 0 failed. State in /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system/.originos7-look-state
  undo with: bash hw/look/apply-look.sh --revert --tree /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system
- settings: the three animation scales and the two rate bounds are written in the tree
- date: 2026-12-15T21:07:40+00:00
```

## 22. Fit: cut unused image content

```text
- cut custom/app/JoviCopilot: 237 MiB (list says 237 MiB, measured 2026-12-13)
  loses: the vivo AI assistant app. No button opens it. It is not a service and has no .rc.
  boot:  the assistant is an ordinary app of custom/app. Stage 11 already removed AiAgent, AIService and VivoGptAgent: the framework path to the assistant is gone in this build already, and the system booted the same way.
- cut custom/priv-app/Baidu: 138 MiB (list says 138 MiB, measured 2026-12-13)
  loses: the preinstalled Baidu app: search box of the Chinese browser and its window. The browser itself (VivoBrowser) is already absent.
  boot:  nothing starts it at boot. custom/priv-app only decides which apps init installs at first boot; a missing folder is logged by PackageManagerService and skipped. Play Store and Play services are not involved.
- cut custom/app/vivogame: 104 MiB (list says 104 MiB, measured 2026-12-13)
  loses: the vivo game box UI. Games still install from the Play Store and run.
  boot:  the game box is opened by the vivo game manager on demand, never by init. The table hw/vivo/boot-min/targets/boot-min.tsv gives the game centre as "safe": absent means no game mode, no boot error.
- cut custom/app/IqooSecure: 103 MiB (list says 103 MiB, measured 2026-12-13)
  loses: the iQOO security app (phone cleaner, virus scan). This S20 is an x1s: vivo's own security settings remain.
  boot:  it is a foreground app of custom/app with no service and no .rc. hw/vivo/boot-min/targets/boot-min.tsv lists the iQOO power-saving package as "risqué" only for power management, not for boot; this one is the UI, and its removal is the same shape.
- tree: 10643
- the image loses at least 80% of that, measured on the 2026-12-13 image
- date: 2026-12-15T21:07:41+00:00
```

## 23. Fingerprint library

```text
sudo: preserving the entire environment is not supported, '-E' is ignored
library: android.hardware.biometrics.fingerprint@2.1.so
  size   190984 bytes
  sha256 f5be5187cf0bc821f2742cdde42d53975d2894f1c438c47745c85ba4ce3c4225
  origin AOSP hardware/interfaces/biometrics/fingerprint/2.1,
         taken from the LineageOS 18.1 GSI of 2024-01-21 (public download)
  licence Apache License 2.0, AOSP code, no Samsung or vivo blob

   prebuilt in the repository: /home/runner/work/originos7-s20/originos7-s20/hw/fingerprint/prebuilt/system/lib64/android.hardware.biometrics.fingerprint@2.1.so
   no network used

   ok 190984 bytes, sha256 f5be5187cf0bc821f2742cdde42d53975d2894f1c438c47745c85ba4ce3c4225

   target: /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system/system/lib64/android.hardware.biometrics.fingerprint@2.1.so
   mode 0644, root:root, label system_file (default for /system)
   written

PASS  android.hardware.biometrics.fingerprint@2.1.so  190984 bytes  sha256 f5be5187cf0bc821f2742cdde42d53975d2894f1c438c47745c85ba4ce3c4225  mode 644

done
```

## 24. Camera app: Open Camera 1.57

```text
- APK: 5187066 bytes (5066 KiB), sha256 4a9c6d8c98d536e8858bb15c15aa405124e4190a23fe641e6e53cbeb35a930d9
- signer certificate sha256: 438991c968e8d308ca34078d37511c90c502d596baf9f0d0c5fbd1c9bf67df6d (F-Droid signer index, net.sourceforge.opencamera)
- package net.sourceforge.opencamera, versionCode 97, minSdk 23, targetSdk 36
- native libraries: none (pure Java)
- in the image: /priv-app/OpenCamera/OpenCamera.apk, root:root, mode 0644
- allowlist: none needed: 0 of the 8 requested permissions is signature|privileged (CAMERA is a runtime permission)
- system tree after install: 10195 MiB; the image limit and its 40 MiB margin are checked by ci/build12.sh
- intents: IMAGE_CAPTURE, STILL_IMAGE_CAMERA, VIDEO_CAPTURE answered by this package and by the accepted co-handler(s) com.samsung.android.ruler: Android shows a chooser (scan-intents.py)
- vivo camera: not removed, not replaced by this stage
- date: 2026-12-15T21:07:44+00:00
```

## 25. Final trim and labels in the image

```text
- removed app/LiveWallpaperBoxRes
- kept app/VivoThemeRes (KEEP)
- removed app/GameCube
- kept app/BBKAppStore (KEEP)
- removed app/NightPearlUI
- removed app/HiBoard
- removed app/VoiceWakeup
- removed app/UpnpServer
- removed app/ImageEcoKit
- tree: 10195 -> 9608 MiB
- apps kept, as the image carries them:
  priv-app/JoviIme: 171 MiB
  priv-app/VivoShare: 45 MiB
  app/BBKAppStore: 92 MiB
  app/BBKCloud: 64 MiB
  app/BBKThemeLite: 63 MiB
  app/VivoThemeRes: 159 MiB
  app/BBKLauncher2: 79 MiB
- context lines: 764
/home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system/system/etc/selinux/plat_file_contexts:  line 544 has unsupported escaped character d (0x64) for literal matching, continuing using regex
/home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system/system/etc/selinux/plat_file_contexts:  line 545 has unsupported escaped character d (0x64) for literal matching, continuing using regex
- built with file contexts: yes
sort: write failed: 'standard output': Broken pipe
- inode data layouts, read back with dump.erofs:
  custom/app/VivoGallery/VivoGallery.apk layout 1
  custom/app/ihealth/ihealth.apk layout 1
  priv-app/Settings/Settings.apk layout 1
  priv-app/JoviIme/JoviIme.apk layout 1
  priv-app/NewCall/NewCall.apk layout 1
- reader: dump.erofs finds a file packed in a test image
- in system.img: etc/selinux/mapping/30.0.cil
- in system.img: etc/vintf/compatibility_matrix.4.xml
- in system.img: apex/com.android.vndk.v30.apex
- system.img: 6567 MiB, product: 561 MiB
- total used: 8487 MiB / 9000 MiB
- date: 2026-12-15T21:12:01+00:00
```

## 26. Factory vendor and ODM (base-v1.0.0)

```text
- download: https://github.com/camzzz67/originos7-s20/releases/download/base-v1.0.0/OriginOS7-base-x1s.zip

- base zip: 938658370 bytes, sha256 6e8dd54c7eb9ad2e8906f0b5829e42f892f9a88b6303f0485e917f305b249f22
- vendor.img: 1072431104 bytes, sha256 1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2
- vendor.img: factory image, unchanged
- odm.img: 540672 bytes, sha256 3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad
- odm.img: factory image, unchanged
- vendor.img: 1072431104 bytes, sha256 1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2
- odm.img: 540672 bytes, sha256 3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad
- date: 2026-12-15T21:12:19+00:00
```

## 27. Boot, DTBO, SELinux mapping and flat tree

```text
- boot.img: from /home/runner/work/originos7-s20/originos7-s20/work/dl/artisan (67108864 bytes)
- dtbo.img: from /home/runner/work/originos7-s20/originos7-s20/work/dl/artisan (8388608 bytes)
- mapping: vivo/root/system/system/etc/selinux/mapping/30.0.cil (123876 bytes, sha256 006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd)
- flat tree: system is nested, link to vivo/root/system/system
- flat tree: /home/runner/work/originos7-s20/originos7-s20/work/ptree -> product system system_ext vendor
- flat tree: system/bin/init present
BOOTIMG=/home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img
- boot: /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img (44994560 bytes), page 2048, header 2
- ramdisk: 12 entries, 693594 bytes gzipped
- fstab fstab.exynos990: 6 rows written, 1 wrong rows replaced, 8 duplicates dropped
  /system      erofs  wait,logical,first_stage_mount
  /product     erofs  nofail,logical,first_stage_mount
  /system_ext  erofs  nofail,logical,first_stage_mount
  /vendor      erofs  wait,logical,first_stage_mount
  /odm         erofs  wait,logical,first_stage_mount
  /vendor_dlkm erofs  wait,logical,first_stage_mount
- prop.default: created, ro.sf.lcd_density=600
- fstab diff against the ArtisanROM one:
  + product	/product	erofs	ro	nofail,logical,first_stage_mount
  + system_ext	/system_ext	erofs	ro	nofail,logical,first_stage_mount
  + vendor_dlkm	/vendor_dlkm	erofs	ro	wait,logical,first_stage_mount
  - system	/system	ext4	ro	wait,logical,first_stage_mount
  - system	/system	f2fs	ro	wait,logical,first_stage_mount
  - product	/product	erofs	ro	wait,logical,first_stage_mount
  - product	/product	ext4	ro	wait,logical,first_stage_mount
  - product	/product	f2fs	ro	wait,logical,first_stage_mount
  - vendor	/vendor	ext4	ro	wait,logical,first_stage_mount
  - vendor	/vendor	f2fs	ro	wait,logical,first_stage_mount
  - odm	/odm	ext4	ro	wait,logical,first_stage_mount
  - odm	/odm	f2fs	ro	wait,logical,first_stage_mount
- ramdisk: 693594 -> 693005 bytes gzipped
- kernel, second and dtb: unchanged
- entries: 12 before, 13 after, 11 byte for byte identical
- changed by the edit: fstab.exynos990
- written: /tmp/tmp.t0sJRobsf2/boot.new (44994560 bytes, sha256 a99c9a8606cd369b4c9452bfc8fa3cc2e8e1650a0e8c18d98c4507cff7c635a8)
- build boot pin: 44994560 bytes, sha256 a99c9a8606cd369b4c9452bfc8fa3cc2e8e1650a0e8c18d98c4507cff7c635a8 (/home/runner/work/originos7-s20/originos7-s20/kernel/boot-pinned.txt)
- pin OK: the ramdisk edit gives exactly the pinned build boot
- written: /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img (44994560 bytes, sha256 a99c9a8606cd369b4c9452bfc8fa3cc2e8e1650a0e8c18d98c4507cff7c635a8)
- original kept: /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img.orig
- source boot: 44994560 bytes, sha256 3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652; source pin: 44994560 bytes, sha256 3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652
- system_ext contexts: system_file catch-all + plat_file_contexts remapped to /system_ext + /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system_ext/etc/selinux/system_ext_file_contexts (330 lines), mount point /system_ext (1095 lines total)
/tmp/system_ext_contexts.NcEUlu:  line 545 has unsupported escaped character d (0x64) for literal matching, continuing using regex
/tmp/system_ext_contexts.NcEUlu:  line 546 has unsupported escaped character d (0x64) for literal matching, continuing using regex
- system_ext rebuilt from tree /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system_ext (679 MiB), with labels
- vendor_dlkm rebuilt from tree /home/runner/work/originos7-s20/originos7-s20/work/vivo/root/system/vendor_dlkm, mount point /vendor_dlkm
```

## 28. Single super image sized from the images

```text
- system: image 6886363136 bytes, partition 6887047168 bytes (rounded up to 1 MiB)
- system_ext: image 351432704 bytes, partition 352321536 bytes (rounded up to 1 MiB)
- product: image 588525568 bytes, partition 589299712 bytes (rounded up to 1 MiB)
- vendor: image 1072431104 bytes, partition 1072693248 bytes (rounded up to 1 MiB)
- odm: image 540672 bytes, partition 1048576 bytes (rounded up to 1 MiB)
- vendor_dlkm: image 4096 bytes, partition 1048576 bytes (rounded up to 1 MiB)
- sum of the six partitions: 8903458816 bytes
- image limit: 9382658048 bytes (device 9437184000 less margin 54525952), 479199232 bytes stay free
Invalid sparse file format at header magic
Invalid sparse file format at header magic
Invalid sparse file format at header magic
Invalid sparse file format at header magic
Invalid sparse file format at header magic
Invalid sparse file format at header magic
- lpmake wrote 9437184000 bytes (the whole device)
- super.img cut from 9437184000 to 9382658048 bytes, 54525952 bytes stay free
- in the table: system 6887047168 bytes
- in the table: system_ext 352321536 bytes
- in the table: product 589299712 bytes
- in the table: vendor 1072693248 bytes
- in the table: odm 1048576 bytes
- in the table: vendor_dlkm 1048576 bytes

  Slot 0:
  Metadata version: 10.0
  Metadata size: 744 bytes
  Metadata max size: 65536 bytes
  Metadata slot count: 2
  Header flags: none
  Partition table:
  ------------------------
    Name: system
    Group: main
    Attributes: readonly
    Extents:
  ------------------------
    Name: system_ext
    Group: main
    Attributes: readonly
    Extents:
  ------------------------
    Name: product
    Group: main
    Attributes: readonly
    Extents:
  ------------------------
    Name: vendor
    Group: main
    Attributes: readonly
    Extents:
  ------------------------
    Name: odm
    Group: main
    Attributes: readonly
    Extents:
  ------------------------
    Name: vendor_dlkm
    Group: main
    Attributes: readonly
    Extents:
  ------------------------
  Super partition layout:
  ------------------------
  super: 2048 .. 13453312: system (13451264 sectors)
  super: 13453312 .. 14141440: system_ext (688128 sectors)
  super: 14141440 .. 15292416: product (1150976 sectors)
  super: 15292416 .. 17387520: vendor (2095104 sectors)
  super: 17387520 .. 17389568: odm (2048 sectors)
  super: 17389568 .. 17391616: vendor_dlkm (2048 sectors)
  ------------------------
  Block device table:
  ------------------------
    Partition name: super
    First sector: 2048
    Size: 9437184000 bytes
    Flags: none
  ------------------------
  Group table:
  ------------------------
    Name: default
    Maximum size: 0 bytes
    Flags: none
  ------------------------
    Name: main
    Maximum size: 9435086848 bytes
    Flags: none
  ------------------------
  image /home/runner/work/originos7-s20/originos7-s20/out/super.img: 9382658048 bytes
  metadata 10.0, header 128 bytes, tables 616 bytes, max size 65536, slots 2
  logical block size 4096, alignment 1048576
  block device super: 9437184000 bytes, first logical sector 2048
  group default: flags 0, maximum 0
  group main: flags 0, maximum 9435086848
  partition system       6887047168 bytes  group main       attributes 0x1  extents 1  at sector 2048
  partition system_ext    352321536 bytes  group main       attributes 0x1  extents 1  at sector 13453312
  partition product       589299712 bytes  group main       attributes 0x1  extents 1  at sector 14141440
  partition vendor       1072693248 bytes  group main       attributes 0x1  extents 1  at sector 15292416
  partition odm             1048576 bytes  group main       attributes 0x1  extents 1  at sector 17387520
  partition vendor_dlkm      1048576 bytes  group main       attributes 0x1  extents 1  at sector 17389568
  TABLE OK: 6 partition(s) at the expected sizes

- super.img: 9382658048 bytes, sha256 a37f0b84468e50e4d37cd5e1adf82e15e56b8339c07e2a2eb728f101849cf105, device 9437184000, margin 54525952 bytes
```

## 29. Flashable ZIP

```text
- boot.img of the pack: /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img (44994560 bytes, 16871424 bytes free in the boot partition)
- image check before packaging:
- system.img: 6886363136 bytes, sha256 cc1bfed312d66f66366c6debea8559c42bb1f490c8417218910513f05a3fcd7b
- system_ext.img: 351432704 bytes, sha256 54237183bb0724ad99c03cfef378175b474c35975a80a0cde15fe9fa45473783
- product.img: 588525568 bytes, sha256 11c3a431913560a3f30da5a79523c963ac684fcfdce0c04d9691378d6118e745
- vendor_dlkm.img: 4096 bytes, sha256 4f491bbb21fdc1407771718588ba4b3c4959c87863ccc1c3dabe2047b659b435
- vendor.img: 1072431104 bytes, sha256 1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2
- odm.img: 540672 bytes, sha256 3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad
- boot.img: 44994560 bytes, sha256 a99c9a8606cd369b4c9452bfc8fa3cc2e8e1650a0e8c18d98c4507cff7c635a8
- dtbo.img: 8388608 bytes, sha256 fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699
- partitions sum: 8899297280 bytes / 9437184000
- table of super.img, read back:
  image /home/runner/work/originos7-s20/originos7-s20/out/super.img: 9382658048 bytes
  metadata 10.0, header 128 bytes, tables 616 bytes, max size 65536, slots 2
  logical block size 4096, alignment 1048576
  block device super: 9437184000 bytes, first logical sector 2048
  group default: flags 0, maximum 0
  group main: flags 0, maximum 9435086848
  partition system       6887047168 bytes  group main       attributes 0x1  extents 1  at sector 2048
  partition system_ext    352321536 bytes  group main       attributes 0x1  extents 1  at sector 13453312
  partition product       589299712 bytes  group main       attributes 0x1  extents 1  at sector 14141440
  partition vendor       1072693248 bytes  group main       attributes 0x1  extents 1  at sector 15292416
  partition odm             1048576 bytes  group main       attributes 0x1  extents 1  at sector 17387520
  partition vendor_dlkm      1048576 bytes  group main       attributes 0x1  extents 1  at sector 17389568
  TABLE OK: 6 partition(s) at the expected sizes
- super.img: 9382658048 bytes (8948 MiB), partition 9437184000 bytes, free 52 MiB
- super.img first bytes: 00000000, metadata magic at 4096: 67446c61 (want 67446c61)
- super.img fits: 54525952 bytes free on the partition
- system.img 6886363136 bytes, inside super.img (partition 9437184000 bytes)
- in system.img: etc/selinux/mapping/30.0.cil
- in system.img: etc/vintf/compatibility_matrix.4.xml
- in system.img: apex/com.android.vndk.v30.apex
EROFS-GUARD: image=/home/runner/work/originos7-s20/originos7-s20/out/system.img config=/tmp/tmp.uqSWoCWIVt
EROFS 4.19 compatibility check
  image          : /home/runner/work/originos7-s20/originos7-s20/out/system.img (6886363136 bytes, 1681241 blocks)
  config         : /tmp/tmp.uqSWoCWIVt
  kernel         : CONFIG_EROFS_FS=y ZIP=y ZIP_LZMA=n CLUSTER_PAGE_LIMIT=1
  superblock     : magic 0xe0f5e1e2 blkszbits 12 feature_compat 0x7 feature_incompat 0x0
  inodes walked  : 19426  (layouts {2: 12967, 1: 6289, 0: 170}, inode versions {1: 19426})
  WARN: feature_compat = 0x7 ignored by 4.19 (harmless)
RESULT: OK - the 4.19 staging driver can read this image
EROFS-GUARD: OK
- erofs guard: system.img is readable by the kernel of /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img
EROFS-GUARD: image=/home/runner/work/originos7-s20/originos7-s20/out/system_ext.img config=/tmp/tmp.rL0j7qhdk5
EROFS 4.19 compatibility check
  image          : /home/runner/work/originos7-s20/originos7-s20/out/system_ext.img (351432704 bytes, 85799 blocks)
  config         : /tmp/tmp.rL0j7qhdk5
  kernel         : CONFIG_EROFS_FS=y ZIP=y ZIP_LZMA=n CLUSTER_PAGE_LIMIT=1
  superblock     : magic 0xe0f5e1e2 blkszbits 12 feature_compat 0x7 feature_incompat 0x0
  inodes walked  : 948  (layouts {2: 239, 0: 8, 1: 701}, inode versions {1: 948})
  WARN: feature_compat = 0x7 ignored by 4.19 (harmless)
RESULT: OK - the 4.19 staging driver can read this image
EROFS-GUARD: OK
- erofs guard: system_ext.img is readable by the kernel of /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img
EROFS-GUARD: image=/home/runner/work/originos7-s20/originos7-s20/out/product.img config=/tmp/tmp.dsM31BGl1v
EROFS 4.19 compatibility check
  image          : /home/runner/work/originos7-s20/originos7-s20/out/product.img (588525568 bytes, 143683 blocks)
  config         : /tmp/tmp.dsM31BGl1v
  kernel         : CONFIG_EROFS_FS=y ZIP=y ZIP_LZMA=n CLUSTER_PAGE_LIMIT=1
  superblock     : magic 0xe0f5e1e2 blkszbits 12 feature_compat 0x7 feature_incompat 0x0
  inodes walked  : 194  (layouts {2: 111, 1: 67, 0: 16}, inode versions {1: 194})
  WARN: feature_compat = 0x7 ignored by 4.19 (harmless)
RESULT: OK - the 4.19 staging driver can read this image
EROFS-GUARD: OK
- erofs guard: product.img is readable by the kernel of /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img
EROFS-GUARD: image=/home/runner/work/originos7-s20/originos7-s20/out/vendor_dlkm.img config=/tmp/tmp.1DpRKmFITK
EROFS 4.19 compatibility check
  image          : /home/runner/work/originos7-s20/originos7-s20/out/vendor_dlkm.img (4096 bytes, 1 blocks)
  config         : /tmp/tmp.1DpRKmFITK
  kernel         : CONFIG_EROFS_FS=y ZIP=y ZIP_LZMA=n CLUSTER_PAGE_LIMIT=1
  superblock     : magic 0xe0f5e1e2 blkszbits 12 feature_compat 0x3 feature_incompat 0x0
  inodes walked  : 2  (layouts {2: 2}, inode versions {1: 2})
  WARN: feature_compat = 0x3 ignored by 4.19 (harmless)
RESULT: OK - the 4.19 staging driver can read this image
EROFS-GUARD: OK
- erofs guard: vendor_dlkm.img is readable by the kernel of /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img
- update-binary: 6134 bytes, first line #!/sbin/sh, calls install-logical.sh
- packed super.img: 9382658048 bytes, sha256 a37f0b84468e50e4d37cd5e1adf82e15e56b8339c07e2a2eb728f101849cf105
- packed boot.img: 44994560 bytes, sha256 a99c9a8606cd369b4c9452bfc8fa3cc2e8e1650a0e8c18d98c4507cff7c635a8
- packed dtbo.img: 8388608 bytes, sha256 fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699
- camera: not installed — provider pins missing
- updater-script: no package_extract_file for super.img
- check-super.sh expects 9382658048 bytes
- copied super.img, sha256 ok
- copied boot.img, sha256 ok
- copied dtbo.img, sha256 ok
- present: super.img (9382658048 bytes)
- present: boot.img (44994560 bytes)
- present: dtbo.img (8388608 bytes)
- present: install-logical.sh (8587 bytes)
- present: check-super.sh (1356 bytes)
- present: images.sha256 (305 bytes)
- present: FLASH-INFO.txt (1567 bytes)
- present: META-INF/com/google/android/update-binary (6134 bytes)
- present: META-INF/com/google/android/updater-script (3931 bytes)
- super.img is in the zip (9382658048 bytes): this is the one write of the install
- zip: 7113 MiB
Archive:  /home/runner/work/originos7-s20/originos7-s20/out/OriginOS7-S20.zip
  Length      Date    Time    Name
---------  ---------- -----   ----
---------                     -------
- date: 2026-12-15T21:24:18+00:00
```

## 30. ZIP install checks

```text
- super.img: 9382658048 bytes, super partition 9437184000 bytes
- super.img fits: 52 MiB stay free on the partition
- information only: super is 9382658048 bytes, the old table had 9437184000 (fits)
- information only: system is 6886363136 bytes, the old table had 7258865664 (fits)
- information only: system_ext is 351432704 bytes, the old table had 357175296 (fits)
- information only: product is 588525568 bytes, the old table had 391098368 (197427200 more), which the new super image absorbs
- information only: vendor is 1072431104 bytes, the old table had 1072431104 (fits)
- information only: odm is 540672 bytes, the old table had 540672 (fits)
- the installer writes this file in one pass: nothing has to be cut
```

## 31. Root packs

```text
- boot.img in: /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img (44994560 bytes, sha256 a99c9a8606cd369b4c9452bfc8fa3cc2e8e1650a0e8c18d98c4507cff7c635a8)
root-image.sh: magisk: APK Magisk-v31.1.apk, 10679283 bytes, sha256 89cefac0a318…, package com.topjohnwu.magisk
root-image.sh: apatch: kptools-linux sha256 4964fe04a3e9…, kpimg-android sha256 fff34c4667fb…
root-image.sh: kernelsu, resukisu: kernel-side roots, no boot image to patch
root-image.sh: boot pin: /home/runner/work/originos7-s20/originos7-s20/kernel/boot-pinned.txt (sha256 a99c9a8606cd…)
apply     : patch /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img
image     : /home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img
size      : 44994560 bytes
sha256    : a99c9a8606cd369b4c9452bfc8fa3cc2e8e1650a0e8c18d98c4507cff7c635a8
header    : boot v2, page 2048
kernel    : 4.19.325 (kernel:ok)
kernel sz : 43954192 bytes
ramdisk   : 693005 bytes
expected  : a99c9a8606cd369b4c9452bfc8fa3cc2e8e1650a0e8c18d98c4507cff7c635a8
expected  : match
download  : https://github.com/topjohnwu/Magisk/releases/download/v31.1/Magisk-v31.1.apk

Magisk    : v31.1 (APK SHA256 match)

patching  : this takes a few seconds
ui_print - Unpacking boot image
ui_print
Parsing boot image: [/home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img]
HEADER_VER      [2]
KERNEL_SZ       [43954192]
RAMDISK_SZ      [693005]
SECOND_SZ       [0]
RECOV_DTBO_SZ   [0]
DTB_SZ          [340940]
OS_VERSION      [16.0.0]
OS_PATCH_LEVEL  [2026-05]
PAGESIZE        [2048]
NAME            [SRPSI19A018KU]
CMDLINE         [androidboot.hardware=exynos990 loop.max_part=7]
CHECKSUM        [0b8c03b849554e9a5b88b6314ebe9bcb3f26be85000000000000000000000000]
KERNEL_FMT      [raw]
RAMDISK_FMT     [gzip]
ui_print - Checking ramdisk status
ui_print
Loading cpio: [ramdisk.cpio]
ui_print - Stock boot image detected
ui_print
ui_print - Patching ramdisk
ui_print
Loading cpio: [ramdisk.cpio]
Add file [init] (100750)
Create directory [overlay.d] (0750)
Create directory [overlay.d/sbin] (0750)
Add file [overlay.d/sbin/magisk.xz] (100644)
Add file [overlay.d/sbin/init-ld.xz] (100644)
Patch with flag KEEPVERITY=[false] KEEPFORCEENCRYPT=[false]
Found fstab file [fstab.exynos990]
Loading cpio: [ramdisk.cpio.orig]
Backup [init] -> [.backup/init.xz]
Record new entry: [overlay.d] -> [.backup/.rmlist]
Record new entry: [overlay.d/sbin] -> [.backup/.rmlist]
Record new entry: [overlay.d/sbin/init-ld.xz] -> [.backup/.rmlist]
Record new entry: [overlay.d/sbin/magisk.xz] -> [.backup/.rmlist]
Create directory [.backup] (0000)
Add file [.backup/.magisk] (100000)
Dumping cpio: [ramdisk.cpio]
Loading dtbs from [dtb]
Loading dtbs from [dtb]
Failed to patch
Failed to patch
Failed to patch
ui_print - Repacking boot image
ui_print
Parsing boot image: [/home/runner/work/originos7-s20/originos7-s20/work/kernel/boot.img]
HEADER_VER      [2]
KERNEL_SZ       [43954192]
RAMDISK_SZ      [693005]
SECOND_SZ       [0]
RECOV_DTBO_SZ   [0]
DTB_SZ          [340940]
OS_VERSION      [16.0.0]
OS_PATCH_LEVEL  [2026-05]
PAGESIZE        [2048]
NAME            [SRPSI19A018KU]
CMDLINE         [androidboot.hardware=exynos990 loop.max_part=7]
CHECKSUM        [0b8c03b849554e9a5b88b6314ebe9bcb3f26be85000000000000000000000000]
KERNEL_FMT      [raw]
RAMDISK_FMT     [gzip]
Repack to boot image: [new-boot.img]
HEADER_VER      [2]
KERNEL_SZ       [43954192]
RAMDISK_SZ      [749585]
SECOND_SZ       [0]
RECOV_DTBO_SZ   [0]
DTB_SZ          [340940]
OS_VERSION      [16.0.0]
OS_PATCH_LEVEL  [2026-05]
PAGESIZE        [2048]
NAME            [SRPSI19A018KU]
CMDLINE         [androidboot.hardware=exynos990 loop.max_part=7]
CHECKSUM        [6a0aa82fc98438eed0b18aacaedd38fb26faf064000000000000000000000000]
image     : /tmp/tmp.1tkie70YBy/tools/new-boot.img
size      : 45051904 bytes
sha256    : 74332e33a2a648a996088e8256cbc33992ed3b726289137930561a63c20802b8
header    : boot v2, page 2048
kernel    : 4.19.325 (kernel:ok)
kernel sz : 43954192 bytes
ramdisk   : 749585 bytes
  growth  : 57344 bytes
  ramdisk : init is magiskinit, overlay.d and .backup present
  kernel  : unchanged

write     : /home/runner/work/originos7-s20/originos7-s20/out/root/boot-magisk-v31.1.img
sha256    : 74332e33a2a648a996088e8256cbc33992ed3b726289137930561a63c20802b8 (match)
hash file : /home/runner/work/originos7-s20/originos7-s20/out/root/boot-magisk-v31.1.img.sha256
stock     : /home/runner/work/originos7-s20/originos7-s20/out/root/boot-stock.img (unchanged copy, for a rollback without a PC)
stock hash: a99c9a8606cd369b4c9452bfc8fa3cc2e8e1650a0e8c18d98c4507cff7c635a8
manifest  : /home/runner/work/originos7-s20/originos7-s20/out/root/boot-magisk-v31.1.img.manifest

Done. Flash boot-magisk-v31.1.img on the Boot partition in TWRP, after the ROM has
booted once. To go back, flash boot-stock.img on Boot.
root-image.sh: image: /home/runner/work/originos7-s20/originos7-s20/out/root/boot-magisk-v31.1.img (45051904 bytes, sha256 74332e33a2a648a996088e8256cbc33992ed3b726289137930561a63c20802b8)
- magisk: boot-magisk-v31.1.img (45051904 bytes, sha256 74332e33a2a648a996088e8256cbc33992ed3b726289137930561a63c20802b8)
- apatch: SKIP (APATCH_SUPERKEY is not set; the key is the owner's, never the repository's)
- kernel root: none (the kernel of this build carries no root driver)
managers.sh: magisk: download https://github.com/topjohnwu/Magisk/releases/download/v31.1/Magisk-v31.1.apk

managers.sh: magisk: Magisk-v31.1.apk, 10679283 bytes, sha256 89cefac0a318…, package com.topjohnwu.magisk
managers.sh: ksunext: download https://github.com/KernelSU-Next/KernelSU-Next/releases/download/v3.4.2/KernelSU_Next_v3.4.2_33355-release.apk

managers.sh: ksunext: KernelSU_Next_v3.4.2_33355-release.apk, 16682167 bytes, sha256 774a5511f703…, package com.rifsxd.ksunext
managers.sh: resukisu: download https://github.com/Baka-SU/BakaSU/releases/download/v4.2.0-rc3/ReSukiSU_v4.2.0-rc3_35171-arm64-v8a-release.apk

managers.sh: resukisu: ReSukiSU_v4.2.0-rc3_35171-arm64-v8a-release.apk, 9379362 bytes, sha256 25657bc44943…, package com.resukisu.resukisu
managers.sh: apatch: download https://github.com/bmax121/APatch/releases/download/11307/APatch_11307_6ccd02f_HEAD-release-signed.apk

managers.sh: apatch: APatch_11307_6ccd02f_HEAD-release-signed.apk, 7415690 bytes, sha256 ebe74d0c404d…, package me.bmax.apatch
MANAGERS PASS (4 verified)
- managers: 4 APK verified in out/root/managers
- date: 2026-12-15T21:25:33+00:00
```

## 32. Z08 diagnosis

```text
- system: start 1048576, file 6886363136, declared 6886363136
  file       cc1bfed312d66f66366c6debea8559c42bb1f490c8417218910513f05a3fcd7b
  image@file cc1bfed312d66f66366c6debea8559c42bb1f490c8417218910513f05a3fcd7b MATCH
  image@decl cc1bfed312d66f66366c6debea8559c42bb1f490c8417218910513f05a3fcd7b MATCH
- system_ext: start 6888095744, file 351432704, declared 351432704
  file       54237183bb0724ad99c03cfef378175b474c35975a80a0cde15fe9fa45473783
  image@file 54237183bb0724ad99c03cfef378175b474c35975a80a0cde15fe9fa45473783 MATCH
  image@decl 54237183bb0724ad99c03cfef378175b474c35975a80a0cde15fe9fa45473783 MATCH
- product: start 7240417280, file 588525568, declared 588525568
  file       11c3a431913560a3f30da5a79523c963ac684fcfdce0c04d9691378d6118e745
  image@file 11c3a431913560a3f30da5a79523c963ac684fcfdce0c04d9691378d6118e745 MATCH
  image@decl 11c3a431913560a3f30da5a79523c963ac684fcfdce0c04d9691378d6118e745 MATCH
- vendor: start 7829716992, file 1072431104, declared 1072431104
  file       1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2
  image@file 1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2 MATCH
  image@decl 1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2 MATCH
- odm: start 8902410240, file 540672, declared 540672
  file       3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad
  image@file 3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad MATCH
  image@decl 3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad MATCH
- date: 2026-12-15T21:26:12+00:00
```

## 33. Labels and single files

```text
- system build.prop: [u:object_r:system_file:s0]
- system framework/framework.jar: [u:object_r:system_file:s0]
- system bin/app_process64: [u:object_r:zygote_exec:s0]
- system bin/toybox: [u:object_r:toolbox_exec:s0]
- system etc/selinux/plat_file_contexts: [u:object_r:file_contexts_file:s0]
- system priv-app/Settings/Settings.apk: [u:object_r:system_file:s0]
- system scan: 120 files, 120 labeled u:object_r:, 0 without label
  apex/com.android.adbd.apex u:object_r:system_file:s0
  apex/com.android.adservices.apex u:object_r:system_file:s0
  apex/com.android.apex.cts.shim.apex u:object_r:system_file:s0
  apex/com.android.appsearch.apex u:object_r:system_file:s0
  apex/com.android.art.apex u:object_r:system_file:s0
  apex/com.android.bt.apex u:object_r:system_file:s0
- system: probes 6, typed 6, unlabeled 0, distinct types 4
- system_ext etc/build.prop: [u:object_r:system_file:s0]
- system_ext etc/selinux/system_ext_file_contexts: [u:object_r:file_contexts_file:s0]
- system_ext scan: 120 files, 120 labeled u:object_r:, 0 without label
  apex/com.android.compos.apex u:object_r:system_file:s0
  apex/com.android.hardware.biometrics.fingerprint.virtual.apex u:object_r:system_file:s0
  apex/com.android.vndk.v31.apex u:object_r:system_file:s0
  apex/com.android.vndk.v33.apex u:object_r:system_file:s0
  apex/com.android.vndk.v34.apex u:object_r:system_file:s0
  app/ATMWifiMeta/ATMWifiMeta.apk u:object_r:system_file:s0
- system_ext: probes 2, typed 2, unlabeled 0, distinct types 27
- product etc/build.prop: [u:object_r:system_file:s0]
- product etc/selinux/product_file_contexts: [u:object_r:file_contexts_file:s0]
- product priv-app/Phonesky/Phonesky.apk: [u:object_r:system_file:s0]
- product app/GCam/LMC8.4_R15_ruler.apk: [u:object_r:system_file:s0]
- product scan: 120 files, 120 labeled u:object_r:, 0 without label
  apex/com.google.android.gmssystem.prodvic.apex u:object_r:system_file:s0
  app/GCam/LMC8.4_R15_ruler.apk u:object_r:system_file:s0
  app/GoogleCalendarSyncAdapter/GoogleCalendarSyncAdapter.apk u:object_r:system_file:s0
  app/GoogleCalendarSyncAdapter/oat/arm64/GoogleCalendarSyncAdapter.odex u:object_r:system_file:s0
  app/GoogleCalendarSyncAdapter/oat/arm64/GoogleCalendarSyncAdapter.vdex u:object_r:system_file:s0
  app/GoogleLocationHistory/GoogleLocationHistory.apk u:object_r:system_file:s0
- product: probes 4, typed 4, unlabeled 0, distinct types 13
- vendor build.prop: [u:object_r:vendor_file:s0]
- vendor bin/hw/android.hardware.audio.service: [u:object_r:hal_audio_default_exec:s0]
- vendor scan: 120 files, 120 labeled u:object_r:, 0 without label
  apex/com.samsung.android.authfw.ta.preload.apex u:object_r:vendor_apex_file:s0
  apex/com.samsung.android.biometrics.face.signed.apex u:object_r:vendor_apex_file:s0
  apex/com.samsung.android.biometrics.fingerprint.signed.apex u:object_r:vendor_apex_file:s0
  apex/com.samsung.android.camera.unihal.signed.apex u:object_r:vendor_apex_file:s0
  apex/com.samsung.android.wifi.broadcom.signed.apex u:object_r:vendor_apex_file:s0
  app/mcRegistry/00060308060501020000000000000000.tabin u:object_r:mobicore_file:s0
- vendor: probes 2, typed 2, unlabeled 0, distinct types 88
- odm etc/build.prop: [u:object_r:vendor_configs_file:s0]
- odm scan: 10 files, 10 labeled u:object_r:, 0 without label
  etc/NOTICE.xml.gz u:object_r:vendor_configs_file:s0
  etc/build.prop u:object_r:vendor_configs_file:s0
  etc/fs_config_dirs u:object_r:vendor_configs_file:s0
  etc/fs_config_files u:object_r:vendor_configs_file:s0
  etc/group u:object_r:vendor_configs_file:s0
  etc/passwd u:object_r:vendor_configs_file:s0
- odm: probes 1, typed 1, unlabeled 0, distinct types 2
- system stock top: adb_keys apex bin bootstrap-apex bugreports
- system built top: apex app bin build.prop custom
- system vs stock: 36 common files, 36 same label, 0 different
- product stock top: apex app bin camera etc
- product built top: apex app bin camera etc
- product vs stock: 95 common files, 95 same label, 0 different
- system_ext stock top: apex app bin etc framework
- system_ext built top: apex app bin etc framework
- system_ext vs stock: 120 common files, 120 same label, 0 different
- zip: 7459449263 bytes, sha256 29b35da71e676fd955b982f4ff434b6d8b61a051c511a669204cd98721497b9c
- publish disabled (NO_PUBLISH=1): zip built, not uploaded
- results: system=PASS system_ext=PASS product=PASS vendor=PASS odm=PASS
- date: 2026-12-15T21:26:41+00:00
```

## 34. Images check

```text
  IMAGES - 2026-12-15T21:26:41+00:00

  == 1. EROFS: superblock, readability, and the four bytes at 9296
     system: magic ok, block size 4096, feature_incompat 0x00000000, fsck.erofs exit 0, bytes at 9296: 1600105f
        not 0 or 1: the measurement does not hold on this image (ordinary data at that offset)
     system_ext: magic ok, block size 4096, feature_incompat 0x00000000, fsck.erofs exit 0, bytes at 9296: 6f2e6861
        not 0 or 1: the measurement does not hold on this image (ordinary data at that offset)
     product: magic ok, block size 4096, feature_incompat 0x00000000, fsck.erofs exit 0, bytes at 9296: c5480026
        not 0 or 1: the measurement does not hold on this image (ordinary data at that offset)
     vendor: magic ok, block size 4096, feature_incompat 0x00000001, fsck.erofs exit 0, bytes at 9296: 00000000
        compression code in {0,1}: the measurement holds here
     odm: magic ok, block size 4096, feature_incompat 0x00000001, fsck.erofs exit 0, bytes at 9296: c00c0061
        not 0 or 1: the measurement does not hold on this image (ordinary data at that offset)

  == 2. odm precompiled policy against the system policy
     odm    precompiled: ce604792a5d11583da397cdeed1a82a7ca4871b12b626997ca4d7032b0e74078
     system platform: 0756670a58b2a62b3484b82538f32dc3a96d94e51018d69b029daafa5dddc29f
     VERDICT: different, init compiles the policy itself

  == 3. boot.img as produced (fstab and prop.default inside the ramdisk)
     system rows [('erofs', 'wait,logical,first_stage_mount')] | product rows [('erofs', 'nofail,logical,first_stage_mount')] | density 600

  VERDICT: PASS
```

## 35. Measurements without removal

```text
== 1. Packed images in out/ (bytes, Mio)
== 2. Budget of the super group (from ci/build12.sh)
   group  9432989696 bytes (8996 Mio), margin 50331648 bytes
   limit  9382658048 bytes (8948 Mio)
   system 7313661952  system_ext 357175296  product 587452416  vendor 1072431104  odm 540672
   sum    9331261440 bytes (8898 Mio), free 51396608 bytes
   fits, 49 Mio of the margin stay free
== 3. Trees (du -sm, Mio)
== 4. The 25 largest directories of each partition (Mio)
== 5. The 25 largest apk folders of the system (Mio)
== 6. What ci/debloat.txt removes, entry by entry
== 7. Duplicates inside the system
== 7b. system/custom: the biggest folder, its 10 largest subdirectories (Mio)
== 8. The reference, for scale
== 1. Packed images in out/ (bytes, Mio)
== 2. Budget of the super group (from ci/build12.sh)
   group  9432989696 bytes (8996 Mio), margin 50331648 bytes
   limit  9382658048 bytes (8948 Mio)
   system 7313661952  system_ext 357175296  product 587452416  vendor 1072431104  odm 540672
   sum    9331261440 bytes (8898 Mio), free 51396608 bytes
   fits, 49 Mio of the margin stay free
== 3. Trees (du -sm, Mio)
== 4. The 25 largest directories of each partition (Mio)
== 5. The 25 largest apk folders of the system (Mio)
== 6. What ci/debloat.txt removes, entry by entry
== 7. Duplicates inside the system
== 7b. system/custom: the biggest folder, its 10 largest subdirectories (Mio)
== 8. The reference, for scale
== 1. Packed images in out/ (bytes, Mio)
== 2. Budget of the super group (from ci/build12.sh)
   group  9437184000 bytes (9000 Mio), margin 54525952 bytes
   limit  9382658048 bytes (8948 Mio)
   system 6886363136  system_ext 351412224  product 588525568  vendor 1072431104  odm 540672
   sum    8899272704 bytes (8487 Mio), free 483385344 bytes
   fits, 460 Mio of the margin stay free
== 3. Trees (du -sm, Mio)
== 4. The 25 largest directories of each partition (Mio)
== 5. The 25 largest apk folders of the system (Mio)
== 6. What ci/debloat.txt removes, entry by entry
== 7. Duplicates inside the system
== 7b. system/custom: the biggest folder, its 10 largest subdirectories (Mio)
== 8. The reference, for scale
== 1. Packed images in out/ (bytes, Mio)
== 2. Budget of the super group (from ci/build12.sh)
   group  9437184000 bytes (9000 Mio), margin 54525952 bytes
   limit  9382658048 bytes (8948 Mio)
   system 6886363136  system_ext 351412224  product 588525568  vendor 1072431104  odm 540672
   sum    8899272704 bytes (8487 Mio), free 483385344 bytes
   fits, 460 Mio of the margin stay free
== 3. Trees (du -sm, Mio)
== 4. The 25 largest directories of each partition (Mio)
== 5. The 25 largest apk folders of the system (Mio)
== 6. What ci/debloat.txt removes, entry by entry
== 7. Duplicates inside the system
== 7b. system/custom: the biggest folder, its 10 largest subdirectories (Mio)
== 8. The reference, for scale
== 1. Packed images in out/ (bytes, Mio)
== 2. Budget of the super group (from ci/build12.sh)
   group  9437184000 bytes (9000 Mio), margin 54525952 bytes
   limit  9382658048 bytes (8948 Mio)
   system 6886363136  system_ext 351412224  product 588525568  vendor 1072431104  odm 540672
   sum    8899272704 bytes (8487 Mio), free 483385344 bytes
   fits, 460 Mio of the margin stay free
== 3. Trees (du -sm, Mio)
== 4. The 25 largest directories of each partition (Mio)
== 5. The 25 largest apk folders of the system (Mio)
== 6. What ci/debloat.txt removes, entry by entry
== 7. Duplicates inside the system
== 7b. system/custom: the biggest folder, its 10 largest subdirectories (Mio)
== 8. The reference, for scale
== 1. Packed images in out/ (bytes, Mio)
== 2. Budget of the super group (from ci/build12.sh)
   group  9437184000 bytes (9000 Mio), margin 54525952 bytes
   limit  9382658048 bytes (8948 Mio)
   system 6886363136  system_ext 351432704  product 588525568  vendor 1072431104  odm 540672
   sum    8899293184 bytes (8487 Mio), free 483364864 bytes
   fits, 460 Mio of the margin stay free
== 3. Trees (du -sm, Mio)
== 4. The 25 largest directories of each partition (Mio)
== 5. The 25 largest apk folders of the system (Mio)
== 6. What ci/debloat.txt removes, entry by entry
== 7. Duplicates inside the system
== 7b. system/custom: the biggest folder, its 10 largest subdirectories (Mio)
== 8. The reference, for scale
update-docs.sh: docs/ZIP.txt and DOWNLOAD.md now say 7459449263 bytes, 29b35da71e676fd955b982f4ff434b6d8b61a051c511a669204cd98721497b9c
update-docs.sh: link <https://github.com/camzzz67/originos7-s20/releases/download/v6/OriginOS7-S20.zip>
```
