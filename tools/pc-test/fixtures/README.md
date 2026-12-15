# Fake inputs of the dry run

`adb` in this folder is **not** adb. It never talks to a phone, it never writes
a partition, and it never installs a zip. It answers the commands of
[`docs/FIRST-BOOT-RUNBOOK.md`](../../../docs/FIRST-BOOT-RUNBOOK.md) as a Galaxy
S20 (SM-G980F, `x1s`) in TWRP would, and it refuses every command it does not
simulate. Every value it prints is invented.

It is used by [`../selftest-dry-run.sh`](../selftest-dry-run.sh), which replays
steps 1 to 4 of the runbook, and by
[`tools/verify/all.sh`](../../verify/all.sh).

## Guard

The stub refuses to run without `ORIGINOS_FIXTURE=1`, so no real run reaches it
by accident. A run outside a test stops with exit `97`.

## Modes

`ADB_FIXTURE_MODE` selects what the cable shows:

| Mode | `adb devices` | Use |
|---|---|---|
| `recovery` (default) | `FIXTURE01  recovery` | the phone is in TWRP: the steps 1 to 4 pass |
| `booted` | `FIXTURE01  device` | the phone booted into Android: `flash-pc` refuses, not in TWRP |
| `absent` | no line | no phone, or a dead cable |
| `unauthorized` | `FIXTURE01  unauthorized` | USB debugging not accepted on the screen |
| `offline` | `FIXTURE01  offline` | the device is seen but does not answer |
| `sideload` | `FIXTURE01  sideload` | TWRP waits for a sideload |

## What it simulates, and what it refuses

Simulated, in mode `recovery`:

- `adb devices`, `adb get-state`, `adb version`, `adb start-server`,
  `adb kill-server`, `adb wait-for-device`;
- `adb shell` with `getprop`, `command -v twrp`, `ls /dev/block/by-name`,
  `df -k /sdcard`, and `wc -c < /sdcard/<file>`;
- `adb push` and `adb pull`, into and from `ADB_FIXTURE_STORE` only.

Refused, with a message on the error output and exit `1`:

- `twrp install`, in any form: a dry run cannot install a zip, and the stub will
  not pretend that it did;
- `reboot`: the stub cannot restart a phone;
- any other `shell` command, and any other `adb` command.

Two more variables: `ADB_FIXTURE_STORE` (the folder that holds what was pushed,
required for `push` and `pull`) and `ADB_FAKE_LOG` (a file that records every
call).

## Limit

A passing run with this stub proves the scripts and the page. It does not prove
that an S20 starts, that TWRP of that version behaves the same, or that the
release zip is good. Steps 5 to 8 of the runbook need the phone.
