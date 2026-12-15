# Framework resources that decide the screen

These resources live in `framework-res.apk` of the vivo system. They are **not
properties**, so changing them requires a static RRO (if vivo marks the resource
overlayable) or a patched `framework-res.apk`. Both are build-side work; nothing
here is a patch.

Each row gives the effect on this port and the measurement.

| Resource | Type | Wanted on S20 | Why |
|---|---|---|---|
| `config_defaultRefreshRate` | integer | `60` | AOSP default. The phone should not boot at 120 WQHD |
| `config_defaultPeakRefreshRate` | integer | `120` | highest rate the system offers by default |
| `config_supportsSeamlessRefreshRateSwitching` | bool | measure | true only if the panel switches without a visible blink. The S20 does HS/NS switching, which can flicker |
| `config_automatic_brightness_available` | bool | `true` | exposes auto brightness; needs a light sensor in the vendor HAL |
| `config_supportDoubleTapWake` | bool | `true` | gates `Settings.Secure.DOUBLE_TAP_TO_WAKE`, which drives the Samsung touch controller |
| `config_dozeComponent` | string | SystemUI doze | the component that draws AOD. If vivo removed it, the AOSP AOD route is closed |
| `config_dozePulsePickup` | bool | `true` | lift-to-wake needs `Sensor.TYPE_PICK_UP_GESTURE` from the Samsung sensor hub |
| `config_dozePulsePickupProxSensor` | string | measure | proximity sensor used to avoid pulsing in a pocket |
| `config_mainBuiltInDisplayCutout` | string | S20 path | the S20 has a centred punch hole. The vivo path is for another panel: the status bar will overlap the hole |
| `config_fillMainBuiltInDisplayCutout` | bool | `false` | must stay false with a real cutout path |
| `config_statusBarHeight` / `config_statusBarPaddingTop` | dimen | measure | tied to the cutout; wrong values clip the clock |
| `config_screenBrightnessSettingMinimum/Maximum` | integer | measure | wrong range makes the slider useless at one end |
| `config_screenBrightnessDim` | integer | measure | the dim step before screen off |

## Read stock S20 values

The correct cutout path and density are on the phone, not in this repository.
Read them from the stock S20 firmware of the same model:

```sh
aapt2 dump resources framework-res.apk | grep -A6 -E "config_mainBuiltInDisplayCutout|config_defaultPeakRefreshRate"
```

Do not invent a cutout path. A wrong path is worse than none: it draws a black
notch in the wrong place and the clock jumps.

## Measurement order

1. Get the display up at 60 Hz first. A wrong density or cutout does not stop
   the boot, but it hides every other problem.
2. Change one resource per build. A resource and a resolution change in the same
   flash cannot be distinguished.
3. Check the refresh rate last.

## Not achievable through resources

- 1440x3200 at 120 Hz: the mode is not in the panel table.
- Samsung colour profiles ("Vivid", "Natural" with Samsung tuning): the code is
  in Samsung's framework. AOSP colour modes are separate.
