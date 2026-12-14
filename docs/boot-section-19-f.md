
### 19.5 The test that decides

Five commands, on the phone, no root needed for the first four:

```sh
adb shell 'ls -l /vendor/bin/hw /vendor/etc/init | grep -i camera'
adb shell 'service list | grep -i camera'
adb shell dumpsys media.camera | head -40
adb shell 'logcat -d -b all | grep -iE "camera|hal_camera|avc" | tail -100'
bash hw/camera/probe/cam-probe.sh          # writes probe-report/ on the host
```

How to read the answers:

| What you see | What it means |
|---|---|
| `service list` shows `vendor.camera.provider` | the AIDL provider registered: the vendor side of section 19.2 works |
| no such service, and `logcat` shows `Error while registering camera provider service` | the provider binary ran and failed: read the error number that follows |
| `dumpsys media.camera` lists `Camera ID: 0` with sizes and focal lengths | `cameraserver` found the provider: the camera can work, continue with Open Camera |
| `dumpsys media.camera` says `No camera devices found` | `cameraserver` did not enumerate the AIDL provider: the patched vivo side is the cause, and no app can fix it |
| `avc: denied` with `hal_camera_default` | SELinux: the fix is a vendor policy rule, not an app |

Then open Open Camera and take one photo of each back lens, one with the front
lens, and one 1080p30 clip. Write what worked in `hw/camera/sensors.tsv`, the
table that exists for that purpose. Until that test exists, this section stays
an `unknown`, and no page may say the camera works.

### 19.6 Limits of this section

- Nothing was observed at run time. Every value is read in a file.
- The vivo matrix files were measured present, and the level-202604 content is
  AOSP's; the camera `<hal>` was read in the AOSP source, not in the vivo copy.
- The vendor image was downloaded again for this measurement and its sha256
  matched the pinned value, so the numbers above describe the exact image the
  zip ships.
- The AIDL device interface version served is V1. Whether the V4 client of the
  vivo system accepts it is not measurable here.
