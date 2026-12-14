# `hw/display/` — display work for OriginOS 7 on `x1s`

Files for the screen: refresh rate, resolution, brightness, colour, density,
always-on display, double-tap wake and proximity.

The full analysis is in [docs/DISPLAY.md](../../docs/DISPLAY.md). Read it first:
it separates what the Samsung vendor layer decides from what the vivo framework
decides, and it says what has no chance.

**Nothing here is tested on a phone.** Nothing here is applied by the current
build. The build chat must copy the files into the image. Rules are the same as
in `hw/camera/` and `hw/fingerprint/`: no property is set before the probe shows
that something reads it.

## Contents

| Path | What it is | Ready to use |
|---|---|---|
| `props/10-display-port.prop` | display properties, with the reader of each line named | partly: no active line yet |
| `configs/floating_feature.md` | Samsung `floating_feature.xml` HFR keys, S20 values, and who reads them here | reference only |
| `configs/framework-res.md` | framework resources that decide default rate, AOD, double tap, auto brightness | a list to measure, not a patch |
| `configs/modes.tsv` | the ten panel modes of the S20, with a source column per line | yes: sourced, not yet measured here |
| `force/originos-display.rc` | init service: starts the 120 Hz script after `sys.boot_completed` | yes, needs the policy |
| `force/originos-display.sh` | the boot script: apply FHD 120 Hz, watch 90 s, re-apply, fall back to 60 | yes, needs the policy |
| `force/sepolicy/originos_display.te` | SELinux domain of the service | compile into the vendor policy |
| `force/install.sh` | copies the two files into a product tree, dry run by default | yes |
| `verify/display-verify.sh` | the one command: mode, modes, measured rate, held after reboot | yes, needs a device |
| `verify/rollback.sh` | undo the boot service from the PC | yes, needs a device |
| `verify/selftest.sh` | proves the verifier and the rollback with a fake `adb`, no phone | yes |
| `probe/display-probe.sh` | host script: reads display state and the mode list over adb | yes, needs a device |
| `probe/display-checklist.md` | numbered on-device test plan, with expected values | yes |

## The chain to keep in mind

```
panel (DDIC mode table)  ->  Samsung HWC (composer.exynos990)
   ->  SurfaceFlinger (vivo build)  ->  DisplayManager / DisplayModeDirector
   ->  Settings app
```

The vendor layer owns the modes. The framework can only pick a mode the HWC
publishes. A property, a settings key or an overlay cannot add a mode.

## Wiring (for whoever owns `ci/`)

1. **Properties.** Append `props/10-display-port.prop` to the file the build
   already patches. `ci/brand.sh` has the pattern to reuse: `patch_prop` writes
   one key into `system/build.prop`, `system/system/build.prop` or
   `system/etc/build.prop`. Vendor-side keys belong in the vendor image, not in
   the vivo system tree. Only uncommented lines apply; today none do.

2. **Framework resources.** `configs/framework-res.md` lists the resources that
   must be set. Changing them needs a static RRO (and vivo must mark the
   resource overlayable) or a patched `framework-res.apk`. That work is not in
   this folder.

3. **Do not** touch `floating_feature.xml` and expect a change: the reader of
   that file is Samsung's framework, and this ROM does not contain it. See
   `configs/floating_feature.md`.

## What this folder does not do

- It does not add a HAL, a composer or a kernel change.
- It does not patch the vivo `rms` refresh-rate service. That code ships inside
  `vivo-services.jar` and is not public.
- It cannot test anything. Every expected value comes from a public source or
  from a sibling Samsung model, not from our device.

## The one command

```sh
bash hw/display/verify/display-verify.sh --reboot
```

It prints the mode list, the active mode, the rate measured over about three
seconds of SurfaceFlinger present timestamps, and whether the mode held after a
reboot. Exit 5 means it did not hold. The same command without `--reboot`
leaves the phone alone.

If the mode list has no `fps=120.0` entry at 1080x2400, the problem is the
vendor side (composer, VINTF, SELinux), not a setting. Stop there and read
`docs/DISPLAY.md` section 2.4.

## What the boot service does, and what it cannot do

`force/originos-display.sh` applies the FHD 120 Hz mode after boot, watches the
rate for 90 s, re-applies each drift up to 8 times, and falls back to 60 Hz if
the mode is never accepted. It does not patch the vivo framework, so a rate
drop after those 90 s is not covered: `--reboot` is how you find out.

Nothing here makes 1440x3200 run at 120 Hz. The panel mode table has no such
mode; see `docs/DISPLAY.md` section 2.1 and 6.
