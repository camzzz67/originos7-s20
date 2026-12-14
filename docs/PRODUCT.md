# Can `product` be removed and everything moved into `system`?

Decision to check: the `y2s` reference writes `boot`, `vendor` and `system`
only, and it boots. So `product` (371 MiB measured) would not be needed
either, and the margin would become comfortable.

**Answer: yes, `product` can go.** `SystemConfig` skips a missing `product`
folder the same way it skips `system_ext` (`SystemConfig.java:794-801`), `init`
reads no script there in this system (no `product/etc/init`), and an APEX placed
in `product/apex` can go to `system/apex`: `apexd` scans the five folders the
same way (`apex_constants.h:28-46`) and the partition name serves one purpose
only, the `vndkVersion` check, which applies to the `Vendor`, `Odm` and `Product`
partitions only. Three things must be moved, not lost: the GMS APEX (146.5 MB),
the permission and sysconfig XML (67 KB), and the Google applications.

## 1. Content of `product`, measured

Payload partition: **389 165 319 B** (371.1 MiB). Logical sum of the files:
≈ 526 MB (the EROFS image is compressed).

| Folder | Logical size | Files |
|---|---:|---:|
| `app/` | 336 224 986 | 16 |
| `apex/` | 146 501 632 | 1 |
| `priv-app/` | 41 793 507 | 16 |
| `lib64/` | 1 152 760 | 1 |
| `etc/` | 253 898 | 46 |
| `overlay/` | 221 201 | 15 |
| `bin/` | 84 952 | 1 |
| `camera/` | 21 019 | 3 |

**No `etc/init/`. No `etc/vintf/`.** So `init` reads nothing in `product` for
this system, and neither does `hwservicemanager`.

### 1.1 `apex/`

| File | Bytes |
|---|---:|
| `com.google.android.gmssystem.prodvic.apex` | 146 501 632 |

It is the GMS APEX, the one the Play Store needs. It is in its place in
`product/apex`, and it is the only one.

### 1.2 `app/` and `priv-app/`

`app/` (6 packages):

| Package | Bytes |
|---|---:|
| `WebViewGoogle64` | 252 402 443 |
| `talkback` | 54 591 711 |
| `SwitchAccess` | 17 696 973 |
| `GoogleCalendarSyncAdapter` | 8 803 783 |
| `GoogleLocationHistory` | 2 717 486 |
| `ModuleMetadata` | 12 590 |

`priv-app/` (6 packages):

| Package | Bytes |
|---|---:|
| `GmsCore` | 29 543 426 |
| `AndroidAutoStub` | 4 191 968 |
| `ConfigUpdater` | 3 970 757 |
| `ANGLE_settings` | 2 125 237 |
| `StatementService` | 1 936 872 |
| `GooglePlayServicesUpdater` | 25 247 |

### 1.3 `etc/`: what is read at boot

| Path | Bytes | Content |
|---|---:|---|
| `etc/permissions/` | 38 037 | 5 files |
| `etc/sysconfig/` | 29 448 | 9 files |
| `etc/build.prop` | 3 653 | `ro.product.product.*` properties |
| `etc/selinux/` | 687 | 16 files (no policy `.cil`) |
| `etc/security/` | 2 906 | 2 files |
| `etc/aconfig/` | 176 | 4 files |
| `etc/default-permissions/` | 4 238 | 1 file |

`etc/permissions/`:

| File | Bytes |
|---|---:|
| `privapp-permissions-google-product.xml` | 34 499 |
| `product-permissions-mediatek.xml` | 1 832 |
| `com.android.statementservice.xml` | 1 021 |
| `android.software.angle.xml` | 397 |
| `split-permissions-google.xml` | 288 |

`etc/sysconfig/`:

| File | Bytes |
|---|---:|
| `preinstalled-packages-platform-overlays.xml` | 12 825 |
| `google.xml` | 6 247 |
| `preinstalled-packages-platform-handheld-product.xml` | 3 480 |
| `initial-package-stopped-states-aosp.xml` | 2 460 |
| `preinstalled-packages-platform-telephony-product.xml` | 1 566 |
| `preinstalled-packages-media-product.xml` | 1 017 |
| `preinstalled-packages-base-product.xml` | 1 046 |
| `allowed_apex_com.google.android.gmssystem.xml` | 642 |
| `cn_feature.xml` | 165 |

The `allowed_apex` file is decisive for the GMS update:

```xml
<config>
    <!-- Allow GMS System, a 1P non-mainline module APEX, to install automatic updates from Play using the vendor codepath. -->
    <allowed-vendor-apex package="com.google.android.gmssystem" installerPackage="com.android.vending" />
    <whitelisted-staged-installer package="com.android.vending" isModulesInstaller="true" />
</config>
```

`etc/build.prop` holds `ro.product.product.brand/device/name` (vivo,
`mssi_64_64only_cn_armv82`) and above all
`ro.product.build.fingerprint=vivo/PD2609/PD2609:17/CP2A.260605.016/260919185055:user/release-keys`.

### 1.4 `overlay/`: 15 entries, 221 201 B

Resource RROs: `DisplayCutoutEmulationCorner/Double/Hole/Tall/Waterfall`,
`FontNotoSerifSource`, `NavigationBarMode3Button/Gestural`, `NotesRoleEnabled`,
`TransparentNavigationBar`, `WifiSystemResMainlineOverlay`, `WifiSystemResOverlay`,
plus two APK at the root: `GmsConfigOverlayCommon.apk` (20 790) and
`TelecomResOverlay.apk` (12 517), and `VivoWifiResOverlay.apk` (16 812).

## 2. The code: `product` missing, is it fatal?

### 2.1 Permissions: no, same path as `system_ext`

`SystemConfig.java:749-767` declares the permissions of `product`:

```java
749        int productPermissionFlag = ALLOW_FEATURES | ALLOW_LIBS | ALLOW_PERMISSIONS
750                | ALLOW_APP_CONFIGS | ALLOW_PRIVAPP_PERMISSIONS | ALLOW_SIGNATURE_PERMISSIONS
...
753        if (Build.VERSION.DEVICE_INITIAL_SDK_INT <= Build.VERSION_CODES.R) {
754            productPermissionFlag = ALLOW_ALL;
755        }
756        readPermissions(parser, Environment.buildPath(
757                Environment.getProductDirectory(), "etc", "sysconfig"), productPermissionFlag);
758        readPermissions(parser, Environment.buildPath(
759                Environment.getProductDirectory(), "etc", "permissions"), productPermissionFlag);
```

and the function called is the same as for `system_ext`:

```java
794    public void readPermissions(final XmlPullParser parser, File libraryDir, int permissionFlag) {
796        if (!libraryDir.exists() || !libraryDir.isDirectory()) {
797            if (permissionFlag == ALLOW_ALL) {
798                Slog.w(TAG, "No directory " + libraryDir + ", skipping");
800            return;
```

Our vendor is at `DEVICE_INITIAL_SDK_INT = 30`, so `ALLOW_ALL` and the message
`No directory ... skipping`. **No refusal.**

### 2.2 `init`: nothing to read

`product/etc/init` does not exist in this system (§1). `init` imports the `.rc`
files of `/{system,system_ext,product,vendor,odm}/etc/init` when they exist; a
missing folder provides no script. No line of `/system/etc/init/hw/init.rc`
names `product/etc/init` explicitly.

## 3. Can the APEX of `product/apex` go to `system/apex`?

**Yes.** Three lines prove it.

1. `apexd/apex_constants.h:28-46` — the five folders, as equals:

   ```cpp
   28  enum class ApexPartition { System, SystemExt, Product, Vendor, Odm };
   35  static constexpr const char* kApexPackageSystemDir = "/system/apex";
   37  static constexpr const char* kApexPackageProductDir = "/product/apex";
   40  static const std::unordered_map<ApexPartition, std::string>
   42          {ApexPartition::System, kApexPackageSystemDir},
   44          {ApexPartition::Product, kApexPackageProductDir},
   ```

2. `apexd/apex_file_repository.cpp:167-175` — `AddPreInstalledApex` scans each
   folder of the table: `ScanBuiltInDir(dir, partition)`. And a missing folder
   is ignored (`:68-71`):

   ```cpp
   68    if (access(dir.c_str(), F_OK) != 0 && errno == ENOENT) {
   69        LOG(WARNING) << dir << " does not exist. Skipping";
   70        return {};
   ```

3. The file name does not count: `apexd.cpp:989-997` builds the mount point with
   `manifest.name()`, not with the file name. The `.prodvic` suffix of
   `com.google.android.gmssystem.prodvic.apex` therefore disappears in use: the
   APEX mounts at `/apex/com.google.android.gmssystem`.

What the partition changes, and it is one thing only: `VerifyVndkVersion`
(`apexd.cpp:635-663`) refuses a `vndkVersion` on an APEX of the `Vendor`, `Odm`
or `Product` partitions. Going from `Product` to `System` **removes** a
restriction instead of adding one. The GMS APEX has no `vndkVersion` anyway.

Careful: the `allowed_apex` of §1.3 is indexed on the **name** of the package
(`package="com.google.android.gmssystem"`), not on the partition. So it must be
kept, even after the move of the APEX, otherwise the Play Store can no longer
update GMS.

## 4. Verdict and list of moves

**Removing `product` is possible.** What must be moved, exactly:

| Source in `product` | Destination | Size | Why |
|---|---|---:|---|
| `apex/com.google.android.gmssystem.prodvic.apex` | `system/apex/` | 146 501 632 | the Play Store does not start without GMS |
| `etc/permissions/privapp-permissions-google-product.xml` | `system/etc/permissions/` | 34 499 | privileged permissions of GmsCore, ConfigUpdater, StatementService |
| `etc/permissions/split-permissions-google.xml` | `system/etc/permissions/` | 288 | split Google permissions |
| `etc/sysconfig/allowed_apex_com.google.android.gmssystem.xml` | `system/etc/sysconfig/` | 642 | lets Play update GMS |
| `etc/sysconfig/google.xml` | `system/etc/sysconfig/` | 6 247 | GMS/GSF configuration |
| `etc/sysconfig/preinstalled-packages-*.xml` (5) | `system/etc/sysconfig/` | 19 934 | preinstalled packages of `product` |
| `priv-app/GmsCore` | `system/priv-app/` | 29 543 426 | Play Services |
| `priv-app/ConfigUpdater`, `StatementService`, `GooglePlayServicesUpdater`, `ANGLE_settings` | `system/priv-app/` | 8 058 113 | companions of GMS |
| `app/WebViewGoogle64` | `system/app/` | 252 402 443 | Google WebView (or keep the one of `system`) |
| `app/GoogleCalendarSyncAdapter`, `GoogleLocationHistory`, `ModuleMetadata` | `system/app/` | 11 533 859 | Google synchronisation |
| `overlay/*.apk` (3) | to decide | 50 119 | resources; they block nothing |

**Nothing mandatory at boot.** What disappears without a move: `talkback`
(54.6 MB), `SwitchAccess` (17.7 MB), `AndroidAutoStub` (4.2 MB), the 12 RRO of
display cutout and navigation bar, `camera/` (21 019), `bin/` (84 952),
`lib64/` (1 152 760), `product-permissions-mediatek.xml` (1 832), and
`product/etc/build.prop` — the last one holds the vivo
`ro.product.build.fingerprint`, which is not the final fingerprint of our port
anyway.

**What is lost, and must be known:**

- `ro.product.product.*` and `ro.product.build.fingerprint`: the fingerprint will
  be built without the contribution of `product`. Visible in
  `getprop ro.build.fingerprint`, no effect on the boot.
- `talkback`, `SwitchAccess`, `AndroidAutoStub`: accessibility and Android Auto.
  To inject again from the GApps zip if they are wanted.
- The display cutout RROs: the screen keeps the default cutout.
- `product-permissions-mediatek.xml`: MediaTek permissions of `product`, useless
  on an Exynos.

**Gain: 371 MiB** (389 165 319 B of payload). With `system_ext` on top, that is
**682 MiB** gained, for a real move of 146.5 MB of APEX and a few hundred KB of
XML.

## 5. What our GApps script already writes into `product`

`hw/gapps/gapps-inject.sh` writes into a `product` tree by default
(`--tree work/vivo/root/product`), and its `packages.tsv` lists 24 modules. The
three "required" for a Play Store that works:

| Module | Package | Announced size | Current destination |
|---|---|---:|---|
| `apex:com.google.android.gmssystem.prodvic.apex` | `com.google.android.gms` | 139.7 MiB | `product/apex` |
| `Phonesky` | `com.android.vending` | 102.0 MiB | `product/priv-app` |
| `GoogleServicesFramework` | `com.google.android.gsf` | 1.1 MiB | `product/priv-app` |

If `product` goes, those three must go into `system`: the script already has a
`--partition` option, but it accepts `product` and `system_ext` only
(`gapps-inject.sh:116`). It will have to learn `system`.

## 6. What I could not read

- The conclusion rests on the code, on the measurement of the partition and on
  the reference; nothing is observed on a phone in this work.
- The `overlay/` of `product` has no proven destination in `system`: I did not
  read the list of overlay folders that `PackageManager` scans.
- The files of `product/etc/permissions` and `etc/sysconfig` were not opened one
  by one: names and sizes only (only the `allowed_apex` was read in full).
- The `system.img` of `y2s` was not decompressed: I do not know whether its tree
  holds an empty or a missing `/product`, nor whether it merged the content.
- The content of `product/lib64/` and `product/bin/` (one file each) was not
  named.
