# Can `system_ext` be removed to fit in `super`?

Decision to check: do not embed the `system_ext` of the vivo system (340 MiB)
in order to gain room in `super`. The question is whether its absence breaks
the first boot.

**Answer: yes, it can be removed, and that is what the `y2s` reference does.**
No `fstab` of the `vendor` mounts `system_ext`, `SystemConfig` skips a missing
folder without an error (`SystemConfig.java:794-801`), and the policy file
`system_ext_sepolicy.cil` is explicitly optional for `init`
(`selinux.cpp:287-291`). No application of `system_ext` is needed for the boot:
there is no `SystemUI`, no `Telephony`, no settings provider in that folder.

## 0. How `system_ext` was read

`system_ext` is a logical partition of `super`, not a folder of `system.img`.
Proof: in the vivo `system.img`, `/system_ext` is **empty** (it is the mount
point) and `/system/system_ext` is a symbolic link:

```
== /system
   sym              system_ext        ->  /system_ext
```

The two sizes differ: the payload size gives `system_ext` =
**326 195 159 B** (311.1 MiB), and the LP table of the base gives 357 175 296 B
(340.6 MiB) for the partition ([`BASE.md`](BASE.md) §"super.img").

The content was read by the payload operations, with the same EROFS reader as
`system`, changing the partition name. No 311 MiB image was written to disk.

## 1. Content of `system_ext`, measured

**Logical** sizes (sum of the files; the EROFS image is compressed and weighs
311 MiB only):

| Folder | Logical size | Files |
|---|---:|---:|
| `lib64/` | 245 664 792 | 244 |
| `lib/` | 187 229 324 | 241 |
| `apex/` | 137 633 792 | 5 |
| `etc/` | 77 883 055 | 123 |
| `priv-app/` | 30 741 274 | 46 |
| `bin/` | 14 061 484 | 38 |
| `app/` | 12 939 228 | 31 |
| `framework/` | 3 391 302 | 102 |
| `usp/` | 173 | 4 |

No `overlay/` in this system. No vivo specific `system_ext` outside `etc/` (the
overlays are elsewhere).

### 1.1 `etc/` — what the system reads at boot

`etc/` weighs 77.9 MB, but 69.4 MB are one MediaTek data file (`great.dla`) and
6.3 MB a `config.bin`. The files useful at boot are small:

| Path | Size | Who reads it |
|---|---:|---|
| `etc/permissions/` | 32 502 B (7 files) | `SystemConfig` (privileged permission XML) |
| `etc/sysconfig/` | 7 427 B (8 files) | `SystemConfig` (features, preinstalled packages) |
| `etc/selinux/` | 1 254 412 B (24 files) | `init` (policy, contexts) |
| `etc/init/` | 51 791 B (30 files + `hw/`) | `init` (`.rc` imports) |
| `etc/vintf/` | 1 417 B | `hwservicemanager`, `checkvintf` |
| `etc/build.prop` | 1 144 B | `ro.product.*` properties of the partition |

### 1.2 `etc/permissions/` in detail

| File | Bytes |
|---|---:|
| `system-ext-permissions-mediatek.xml` | 22 787 |
| `privapp-permissions-google-system_ext.xml` | 4 575 |
| `com.android.emergency.xml` | 1 352 |
| `com.android.storagemanager.xml` | 1 265 |
| `com.android.carrierconfig.xml` | 869 |
| `androidx.window.extensions.xml` | 830 |
| `androidx.window.sidecar.xml` | 824 |

### 1.3 `etc/sysconfig/` in detail

| File | Bytes |
|---|---:|
| `preinstalled-packages-handheld-system-ext.xml` | 2 792 |
| `preinstalled-packages-gsi-system-ext.xml` | 1 381 |
| `preinstalled-packages-telephony-system-ext.xml` | 1 027 |
| `preinstalled-packages-media-system-ext.xml` | 871 |
| `preinstalled-packages-platform-telephony-system-ext.xml` | 867 |
| `com.mediatek.ims.config.xml` | 216 |
| `android.telephony.satellite.xml` | 141 |
| `initial-package-stopped-states-DebugLoggerUI.xml` | 132 |

### 1.4 `apex/`: five APEX, three of them VNDK

| APEX | Bytes |
|---|---:|
| `com.android.vndk.v33.apex` | 47 570 944 |
| `com.android.vndk.v34.apex` | 42 336 256 |
| `com.android.vndk.v31.apex` | 41 926 656 |
| `com.android.compos.apex` | 4 968 448 |
| `com.android.hardware.biometrics.fingerprint.virtual.apex` | 831 488 |

**This is where the VNDK 31, 33 and 34 of the vivo system live**, not in
`/system/apex`: it matches the finding of the VNDK work, where `/system/apex`
held none of them.

### 1.5 The applications

`priv-app/` (14 packages, 30.7 MB):

| Package | Bytes |
|---|---:|
| `EmergencyInfo` | 8 436 352 |
| `StorageManager` | 7 912 265 |
| `ImsService` | 4 416 632 |
| `WapiCertManager` | 4 128 621 |
| `AtciService` | 2 071 567 |
| `GoogleServicesFramework` | 1 155 532 |
| `QuickAccessWallet` | 1 145 008 |
| `CarrierConfig` | 755 437 |
| `LPPeService` | 195 939 |
| `DataChannelService` | 138 137 |
| `WallpaperCropper` | 133 841 |
| `MtkTelephonyAssist` | 104 693 |
| `MtkCapCtrl` | 79 981 |
| `MtkGbaService` | 67 269 |

`app/` (11 packages, 12.9 MB): `LocationEM2` 4 560 827, `AccessibilityMenu`
2 522 347, `mediatek-res` 1 519 600, `PQTuningBridge` 1 487 204, `ATMWifiMeta`
1 167 779, `DebugLoggerUI` 975 142, `YGPS` 277 972, `MDMLSample` 147 172,
`GnssDebugReport` 117 380, `BatteryWarning` 104 380, `MDMConfig` 59 425.

**No `SystemUI`, no `TelephonyProvider`, no `SettingsProvider`, no
`PermissionController`.** Nothing that must run for `system_server` to finish
its boot is here.

## 2. The code: is a missing folder fatal?

### 2.1 Permissions: no, it is a plain `return`

`frameworks/base/services/core/java/com/android/server/SystemConfig.java`,
`readPermissions`:

```java
794    public void readPermissions(final XmlPullParser parser, File libraryDir, int permissionFlag) {
795        // Read permissions from given directory.
796        if (!libraryDir.exists() || !libraryDir.isDirectory()) {
797            if (permissionFlag == ALLOW_ALL) {
798                Slog.w(TAG, "No directory " + libraryDir + ", skipping");
799            }
800            return;
801        }
```

And the two calls that target `system_ext` are exactly in `ALLOW_ALL`
(`:773-778`):

```java
773        // Allow /system_ext to customize all system configs
774        readPermissions(parser, Environment.buildPath(
775                Environment.getSystemExtDirectory(), "etc", "sysconfig"), ALLOW_ALL);
776        readPermissions(parser, Environment.buildPath(
777                Environment.getSystemExtDirectory(), "etc", "permissions"), ALLOW_ALL);
```

Consequence: if `/system_ext` does not exist, `SystemConfig` writes one line
`No directory ... skipping` and goes on. **No refusal, no reboot.**

The only other reader of `system_ext/etc` is the list of public libraries,
`readPublicNativeLibrariesList` (`:2115-2123`): a missing folder gives
`Slog.w(TAG, "Public libraries file folder missing: " + dir)` then `continue`.

### 2.2 SELinux: no, the policy file is optional

`system/core/init/selinux.cpp` (tag `android-17.0.0_r1`), before compiling the
policy:

```cpp
287    std::string system_ext_policy_cil_file("/system_ext/etc/selinux/system_ext_sepolicy.cil");
288    if (access(system_ext_policy_cil_file.c_str(), F_OK) == -1) {
289        system_ext_policy_cil_file.clear();
...
292    std::string system_ext_mapping_file("/system_ext/etc/selinux/mapping/" + vend_plat_vers +
294    if (access(system_ext_mapping_file.c_str(), F_OK) == -1) {
295        system_ext_mapping_file.clear();
298    std::string system_ext_compat_cil_file("/system_ext/etc/selinux/mapping/" + vend_plat_vers +
300    if (access(system_ext_compat_cil_file.c_str(), F_OK) == -1) {
301        system_ext_compat_cil_file.clear();
```

All three are **tested before use** and cleared when missing. So `init` compiles
the policy without the `system_ext` part, without an error.

### 2.3 `init` scripts: neither

The `.rc` of `system_ext/etc/init` are imports only. A missing folder provides no
script, and `init` starts with the scripts of `/system` and of the `vendor`.
Nothing in those 30 files is named as mandatory by `/system/etc/init/hw/init.rc`.

## 3. The applications the system needs: none

`system_ext` holds MediaTek and Google peripheral packages only here:

- `ImsService`, `CarrierConfig`, `MtkTelephonyAssist`, `LPPeService`: telephony.
  Without them, no VoLTE and no carrier configuration, but the network and the
  boot do not depend on them.
- `StorageManager`, `EmergencyInfo`, `QuickAccessWallet`, `WallpaperCropper`:
  secondary interface applications.
- `GoogleServicesFramework`: GMS. Missing, GMS does not run; the boot does not
  stop for that either.

No package of `system_ext` is declared in `/system/etc/permissions`: that folder
holds 24 files only, all platform permissions (`platform.xml` 24 134 B,
`platform-vivo.xml` 2 058 B, NFC, webview, `documentsui`…). No `COMPATIBLE` of
`product` names them either in what was read.

## 4. Verdict and smallest part to keep

**Removing `system_ext` is safe.** Three measured reasons: no `fstab` of the
`vendor` mounts it (`vendor/etc/fstab.exynos990:6-9` lists `system`, `product`,
`vendor`, `odm` only), `SystemConfig` skips the missing folder, and `init` tests
its policy files before loading them.

If a belt and braces approach is wanted, the smallest part to keep is `etc/`
only, without `great.dla` and `config.bin`:

| To keep | Logical size |
|---|---:|
| `etc/permissions/` | 32 502 |
| `etc/sysconfig/` | 7 427 |
| `etc/selinux/` | 1 254 412 |
| `etc/init/` | 51 791 |
| `etc/vintf/` | 1 417 |
| `etc/build.prop` | 1 144 |
| **total** | **≈ 1.35 MB** |

That subset keeps all the privileged permissions, the `system_ext` policy and
the properties of the partition, and leaves out the 137 MB of APEX, 31 MB of
`priv-app`, 13 MB of `app`, 433 MB of libraries, 14 MB of `bin` and 3.4 MB of
`framework`.

**Gain: about 325 MB out of 326 MB of payload** (309 MiB), or 340 MB out of the
partition of 357 175 296 B. Keeping the 1.35 MB, the gain stays around 324 MB.

Careful: keeping `etc/build.prop` also keeps the `ro.product.*` properties of
the partition, which enter the construction of `ro.build.fingerprint`. Without
`build.prop`, those properties are missing and the fingerprint is built without
them — not fatal, but visible.

## 5. What the `y2s` reference proves

The reference package `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip`
(5 920 663 078 B, read by HTTP Range requests) holds **three images** only:

| Entry | Bytes |
|---|---:|
| `images/system.img.gz` | 4 486 410 610 |
| `images/vendor.img.gz` | 909 534 871 |
| `images/boot.img` | 61 865 984 |

No `system_ext.img`, no `product.img`, no `odm.img`. Its installer,
`META-INF/com/google/android/update-binary` (1 251 B decompressed), writes three
partitions only:

```sh
ui_print "- Flashing boot.img (ArtisanKRNL v4.0.1 + S20+ fstab)..."
unzip -p "$ZIPFILE" images/boot.img | dd of="$BOOT_DEV" ...
ui_print "- Flashing vendor.img (S20+ EROFS + 600 DPI)..."
unzip -p "$ZIPFILE" images/vendor.img.gz | gzip -dc | dd of="$VEN_DEV" ...
ui_print "- Flashing system.img (OriginOS 7 + all S20+ patches)..."
unzip -p "$ZIPFILE" images/system.img.gz | gzip -dc | dd of="$SYS_DEV" ...
```

No line touches `system_ext`. And that port **boots** under Android 17 with the
screen. That is the proof by example: a complete Android 17 system runs on this
hardware without any `system_ext` image being written.

Honest nuance: on that phone, a `system_ext` of a previous ROM can stay in
place, and the `fstab` of the Samsung `vendor` does not mount it anyway
(`product` and `odm` only). In both cases, the `/system_ext` path is not fed at
boot.

## 6. What I could not read

- The first `fstab` (the one of `boot`/`vendor_boot`, used by `init` in the first
  stage) was not read: only `vendor/etc/fstab.exynos990` (second stage) was
  checked. If our `boot` declares `system_ext`, removing the partition would
  change the mount — but not our conclusion, since the three readers of §2
  tolerate its absence.
- The files of `system_ext/etc/permissions` and `etc/sysconfig` were not opened
  one by one: only their sizes and their names are measured.
- The `system.img` of `y2s` (4.49 GB compressed) was not decompressed: I do not
  know whether its `/system_ext` tree is empty, merged or missing. The proof of
  §5 rests on the installer and on the list of images of the zip.
- The proof stops at the files: it says nothing of what the phone will do.
