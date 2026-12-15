# Feasibility of the port

Summary of the technical research of 2026-12-12, rewritten. It says what is
realistic, what is hard and what is not. Nothing here was tested on an S20: no
boot took place. "Realistic" means "seen in other ports or coherent with the
architecture", not "verified".

## Realistic

| Point | Why | Caveat |
|---|---|---|
| Boot the vivo interface | vivo `system` on the `vendor`, kernel and `dtbo` of ArtisanROM `x1s` | patched `vbmeta` (flag 2), verity off, permissive kernel. Without a permissive kernel, RKP and Knox reboot the phone |
| Wi-Fi, Bluetooth | HAL and drivers in the Samsung `vendor`, vivo framework on top | partial. Depends on the interfaces between the vivo framework and the Samsung HALs |
| Screen, touch | Panel and touchscreen handled by the `vendor` | partial. Resolution and density to check |
| USB, ADB | Function of the kernel and of the `vendor` | partial |

The main camera can work with a third-party application (GCam for Exynos). Not
with the vivo application.

## Hard

| Point | Difficulty |
|---|---|
| Mobile data and calls | Need an `ImsService` bound to the framework and a `CarrierConfig` per carrier |
| VoLTE | Same work as calls, with the Samsung radio stack and the vivo services. The result changes with the carrier |
| The three sensors and the optical zoom | Samsung restricts direct access to the sensors. The vivo framework does not know that API |
| 120 Hz | The 120 Hz mode exists in FHD only on this model. Thermal hold to measure |
| Stability | After an update or a reboot, a cross-vendor port can block on a missing HAL or an inconsistent VINTF manifest |

## Not realistic as it is

| Point | Reason |
|---|---|
| Fingerprint | The chain goes from the HAL to the TA in the TEE, then to the KeyMint token. It does not port by copying files. The vivo TA does not run on the Exynos TEE |
| vivo camera, with its processing and its zoom | Depends on the hardware and on the vivo TA. A third-party app does not give the same result |
| AOD | Depends on the Samsung `vendor` and on the vivo framework, with a screen state of its own in each layer |
| VoWiFi | Same IMS stack as VoLTE, plus carrier support |
| RCS | Depends on the Google services and on the carrier IMS |
| Dual SIM IMS | Two IMS stacks to make live together |
| Stable overclock at 3 GHz | The kernels announce 3016 MHz, but the ACPM refuses: the real measurement caps around 2834 MHz. The real stable value is near 2 GHz. The undervolt is calibrated for One UI, not guaranteed here |
| A reliable daily phone, "no brick" | No guarantee of that kind |

## Conclusion

The project builds a demonstration meant to boot, not an everyday phone.
Nothing in the repository proves a boot yet: [STATE.md](STATE.md) says what is
checked and what is missing. The real locks are the TEE/fingerprint pair and
the IMS stack. The TWRP zip and the
installation procedure are not the blocking points.

## What changed since

Section empty. To fill when a fix is tested on the device. One line per fix:

```
date | fix | what changes | test on the device | log
```

## Sources

- HyperOS port to the S20 Exynos (same developer as ArtisanROM):
  <https://github.com/Android-Artisan/HyperOS-S20x>
- OriginOS 5 port to the A21s:
  <https://xdaforums.com/t/shared-originos-5-0-for-samsung-galaxy-a21s.4796748>
- OriginOS port to the S10:
  <https://xdaforums.com/t/shared-originos-for-s10-series.4759010>
- Cross-vendor port method:
  <https://gist.github.com/minhmc2007/5a2853b39e635c1545af49f3510f5bd3>
- AOSP: Verified Boot, dm-verity, IMS, Camera HAL, Fingerprint HAL:
  <https://source.android.com>
- Exynos 990 overclock:
  <https://xdaforums.com/t/ragnarok-sweep-cpu-gpu-overclock-for-exynos-990samsung-galaxy-s20-s20-s20-ultra-exynos-990.4810472>
