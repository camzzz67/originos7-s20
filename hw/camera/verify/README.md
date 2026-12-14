# Verify the camera from a PC

`verify-camera.py` runs over adb and writes a report with proof files. It needs
Python 3.8+ and `adb` in `PATH`; no root on the phone. It imports
`verify_lib.py` from the same folder; keep both files together.

```bash
python3 hw/camera/verify/verify-camera.py
python3 hw/camera/verify/verify-camera.py --capture main,wide,tele,front
python3 hw/camera/verify/verify-camera.py --capture none
python3 hw/camera/verify/verify-camera.py --push-config
```

Default output: `camera-report/<date>/`. A name given with `--out` is used as
is. The script sends nothing over the network.

## What it checks

| Check | Source | Proof |
|---|---|---|
| system up | `getprop sys.boot_completed` | `00-device.txt` |
| GCam installed | `pm path com.samsung.android.ruler` | `01-package.txt` |
| settings on the phone | `sha256sum /sdcard/LMC8.4/...` | `02-config-phone.txt` |
| cameras seen by the system | `dumpsys media.camera` | `03-dumpsys-camera-cold.txt`, `-warm.txt` |
| services and HAL | `service list`, `lshal` | `04-services.txt` |
| ids, focal lengths, JPEG sizes, zoom | parsed from the dump | `05-parsed.txt` |
| lenses offered by GCam | `uiautomator dump` | `06-lenses.txt`, `ui-*.xml` |
| one real photo per lens | camera app, then `adb pull` | `proof/<lens>-*.jpg`, `captures.tsv` |

A photo counts only when a JPEG newer than the run marker appears on the phone,
it is pulled to the PC, it is larger than 50 kB, and its JPEG size is read from
the file. The file, its SHA256, its size and its dimensions go in
`captures.tsv`.

## When lens selection fails

GCam's zoom row is UI text. The script recognizes `0.6x`/`0.5x` for the wide,
`3x`/`5x` for the tele, `1x` for the main, and the camera-switch button for the
front. If the row uses other labels, the run stops that lens with a clear
message and keeps the UI dump. Pass the position by hand:

```bash
python3 hw/camera/verify/verify-camera.py \
  --tap wide=900,2100 --tap tele=1050,2100
```

Use `adb shell wm size` to read the screen size. Coordinates are in that
resolution. A manual tap is recorded as such in `captures.tsv`.

## Limits

- A button named `3x` is not proof that the optical telephoto opened. Check the
  wide and tele photos by eye, or check the ID list in `05-parsed.txt`.
- Some builds do not print focal lengths or JPEG sizes in `dumpsys
  media.camera`. The script then warns and keeps the raw dump; the app-side
  lens list is the fallback.
- Video and torch are not automated. Record them by hand, as in
  `../gcam/README.md` and `../EXPECTED.md`.
- The script grants `CAMERA` and `RECORD_AUDIO` with `pm grant`. If the app
  shows its own first-run dialogs, it tries the usual Allow/Next labels once;
  a dialog in another language may need one tap by hand.
- `--push-config` writes the settings file to the phone. Without it, the script
  never writes to the phone, except photos taken by the camera app.

The script was tested end to end against a simulated adb, not on an S20. Treat
its output as evidence of what the phone returned, not as a working camera
until the photos exist.
