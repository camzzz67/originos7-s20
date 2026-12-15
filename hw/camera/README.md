# hw/camera — camera support for the OriginOS 7 S20 port

Everything here can be prepared without the phone. Nothing here is in the ROM
zip: the wiring is in `ci/`. This folder holds configuration, device tooling
and the sensor map.

Read [../../docs/CAMERA.md](../../docs/CAMERA.md) first. It explains why the
vivo camera app cannot work on the Samsung HAL and why a third-party app
(GCam) is the route with a chance.

## Contents

| Path | What it is | Ready to use |
|---|---|---|
| `sensors.md` | expected sensor map, focal lengths and camera IDs | yes, as a reference |
| `sensors.tsv` | the same table for machines; measured values go here | template, to fill on device |
| `props/10-camera-port.prop` | camera properties; real values active, experimental values commented | partly, see comments |
| `opencamera/` | the camera app shipped by the build: Open Camera 1.57, its pin, the installer and the intent scan | yes, `ci/build9.sh` calls it |
| `gcam/README.md` | GCam mod, package name, settings and preinstall | yes, procedure |
| `gcam/install.sh` + `gcam.conf` | injects the APK into a mounted product tree with checks | yes, needs a mounted tree |
| `gcam/ids/` | `extra_ids=52` and the camera ID property, with their status | documentation only |
| `gcam/configs/` | where GCam reads configs; no invented XML | yes |
| `probe/cam-probe.sh` | host script: collects camera state over adb into `probe-report/` | yes, needs a device |
| `probe/cam-checklist.md` | numbered on-device check plan with expected values | yes |

Every expected value comes from public sources or vendor files. Each row of
the check plan names the command that produces its result.

## Wiring in `ci/`

The zip does not read this folder. Integration requires these steps:

1. **Vivo camera app removal.** `ci/build6.sh` deletes every `app/` and
   `priv-app/` folder matching `*vivo*`; the app is `/system/app/VivoCamera`
   (540 MiB, see `reports/last-run.md` §11). Keeping it costs about 370 MiB in
   the image against 336 MiB of headroom (see `docs/CAMERA.md` §3.5).
2. **Properties.** Append `props/10-camera-port.prop` to the vendor property
   file written by `ci/build4.sh`. Only uncommented lines apply; none apply
   today.
3. **GCam preinstall (route B).** Run the injector on the product tree before
   `mkfs.erofs`:

   ```bash
   P="$W/vivo/root/product"; [ -d "$P/app" ] || P="$P/product"
   sudo bash hw/camera/gcam/install.sh --product "$P" --download
   ```

   It writes `/product/app/GCam/LMC8.4_R15_ruler.apk` (0644, root:root) and
   checks that the APK is a zip with a manifest. Product is the correct
   partition: `ci/build7.sh` rebuilds it with its file contexts, so the new
   file receives its label at build time. No privapp allowlist is needed
   because the app is not privileged.
4. **Extra camera IDs (optional).** If the probe shows the telephoto missing,
   the fix belongs on the provider side (`provider-service.samsung` with
   `samsungCameraVars.extra_ids=52`), not in this folder. See
   `gcam/ids/extra_ids.mk`.

## Limits

- This folder adds no HAL, service or kernel change.
- It does not patch `CameraProviderManager` of OriginOS.
- It measures nothing. Every expected value comes from public sources or the
  S20 firmware blob list, not from this device.
