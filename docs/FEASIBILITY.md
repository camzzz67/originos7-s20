# Feasibility of the port

Assessment dated 2026-12-12. "Realistic" means seen in other ports or consistent with the architecture, not verified. No S20 boot had been tested at that date. For measured state see [STATE.md](STATE.md) and [BOOT-CERTAINTY.md](BOOT-CERTAINTY.md).

The kernel must start with `androidboot.selinux=permissive` (see also `docs/SEPOLICY.md`); an enforcing kernel requires extra policy rules.

## Realistic

| Point | Reason | Caveat |
|---|---|---|
| Boot the vivo interface | vivo `system` on the vendor, kernel and `dtbo` of ArtisanROM `x1s` | Patched `vbmeta` (flag 2), verity off, permissive kernel. Without a permissive kernel, RKP and Knox reboot the phone |
| Wi-Fi, Bluetooth | HAL and drivers in the Samsung vendor, vivo framework on top | Partial. Depends on the interfaces between the vivo framework and Samsung HALs |
| Screen, touch | Panel and touchscreen handled by the vendor | Partial. Resolution and density to check |
| USB, ADB | Kernel and vendor functions | Partial |

The only camera route in this assessment is a third-party application (GCam for Exynos); the vivo application depends on vivo services.

## Hard

| Point | Difficulty |
|---|---|
| Mobile data and calls | Need an `ImsService` bound to the framework and a `CarrierConfig` per carrier |
| VoLTE | Same work as calls, with the Samsung radio stack and vivo services. Result varies by carrier |
| Three sensors and optical zoom | Samsung restricts direct access to the sensors. The vivo framework does not know that API |
| 120 Hz | The 120 Hz mode exists in FHD only on this model. Thermal hold must be measured |
| Stability | After an update or reboot, a cross-vendor port can block on a missing HAL or an inconsistent VINTF manifest |

## Not realistic as it is

| Point | Reason |
|---|---|
| Fingerprint | The chain runs from the HAL to the TA in the TEE, then to the KeyMint token. It does not port by copying files. The vivo TA does not run on the Exynos TEE |
| vivo camera with its processing and zoom | Depends on the hardware and vivo TA. A third-party app does not give the same result |
| AOD | Depends on the Samsung vendor and vivo framework, with a separate screen state in each layer |
| VoWiFi | Same IMS stack as VoLTE, plus carrier support |
| RCS | Depends on Google services and carrier IMS |
| Dual-SIM IMS | Two IMS stacks to run together |
| Stable overclock at 3 GHz | Kernels announce 3016 MHz, but ACPM refuses; real measurement caps around 2834 MHz. Stable value is near 2 GHz. The undervolt is calibrated for One UI, not guaranteed here |
| A reliable daily phone, "no brick" | No guarantee of that kind |

## Conclusion

The project builds an experimental ROM, not an everyday phone. Nothing in the repository proves a boot; [STATE.md](STATE.md) lists what is checked and what is missing. The main locks are the TEE/fingerprint pair and the IMS stack. The TWRP zip and installation procedure are not blocking points.

## Sources

- HyperOS port to the S20 Exynos (same developer as ArtisanROM): <https://github.com/Android-Artisan/HyperOS-S20x>
- OriginOS 5 port to the A21s: <https://xdaforums.com/t/shared-originos-5-0-for-samsung-galaxy-a21s.4796748>
- OriginOS port to the S10: <https://xdaforums.com/t/shared-originos-for-s10-series.4759010>
- Cross-vendor port method: <https://gist.github.com/minhmc2007/5a2853b39e635c1545af49f3510f5bd3>
- AOSP: Verified Boot, dm-verity, IMS, Camera HAL, Fingerprint HAL: <https://source.android.com>
- Exynos 990 overclock: <https://xdaforums.com/t/ragnarok-sweep-cpu-gpu-overclock-for-exynos-990samsung-galaxy-s20-s20-s20-ultra-exynos-990.4810472>
