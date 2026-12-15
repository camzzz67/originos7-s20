# First boot check

Run these checks in order after the first flash. Each row gives one command and
the meaning of its result. Nothing here writes to the phone.

| # | Check | Command | Result |
|---|---|---|---|
| 1 | The phone answers over USB | `adb devices` | a serial number: continue. `unauthorized`: accept the prompt on the screen. empty: no boot or no driver |
| 2 | Android finished starting | `adb shell getprop sys.boot_completed` | `1`: started. empty: still starting or never starts |
| 3 | `system_server` runs | `adb shell pidof system_server` | a number: it runs. empty after 60 s: it restarts; read #6 |
| 4 | Health and radio HALs exist | `adb shell lshal \| grep -E 'health\|radio'` | `@2.1::IHealth/default`: battery can work. `IHealth/default`: AIDL. nothing: read #6 |
| 5 | Battery state is readable | `adb shell dumpsys battery \| head -5` | `level: 57`: works. `level: 0` or an error: the HAL returns nothing |
| 6 | Why `system_server` died | `adb logcat -d \| grep -E 'HealthService\|Failed to start service\|FATAL' \| head -20` | `Failed to start service …BatteryService`: no health HAL; see `docs/BOOT-DIAG.md` 17.4 |
| 7 | Screen is drawn | `adb shell dumpsys SurfaceFlinger \| head -3` | `Display 0 HWC layers`: drawn. an error: no display, not a health fault |
| 8 | SELinux mode | `adb shell getenforce` | `Enforcing`: normal. `Permissive`: temporary and documented |
| 9 | Radio HAL is served | `adb shell getprop gsm.sim.state` | `READY`: SIM seen. `NOT_READY` or empty: no call or data, not a boot failure |
| 10 | Why radio is silent | `adb shell logcat -b radio -d \| tail -20` | `IRadio <1.4 is no longer supported.`: no radio HAL. `rild` lines: the HAL runs |
| 11 | A HAL failed to link | `adb shell logcat -d \| grep 'CANNOT LINK EXECUTABLE' \| head` | empty: good. a path: that HAL lacks a library; the screen stays black |
| 12 | Vendor started its units | `adb shell getprop init.svc.vendor.health` | `running`: good. `stopped` or empty: the unit did not start; read #6 |

## Reading the answers together

- #1 to #3 pass: Android starts. The remaining checks cover function, not boot.
- #4 returns nothing **and** #6 shows `BatteryService`: boot stops there. This
  is the one fatal case; `docs/BOOT-DIAG.md` 17.4 gives the repair.
- #4 and #5 pass with a black screen: the fault is in the display, not health.
- #9 and #10 are silent with a working screen: calls and data are missing only,
  as `docs/BOOT-DIAG.md` 17.5 predicts.

## Before flashing

`sh tools/device/read-images.sh OriginOS7-S20.zip` answers #4, #9 and #12 from
the files without a phone. `docs/READ-IMAGES.md` gives its output and verdicts.

## When the phone does not start

Two tools collect evidence and check the saved boot without guessing:

```sh
sh tools/device/first-boot-capture.sh     # collects the cause, writes a zip
sh tools/device/boot-restore.sh --dry-run # checks the saved boot, writes nothing
```

Read `resume.txt` from the capture first; it states what was found and what was
missing. Then send the zip. Section 18 of `docs/BOOT-DIAG.md` gives the order,
exit codes and limits.
