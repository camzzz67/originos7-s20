# Display: a HIDL 2.3 composer under an Android 17 system

The Android 11 `vendor` of the `x1s` provides the composer through HIDL only: `android.hardware.graphics.composer@2.3`. The question is whether the Android 17 system accepts it or waits for AIDL only (`android.hardware.graphics.composer3`).

**Answer: it accepts it.** AOSP `main` keeps both paths. `HidlComposerHal.cpp` (65 170 B) implements versions 2.2, 2.3 and 2.4 at lines `:982`, `:1083` and `:1205`. `ComposerHal.cpp` chooses AIDL only when the device declares an AIDL service. The `vendor` does not declare `composer3`, so the HIDL path opens. The `y2s` reference confirms it in practice: `composer@2.3`, Android 17 system, and the display works.

## 1. What the `vendor` declares, line by line

File `/vendor/etc/vintf/manifest.xml` (532 lines) has three graphics entries, all `format="hidl"`:

```xml
140    <hal format="hidl">
141        <name>android.hardware.graphics.allocator</name>
142        <transport>hwbinder</transport>
143        <version>2.0</version>
144        <interface>
145            <name>IAllocator</name>
146            <instance>default</instance>
147        </interface>
148        <fqname>@2.0::IAllocator/default</fqname>
149    </hal>
150    <hal format="hidl">
151        <name>android.hardware.graphics.composer</name>
152        <transport>hwbinder</transport>
153        <version>2.3</version>
154        <interface>
155            <name>IComposer</name>
156            <instance>default</instance>
157        </interface>
158        <fqname>@2.3::IComposer/default</fqname>
159    </hal>
160    <hal format="hidl">
161        <name>android.hardware.graphics.mapper</name>
162        <transport arch="32+64">passthrough</transport>
163        <version>2.1</version>
164        <interface>
165            <name>IMapper</name>
166            <instance>default</instance>
167        </interface>
168        <fqname>@2.1::IMapper/default</fqname>
169    </hal>
```

What is absent:

| Expected | Present? |
|---|---|
| `android.hardware.graphics.composer@2.4` | no |
| `android.hardware.graphics.composer3` in AIDL (`format="aidl"`) | no |
| `android.hardware.graphics.mapper@4.0` | no (the manifest says 2.1) |
| `android.hardware.graphics.allocator@3.0` or `4.0` | no (2.0) |
| `android.hardware.graphics.common@1.x` | no entry: it is a library of types, not a service |

No other file in `vendor/etc/vintf/manifest/` mentions graphics (`grep -l graphics`: none). The `odm` has no graphics entry.

### 1.1 Matching binaries, measured

| Path in the `vendor` | Bytes |
|---|---:|
| `bin/hw/android.hardware.graphics.composer@2.3-service` | (binary) |
| `lib64/hw/hwcomposer.exynos990.so` | 71 864 |
| `bin/hw/android.hardware.graphics.allocator@2.0-service` | (binary) |
| `lib64/hw/android.hardware.graphics.allocator@2.0-impl.so` | 20 976 |
| `lib64/hw/android.hardware.graphics.mapper@2.0-impl-2.1.so` | 34 864 |
| `lib64/hw/gralloc.exynos990.so` | 80 024 |
| `lib64/hw/gralloc.default.so` | 20 640 |
| `lib64/libhwc2on1adapter.so` | (present) |
| `lib64/libgrallocusage.so` | (present) |
| `lib64/libExynosHWCService.so` | (present) |

`strings` on `android.hardware.graphics.mapper@2.0-impl-2.1.so` returns only `android.hardware.graphics.mapper@2.0` and `@2.1`. That module registers no mapper 4.0. The `vendor` provides mapper 2.1, not 4.0.

## 2. How Android 17 accepts the HIDL 2.3 composer

`frameworks/native/services/surfaceflinger/DisplayHardware/ComposerHal.cpp`, 42 lines, AOSP `main`, makes the choice:

```cpp
#include "AidlComposerHal.h"
#include "HidlComposerHal.h"

std::unique_ptr<Composer> Composer::create(const std::string& serviceName) {
    if (AidlComposer::isDeclared(serviceName)) {
        return std::make_unique<AidlComposer>(serviceName);
    }
    return std::make_unique<HidlComposer>(serviceName);
}
```

`AidlComposer::isDeclared` is at `AidlComposerHal.cpp:236-238`: `return AServiceManager_isDeclared(instance(serviceName).c_str());`. It checks the VINTF declaration, not availability. The `vendor` does not declare `composer3` (§1), so `isDeclared` returns false and `HidlComposer` is created.

The HIDL path remains complete in `HidlComposerHal.cpp`, AOSP `main` (65 170 B):

| Line | Content |
|---|---|
| `:30` | `#include <android/hardware/graphics/composer/2.1/types.h>` |
| `:32` | `#include <composer-command-buffer/2.2/ComposerCommandBuffer.h>` |
| `:982` | `// Composer HAL 2.2` |
| `:1083` | `// Composer HAL 2.3` |
| `:1205` | `// Composer HAL 2.4` |

No Android version removed the graphics HIDL on the client side. Measurement on the tags, file `DisplayHardware/ComposerHal.cpp`:

| Tag | Bytes | HIDL references |
|---|---:|---:|
| `android-12.0.0_r1` | 51 612 | 68 |
| `android-13.0.0_r1` | 1 103 | 2 |
| `android-14.0.0_r1` | 1 103 | 2 |
| `android-15.0.0_r1` | 1 103 | 2 |
| `android-16.0.0_r1` | 1 119 | 2 |
| `android-17.0.0_r1` | 1 074 | 2 |
| `main` | 1 103 | 2 |

The drop from Android 12 to Android 13 is a split, not a removal. Since Android 13, `ComposerHal.cpp` is only the switch; the HIDL code lives in `HidlComposerHal.cpp`, present in `DisplayHardware/` at `android-13.0.0_r1` as at `main`.

## 3. `mapper` and `allocator`: no wait for AIDL

### 3.1 Mapper

`frameworks/native/libs/ui/GraphicBufferMapper.cpp` tries the versions in order, `main`:

```cpp
54    Gralloc2Mapper::preload();
55    Gralloc3Mapper::preload();
56    Gralloc4Mapper::preload();
57    Gralloc5Mapper::preload();
...
61    mMapper = std::make_unique<const Gralloc5Mapper>();
63        mMapperVersion = Version::GRALLOC_5;
...
76    mMapper = std::make_unique<const Gralloc2Mapper>();
78        mMapperVersion = Version::GRALLOC_2;
```

The mapper 2.x remains a candidate. It matches the `vendor` mapper, which uses passthrough mode in `Gralloc2.cpp:79-90`:

```cpp
void Gralloc2Mapper::preload() {
    android::hardware::preloadPassthroughService<hardware::graphics::mapper::V2_0::IMapper>();
}
...
    if (mMapper->isRemote()) {
        LOG_ALWAYS_FATAL("gralloc-mapper must be in passthrough mode");
```

The `vendor` manifest declares `transport arch="32+64" passthrough` (line 162), the expected form.

### 3.2 Allocator

`GraphicBufferAllocator.cpp:52-67` selects the allocator from the mapper version:

```cpp
    switch (mMapper.getMapperVersion()) {
        case Version::GRALLOC_5: mAllocator = Gralloc5Allocator…
        case Version::GRALLOC_4: mAllocator = Gralloc4Allocator…
        case Version::GRALLOC_3: mAllocator = Gralloc3Allocator…
        case Version::GRALLOC_2: mAllocator = Gralloc2Allocator…
```

`Gralloc2.cpp` uses `allocator@2.0` (`using …allocator::V2_0::IAllocator;`). The `vendor` `allocator@2.0` (`…@2.0-impl.so`, 20 976 B) is the matching partner. The system needs no `allocator@3.0` and no AIDL `allocator` for a vendor that provides 2.0 only.

## 4. Verdict: the display is compatible

Android 17 refuses nothing that this `vendor` provides:

| Link | What the `vendor` has | What Android 17 asks | Verdict |
|---|---|---|---|
| Composer | HIDL 2.3 | HIDL 2.1 to 2.4, or AIDL `composer3` | accepted |
| Mapper | HIDL 2.1 passthrough | HIDL 2.0/2.1, 3.0, 4.0, or AIDL | accepted |
| Allocator | HIDL 2.0 | the one of the mapper version | accepted |

The remaining gaps are outside the HAL version:

1. **VNDK 30** ([`VNDK-APEX.md`](VNDK-APEX.md)): without it, neither `hwcomposer.exynos990.so` nor `gralloc.exynos990.so` links.
2. The links of the `composer@2.3-service` binary with the system libraries (`libui`, `libhidlbase`, `libbase`, `libsync`…).
3. SELinux: `surfaceflinger` must be able to find the service `android.hardware.graphics.composer@2.3::IComposer`. The `vendor` provides `hwservice_contexts` as `vendor_hwservice_contexts`, 10 970 B.

No bridge is needed. There is no compatible `hwc2` to write and no AIDL service to add. The HIDL path exists on both sides.

### 4.1 What the `y2s` reference proves

The `y2s` port uses the same factory Android 11 `vendor` (S20+, `G986BXXSNHYB1`), which also declares `graphics.composer@2.3` ([`REFERENCE-VENDOR-VINTF.md`](REFERENCE-VENDOR-VINTF.md) §0, line 58), and it boots under Android 17 with the screen. That port is a working example of HIDL 2.3 accepted by Android 17 on the same hardware generation. It is not a measurement made here.

## 5. What the vivo system carries for the graphics HIDL

Read in `/system/lib64` of the vivo image (Android 17), actual sizes:

| File | Bytes |
|---|---:|
| `android.hardware.graphics.composer@2.1.so` | 303 264 |
| `android.hardware.graphics.composer@2.2.so` | 219 968 |
| `android.hardware.graphics.composer@2.3.so` | 303 392 |
| `android.hardware.graphics.composer@2.4.so` | 353 160 |
| `android.hardware.graphics.composer3-V5-ndk.so` | 252 512 |
| `android.hardware.graphics.mapper@2.0.so` | 118 984 |
| `android.hardware.graphics.mapper@2.1.so` | 119 056 |
| `android.hardware.graphics.mapper@3.0.so` | 119 272 |
| `android.hardware.graphics.mapper@4.0.so` | 152 416 |
| `android.hardware.graphics.allocator@2.0.so` | 102 496 |
| `android.hardware.graphics.allocator@3.0.so` | 102 496 |
| `android.hardware.graphics.allocator@4.0.so` | 102 392 |
| `android.hardware.graphics.allocator-V2-ndk.so` | 69 072 |
| `libgralloctypes.so` | 101 680 |
| `libui.so` | 460 480 |
| `libgui.so` | 2 247 536 |

The system carries both worlds: the four HIDL composer clients (2.1 to 2.4), AIDL `composer3`, and the four HIDL mappers. Nothing was removed from the vivo image.

Absent from `/system/lib64`: `libhwc2on1adapter.so` and `libgrallocusage.so`. Both are in the `vendor` of the `x1s`.

## 6. What is not checked

- The quoted code is AOSP `main` and public tags, not the exact branch of the vivo system. An OEM can remove a path. The vivo image shows the libraries, not the code.
- The `composer@2.3-service` of the `vendor` has not been run. Its linkage dependencies were not checked symbol by symbol.
- The mapper 2.1 of the `vendor` has not been loaded by a real `SurfaceFlinger`. The `preloadPassthroughService` chain is read, not run.
- The `y2s` reference is a community port that boots. Its screen was not measured here; this page relies on that project's documentation.
