## 19. Camera: what the system asks for, what the vendor serves, and which app to ship

Measured on 2026-12-14, from two files only: the vivo system `PD2609`
(Android 17) and `vendor.img` of LineageOS 24.0 `x1s` (build 20261211,
253 452 288 bytes, sha256 `6c2103a1…95246a`). Nothing was flashed and no image
was changed. No runtime value is written as a result.

### 19.1 What the system asks for

The vivo system carries the AOSP level-202604 compatibility matrix
(`system/etc/vintf/compatibility_matrix.202604.xml`, measured present in
`docs/REFERENCE-IMAGE.md` section 6; its content is AOSP's). Read in
`hardware/interfaces/compatibility_matrices/compatibility_matrix.202604.xml`,
the camera entry is AIDL, and only AIDL:

```xml
<hal format="aidl" updatable-via-apex="true">
    <name>android.hardware.camera.provider</name>
    <version>1-3</version>
    <interface>
        <name>ICameraProvider</name>
        <regex-instance>[^/]+/[0-9]+</regex-instance>
    </interface>
</hal>
```

Three facts follow. The provider must speak **AIDL**, any version from **1 to
3**. The interface is `ICameraProvider`. The instance must be
`<name>/<id>`, for example `internal/0`. There is **no HIDL camera entry** at
this level: a HIDL 2.4 to 2.7 provider does not satisfy the matrix.

What the vivo camera client still knows, read in `/system/bin/cameraserver`
(4 498 312 bytes, extracted by `fsck.erofs`):

| String in the binary | Count |
|---|---:|
| `android.hardware.camera.provider@2.4` | 4 |
| `android.hardware.camera.provider@2.5` | 2 |
| `android.hardware.camera.provider@2.6` | 4 |
| `android.hardware.camera.provider@2.7` | 3 |
| `android.hardware.camera.provider.ICameraProvider` (AIDL) | 1 |
| `android.hardware.camera.device.ICameraDevice` (AIDL) | 1 |

The binary links the HIDL device clients directly: `camera.device@3.3.so`
(119 064 B), `@3.4` (169 112 B), `@3.5` (268 680 B), `@3.6` (268 624 B),
`@3.7` (301 608 B), all in `/system/lib64`. It also ships the AIDL device
client `android.hardware.camera.device-V4-ndk.so` (185 488 B). So the client
code accepts both worlds, but the matrix asks for one: the AIDL one.

The name of the service, therefore, has two acceptable forms. For the standard
path: `android.hardware.camera.provider.ICameraProvider/<name>/<id>` (AIDL,
version 1 to 3). For the vivo path, which needs a vivo vendor:
`vendor.vivo.hardware.camera.provider@1.0::IVivoCameraProvider/default`, as
declared in `/system/etc/vintf/manifest.xml` (2 718 bytes) of the vivo system.
The vivo path is out of reach: its service lives in the vivo vendor partition,
which this port does not have.
