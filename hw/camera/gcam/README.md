# GCam on the S20 Exynos — route B

Goal: one camera app that works every day for main, ultrawide, telephoto and
zoom, on the Samsung vendor of this port. GCam is the only route with published
success on Exynos 990. Nothing here is tested on our ROM: follow the steps, then
fill the result in `docs/ETAT-DES-FONCTIONS.md` only after a real test.

## 1. Which mod

| Mod | Why | Note |
|---|---|---|
| Hasli LMC8.4 R15, Samsung build | the build most often reported working on S20 Exynos | start here |
| BSG 8.x | small, stable, no config needed | fallback |
| Zoran ZGCam (7.4 base) | classic Exynos pick | older UI |
| BigKaka AGC 8.4 | reported working on Exynos | needs a config |

Sources: <https://www.celsoazevedo.com/files/android/google-camera/links>,
<https://xdaforums.com/t/gcam-working-on-exynos.4301801>.

Do not ship a `.xml` config in this repository. GCam config files are tied to
one mod version and one device; a wrong one breaks the app silently. Ship the
APK, then set the options by hand with the list in section 4.

## 2. Package name: this is the lever for the extra lenses

The Samsung framework treats a few package names as allowed for the auxiliary
cameras. Install the mod under one of these names:

| Package name | Status |
|---|---|
| `com.samsung.android.ruler` | first choice, reported working |
| `com.samsung.android.scan3d` | second choice |
| `com.sec.android.app.camera` | last resort: collides with the Samsung app if it is present |

Most GCam builds allow this with an `apk` patch or a build variant
(`_ruler`, `_scan3d`). Use the variant, do not rename the package by hand unless
the mod publishes a renamed APK.

If a mod is not available under a Samsung name, install it under its normal name
first, measure the camera ID list, and only then decide.

## 3. Install

A normal user app is enough. Do not push it to `priv-app`: that would require a
privapp permission allowlist entry and buys nothing.

```bash
adb install -r LMC8.4_R15_ruler.apk
adb shell pm list packages
```

Look for `ruler`, `scan3d` or `googlecamera` in the list.

Preinstall in the ROM (for the `ci/` owner): put the APK in
`system/app/GCam/GCam.apk`. A system app that is not in `priv-app` needs no
allowlist and can still be updated by the user.

## 4. Settings to check, in this order

1. **Camera IDs** — in the developer settings of the mod, set the ID list once
   the probe has shown the real values (see `../probe/cam-probe.sh`). Reports
   for S20 Exynos mention `0,1,2,52` where 0 is the main, 2 the ultrawide and 52
   the telephoto. Our values may differ: measure, do not copy.
2. **Auxiliary lenses** — enable the auxiliary camera option. If it stays off,
   you get only the main sensor.
3. **Model** — pick `Pixel 4a` or `Pixel 5` for the HDR+ processing profile;
   avoid Pixel 6+ profiles on an Exynos 990 (they expect newer libs).
4. **Resolution** — leave the main camera at 12 MP. Forcing 64 MP on the
   S5KGW2 usually produces a soft, remosaiced image on a non-Samsung stack.
5. **Front camera** — test early. If it stays black, do not spend time on it;
   this is the known weak point.
6. **Video** — test 1080p30, 4K30, then 4K60. Disable any 60 fps in all modes
   option that crashes.

## 5. Known limits (from public reports, not from our device)

- Front camera may not work at all (reported since One UI 2.5 on S20).
- Slow motion and motion tracking are often broken in ports.
- Video stabilisation is weaker than the Samsung app.
- No Samsung look: no SEF, no Super Night, no ZEISS.
- 8K video: the S20 does 8K from the 64 MP sensor on the Samsung stack. Do not
  expect it from GCam on a foreign framework.

## 6. What to record after the test

In `docs/ETAT-DES-FONCTIONS.md`, one line per item, with the build date and a logcat
excerpt: main photo, ultrawide, telephoto, 3x zoom, 10x zoom, front photo, video
1080p, video 4K, torch. A line becomes **Working** only after a test on
SM-G980F or SM-G981B.
