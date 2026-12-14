
### 19.2 What the vendor serves

The `vendor` of this port is the LineageOS 24.0 `x1s` tree, not the Samsung
One UI vendor. Measured on the image, extracted with `fsck.erofs` 1.7.1:

| Path | Bytes | sha256 |
|---|---:|---|
| `bin/hw/android.hardware.camera.provider-service.samsung` | 170 168 | `80d08f03bc1d18996fc0ab0ff8d8105be0207175624c0f02efe95f977261634a` |
| `etc/init/android.hardware.camera.provider-service.samsung.rc` | 347 | not hashed: init script |
| `etc/vintf/manifest/android.hardware.camera.provider-service.samsung.xml` | see note | declares the HAL |
| `lib64/android.hardware.camera.provider-V1-ndk.so` | 65 136 | `d6794535216ad7f48797c4565206711ae3c4bb7fa3364470b896ad333407f787` |
| `lib64/android.hardware.camera.device-V1-ndk.so` | 164 584 | not hashed |
| `lib64/android.hardware.camera.common-V1-ndk.so` | 18 952 | not hashed |
| `lib64/android.hardware.camera.metadata-V1-ndk.so` | 10 672 | not hashed |
| `lib64/camera.device-impl.samsung.so` | 227 232 | `784313e7ff89243439cf5703054cb1f3197fc787691177d291fd8da219fb9c29` |
| `lib64/libexynoscamera3.so` | 3 122 944 | `7108166d289a4695a3a7bdcc4139dba0754689a24dadc3e2985b1b1efed4d23e` |
| `lib64/hw/camera.exynos990.so` | 42 976 | `5d5d6808f72b15de9c23007e28d73f1d42ffc285c47419c6cf80f11df04cb5a1` |

The plugins that sit next to `libexynoscamera3.so` are present too:
`libexynoscamera_plugin.so` (15 880 B), `_plugin_utils` (11 480 B),
`_bayergdc_plugin` (28 592 B), `_vpl_plugin` (53 560 B), `_fakefusion`
(14 000 B), `_fakefusion_plugin` (16 016 B), `_fakemultiframe` (19 648 B), and
`libGrallocMapperCamera.so` (64 072 B).
