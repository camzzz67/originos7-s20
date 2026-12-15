# Samsung `floating_feature.xml` — HFR keys and readers

Samsung stores display features in `/vendor/etc/floating_feature.xml` on One UI
3 and later (`/system/etc/` on older builds). The file is a flat list of
`<SEC_FLOATING_FEATURE_...>value</...>` entries.

**The reader is Samsung's framework** (`SemFloatingFeature`, inside Samsung's
`framework.jar`). This ROM replaces the system with vivo's, so **nothing in this
build reads this file**. Editing it changes no behaviour. It is documented here
because the file is still present in the ArtisanROM vendor image and because a
vendor library may read a few keys directly (probable, not verified).

## HFR keys

| Key | Values seen on Samsung phones | Meaning |
|---|---|---|
| `SEC_FLOATING_FEATURE_LCD_CONFIG_HFR_MODE` | `0`, `1`, `2`, `3` | selects variable-refresh mode. `0` = HFR off, `1` = two-state switch, `2`/`3` = seamless switching |
| `SEC_FLOATING_FEATURE_LCD_CONFIG_HFR_SUPPORTED_REFRESH_RATE` | `60,120`, `60,48,96,120` | rates the Samsung framework may offer |
| `SEC_FLOATING_FEATURE_LCD_CONFIG_HFR_DEFAULT_REFRESH_RATE` | `60`, `120` | rate at boot |
| `SEC_FLOATING_FEATURE_LCD_CONFIG_HFR_SUPPORTED_REFRESH_RATE_NS` | `60` | non-seamless rates: clock regions a seamless switch cannot use |
| `SEC_FLOATING_FEATURE_LCD_CONFIG_SEAMLESS_BRT` | `84,85` | brightness thresholds for seamless switching |
| `SEC_FLOATING_FEATURE_LCD_CONFIG_SEAMLESS_LUX` | `200,1500` | light thresholds for the same |
| `SEC_FLOATING_FEATURE_LCD_CONFIG_AOD_REFRESH_RATE` | `0` | AOD rate; `0` = panel AID clock |
| `SEC_FLOATING_FEATURE_COMMON_SUPPORT_DYN_RESOLUTION_CONTROL` | `true` / `false` | enables the resolution menu in Samsung Settings |

Values from a genuine S20 (`x1s`) dump were **not found**. The closest verified
values are from the S21 (`o1s`): `HFR_MODE=2`, `60,48,96,120`, default `120`.
Treat any S20 value here as **probable only**. When a dump is available, replace
this paragraph with the measured values.

## Impact on the port

1. The Samsung framework is absent, so the Samsung Settings switch "Motion
   smoothness" does not exist. The vivo Settings app has its own switch, driven
   by vivo's `rms` service, not by this file.
2. `HFR_SUPPORTED_REFRESH_RATE` cannot add 120 Hz at WQHD. The panel mode table
   has no 1440x3200 mode above 60 Hz; see `docs/DISPLAY.md` section 2.2.
3. If a vendor library reads this file, the effect is small: the Samsung
   composer builds its mode list from the panel driver, not from here. To check,
   compare `dumpsys display` before and after a change. An identical mode list
   means nothing read the file.

## Check on the device

```sh
adb shell 'grep -E "SEC_FLOATING_FEATURE_LCD|HFR" /vendor/etc/floating_feature.xml'
```

This is a read. Do not modify the vendor file in a build that cannot be rolled
back.
