# GCam config folder

## Where GCam looks for configs

```
/sdcard/GCam/Configs/
```

In the app: long-press the dark area next to the shutter, or use Settings, then
Load config. The folder name is fixed by the mod.

## Why no XML file is shipped in this repository

A GCam config XML is specific to one mod and one release. The format is not
published by the modder, and a wrong or unknown key makes the mod reject the
file or open with broken defaults. A generated XML would look like a
configuration and would fail silently on the phone. So none is shipped.

Use the app to export a working config once it is tuned:

1. Tune the app by hand (see `../README.md`, section 4).
2. In the app, save the config (long press, then Save config).
3. Pull it from the phone and keep it here:

```bash
adb pull /sdcard/GCam/Configs/ ./configs/
```

4. Push it back after a clean flash:

```bash
adb shell mkdir -p /sdcard/GCam/Configs
adb push ./configs/<name>.xml /sdcard/GCam/Configs/
```

## Preinstalling a config in the image

Per-user storage cannot be preinstalled. Either push the config over adb (above),
or store it in the image for reference and copy it on first boot:

```bash
bash install.sh --product <product_tree> --apk <apk> --config ./configs/<name>.xml
```

That copies the file to `/product/etc/gcam/<name>.xml`. It does not apply it;
the owner still has to copy it into `/sdcard/GCam/Configs/`.

## What matters more than a config

The camera ID list and the package name. See `../README.md` and
`../ids/extra_ids.mk`. A config cannot add a lens that the provider does not
expose.
