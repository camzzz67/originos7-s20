# Core checklist — sound, sensors, torch, vibration, USB

One line per test. Fill `Result` with **OK**, **KO**, **partial** or **not
tested**. A line only becomes OK after real use on the phone, not after a
`dumpsys` that looks right.

Run `bash hw/core/probe/core-probe.sh` first. Keep the report with the results.

## 0. Before anything

| # | Test | Command or action | Expected | Result |
|---|---|---|---|---|
| 0.1 | ROM boots | wait 15 min, then `getprop sys.boot_completed` | `1` | |
| 0.2 | Probe runs | `bash hw/core/probe/core-probe.sh` | report folder written | |
| 0.3 | HAL versions | read `01-vintf.txt` | note AIDL or HIDL per chain | |
| 0.4 | SELinux | `getenforce` | note the mode | |

Record the three HAL verdicts here, because everything else depends on them:

| Chain | AIDL | HIDL | Nothing |
|---|---|---|---|
| Audio | | | |
| Sensors | | | |
| Vibrator | | | |
| USB | | | |

## 1. Sound

| # | Test | Action | Expected | Result |
|---|---|---|---|---|
| 1.1 | Speaker, ringtone | Settings > Sound, play the ringtone | sound from the bottom speaker, no crackle | |
| 1.2 | Speaker, media | play a video at medium volume | stereo, both speakers, no dropout | |
| 1.3 | Volume keys | raise and lower during playback | smooth steps, no mute gap | |
| 1.4 | Headset detection | plug a 3.5 mm headset | icon appears, sound moves to the headset | |
| 1.5 | Headset playback | play music | both channels, no buzz | |
| 1.6 | Microphone | record 10 s, play back | clear voice, no clipping | |
| 1.7 | Call, outgoing | call another number | audio both ways, earpiece | |
| 1.8 | Call, incoming | receive a call | ringtone, audio both ways | |
| 1.9 | Call on speaker | switch to speaker during a call | louder audio, no echo loop | |
| 1.10 | Bluetooth audio | pair a headset, play | sound in the headset | |

If 1.1 fails, stop and read `04-audio-runtime.txt`: the cause is the HAL or the
policy, never the ringtone file.

## 2. Torch

| # | Test | Command or action | Expected | Result |
|---|---|---|---|---|
| 2.1 | Camera provider | `01c-services.txt` | a camera service is listed | |
| 2.2 | Flash declared | `05-camera-torch.txt` | one camera has `FLASH_INFO_AVAILABLE: true` | |
| 2.3 | Panel tile | pull down, tap the torch tile | LED on, tile highlighted | |
| 2.4 | Tile off | tap again | LED off | |
| 2.5 | Camera app torch | open the camera, set flash to torch | LED on | |
| 2.6 | Gesture | double press Power (if the setting exists) | LED on | |
| 2.7 | Sysfs present | `ls -l /sys/class/camera/flash/` | `rear_flash` exists | |
| 2.8 | Manual LED (root, once) | see `torch-vibrator/README.md` | LED on at 350 mA | |

2.3 and 2.6 are different paths. Note them separately.

## 3. Vibrator

| # | Test | Action | Expected | Result |
|---|---|---|---|---|
| 3.1 | Basic | long press the home screen | one short vibration | |
| 3.2 | Keyboard | type on the keyboard | haptic feedback per key | |
| 3.3 | Intensity | Settings > Sound > vibration intensity | the setting changes the strength | |
| 3.4 | Incoming call | silent mode, receive a call | vibration pattern | |
| 3.5 | Sysfs | `07-vibrator.txt` | `enable` and `intensity` exist | |

## 4. Sensors

| # | Test | Action | Expected | Result |
|---|---|---|---|---|
| 4.1 | Sensor list | `06-sensors.txt` | accel, gyro, light, proximity, mag listed | |
| 4.2 | Accelerometer | rotate the phone in a game or a level app | orientation follows | |
| 4.3 | Gyroscope | 360° photo or a VR test | rotation follows, no drift | |
| 4.4 | Light sensor | cover the top bezel | screen dims, then brightens | |
| 4.5 | Auto brightness | move from a dark room to daylight | readable in both, no jump | |
| 4.6 | Proximity in call | call, put the phone to your ear | screen off, then on again | |
| 4.7 | Magnetometer | compass app, figure 8 calibration | north is correct | |
| 4.8 | Step counter | walk 100 steps | count increases | |

4.5 is the one that can fail even with a working 4.4: the light sensor reports,
and the vivo brightness curves do not fit the Samsung panel.

## 5. USB and ADB

| # | Test | Action | Expected | Result |
|---|---|---|---|---|
| 5.1 | adb | `adb devices` | device listed, `device` state | |
| 5.2 | adb authorization | revoke keys, replug | prompt appears when `ro.adb.secure=1` | |
| 5.3 | MTP | plug into a PC, choose file transfer | storage appears | |
| 5.4 | File copy | copy a 100 MiB file both ways | no error, correct size | |
| 5.5 | PTP | choose photo transfer | camera folder appears | |
| 5.6 | Charging | plug a charger | charge current > 0 | |
| 5.7 | OTG | plug a USB key with an adapter | the key is readable | |
| 5.8 | Tethering | enable USB tethering | the PC gets a network | |
| 5.9 | Release props | `getprop ro.adb.secure; getprop ro.debuggable` | `1` and `0` for daily use | |

## 6. Daily stability

| # | Test | Action | Expected | Result |
|---|---|---|---|---|
| 6.1 | Reboot | reboot 3 times | boots every time, no loop | |
| 6.2 | zram | `09-memory.txt` | swap present, zram sized | |
| 6.3 | Memory pressure | open 10 apps, switch between them | no app killed while visible | |
| 6.4 | Heat | 15 min of video | warm, not hot, no throttle warning | |
| 6.5 | 120 Hz | Display settings | 120 Hz available in FHD | |
| 6.6 | Battery drain | overnight, screen off | note the percentage lost | |
| 6.7 | SELinux | `getenforce` | `Enforcing` for daily use | |

## 7. Send the result

Open one issue per failed area with the probe report, the model, the build date
and the last 50 lines of `logcat`. Then update `docs/ETAT-DES-FONCTIONS.md`: a line changes
only with a real result.
