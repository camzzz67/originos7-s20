# `hw/core/` — sound, sensors, torch, vibration, USB

Support files for the hardware core of the OriginOS 7 port on the Galaxy S20
(SM-G980F / SM-G981B, Exynos 990, `x1s`).

The analysis is in [docs/CORE.md](../../docs/CORE.md). **Nothing here is tested
on a phone, and nothing here is in the ROM zip.** The wiring is in `ci/`. This
folder holds properties, checks, a SELinux template and one read-only probe.

## Contents

| Path | What it is | Ready to use |
|---|---|---|
| `props/10-core-port.prop` | build properties; one active line, the rest commented with a reason | yes, as a whole file |
| `props/20-usb-debug.prop` | USB and ADB values for debugging | yes, while debugging only |
| `props/30-usb-release.prop` | values to restore before daily use | yes, after debugging |
| `audio/README.md` | audio files to check and the policy-variant trap | reference |
| `sensors/required-files.txt` | each vendor file with its role and status | reference |
| `torch-vibrator/README.md` | torch and vibrator chain, manual LED test | reference |
| `usb/README.md` | modes, gadget functions, properties | reference |
| `stability/README.md` | SELinux, zram, lmkd, boot, performance | reference |
| `sepolicy/core_vendor.te` | allow-rule template, commented out | only after an `avc: denied` |
| `probe/core-probe.sh` | host script, read-only, writes a report folder | yes, needs a device |
| `probe/core-checklist.md` | numbered test plan with expected values | yes |

## Wiring in `ci/`

1. **Properties.** Append `props/10-core-port.prop` to the vendor property file
   written by the build (`ci/build4.sh` writes model properties). During
   debugging, append `props/20-usb-debug.prop`. Replace it with
   `props/30-usb-release.prop` before a daily-use build.
2. **SELinux rules.** Do not add `sepolicy/core_vendor.te` as it stands. Every
   rule in it is commented out on purpose. Add a rule only when the probe or
   `logcat` names that exact denial.
3. **Nothing else.** This folder adds no HAL, service, init script or kernel
   change. If a probe shows a missing HAL, the fix belongs in the vendor or
   system image, not in this folder.

## Probe usage

```sh
adb devices
bash hw/core/probe/core-probe.sh
```

It writes one text file per area into `core-report/` and sends nothing
anywhere. It runs only read commands: no `setprop`, no `echo` into a sysfs
node, no root. Run it cold after boot, then again with music playing and the
camera open when possible.

## Rules

- Do not write "works" before a test on SM-G980F or SM-G981B.
- Do not set a property that the probe did not show as read.
- Do not change `ro.boot.*`, `ro.warranty_bit` or `ro.boot.verifiedbootstate`.
- Do not ship `ro.adb.secure=0` on a phone used every day.
