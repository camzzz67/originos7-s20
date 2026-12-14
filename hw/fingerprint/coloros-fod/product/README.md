# `product/` — automatic fingerprint preparation

These two files make the sensor preparation run at boot, with no keypress. The
owner flashes the zip and reboots; nothing else.

| Source | Destination in the image | Mode | Owner | Label |
|---|---|---|---|---|
| `bin/originos-fod.sh` | `/product/bin/originos-fod.sh` | 0755 | root:root | `product_file` (check `ls -Z /product/bin`) |
| `etc/init/originos-fod.rc` | `/product/etc/init/originos-fod.rc` | 0644 | root:root | `product_file` (check `ls -Z /product/etc/init`) |

The build calls, once, after the product tree is in place:

```sh
sh hw/fingerprint/coloros-fod/install-product.sh "$TREE" --apply
```

## What happens at boot

`init` reads the `.rc` from `/product/etc/init` like any other partition init
file. When `sys.boot_completed` becomes 1:

1. `mkdir` creates `/data/vendor/biometrics/{fp/User_0,meta}` with owner
   `system` and mode 0770.
2. `copy` reads `/efs/biometrics/meta/sensor_id` into that directory. If the
   file is absent, init logs a copy error and the boot continues.
3. `write` sends `fod_enable,1` to `/sys/class/sec/tsp/cmd`.
4. `start originos-fod` runs `/system/bin/sh /product/bin/originos-fod.sh` as
   `u:r:originos_fod:s0`, one shot.

The script repeats the same steps with checks, sets the properties, finds and
starts the Samsung HAL, checks the four libraries, and logs each result with
tag `OriginFOD`.

## Why both

The init commands need no SELinux policy and run even if the service is
refused. The script has the logic that init cannot do: detect the HAL binary
name, start it by its init service, and report. If the build does not compile
`../sepolicy/origin_fod_service.te`, the service fails with a log line and the
init commands still run.

## Read the result

```sh
adb logcat -s OriginFOD
adb shell cat /data/local/tmp/originos-fod.log
adb shell dmesg | grep -E 'originos-fod|avc: denied'
```

A second run changes nothing: the copies are guarded, the directories already
exist, and the HAL start is skipped when the process is alive.
