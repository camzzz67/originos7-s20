# `hw/ui/rro/settings/`: RRO for the About screen

A static overlay for the Settings app. It sets the two lines the About screen cannot take from a property:

| Desired line | Overlay action | Limit |
|---|---|---|
| `Ported by` | renames the "Build number" line | the value remains `ro.build.display.id`, which already carries `Origin OS 7 for S20 by camzzz \| TikTok: flobrg59` |
| fixed battery capacity | replaces a string, if the value is a string | does not work if the app reads the gauge |

An RRO replaces the **text** of a resource. It does not add a line, read the gauge, or change code.

## Build

```sh
cd hw/ui/rro/settings
./build.sh                                  # target com.android.settings
./build.sh --target com.vivo.settings       # if probe.sh shows another name
```

If `aapt2` is not in `PATH`:

```sh
./build.sh --sdk "$ANDROID_HOME"
./build.sh --sdk /opt/android-sdk/build-tools/35.0.0
```

Output: `out/OriginOS7SettingsOverlay.apk`. Disposable key; no signature check is performed for a static overlay.

If `./build.sh` reports "permission denied", the executable bit was lost in the commit: run `bash build.sh`, or `chmod +x build.sh inject.sh probe.sh`.

## Inject

```sh
./inject.sh --tree /path/to/product --apply
# or, if the tree is system_ext:
./inject.sh --tree /path/to/system_ext --dest system_ext --apply
```

Without `--apply`, nothing is written. The file goes into `<tree>/overlay/`, mode 0644, root:root. The image is then rebuilt in `ci/`; this folder does not touch it.

## Verify

```sh
bash probe.sh                     # read everything before changing a name
adb shell cmd overlay list | grep -i originos7
adb logcat -b all | grep -iE 'overlay|not overlayable|targetName'
```

| Message | Meaning | Action |
|---|---|---|
| `enabled` in the list | overlay read | open About, inspect the line |
| absent from the list | file in the wrong place, or SELinux label lost | check `overlay/` and its context |
| `not overlayable` | vivo does not allow the resource | patch the APK: separate work, outside this folder |
| `targetName` | the target declares a named group | add `android:targetName="<group>"` to the manifest |

## Before changing a resource name

The names in `res/values/strings.xml` are AOSP names. A name that does not exist in the target APK is ignored without error: the overlay installs and the screen does not change. `probe.sh` therefore reads the real table first.

Order: `probe.sh` -> fix names -> `build.sh` -> `inject.sh --apply` -> boot -> `cmd overlay list` -> About.
