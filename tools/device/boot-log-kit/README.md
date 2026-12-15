# Boot-log kit

On-phone shell scripts and the PC driver for two-phase boot-log capture on the
Galaxy S20 (`x1s`) in TWRP. The full procedure and the exact command are in
[`docs/BOOT-LOG-KIT.md`](../../../docs/BOOT-LOG-KIT.md).

| File | Where it runs | Role |
|---|---|---|
| `capture.sh` | phone | read one phase (`pre` or `post`) into `/sdcard/boot-log-kit/runs/<id>/<phase>/` |
| `arm.sh` | phone | capture `pre`, write `pre.done`, then run `reboot system` |
| `post.sh` | phone | capture `post` and write `post.done` |
| `run-pc.sh` | PC | push the scripts as files, launch them with `setsid`, wait for the markers, pull to `reports/device/<id>/`, write `MANIFEST.md` and `SHA256SUMS` |
| `decode-ramoops.py` | PC | decode pstore `*.enc.z` files into `.decoded.txt` |

All `.sh` files use LF line endings. Scripts are pushed as files with
`adb push`, never passed inline to `adb shell`. TWRP stops background jobs
when an `adb shell` session closes, so `arm.sh` and `post.sh` are started with
`setsid`, with stdin, stdout and stderr redirected, and report completion with
a marker file on `/sdcard`.
