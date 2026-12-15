# Branding: properties you can change

The properties come from the `build.prop` of `system` or `product`. The build
already sets the S20 identity in `ci/brand.sh`:

- `ro.product.model`, `ro.product.system.model`, `ro.product.vendor.model`,
  `ro.product.odm.model` = `S20`
- `ro.product.device`, `ro.product.system.device` = `x1s`
- `ro.build.display.id` = `Origin OS 7 for S20 by camzzz | TikTok: flobrg59`
- `ro.build.flavor` = `camzzz_x1s-user`
- `ro.camzzz.rom`, `ro.camzzz.author`, `ro.camzzz.tiktok`

`ro.build.display.id` carries the build line. It is not the model name.

A wrong property can block the boot. Change one property at a time, flash, boot,
read `getprop`, then go to the next one. Keep a backup of `boot` and `dtbo` and
the original zip to go back.

## What can be changed

| Property | Effect | Risk |
|---|---|---|
| `ro.product.model` | Model name shown. Already `S20` | Low. Some apps read that name |
| `ro.product.brand` | Brand shown | Low |
| `ro.product.manufacturer` | Manufacturer shown | Low |
| `ro.product.marketname` | Market name in "About" | Low if the settings app reads that key |
| `ro.soc.manufacturer` | Processor maker in "About" | Low |
| `ro.soc.model` | Processor shown, for example `Exynos 990` | Low |
| `ro.build.display.id` | Build line shown | Low. Already set by the build |

`ro.soc.manufacturer` and `ro.soc.model` drive the display only. The SoC name in
the kernel does not change.

To show "Origin OS 7", you must know which key the "About" screen reads. If it is
`ro.vivo.os.version` (see the list not to touch), a property change is not enough:
the app or the framework has to be modified. Do not invent a key at random.

## What must not be touched

| Property | Why |
|---|---|
| `ro.build.fingerprint` | Used for the `vendor`/`system` matching, for dexopt, for the Play Store and for attestation. An inconsistent value breaks the boot or the services |
| `ro.build.version.sdk` | API version expected by the framework and the apps. Changing it does not change the system |
| `ro.product.cpu.abilist`, `abilist32`, `abilist64` | Must reflect the libraries really present. A wrong value causes native errors |
| `ro.hardware` | Chooses the HALs loaded by `hwservicemanager`. A wrong value leaves services missing |
| `ro.board.platform` | Read by the init of the `vendor` and by the kernel modules |
| `ro.product.device`, `ro.product.name` | Read by VINTF, by the installer and by the `vendor`. The build sets them to `x1s`: keep `x1s`, do not put another codename |
| `persist.*` | Written once, survives the flash. A bad value is hard to recover |
| `ro.vivo.*` | Read by the vivo framework, the IMS, the account and the camera. Changing them breaks those services. For another label, patch the app concerned |

## Test method

1. One property per build.
2. Note the value before and after: `adb shell getprop <key>`.
3. Check the complete boot, not only the logo.
4. If the phone no longer boots: restore `boot` and `dtbo`, or flash the stock
   firmware.
5. Write the result into `docs/ETAT-DES-FONCTIONS.md` and, if the fix is tested, into
   `docs/FEASIBILITY.md` section "What has changed since".
