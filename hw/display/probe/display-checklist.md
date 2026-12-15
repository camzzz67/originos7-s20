# Display test plan — S20 on OriginOS 7

Run in this order. Record one item per line in the report. A feature is **OK**
only after you use it on the phone. The probe script is read-only; commands
marked "changes" are the only ones that modify the device.

Prepare:

```sh
bash hw/display/probe/display-probe.sh display-cold
adb shell getprop sys.boot_completed      # must be 1
```

## 1. Does the composer publish 120 Hz?

```sh
adb shell dumpsys display | grep -E "mSupportedModes|fps="
```

| Result | Meaning |
|---|---|
| modes with `fps=120.0` and `1080x2400` | vendor side OK. Go to 2 |
| only `60.0` modes | the composer or its config is wrong. Stop. Read `docs/DISPLAY.md` 2.4 |
| no mode list at all | the composer is not running or not declared. `10-hal.txt` |

Fill `configs/modes.tsv` with the real IDs and rates.

## 2. Which mode is active?

```sh
adb shell dumpsys SurfaceFlinger | grep -iE "activeMode|refresh|frame rate"
```

Expected: one active mode and one rate. Note whether the rate rises while
scrolling (`120`) and drops when scrolling stops (`60` or `24`). A rate stuck at
60 with an `fps=120` mode present means the framework is not requesting it, not
that the panel failed.

## 3. Force 1080p, then 120 Hz (changes)

```sh
adb shell cmd display set-user-preferred-display-mode 1080 2400 120
adb shell settings put system peak_refresh_rate 120.0
adb shell settings put system min_refresh_rate 120.0
```

Check: `adb shell dumpsys SurfaceFlinger | grep -i refresh`. Then open a game or
scroll a long list and watch the motion. Reboot and check again: if the phone
returns to 60 after a reboot, a vivo service (`rms`) overrides the settings.

Undo:

```sh
adb shell cmd display clear-user-preferred-display-mode
adb shell settings delete system peak_refresh_rate
adb shell settings delete system min_refresh_rate
```

## 4. Resolution and density

```sh
adb shell wm size
adb shell wm density
```

`wm size 1080x2400` changes only the render size. It does **not** change the
panel mode and does not enable 120 Hz. Check the real panel mode with item 2.

Target: about 411 dp of width. 1080 px wide needs density 420; 1440 px needs 560.

## 5. Brightness (changes)

```sh
adb shell settings put system screen_brightness 128      # 0..255 in AOSP
adb shell settings put system screen_brightness_mode 1   # 1 = auto
```

Check: the Settings slider moves the backlight, and auto brightness follows a
lamp. Note whether the vivo slider range matches: a slider that does nothing in
its top third means the framework and HAL disagree on the range.

## 6. Dark mode and colour

```sh
adb shell cmd uimode night yes
adb shell cmd uimode night no
```

Check: the system switches, Settings and SystemUI follow, and there is no white
flash on rotation. For colour, compare a grey gradient before and after a change
of the Samsung colour mode. The vivo colour-temperature slider may do nothing;
record that without chasing it.

## 7. AOD

Lock the screen, wait 10 s, then:

```sh
adb shell dumpsys power | grep -iE "doze|mWakefulness"
adb shell dumpsys display | grep -i doze
```

| Result | Meaning |
|---|---|
| `mWakefulness=Doze` and the screen shows a clock | AOSP AOD route works |
| `mWakefulness=Asleep`, screen black | doze is not configured. `config_dozeComponent` |
| screen stays fully on | a third-party AOD app, not the system |

Also read `/sys/class/sec/tsp/support_feature` and `cmd_list`: if `aod_enable` is
listed, the touch controller can enter AOD mode. That is necessary, not
sufficient.

## 8. Double tap to wake

```sh
adb shell settings put secure double_tap_to_wake 1
adb shell cat /sys/class/sec/tsp/cmd_list | head
```

Lock the screen, double tap the middle and note the result. Check whether the
setting reached the controller:

```sh
adb shell 'logcat -d | grep -iE "aot_enable|double_tap|powerhal" | tail -20'
```

## 9. Lift to wake

Settings: search "lift" or "pick up". If the switch is absent, the vivo Settings
app has no AOSP doze page and the AOD route is closed for lift too.

```sh
adb shell dumpsys sensorservice | grep -iE "pick|proximity"
```

`TYPE_PICK_UP_GESTURE` should appear as a sensor (number 25). Without it,
lift-to-wake cannot work, whatever the setting says.

## 10. Proximity in a call

Call a number and cover the top of the screen with a finger. The display must go
black and return when the finger moves. If it stays on, check
`power | grep proximity` and `sensorservice | grep -i prox`. A missing sensor
means the vivo phone app cannot blank the screen; that is not a display bug.

## 11. Report

Send `display-report/`, the model, the build SHA256 and, for each item above, a
line with what you did, what you saw and the exact error text. Open one issue per
feature. Do not write "works" for an item you did not try.
