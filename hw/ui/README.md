# `hw/ui/`: About screen, blur and smoothness

Files for the interface rendering: branding of the About screen, blur of the notification shade, control centre and recent apps, animations, and smoothness measurement.

The full analysis is in [docs/UI.md](../../docs/UI.md). Read it before the files: it separates what comes from a property, a resource, the Samsung `vendor`, and what cannot work.

**Nothing here has been tested on a phone.** Nothing here is applied by the current build: the owner of `ci/` must copy the files into the image. The rules match `hw/display/` and `hw/fingerprint/`: no property is enabled before a probe shows that something reads it.

## Contents

| Path | Purpose | Ready |
|---|---|---|
| `props/10-branding.prop` | displayed model, processor, market; device name and credit are in the file | yes, 3 active lines |
| `props/10-anim.prop` | SurfaceFlinger blur, blur algorithm, animation scales | yes, 2 active lines |
| `rro/settings/` | RRO for the Settings app: manifest, values, `build.sh`, `inject.sh`, `probe.sh` | requires build; resource names to confirm |
| `firstboot.sh` | device name, animation scales, rate bounds, applied after first boot | yes, with adb |
| `perf/gfxinfo.sh` | before/after measurement: frames, latency, jank | yes, with a device |
| `perf/zram.sh` | zram state and activation, refusing if the kernel does not provide it | yes, root |
| `perf/vivo-trim.sh` | audit of vivo services using CPU, named deactivation | yes, read-only by default |

## Layer map

```
property field       ->  build.prop        ->  what the framework reads (Build.java)
line label           ->  string resource  ->  RRO on the Settings app
device name          ->  Settings.Global   ->  live setting, not a property
blur                 ->  SurfaceFlinger + the vivo UI that requests blur
refresh rate         ->  Samsung composer mode, selected at runtime
```

## Wiring (for the owner of `ci/`)

1. **Properties.** Add the active lines of `props/10-branding.prop` and `props/10-anim.prop` to the file the build already patches. `ci/brand.sh` shows the pattern: `patch_prop` writes a key into `system/build.prop`, `system/system/build.prop` or `system/etc/build.prop`. Do not rewrite a key that `ci/brand.sh` already owns.
2. **RRO.** Build with `rro/settings/build.sh`, then run `rro/settings/inject.sh --tree <product tree> --apply`. The static overlay applies at boot.
3. **Live settings.** Run `firstboot.sh` after the first complete boot.

## Limits

- It does not touch `ci/` and does not rebuild the zip.
- It does not patch the vivo framework: no smali, no `services.jar`.
- It does not promise measurements: numbers come from `perf/gfxinfo.sh` on the device, not from this folder.

## First three commands

```sh
adb shell getprop | grep -E 'marketname|soc\.|surface_flinger.supports_background_blur'
adb shell settings get global device_name
bash hw/ui/perf/gfxinfo.sh com.android.settings settings-before
```
