# Audio: files to check, and the one trap to avoid

Full analysis: [docs/CORE.md §1](../../../docs/CORE.md). This page is the
short list of files and checks.

## 1. The decision that comes first

```sh
adb shell lshal | grep -i audio
```

- `android.hardware.audio.core.IConfig/default` or an
  `android.hardware.audio.core` module: AIDL. The Android 17 framework speaks
  the same language, and audio can be fixed by configuration.
- `android.hardware.audio@6.0::IDevicesFactory/default` (or 7.0, 7.1): HIDL.
  The framework compatibility matrix for Android 17 declares no HIDL audio
  entry. The XML fallback may still work, but this is a cross-version gap, not
  a property.
- Nothing: the HAL did not start. Read `logcat -b all -d | grep -i audio` and
  look for `avc: denied`.

## 2. Files the Samsung audio HAL needs

Confirmed names from the Exynos 990 blob lists; the exact set on this vendor is
read by the probe (`03-audio-files.txt`).

| Path | Role |
|---|---|
| `/vendor/bin/hw/android.hardware.audio.service` | HIDL audio service |
| `/vendor/etc/init/android.hardware.audio.service.rc` | its init script |
| `/vendor/lib64/hw/audio.primary.exynos990.so` | platform HAL |
| `/vendor/lib64/hw/vendor.samsung.hardware.audio@1.0-impl.so` | Samsung extension |
| `/vendor/etc/audio_policy_configuration.xml` | policy the framework loads |
| `/vendor/etc/mixer_paths.xml` | routes: speaker, earpiece, headset, mic |
| `/vendor/etc/mixer_gains.xml` | gain tables |
| `/vendor/etc/audio_effects.xml` | effect chain |
| `/vendor/etc/audio_board_info.xml` | board data |
| `/vendor/firmware/abox_tplg.bin` | ABOX topology |
| `/vendor/firmware/cs35l40-*.bin` | speaker amplifier firmware |
| `/vendor/firmware/bidirmic.bin` | microphone path |

The HAL runs as `hal_audio_default`. A foreign system policy often lacks the
binder allow rules, and the first symptom is `AudioFlinger could not open HAL`
with an `avc: denied` just before it.

## 3. The trap: policy variant properties

The framework picks the policy **filename** from properties, then searches
`/odm/etc`, `/vendor/etc/audio/sku_<sku>`, `/vendor/etc`, `/system/etc`.

| Properties set | File looked for |
|---|---|
| (default) | `audio_policy_configuration.xml` |
| `ro.bluetooth.a2dp_offload.supported=true` and `persist.bluetooth.a2dp_offload.disabled=true` | `audio_policy_configuration_a2dp_offload_disabled.xml` |
| plus `persist.bluetooth.bluetooth_audio_hal.disabled=true` | `audio_policy_configuration_bluetooth_legacy_hal.xml` |

Samsung ships the first one and its `<xi:include>` fragments, not the variants.
Set a variant property and the file is missing: the policy falls back to a
default device list with **speaker only**. Earpiece, headset and USB outputs
vanish. This looks like "the HAL is broken" and is not.

Check before changing anything:

```sh
adb shell ls -l /vendor/etc/audio_policy_configuration*.xml
adb shell grep -o 'xi:include href="[^"]*"' /vendor/etc/audio_policy_configuration.xml
```

Every include target must exist in the same folder. A missing include is a
parse error, and a parse error means no policy.

## 4. Outputs, in test order

1. **Speaker**: play a ringtone at medium volume. Then a video.
2. **Headset**: plug a jack, check detection in `dumpsys audio` and in the
   status bar, then play.
3. **Microphone**: record 10 s with the recorder app, play it back.
4. **Call**: one outgoing and one incoming call, audio both ways, earpiece and
   speaker. This is the uncertain one.

## 5. What configuration cannot fix

- Dolby, SoundAlive, SoundBooster: the vivo framework never calls
  `vendor.samsung.hardware.audio@1.0`.
- Per-situation volume curves: same reason.
- A HIDL vendor against an AIDL-only framework matrix: that is a VINTF change
  on the system side, not a property.
