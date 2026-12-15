# pc-test

Boot testing and flashing from a computer over USB with `adb`. Full guide:
[docs/PC-TEST.md](../../docs/PC-TEST.md).

| File | Role |
|---|---|
| `test-boot.bat` | Windows test entry point; calls `pc-test.ps1` |
| `test-boot.sh` | Linux and macOS test entry point; collects then analyzes |
| `pc-test.ps1` | Windows collection: wait, mode, files, verdict |
| `flash-pc.bat` | Windows flash entry point; calls `flash-pc.ps1` |
| `flash-pc.sh` | Linux and macOS flash: checks, copy, `twrp install` |
| `flash-pc.ps1` | Windows flash: same checks and result |
| `recover-pc.bat` | Windows rollback entry point; calls `recover-pc.ps1` |
| `recover-pc.sh` | Linux and macOS rollback: checks, `dd`, read-back |
| `recover-pc.ps1` | Windows rollback: same checks and result |
| `analyze.sh` | analyze a folder and write a French verdict |
| `analyze.ps1` | same analysis for Windows |
| `verdict.rules` | shared rules for both analyzers |
| `selftest.sh` | phone-free test with fake `adb` and test, flash and rollback scenarios |
| `selftest-dry-run.sh` | replay steps 1 to 4 of the first flash with fake `adb`, without a phone |
| `fixtures/adb` | fake `adb` for that replay: one S20 in recovery, nothing else |

The scripts need only `adb`. Nothing is flashed, formatted or rebooted without a
`oui` typed by hand.

## Commands

```sh
cd tools\pc-test
test-boot.bat
flash-pc.bat
recover-pc.bat -RestoreZip D:\restore-x1s.zip -Sha256 <hex>
```

```sh
cd tools/pc-test
sh test-boot.sh
sh flash-pc.sh
sh recover-pc.sh --restore-zip ~/restore-x1s.zip --sha256 <hex>
```

The dated folder is `runs/run-<date>/` for the test, `runs/flash-<date>/` for
the flash and `runs/recover-<date>/` for rollback (ignored by Git). The verdict
is written to `VERDICT-fr.txt` inside the collection folder. On Linux or macOS,
`sh` before the script avoids depending on the file's execute bit.

## Check before flashing

```sh
flash-pc.bat --check-only
sh flash-pc.sh --check-only
```

## Roll back

Three entry points; use one at a time:

```sh
recover-pc.bat -RestoreZip D:\restore-x1s.zip -Sha256 <hex>
recover-pc.bat -RomZip D:\EvolutionX.zip -Images D:\images -RomSha256 <hex>
recover-pc.bat -Backup D:\TWRP\BACKUPS\R58M1234\2026-12-01--10-00-00
```

```sh
sh recover-pc.sh --restore-zip ~/restore-x1s.zip --sha256 <hex>
sh recover-pc.sh --rom-zip ~/EvolutionX.zip --images ~/images --rom-sha256 <hex>
sh recover-pc.sh --backup ~/TWRP/BACKUPS/R58M1234/2026-12-01--10-00-00
```

## Analysis only

```sh
sh analyze.sh runs/run-20261212-2100
powershell -NoProfile -ExecutionPolicy Bypass -File analyze.ps1 -Folder runs\run-20261212-2100
```

## Test without a phone

```sh
sh selftest.sh
```

The test uses POSIX `sh`, not `bash`. `analyze.sh` and `analyze.ps1` read the
same `verdict.rules`, so both systems give the same verdict.
