# First boot check

Run these in order after the first flash. Each line is one command and what
each result means. Nothing here writes to the phone.

| # | Check | Command | Result |
|---|---|---|---|
| 1 | The phone answers over USB | `adb devices` | a serial number: continue. `unauthorized`: accept the prompt on the screen. empty: no boot, or no driver |
| 2 | Android finished starting | `adb shell getprop sys.boot_completed` | `1`: started. empty: still starting, or never starts |
| 3 | `system_server` runs | `adb shell pidof system_server` | a number: it runs. empty after 60 s: it restarts, read #6 |
| 4 | The health and radio HALs exist | `adb shell lshal \| grep -E 'health\|radio'` | `@2.1::IHealth/default`: battery can work. `IHealth/default`: AIDL. nothing: read #6 |
| 5 | The battery is known | `adb shell dumpsys battery \| head -5` | `level: 57`: works. `level: 0` or an error: the HAL answers nothing |
| 6 | Why `system_server` died | `adb logcat -d \| grep -E 'HealthService\|Failed to start service\|FATAL' \| head -20` | `Failed to start service …BatteryService`: no health HAL at all, see `docs/BOOT-DIAG.md` 17.4 |
| 7 | The screen is drawn | `adb shell dumpsys SurfaceFlinger \| head -3` | `Display 0 HWC layers`: drawn. an error: no display, this is not a health problem |
| 8 | SELinux is enforcing | `adb shell getenforce` | `Enforcing`: normal. `Permissive`: temporary, documented |
| 9 | The radio HAL is served | `adb shell getprop gsm.sim.state` | `READY`: SIM seen. `NOT_READY` or empty: no call, no data (not a boot failure) |
| 10 | Why the radio is silent | `adb shell logcat -b radio -d \| tail -20` | `IRadio <1.4 is no longer supported.`: no radio HAL. `rild` lines: the HAL runs |
| 11 | A HAL could not link | `adb shell logcat -d \| grep 'CANNOT LINK EXECUTABLE' \| head` | empty: good. a path: that HAL lacks a library; the screen stays black |
| 12 | The vendor started its units | `adb shell getprop init.svc.vendor.health` | `running`: good. `stopped` or empty: the unit did not start, read #6 |

## How to read the answers together

- #1 to #3 all good: Android starts. The rest is about function, not boot.
- #4 gives nothing **and** #6 shows `BatteryService`: the boot stops there. That
  is the one fatal case; section 17.4 of `docs/BOOT-DIAG.md` gives the repair.
- #4 and #5 good, screen black: the fault is in the display, not in health.
- #9 and #10 silent, screen fine: calls and data are missing only, as section
  17.5 predicts.

## Before you flash

`sh tools/device/read-images.sh OriginOS7-S20.zip` answers #4, #9 and #12 from
the files, without a phone. `docs/READ-IMAGES.md` gives its output and its
verdicts.

## When the phone does not start at all

Two tools do the work, and neither guesses:

```sh
sh tools/device/first-boot-capture.sh     # collects the cause, writes a zip
sh tools/device/boot-restore.sh --dry-run # checks the saved boot, writes nothing
```

Read `resume.txt` of the capture first: it says what was found and what was
missing. Then send the zip. Section 18 of `docs/BOOT-DIAG.md` gives the order,
the exit codes and the limits.
