## 6. Where the libraries are, whether the system accepts a HIDL provider, and the one way

Short version, measured on 2026-12-15 on the `PD2609` payload (`system` and
`system_ext`), the `y2s` package and the LineageOS `vendor.img`:

- **The system side accepts a HIDL camera provider.** `hwservicemanager` of the
  vivo system accepts the Samsung interface chain (§6.3), `cameraserver` asks
  HIDL and AIDL, and the level-202604 matrix is not enforced at boot.
- **Libraries stop it.** Of the ten HIDL camera libraries the Samsung stack
  needs, seven are in `/system/lib64` of the vivo system; the three provider
  libraries (`android.hardware.camera.provider@2.4.so`, `@2.5.so`, `@2.6.so`)
  are in none of the sources held.
- **One way: the HIDL path.** The ten libraries belong in `/vendor/lib64` of the
  vendor image, not in the system (the vendor linker namespace cannot read
  `/system/lib64`). Section 6.4 gives the files, the sources and the checks.

### 6.1 The libraries, source by source

List read with `readelf -d` on the Samsung camera files
(`bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64`,
`lib64/vendor.samsung.hardware.camera.provider@4.0.so`,
`...provider@4.0-legacy.so`, `...device@5.0.so`): ten AOSP HIDL camera sonames
are needed: `android.hardware.camera.common@1.0.so`, `device@1.0.so`,
`device@3.2.so`, `device@3.3.so`, `device@3.4.so`, `device@3.5.so`,
`device@3.6.so`, `provider@2.4.so`, `provider@2.5.so`, `provider@2.6.so`.
The eight of the question are the service's own list (`common@1.0`,
`device@1.0`, `device@3.2` to `3.6`, `provider@2.4`); the two Samsung provider
libraries link `provider@2.5` and `provider@2.6` in turn.

**Source 1: vendor of LineageOS 24.0 `x1s`** (`vendor.img`, 253 452 288 B, sha256
`6c2103a1…95246a`): **0 of 10**. `lib64` carries only AIDL libraries
(`android.hardware.camera.common-V1-ndk.so`, `device-V1-ndk.so`,
`metadata-V1-ndk.so`, `provider-V1-ndk.so`), `camera.device-impl.samsung.so` and
the `libexynoscamera*` files; `lib64/hw` carries `camera.exynos990.so`;
`bin/hw/android.hardware.camera.provider-service.samsung` declares AIDL
`ICameraProvider/internal/0` in its fragment. No `@1.0`, no `@3.2` to `@3.6`,
no `provider@2.x`.

**Source 2: the `y2s` package** (`pixeldrain` `Ue82KWZf`, 5 920 663 078 B, 98
entries, read by HTTP Range): it carries **both a vendor and a system**.

| Entry | Stored | Image after decompression | Bytes | sha256 | Type |
|---|---:|---|---:|---|---|
| `images/boot.img` | 61 865 984 | — | 61 865 984 | not measured | boot image |
| `images/vendor.img.gz` | 909 534 871 | `vendor.img` | 1 054 269 440 | `d4197d655515061b02d5382c1cadcf8dcd957d74872d3189b08f96b176724244` | EROFS |
| `images/system.img.gz` | 4 486 410 610 | `system.img` | 7 585 669 120 | `cefc0bc2d4e80fea75eda075b1f3156909bfb29fbf03484e7dc87d9281a55db0` | ext4 |

The rest is `extras/` (an `OpenCamera.apk`, 4 973 923 B stored, and VivoGallery
libraries). There is no `super`, no `product`, no `system_ext`, no `odm` image in
the package.

- `y2s` **vendor** (`vendor.img`, sha256
  `d4197d655515061b02d5382c1cadcf8dcd957d74872d3189b08f96b176724244`): the same
  Samsung vendor as the `x1s` zip: same provider library
  (`vendor.samsung.hardware.camera.provider@4.0.so`, sha256 `f96e991a…`), same
  manifest (`@2.6::ICameraProvider/legacy/0`, `ISehCameraProvider@4.0/legacy/0`),
  **0 of 10**.
- `y2s` **system** (`system.img`, ext4, system-as-root, sha256
  `cefc0bc2d4e80fea75eda075b1f3156909bfb29fbf03484e7dc87d9281a55db0`):
  `/system/lib64` carries **7 of 10** (table below, different build from the
  `x1s` OTA: other sizes, other hashes), `/system/lib` the 32-bit twins, and no
  `provider@2.x` anywhere. `/system/etc/vintf/compatibility_matrix.202604.xml`
  (23 111 B, sha256 `2ce785af…d67fb13`) has the same camera entry as the `x1s`
  system; `/system/etc/vintf/manifest.xml` (2 119 B, sha256 `a767793e…5c5e341`)
  names no camera HAL. `/vendor`, `/product`, `/system_ext` are empty folders in
  this image.

**Source 3: the `x1s` OTA** (`PD2609`, zip 13 180 678 179 B, `payload.bin`
12 971 539 606 B; `system` 9 803 005 952 B EROFS, `system_ext` 357 175 296 B
EROFS): `system/lib64` carries **7 of 10**;
`system_ext/lib64` carries **0 of 10** (only the vivo stack:
`vendor.vivo.hardware.camera.provider@1.0.so`,
`nativecamera.provider@1.0.so`, `vivodevice`, `vop`, `vif`, `cameralog`).

Found in the `x1s` OTA, `/system/lib64/` (all ELF64, Machine AArch64; same seven
names exist in `/system/lib`, 32-bit, not loaded by the 64-bit service):

| File | Bytes | sha256 | Descriptor (`strings -m1`) |
|---|---:|---|---|
| `android.hardware.camera.common@1.0.so` | 35 440 | `029110cc4fa95a63ebcb1b5d71a8a113502dd9e99dfa148fbbf772dada026ee0` | types library, no `ICamera*` descriptor |
| `android.hardware.camera.device@1.0.so` | 301 416 | `ced71658f0efa0c6df6baed4753b92b434ef81f5d5bc6b2f1b86b2e617f841f3` | `android.hardware.camera.device@1.0::ICameraDevice` |
| `android.hardware.camera.device@3.2.so` | 235 704 | `7b8e531d4fad24566fd87ee4183e3af0f5d0e6d6e50332975b14b873037b7090` | `android.hardware.camera.device@3.2::ICameraDevice` |
| `android.hardware.camera.device@3.3.so` | 119 064 | `7bf429267b216ff7504deda02b22f83593f3dfa3afeae59ffaefadece054df8c` | `android.hardware.camera.device@3.3::ICameraDeviceSession` |
| `android.hardware.camera.device@3.4.so` | 169 112 | `947992b1c860cc3c67c23bed74d87542566b5ba33ef2d5c5ac79e83888729883` | `@3.4::ICameraDeviceCallback`, `@3.4::ICameraDeviceSession` |
| `android.hardware.camera.device@3.5.so` | 268 680 | `e36614ae014a60d9b85f3ee1aa113321fc077ed45cd69efcaf640f35bb95dc1a` | `@3.5::ICameraDevice`, `::ICameraDeviceCallback`, `::ICameraDeviceSession` |
| `android.hardware.camera.device@3.6.so` | 268 624 | `aed0d34b83544e114787c55dad4294ea2b953620d7aec7edf5d95a7e8512fa48` | `@3.6::ICameraDevice`, `::ICameraDeviceSession`, `::ICameraOfflineSession` |

The same directory also holds `device@3.7.so` (301 608 B), `metadata@3.2` to
`@3.6`, the NDK AIDL libraries and the metadata ones;
`android.hardware.camera.provider@2.4.so`, `@2.5.so` and `@2.6.so` are absent
from `/system/lib64`, `/system/lib` and `/system_ext/lib64`.

Found in the `y2s` system, `/system/lib64/` (ELF64, AArch64):

| File | Bytes | sha256 | Descriptor |
|---|---:|---|---|
| `android.hardware.camera.common@1.0.so` | 51 912 | `fd01447f3e2499ebd9e9f8a1657c35f573be17b993329e004c60872e108dce75` | types library |
| `android.hardware.camera.device@1.0.so` | 386 424 | `b46d7df5a331503abf40993415464b514c881a4675287edde2822885d9c2b22f` | `@1.0::ICameraDevice` |
| `android.hardware.camera.device@3.2.so` | 287 424 | `c91e057fbbcca80366793bc68c84916ae88d40553559ac41eb53cae9216e2e49` | `@3.2::ICameraDevice` |
| `android.hardware.camera.device@3.3.so` | 136 584 | `0c45c9a57fb61f417fe027badb24b45472ba29a350d47fdaf79653d406f63fbf` | `@3.3::ICameraDeviceSession` |
| `android.hardware.camera.device@3.4.so` | 203 400 | `5a6d41fa2c0a75062fbd6c33ca8fda845d534407646e0ea35abada0860ce684e` | `@3.4::ICameraDeviceCallback`, `@3.4::ICameraDeviceSession` |
| `android.hardware.camera.device@3.5.so` | 336 848 | `0c1f9e0b628e8385e1ab8d8a79fc29c7b0bf497b95237e6ba87d2ae6983333c0` | `@3.5::ICameraDevice`, `::ICameraDeviceCallback`, `::ICameraDeviceSession` |
| `android.hardware.camera.device@3.6.so` | 320 320 | `7bd20c1b3d9909730f305af717e2b4490a65ea71e84b66fb2cb0519489561d4a` | `@3.6::ICameraDevice`, `::ICameraDeviceSession`, `::ICameraOfflineSession` |

**The three provider libraries are in none of the six trees searched**:
`x1s` zip vendor, `y2s` vendor, `y2s` system, `x1s` OTA system, `x1s` OTA
system_ext, LineageOS vendor. Their names are
`android.hardware.camera.provider@2.4.so`, `@2.5.so`, `@2.6.so`. On a device
that ships the Android 11 AOSP camera stack they are interface libraries
(`Bn`/`Bp` code generated from `hardware/interfaces/camera/provider/2.4`, `2.5`
and `2.6`, Apache-2.0); no copy exists in what we hold.

### 6.2 Are the found files compatible with the Samsung camera binary?

For the seven: **yes, on versions and on symbols, measured with `nm -D`.**

- Same major versions: `android.hardware.camera.device` 1.0 and 3.2 to 3.6,
  `android.hardware.camera.common` 1.0; the HIDL ABI of a major version is fixed.
- Undefined symbols of the four Samsung camera files (service, provider 4.0,
  provider 4.0-legacy, device 5.0): 530 in total. 53 belong to
  `android.hardware.camera.provider` 2.x (`V2_4::ICameraProvider`,
  `V2_5::ICameraProvider`, `V2_6::ICameraProvider`); 211 belong to
  `camera.device` or `camera.common`; 266 are other libraries (libhidlbase,
  libbase, the Samsung device classes and so on).
- Of the 211 device/common symbols, **202 are AOSP symbols and all 202 are
  exported by the seven libraries above**; the 9 others are Samsung's own classes
  (`SehCameraDevice`, `SehLegacyCameraProviderImpl`) delivered by the vendor
  libraries.
- The 53 provider 2.x symbols are covered by **0 of the seven**, as expected:
  they are the content of `provider@2.4.so`, `@2.5.so` and `@2.6.so`. The
  symbol test of those three libraries is therefore not possible from the
  files at hand; it becomes a check once they are built (§6.4).

The `y2s` copies (AArch64, other hashes) were not symbol-tested against the
Samsung files; the `x1s` OTA copies are the ones tested above and the ones
named in the plan.

### 6.3 The system side: matrix, `hwservicemanager`, `cameraserver`

**The matrix, level-202604.** Read in
`system/etc/vintf/compatibility_matrix.202604.xml` (23 115 B, sha256
`f0a63152d682d8584de5d5d56714886ae661f02bf88c696ea28be2bccf5f9346`), lines 181
to 188, the whole camera entry:

```xml
<hal format="aidl" updatable-via-apex="true">
    <name>android.hardware.camera.provider</name>
    <version>1-4</version>
    <interface>
        <name>ICameraProvider</name>
        <regex-instance>[^/]+/[0-9]+</regex-instance>
    </interface>
</hal>
```

It asks an **AIDL** `ICameraProvider` versions 1 to 4, with any instance of the
form `name/number`; it names no HIDL camera provider. The `y2s` system has the
same entry. It is a framework compatibility matrix: in libvintf it is compared
to the *device* manifest by `checkvintf`; `VintfObject::checkCompatibility`
fails when a required matrix HAL is missing from the device manifest. The
`updatable-via-apex="true"` attribute is parsed into `MatrixHal::updatableViaApex`
and merged, and no check reads it (`grep -rn updatableViaApex` in
`system/libvintf`, `main`): a Samsung vendor manifest with no AIDL camera
provider would **not** pass that check.

But nothing runs that check on this system: no `checkvintf` binary in
`/system`, `/system/bin`, `/system_ext` (`find` on both trees), no `vintf`
string in the vivo `init` (3 876 048 B), and no line in any `.rc` of
`/system/etc/init` or `/system_ext/etc/init` calls it (only a comment in
`cppreopts.rc`). `/product` was not extracted, so a tool placed there is not
excluded, but no system-side script calls it. **So the matrix refuses neither at
boot nor at registration; the only runtime gate for a HIDL service is
`hwservicemanager`.**

**`hwservicemanager` accepts the Samsung registration.**
`/system/system_ext/bin/hwservicemanager`, 136 760 B, sha256
`ccab06c03a8fad963d727aefbaee5a57cee528c2719a45a3c38560e953ea0ab3`; it carries
the messages of the VINTF check and of SELinux:
`is in the VINTF manifest, but its superclass `, ` is not. Refusing to register.`,
`No match for interface %s in hwservice_contexts`.

- It starts: its `main` first asks `getTransport` for
  `android.hidl.manager@1.2::IServiceManager/default` and stops with
  `HIDL is not supported on this device so hwservicemanager is not needed` when
  absent (AOSP `service.cpp` lines 149 to 163).
  `/system/system_ext/etc/vintf/manifest.xml` (755 B, sha256 `691dd448…`) declares
  `android.hidl.manager` `@1.2::IServiceManager/default` and `android.hidl.token`
  `@1.0::ITokenManager/default`; the gate passes.
- It labels: `AccessControl::canAdd` uses `FQName::package() + "::" + name`,
  which drops the version. `vendor_hwservice_contexts` of the vendor, line 4:
  `vendor.samsung.hardware.camera.provider::ISehCameraProvider → hal_camera_hwservice`;
  vivo `plat_hwservice_contexts`, line 25:
  `android.hardware.camera.provider::ICameraProvider → hal_camera_hwservice`.
  vivo `plat_sepolicy.cil` line 34337:
  `(allow hal_camera_server hal_camera_hwservice (hwservice_manager (add find)))`.
- It checks the interface chain. The Samsung service registers the name
  **`legacy/0`**: in the disassembly of `main`, the short string built at
  `0x30e8` to `0x310c` is `legacy/0` (length byte 0x10, bytes `6c 65 67 61 63
  79 2f 30`), passed in `x0` to `ISehCameraProvider::registerAsService` at
  `0x3110`. The chain of the object is `ISehCameraProvider@4.0`,
  `ICameraProvider@2.6`, `@2.5`, `@2.4`, `IBase` (all four descriptor symbols
  are in `vendor.samsung.hardware.camera.provider@4.0.so`). The AOSP rule
  (`ServiceManager::addImpl`): if the leaf `childFqName/name` is found by
  `getTransport` in the framework or device manifest, every parent must be
  found too, or the service is refused. Leaf
  `vendor.samsung.hardware.camera.provider@4.0::ISehCameraProvider/legacy/0` is
  in the device manifest (`etc/vintf/manifest/deviceManifest.xml`, 345 B,
  sha256 `25e3002a…f31ca9c8`). Each parent is looked up in the framework and
  device manifests with `HalManifest::getHidlTransport` →
  `forEachInstanceOfInterface` → `forEachInstanceOfVersion`, whose test is
  `manifestInstance.version().minorAtLeast(expectVersion)`
  (`include/vintf/HalGroup.h` lines 125 to 141, `HalManifest.cpp` lines 288 to
  317): a manifest entry of version 2.6 satisfies queries for 2.6, 2.5 and 2.4.
  The single `<version>2.6</version>` entry of the vendor
  (`etc/vintf/manifest.xml` lines 80 to 88) therefore covers the three parents,
  all three `getTransport` calls answer HWBINDER, and the registration is
  accepted. No refusal message is possible for this chain.

**`cameraserver` asks for both.** `/system/bin/cameraserver`, 4 498 312 B, sha256
`425dc3bfba8eed5ea89c79c66ae6717ee99e5879ea386797229d4525f986cf4a`:

- HIDL: the client is compiled in (`HIDL::ICameraProvider::*`, descriptors
  `android.hardware.camera.provider@2.4::ICameraProvider` to `@2.7`,
  `android.hardware.camera.device@3.3.so` to `@3.7.so` in `NEEDED`), with the
  AOSP `CameraProviderManager` messages (`addHidlProviderLocked`,
  `%s: HIDL Camera provider HAL '%s' is not actually available`). AOSP `main`
  lists providers with `listManifestByInterface` on the `@2.4::ICameraProvider`
  descriptor (`CameraProviderManager.cpp` lines 118 to 150); the answer comes
  from the device and framework VINTF manifests (`Vintf.cpp` `getInstances`), so
  the vendor's `@2.6/legacy/0` entry makes `legacy/0` a candidate and the service
  is looked up by `getService`.
- AIDL: `android.hardware.camera.provider.ICameraProvider`, and the instances
  `internal/0`, `internal/1`, `vendorVcf/0`, `virtual/0` (in `cameraserver` and
  `libvivocameraservice.so`, 946 176 B); `cameraserver.rc` declares only the AIDL
  interface `android.frameworks.cameraservice.service.ICameraService/default`.

**Answer to the question: yes, the vivo system can still receive a HIDL camera
provider.** The matrix is not read at boot, `hwservicemanager` accepts the
Samsung chain, and `cameraserver` looks for HIDL providers by the device
manifest. What decides is not a refusal, it is the three missing libraries.

### 6.4 The one recommended way

**Keep the HIDL 2.6 provider and put the ten libraries in `/vendor/lib64` of the
vendor image.** Nothing else is to be changed in the system; no framework
manifest entry is needed (`cameraserver` reads the device manifest); no AIDL
bridge is to be written while this path is untested.

Why the vendor partition: the service runs in a vendor domain, and the linker
configuration generated at boot gives the vendor default namespace the search
paths `/odm/${LIB}`, `/vendor/${LIB}`, `/vendor/${LIB}/hw`, `/vendor/${LIB}/egl`
and the permitted paths `/odm`, `/vendor`, `/system/vendor` only (AOSP
`system/linkerconfig`, `contents/namespace/vendordefault.cc`, `main`).
`/system/lib64` is not reachable from it; the seven files measured there would
not be found by the Samsung service even if they stay in the system.

| Files in `/vendor/lib64/` | Source | Licence |
|---|---|---|
| `android.hardware.camera.common@1.0.so`, `device@1.0.so`, `device@3.2.so`, `device@3.3.so`, `device@3.4.so`, `device@3.5.so`, `device@3.6.so` | build of AOSP `hardware/interfaces/camera` (branch `android11-release`, the branch of the vendor's SDK 30) | Apache-2.0 |
| `android.hardware.camera.provider@2.4.so`, `provider@2.5.so`, `provider@2.6.so` | build of AOSP `hardware/interfaces/camera/provider/2.4`, `2.5`, `2.6` (same branch); interface library only, no `-impl`, no default service | Apache-2.0 |

Fallback for the first seven, if no build tree is opened: the seven files read
in `x1s` OTA `/system/lib64` (bytes and sha256 in §6.1), Apache-2.0 code built
by vivo, already proven on symbols (§6.2). They are not copied into this
repository and this page does not make them part of the kit; they are the same
seven files a build of the branch produces. The three provider libraries have no
fallback: none of the images held contains them.

Per file: owner `root:root`, mode `0644`. SELinux: the existing
`vendor_file_contexts` covers `/vendor/lib64`, so the label stays `vendor_file`;
no policy rule is added. No property, no manifest line, no init service change.

**How to verify without a phone, once the ten files are built:**

1. Library closure: `readelf -d` on the four Samsung camera files lists the ten
   sonames; each file exists in the new vendor `lib64` with the requested name,
   and `readelf -h` says `AArch64`.
2. Symbol closure: `nm -D --undefined-only` on the same four files, filtered to
   `camera`: the 202 device/common symbols and the 53 provider 2.x symbols are
   all in `nm -D --defined-only` of the ten new libraries; zero missing.
3. Interface versions: `strings` on `provider@2.4.so`, `@2.5.so`, `@2.6.so` shows
   `android.hardware.camera.provider@2.4::ICameraProvider`,
   `@2.5::ICameraProvider`, `@2.6::ICameraProvider` and the matching
   `ICameraProviderCallback`; the device HAL (`device@5.0.so`) keeps asking for
   3.2 to 3.6, as before.
4. VINTF and labels: the device manifest still has
   `@2.6::ICameraProvider/legacy/0` and `ISehCameraProvider@4.0/legacy/0`; the
   `getTransport` queries of §6.3 all answer HWBINDER because 2.6 is at least
   2.4 and 2.5; the two `hwservice_contexts` entries and the `allow
   hal_camera_server` rule of §6.3 are unchanged.

**On the phone, later** (not done here, nothing was flashed or rebuilt):
`service list | grep -i camera` should list
`android.hardware.camera.provider@2.4/2.5/2.6/2.7::ICameraProvider/legacy/0`
and `vendor.samsung.hardware.camera.provider@4.0::ISehCameraProvider/legacy/0`;
`dumpsys media.camera` should show the Samsung sensors; `logcat` should show no
`Refusing to register`, no `No match for interface`, no
`HIDL Camera provider HAL 'legacy/0' is not actually available`.

**What could still fail after that, and is not measured here:** the vendor
SELinux policy that assigns the service domain must be allowed to `add`
`hal_camera_hwservice` (the vivo platform allows `hal_camera_server`; the vendor
policy names `hal_camera_default`; the composed policy of the two was not
decoded); the vendor
HAL `libexynoscamera3.so` must run on the vivo kernel; and the vivo
`cameraserver` hooks around AIDL stay untested. If the on-phone test fails on
one of these, the AIDL bridge of section 4 stays the fallback and is not
a small job.

**This is a plan. None of it was tried.** No image was rebuilt, nothing was
flashed, no library was added to any image or to this repository.

