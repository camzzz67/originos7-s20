# hw/camera — camera support for the OriginOS 7 S20 port

Everything here can be prepared **without the phone**. Nothing here is in the
ROM zip: the wiring lives in `ci/`, which belongs to another chat. This folder
only holds configuration, device tooling and the sensor map.

Read [../../docs/CAMERA.md](../../docs/CAMERA.md) first. It explains why the
vivo camera app cannot work on the Samsung HAL, and why a third-party app
(GCam) is the route with a chance.

## Contents

| Path | What it is | Ready to use |
|---|---|---|
| `sensors.md` | expected sensor map, focal lengths, expected camera IDs | yes, as a reference |
| `sensors.tsv` | the same table for machine use; measured values go here | template, to fill on device |
| `props/10-camera-port.prop` | camera properties. Real ones active, experimental ones commented | partly: see comments |
| `opencamera/` | the camera app the build ships: Open Camera 1.57, its pin, the installer, the intent scan | yes, `ci/build9.sh` calls it |
| `gcam/README.md` | which GCam mod, which package name, settings, preinstall | yes, steps to follow |
| `gcam/install.sh` + `gcam.conf` | inject the APK into a mounted product tree, with checks | yes, needs a mounted tree |
| `gcam/ids/` | `extra_ids=52` and the camera ID property, with their real status | documentation only |
| `gcam/configs/` | where GCam reads configs; no invented XML | yes |
| `probe/cam-probe.sh` | host script: collects camera state over adb into `probe-report/` | yes, needs a device |
| `probe/cam-checklist.md` | numbered on-device check plan with expected values | yes |

Every expected value in this folder comes from public sources or from the vendor
files, and each row of the check plan names the command that produces it.

## Wiring (for whoever owns `ci/`)

The zip does not read this folder. To make the content real, that chat must do:

1. **Do not remove the vivo camera app by accident — or remove it on purpose.**
   `ci/build6.sh` deletes every `app/` and `priv-app/` folder matching
   `*vivo*`, and the app is `/system/app/VivoCamera` (540 MiB, see
   `reports/last-run.md` §11). Today it is removed. Keeping it costs about
   370 MiB in the image against 336 MiB of headroom (see CAMERA.md §3.5).

2. **Properties.** Append `props/10-camera-port.prop` to the vendor prop file
   the build already writes (today `ci/build4.sh` writes model properties). Only
   uncommented lines apply; today none are.

3. **GCam preinstall (route B).** Run the injector on the product tree, before
   its `mkfs.erofs`:

   ```bash
   P="$W/vivo/root/product"; [ -d "$P/app" ] || P="$P/product"
   sudo bash hw/camera/gcam/install.sh --product "$P" --download
   ```

   It writes `/product/app/GCam/LMC8.4_R15_ruler.apk` (0644, root:root) and
   checks the APK is a zip with a manifest. Product is the right partition:
   `ci/build7.sh` already rebuilds it with its file contexts, so the new file
   gets its label at build time. No privapp allowlist is needed: the app is not
   privileged.

4. **Extra camera IDs (optional, later).** If the probe shows the telephoto is
   missing, the fix is on the provider side (`provider-service.samsung` with
   `samsungCameraVars.extra_ids=52`), not in this folder. See
   `gcam/ids/extra_ids.mk`.

## What this folder does not do

- It does not add a HAL, a service or a kernel change.
- It does not patch `CameraProviderManager` of OriginOS.
- It measures nothing: every "expected" value comes from public sources or
  from the S20 firmware blob list, not from our device.
