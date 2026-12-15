# Interface: "About", blur, animations and smoothness

State at 2026-12-12. Everything below about the device is a plan, not a result.
Each claim carries a mark:

- **certain**: read in a source, a file or a dump.
- **probable**: follows from a certain fact, not seen on this device.
- **to test**: needs the phone.

Working files: [`hw/ui/`](../hw/ui/README.md). Model SM-G980F / SM-G981B,
`x1s`, Exynos 990, Mali-G77 MP11, screen 1440x3200.

This document does not touch `ci/`. It says what must be added there, and by
whom.

---

## 1. What is applied

Three files carry active lines. The rest is a procedure.

| File | Active lines | Destination | Expected effect |
|---|---|---|---|
| [`props/10-branding.prop`](../hw/ui/props/10-branding.prop) | 3 | `system/build.prop`, through the `patch_prop` pattern of `ci/brand.sh` | marketing name, processor |
| [`props/10-anim.prop`](../hw/ui/props/10-anim.prop) | 2 | same | blur allowed, blur algorithm |
| [`rro/settings/`](../hw/ui/rro/settings/README.md) | APK to compile | `product/overlay/` | "Ported by" label |
| [`firstboot.sh`](../hw/ui/firstboot.sh) | hot settings | no file | device name, animation scales |

Two rules drove that choice.

1. **Do not duplicate `ci/brand.sh`.** It already writes `ro.product.model=S20`,
   `ro.product.device=x1s`, `ro.build.display.id`, `ro.build.flavor` and the
   `ro.camzzz.*` keys. Two writers for one key, and the winner depends on the
   build order. `10-branding.prop` rewrites none of those keys.
2. **An active line only if a reader is named.** A property nobody reads is a
   dead line that makes people think the work is done.

No forbidden property is touched: neither `ro.build.fingerprint`, nor
`ro.build.version.sdk`, nor `ro.product.cpu.abilist*`, nor `ro.hardware`, nor
`ro.board.platform`, nor `ro.product.device`, nor `ro.product.name`, nor
`persist.*`, nor `ro.vivo.*`.

---

## 2. The "About" screen, line by line

The order and the presence of the lines are in the code of the Settings app. A
RRO changes the text of a resource, **not** the order, **not** the existence of a
line. That constraint decides this whole table.

| Target line | Value | Real source on this port | Set by | State |
|---|---|---|---|---|
| Model | Galaxy S20 5G | `ro.product.marketname`; `Build.MODEL` stays `S20` | active prop | to test |
| Device name | Origin OS 7 | `Settings.Global.DEVICE_NAME`, not a property | `firstboot.sh` | to test |
| Processor | 2.73 GHz Exynos 990 Octa-core | `Build.SOC_MODEL` + `Build.SOC_MANUFACTURER` | active prop | to test |
| RAM | 8 GB | `ActivityManager.MemoryInfo`, measured | nothing | correct as is |
| Phone storage | real size | `StorageStatsManager`, measured | nothing | correct as is |
| Battery capacity | 4000 mAh | fuel gauge, `BATTERY_PROP_CHARGE_FULL_DESIGN` | nothing, or RRO if it is a string | to test |
| Ported by | camzzz - TikTok: flobrg59 | no property; the credit is the value of "Build number" | RRO that renames the line | to compile |
| Version | Android 17 / OriginOS 7 | `ro.vivo.os.version` (not writable) | already set by vivo | correct as is |

### 2.1 Why not a property for everything

**Certain** on the AOSP side: `Build.MODEL`, `Build.SOC_MODEL`, `Build.DISPLAY`
and `Build.SOC_MANUFACTURER` read properties. `Settings.Global.DEVICE_NAME` is
not one: it is a value of the settings database, written once. RAM, storage and
battery capacity are **measured** at boot; no property replaces them.

**Probable**: the vivo Settings app also reads `ro.product.marketname` for the
model line, as [`docs/BRANDING.md`](BRANDING.md) says. It is the only key that
gives the marketing name without breaking `ro.product.model=S20`, which the
installer and `docs/ETAT-DES-FONCTIONS.md` use.

### 2.2 The processor

`ro.soc.manufacturer=Samsung` and
`ro.soc.model=2.73 GHz Exynos 990 Octa-core`. AOSP joins both values, so the
line can show `Samsung 2.73 GHz Exynos 990 Octa-core`. The prefix is a display
defect, not a value defect. If the exact line matters more than anything, remove
the `manufacturer` line and look: many vivo builds show `ro.soc.model` alone.

2.73 GHz is the real clock of the main Cortex-A76 core of the Exynos 990. It is
not an invented figure, and it is not tied to the overclock of the `kernel/`
folder, which is another subject.

### 2.3 Battery capacity

The S20 gauge already reports 4000 mAh. So there is nothing to falsify: the
line is right without a property. A property invented for that value would have
no reader. If the vivo interface shows a fixed number written in a resource, the
RRO can replace it: that is the only case where this folder touches it, and the
name of the resource is read with `probe.sh`.

Check the real figure:

```sh
adb shell dumpsys batterystats | grep -iE "capacity|charge full"
adb shell dumpsys battery
```

### 2.4 The credit

"Ported by camzzz - TikTok: flobrg59" has no property support. The line exists
already, under another name: `ro.build.display.id` is
`Origin OS 7 for S20 by camzzz | TikTok: flobrg59` and shows in the "Build
number" line. The RRO renames that line to "Ported by". The credit becomes its
own line, at the same place, and nothing is falsified.

If vivo does not allow replacing the resource (`not overlayable`), the credit
stays visible in "Build number". That is acceptable, and it is better than a
label added by a third-party app.

---

## 3. Blur

### 3.1 The chain, in three stages

| Stage | Role | Origin |
|---|---|---|
| 1 | SurfaceFlinger `RenderEngine` draws the blur | vivo `system`, AOSP paths |
| 2 | the UI asks for a blur area (`SurfaceControl` and window) | SystemUI, launcher, vivo recents |
| 3 | the Samsung composer composites the final image | ArtisanROM `vendor` |

**Certain** (AOSP source, Android 12 to 17): SurfaceFlinger reads
`ro.surface_flinger.supports_background_blur` at boot and stores
`mSupportsBlur`. At 0, a blur request is ignored. The default value is 0. That
is why the line is active in `10-anim.prop`.

**Certain** too: the blur is computed by the GPU, in the `RenderEngine`, not by
the Samsung composer. The default is the Kawase algorithm, a two-pass version,
cheaper than a full gaussian. The property
`debug.renderengine.blur_algorithm=kawase2` pins that choice if the vendor
default is `gaussian`.

### 3.2 What depends on the Samsung vendor

| Element | Dependency | Consequence if absent |
|---|---|---|
| panel and modes | DDIC table, published by `hwcomposer.exynos990` | no 120 Hz outside FHD |
| GPU composition | the composer must accept a layer composited by the GPU | a blurred layer stays in client composition: more GPU, more power |
| brightness, colours | `setDisplayBrightness`, `persist.sys.sf.native_mode` | independent of the blur |

The blur **does not ask** for a composer feature: it asks for a GPU path. The
Samsung `vendor` provides it. The price is client composition on every frame,
so a cost that does not go away when the screen is static.

### 3.3 What depends on the vivo framework

| Element | Why it is vivo | Our lever |
|---|---|---|
| SurfaceFlinger compiled with blur | it is the vivo binary | the property, nothing more |
| SystemUI that asks for the panel blur | vivo code | none, short of a smali patch |
| control centre and recents | vivo code | none |
| "blur effect" setting in Settings | vivo service | none |

Honest consequence: **our property allows the blur, it does not create it.** If
the vivo UI asks for no blurred area, the screen does not change by one pixel.
And the vivo key that would drive its own blur effect is not known: it is in
neither the public dumps nor this repository. Do not invent one.

### 3.4 What cannot work

1. **Blur through the vivo nodes** (`/sys/lcm/*`, vivo colour and blur engine):
   the vivo kernel nodes do not exist in the Samsung kernel.
2. **One UI blur**: it is in the Samsung framework, absent here.
3. **A blur added by a third-party app**: it is a blurred screenshot, not a
   composition. The result is static and costs more.
4. **Blur behind the recents if vivo draws a fixed image**: no property turns a
   fixed image into a live blur.
5. **Blur in the apps that do not ask for it**: there is no global blur, by
   design in Android.

### 3.5 Check that the blur does not destroy performance

The blur is a full-screen GPU pass per frame. At 120 Hz the budget of a frame is
8.3 ms, not 16.7 ms. On a 2020 Mali-G77 MP11, that is exactly the case where
the margin disappears. No figure is announced here: it must be measured, in that
order.

```sh
# A. référence : sans flou
#    commenter ro.surface_flinger.supports_background_blur dans 10-anim.prop,
#    flasher, puis :
bash hw/ui/perf/gfxinfo.sh com.android.systemui A-no-blur-60s 30
bash hw/ui/perf/gfxinfo.sh com.android.settings  A-no-blur-settings 20

# B. flou activé
#    ligne réactivée, flash, puis les mêmes commandes, mêmes gestes :
bash hw/ui/perf/gfxinfo.sh com.android.systemui B-blur-60s 30
bash hw/ui/perf/gfxinfo.sh com.android.settings  B-blur-settings 20

# C. flou et 120 Hz
adb shell settings put system peak_refresh_rate 120.0
adb shell settings put system min_refresh_rate 120.0
bash hw/ui/perf/gfxinfo.sh com.android.systemui C-blur-120s 30
```

Decision rule, to apply as it is:

| Measure | Verdict | Action |
|---|---|---|
| p99 < 33 ms, slow frames < 5 % | the blur holds | keep |
| p99 < 33 ms at 60 Hz, p99 > 50 ms at 120 Hz | 120 Hz does not hold with the blur | choose: blur at 60, or 120 without blur |
| slow frames > 10 %, or one frame > 100 ms | the blur breaks the UI | disable the blur |
| visible battery drop and warm phone | the GPU works too hard | disable, or try `ro.sf.blurs_are_expensive=1` |

Also measure the temperature and the current, otherwise the result is not
comparable:

```sh
adb shell dumpsys thermalservice | grep -iE "temperature|status" | head
adb shell dumpsys battery | grep -iE "level|temperature"
```

---

## 4. Animations

The brief talks about `animation_duration_scale`. **That key does not exist.**
The three real keys are these, and they are settings, not properties:

| Key (`Settings.Global`) | What it changes |
|---|---|
| `window_animation_scale` | opening and closing of windows |
| `transition_animation_scale` | going from one activity to another |
| `animator_duration_scale` | animations of views and objects |

Method: leave 1.0 for the first boot, measure, then go to 0.75 and measure the
same gestures. A lower scale does not change the number of frames per second: it
shortens the animation, so it reduces the window where a stutter can be seen.
That is perceived smoothness, not measured. Below 0.5, the interface looks
broken.

```sh
bash hw/ui/firstboot.sh --scale 0.75 --dry-run   # voir d'abord
bash hw/ui/firstboot.sh --scale 0.75             # appliquer
bash hw/ui/firstboot.sh --scale 1.0              # revenir au stock
```

---

## 5. Smoothness

### 5.1 What is certain, and already in place

- `debug.sf.enable_gl_backpressure` is `true` by default since Android 14:
  useless to write it, adding it changes nothing.
- `debug.sf.luma_sampling` and `debug.sf.predict_hwc_composition_strategy` are
  already at their useful value.
- The debloat of `system` already removes the heavy vivo apps
  ([`ci/debloat.txt`](../ci/debloat.txt)). The remaining services are few.

### 5.2 zram

zram is a block device of the **kernel**. It needs `CONFIG_ZRAM` and a
compressor in the ArtisanROM kernel, and nothing in the system image enables it
at boot. So the script promises nothing: it reads, then it tests.

```sh
bash hw/ui/perf/zram.sh status     # zram présent ? swap déjà actif ?
bash hw/ui/perf/zram.sh enable     # taille = moitié de la RAM, lz4, jusqu'au reboot
bash hw/ui/perf/zram.sh disable
```

What zram really does: it swaps compressed memory instead of killing an app. It
makes nothing faster; it moves the cost to the CPU. On 8 GB the interest is
small, and waking a compressed app is visible. **Do not make it permanent before
a measure that shows a gain.** Making it permanent needs an `init` service or a
`post-fs-data` script, so a decision of the chat that owns `ci/` and `vendor`.

### 5.3 Memory manager

Do not touch the `ro.lmk.*` properties. With 8 GB, the Android default setting
is correct, and a bad setting gives bursts of app deaths or slow wakes. The only
useful work is to remove the services that consume, not to move the threshold.

### 5.4 vivo services

Order of caution, from [`docs/DEBLOAT.md`](DEBLOAT.md):

| Element | Action | Why |
|---|---|---|
| apps already removed by `ci/debloat.txt` | nothing | they are no longer there |
| `com.vivo.pushservice`, `com.vivo.vms` | **block the network**, do not disable | third-party apps count on them for push |
| `com.vivo.easyshare` | keep | file transfer used by the port |
| BBK account, power management, Bluetooth, installer | keep | boot and basic functions |
| a vivo service seen in `dumpsys cpuinfo` | disable **by its name**, test, reboot | a disabled service that logs an error costs more than it saves |

```sh
bash hw/ui/perf/vivo-trim.sh audit
bash hw/ui/perf/vivo-trim.sh disable com.vivo.exemple
```

The script refuses the packages of the "keep" list and disables nothing without
an explicit name.

### 5.5 What we cannot promise

- **This port will not be smoother than a light ROM.** A slimmed AOSP ROM such as
  Evolution X ships neither the vivo `system_server`, nor its services, nor its
  animations. Here the framework is that of a recent vivo phone put on a 2020
  Samsung `vendor`. The cold boot will probably be slower, and some vivo
  animations will be heavier than an AOSP animation.
- **The blur and 120 Hz compete for the GPU.** Enabling both together is the
  most expensive case for a Mali-G77 MP11, and the Exynos 990 heats up: the
  frequency drops, and the smoothness drops with it.
- **Nothing is measured here.** The only valid figures will be those of
  `perf/gfxinfo.sh` on this phone.

What can be promised: fewer sources of stutter, an adjustable blur, comparable
before/after measures, and no property that breaks the boot.

---

## 6. What will stay impossible

1. **Adding a line** in "About": a RRO does not create a preference. A line can
   be renamed, not added.
2. **Changing the order** of the lines: it is in the app code.
3. **Falsifying RAM or storage**: measured, not declared.
4. **Imposing a blur** that the vivo UI does not ask for.
5. **Repairing the vivo blur through the `/sys/lcm/*` nodes**: vivo kernel
   nodes.
6. **Getting the One UI blur back**: it is in the Samsung framework.
7. **Having 1440x3200 at 120 Hz**: the mode does not exist (see
   [`docs/DISPLAY.md`](DISPLAY.md) section 6).
8. **Guaranteeing smoother than a light AOSP ROM.**

---

## 7. How to measure smoothness on the device

### 7.1 Preparation

Same phone, same build, same brightness, same rate, **not charging**, 10 minutes
after boot, no app in the background except the one under test. Note: build,
real rate, brightness, battery temperature.

### 7.2 Fixed gestures

For two runs to compare, the gesture must be identical. Three gestures, each 3
times:

1. pull the notification panel and close it;
2. open the control centre and close it;
3. open the recent apps, swipe between two apps, come back.

Use `gfxinfo.sh` without a duration: the script waits for the end of the
gesture, so the run stops when the gesture stops.

### 7.3 Commands

```sh
# latence d'image, résumé et centiles
bash hw/ui/perf/gfxinfo.sh com.android.systemui before
bash hw/ui/perf/gfxinfo.sh com.android.settings  before-settings

# brut, à la main si besoin
adb shell dumpsys gfxinfo com.android.settings reset
# ... gestes ...
adb shell dumpsys gfxinfo com.android.settings framestats > framestats.txt
adb shell dumpsys gfxinfo com.android.settings | grep -iE "Janky|50th|90th|95th|99th"

# taux réel, pas le réglage
adb shell dumpsys SurfaceFlinger | grep -iE "refresh|fps"

# images par seconde d'une couche, quand SF publie la latence
adb shell dumpsys SurfaceFlinger --latency "SurfaceView[com.android.settings]"

# pression mémoire et swap
adb shell cat /proc/pressure/memory
adb shell cat /proc/swaps
```

`dumpsys gfxinfo` measures the **UI thread** of a HWUI app. It does not see the
work of the composer, nor an app that draws natively, nor the blur that
SurfaceFlinger computes for another layer. For the blur, the measure that counts
is the gap between run A and run B, at equal gestures, plus the temperature and
the current.

Frames per second by hand: `adb shell dumpsys SurfaceFlinger --latency` gives 128
timestamps; 128 frames over the total duration give the average rate. An average
rate of 58 to 60 at 60 Hz is normal; a rate of 45 on a short gesture signals
dropped frames.

### 7.4 Thresholds

| Indicator | Correct | To fix |
|---|---|---|
| slow frames (`Janky frames`) | < 5 % | > 10 % |
| p99 | < 33 ms | > 50 ms |
| slowest frame | < 100 ms | > 150 ms |
| rate drop during a gesture | < 5 frames | > 15 frames |

### 7.5 Table to fill

| Run | Rate | Brightness | Gestures | p50 | p99 | slow frames | Temp. | Verdict |
|---|---|---|---|---|---|---|---|---|
| A, no blur, 60 Hz | | | 3x3 | | | | | |
| B, blur, 60 Hz | | | 3x3 | | | | | |
| C, blur, 120 Hz | | | 3x3 | | | | | |
| D, blur + scales 0.75 | | | 3x3 | | | | | |

An empty table is better than an invented figure.

---

## 8. What to apply in the build

Section to copy into the chat that owns `ci/`. This repository does not change
`ci/`.

| # | File | Content | Destination |
|---|---|---|---|
| 1 | `hw/ui/props/10-branding.prop` | 3 active lines | `system/build.prop`, `patch_prop` pattern |
| 2 | `hw/ui/props/10-anim.prop` | 2 active lines | same |
| 3 | `hw/ui/rro/settings/` | compiled, signed APK | `product/overlay/`, 0644, root:root |
| 4 | `hw/ui/firstboot.sh` | hot settings | after the first boot |

Recommended order: one run with nothing, the probe, then one line at a time. A
device name and a property in the same build, and nobody knows any more which
one broke what.

---

## 9. Next concrete action

1. Flash the current zip, reach the first boot.
2. `bash hw/ui/rro/settings/probe.sh`: read `01b-package-name.txt`,
   `02b-candidates.txt`, `03-overlayable.txt`, `05-blur.txt`.
   - the "build_number" resource exists and is *overlayable*: compile the RRO;
   - it does not exist: fix the name before compiling, otherwise the overlay
     installs and changes nothing;
   - `blur` absent from `dumpsys SurfaceFlinger`: the blur is not compiled into
     the vivo SurfaceFlinger, and no property will change that.
3. `bash hw/ui/perf/gfxinfo.sh com.android.systemui A-no-blur 0`, then enable
   the blur and do it again. It is the only valid answer to "does the blur hold
   on an Exynos 990".
4. `bash hw/ui/firstboot.sh` for the device name, then read "About" again.
5. Write the results in [`docs/ETAT-DES-FONCTIONS.md`](ETAT-DES-FONCTIONS.md) and
   [ETAT-DES-FONCTIONS.md](ETAT-DES-FONCTIONS.md). This document does not replace them.
