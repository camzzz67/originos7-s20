# Boot-log kit for the S20 in TWRP

This kit captures what survives a failed boot on the Galaxy S20 (`x1s`,
SM-G980F / SM-G981B, Exynos 990) and what appears after another boot attempt.
It runs on the phone in TWRP, driven from the PC over adb. It reads logs only
and writes no partition.

The kit is for the measured failure mode of the v4 and v5 builds: the flash
completes, the `super` read-back matches, TWRP mounts the EROFS partitions, and
the phone then loops and returns to TWRP. In that state `/sys/fs/pstore` can be
empty and `/proc/last_kmsg` can be absent. The kit records every source,
including its absence or emptiness, before and after one `reboot system` cycle.

## 1. The exact command Matt runs

On the PC, open **Git Bash** or **WSL**, go to the repository root, plug in the
S20 with TWRP booted, and run:

```sh
sh tools/device/boot-log-kit/run-pc.sh
```

If more than one device is connected to adb, add the serial:

```sh
sh tools/device/boot-log-kit/run-pc.sh --serial <SERIAL>
```

On a Windows PC with WSL, from the repository root in PowerShell:

```powershell
wsl sh tools/device/boot-log-kit/run-pc.sh
```

Conditions before the command:

| Condition | How to see it |
|---|---|
| The phone is in TWRP, not in Android and not in download mode | `adb devices` shows the serial with `recovery` |
| TWRP answers adb | `adb shell getprop ro.twrp.boot` prints `1` |
| Battery above 50 % | phone screen or `adb shell cat /sys/class/power_supply/battery/capacity` |
| The cable is stable and the screen stays on | do not unplug, do not lock the phone during the reboot |

The command reboots the phone to the system once, waits for it to return
(default 1200 seconds, 20 minutes), runs the second capture, and pulls
everything into the repository. The phone may return to TWRP by itself, as in
the v4/v5 loop; if it stays off adb, wait for it to settle, hold
`Volume Up` + `Power` to enter TWRP, then finish the run with the run ID printed
by the first command:

```sh
sh tools/device/boot-log-kit/run-pc.sh --resume <RUN_ID>
```

Useful options:

| Option | Effect |
|---|---|
| `--serial <SERIAL>` | select one device when several are connected |
| `--resume <RUN_ID>` | run the post capture and the pull for an existing run |
| `--wait <SECONDS>` | change the time allowed for the phone to return (default 1200) |
| `--out <DIR>` | write the report under another directory than `reports/device` |
| `--help` | print the header of the script |

## 2. Why the kit uses pushed files, `setsid` and marker files

TWRP stops processes started by an `adb shell` session when that session ends.
A long capture or a script that waits before rebooting therefore cannot be
started as a plain foreground `adb shell` command, and script text must not be
passed inline where line endings and quoting can change it.

The driver applies these rules:

1. It checks that `capture.sh`, `arm.sh` and `post.sh` contain no CR bytes, and
   refuses to run otherwise. The `.sh` files are stored in LF.
2. It pushes each script as a file with `adb push` to
   `/sdcard/boot-log-kit/`. No script body is sent inline.
3. It starts a script with `setsid`, redirects stdin from `/dev/null` and
   stdout/stderr to a log file, and puts the job in the background. The
   detached session survives the end of the `adb shell` session.
4. Each phase writes a marker file on `/sdcard`:
   `runs/<RUN_ID>/pre.done` and `runs/<RUN_ID>/post.done`. The PC polls the
   marker with short `adb shell` calls instead of holding one session open.
5. The marker is written to a temporary file, flushed with `sync`, renamed to
   `<phase>.done`, and flushed again. A reader sees either no marker or a
   complete marker.

On Windows, the driver runs adb with path conversion disabled for remote
paths, and converts only the local host paths passed to `adb push` and
`adb pull`, so `/sdcard/...` reaches the phone unchanged from Git Bash.

The driver command that starts a phase is equivalent to this manual line for
`arm.sh` (the driver performs it after creating the run directory):

```sh
adb shell "setsid sh /sdcard/boot-log-kit/arm.sh <RUN_ID> </dev/null >/sdcard/boot-log-kit/runs/<RUN_ID>/arm.log 2>&1 &"
```

## 3. What the kit captures

Each phase writes to `/sdcard/boot-log-kit/runs/<RUN_ID>/<phase>/` and records
every source in `inventory.txt` as `FOUND`, `EMPTY`, `MISSING`, `UNREADABLE`,
`FAILED` or `SKIPPED`.

| Source on the phone | Saved file | Phase | Note |
|---|---|---|---|
| `/sys/fs/pstore/*` | `pstore/<name>` | pre and post | ramoops files: `console-ramoops-0`, `dmesg-ramoops-0`, `pmsg-ramoops-0`, `ftrace-ramoops-0`, and any `*.enc.z` |
| `/sys/fs/pstore` listing | `pstore-listing.txt` | pre and post | shows an empty directory as empty |
| `/proc/last_kmsg` | `last_kmsg.proc.txt` | pre and post | absent is recorded as `MISSING` |
| `/cache/recovery/last_kmsg` | `last_kmsg.cache.txt` | pre and post | recovery copy, when present |
| `dmesg` | `dmesg.txt` | pre and post | only when the `dmesg` command exists in the shell |
| `/tmp/recovery.log` | `twrp/recovery.log` | pre and post | TWRP log of the current recovery session |
| `/tmp/recovery.log.old` | `twrp/recovery.log.old` | pre and post | when present |
| `/cache/recovery/last_log` | `twrp/last_log` | pre and post | TWRP log kept across the reboot |
| `/cache/recovery/last_log.old` | `twrp/last_log.old` | pre and post | when present |
| `/proc/cmdline`, `/proc/version`, `/proc/uptime`, `/proc/mounts` | `context/*` | pre and post | boot context |
| `getprop` | `context/getprop.txt` | pre and post | properties of the running recovery or Android |
| UTC date | `context/date-utc.txt` | pre and post | phase timestamp |
| `logcat -d -b all` | `logcat.txt` | post only | only when Android reports `sys.boot_completed=1` |

A run directory contains `pre/`, `post/`, `arm.log`, `post.log`, and the two
markers. Each `SHA256SUMS` line, `inventory.txt` line and `MANIFEST.md` entry
uses the file's SHA-256 value. The PC driver also recomputes the hashes on the
pulled files and writes `SHA256SUMS` and `MANIFEST.md`.

### 3.1 `arm.sh`: capture then `reboot system`

`arm.sh` runs `capture.sh pre`, writes `pre.done` with `status=0`, flushes,
sleeps 3 seconds, flushes again, and runs:

```sh
reboot system
```

If the `reboot` command does not accept the `system` argument in the recovery
shell, the script tries `/system/bin/reboot system`, then `twrp reboot`, then
`setprop sys.powerctl reboot,reboot`. The attempts and their return status are
written to `arm.log`. If the pre capture itself fails, `arm.sh` writes
`pre.done` with a non-zero status and does not reboot, so the pre logs stay
available on the phone.

### 3.2 `post.sh`: capture after the phone returns

The PC waits for the phone to leave adb and come back. TWRP recovery and a
booted Android are both accepted:

- in TWRP, `post.sh` captures pstore, `last_kmsg`, `dmesg` and the new TWRP
  logs of the failed boot attempt;
- in Android with `sys.boot_completed=1`, `post.sh` also captures
  `logcat -d -b all` and the new `dmesg` when the shell allows it.

`post.sh` writes `post.done` with the capture status. The marker stays on
`/sdcard` if the PC missed it during a reconnect.

## 4. Report in the repository

The driver pulls the run directory into:

```
reports/device/<RUN_ID>/
  MANIFEST.md          date, serial, state, markers, files, bytes, SHA-256
  SHA256SUMS           sha256sum -c compatible
  pre/                 pre-reboot capture and inventory
  post/                post-reboot capture and inventory
  arm.log              output of arm.sh
  post.log             output of post.sh
  pre.done             marker with phase, run_id, date_utc, status
  post.done            marker with phase, run_id, date_utc, status
```

When `python3` is present on the PC, every pstore `*.enc.z` file is decoded to
`*.decoded.txt` next to the raw file. A decode failure is recorded in
`decode-notes.txt` and the raw file is kept. `MANIFEST.md` lists the three
values needed to judge a run without opening the logs:

- whether `pre.done` and `post.done` both exist with `status=0`;
- whether `pstore/` contains ramoops files or is recorded as `EMPTY`;
- whether `last_kmsg.proc.txt` is present or recorded as `MISSING`.

`SHA256SUMS` covers every file in the report directory except itself. Check it
on the PC with:

```sh
cd reports/device/<RUN_ID>
sha256sum -c SHA256SUMS
```

## 5. Reading the logs

Read in this order after a run:

1. `MANIFEST.md` and both `inventory.txt` files.
2. `post/inventory.txt` and `pre/inventory.txt` for `pstore`, `last_kmsg` and
   `dmesg`.
3. `post/pstore/console-ramoops-*` or its `*.decoded.txt`, then
   `dmesg-ramoops-*`, then `last_kmsg.proc.txt`.
4. `post/twrp/last_log` and `pre/twrp/recovery.log`.
5. `post/logcat.txt` when the phone reached Android and `sys.boot_completed=1`.

An empty `/sys/fs/pstore` in TWRP and a missing `/proc/last_kmsg` are valid
findings: the inventory records them as `EMPTY` and `MISSING`. They mean the
next diagnosis must use another source (the TWRP log, the `dmesg` of the
recovery kernel, or a later capture).

## 6. Exit codes

| Code | Meaning |
|---|---|
| `0` | pre and post captured, pulled, manifest and hashes written |
| `1` | logs pulled, but `pre.done` or `post.done` is missing or reports an error |
| `2` | no adb, no device, phone not in TWRP, wrong option, or a kit file has CR bytes |
| `3` | the phone did not leave TWRP, did not return within `--wait`, or did not reach a capture state after `--resume` |
| `4` | the report directory or a pulled file could not be written |

## 7. What the kit does not do

- It does not flash, erase, format or write any partition.
- It does not replace TWRP, `boot`, `dtbo`, `super` or `vbmeta`.
- It does not change the ROM or the kernel.
- It does not capture logs from a boot that left no trace in pstore or
  `last_kmsg`; in that case the report records the absence and keeps the TWRP
  evidence of the boot attempt.
