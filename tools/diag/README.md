# diag

Boot diagnosis from a PC with `adb`. Full guide: [docs/DIAG.md](../../docs/DIAG.md).

| File | Role |
|---|---|
| `diag.sh` | wait for the phone, detect booted, logo or recovery state, collect everything in one pass, and write one file with the conclusion first |
| `partition-read.sh` | recovery case: read `boot`, `dtbo`, `vbmeta`, `super` and the persistent log without writing anything |
| `selftest.sh` | phone-free test with a fake `adb`, seven real cases, masking checks and no-write checks |

The scripts use POSIX `sh`, not `bash`. Nothing is flashed, formatted, mounted,
erased or rebooted. The produced file contains no serial number, IMEI, MEID,
ICCID, MAC, IP, e-mail, phone number or Android ID; each is replaced with
`[MASQUE]`.

## Command

```sh
cd originos7-s20
sh tools/diag/diag.sh --wait 900
```

Windows: Git Bash or WSL, with `adb` in `PATH`.

The report goes to `runs/diag-<date>.txt` (ignored by Git).

## Check without a phone

```sh
cd tools/diag
sh selftest.sh
```

## Show commands without contacting the phone

```sh
sh tools/diag/diag.sh --dry-run
```
