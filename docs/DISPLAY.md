# Display: 120 Hz, brightness, colours, AOD and wake

State at 2026-12-12. Everything below about the device is a plan, not a result.

This document answers five questions: what decides the refresh rate, how to set
brightness, colours and scale, why the AOD is split into two services, what
depends on the `vendor` for wake and proximity, and what stays broken. Each
claim carries a mark:

- **certain**: read in a source, a file or a dump.
- **probable**: follows from a certain fact, not seen on this device.
- **to test**: needs the phone.

Working files: [`hw/display/`](../hw/display/README.md).

---

## 1. The display chain in this port

Five stages. The first three are Samsung, the last two vivo.

| Stage | Component | Origin | Role |
|---|---|---|---|
| 1 | panel + DDIC | hardware | its mode table fixes what exists physically |
| 2 | `hwcomposer.exynos990`, `libexynosdisplay.so` | ArtisanROM `vendor` | publishes the list of modes, applies the mode, sets the backlight |
| 3 | `/vendor/bin/hw/…composer…`, `manifest.xml` | ArtisanROM `vendor` | declares the composer (HIDL `android.hardware.graphics.composer`) |
| 4 | `SurfaceFlinger`, `DisplayManager`, `DisplayModeDirector` | vivo `system` | chooses a mode in the list, composites the image |
| 5 | Settings app, `rms`, `SystemUI` | vivo `system` | user buttons and votes |

The rule that commands the rest: **stage 4 can only choose a mode of stage 2.**
A property, a resource or a setting does not create a mode. If the mode
1080x2400@120 is not in the list of the composer, no setting adds it.

The corollary is more useful still: if stage 4 is vivo and stage 2 Samsung, the
bridge is the **AOSP** `IComposer` interface, not a vivo interface. That interface
is standard. That is why the display has a serious chance, unlike the
fingerprint or the camera app.

---

## 2. 120 Hz

### 2.1 What the Samsung `vendor` decides

Three facts, in that order of authority.

**a. The panel table.** The panel of the SM-G980F is a **Samsung S6E3HAB
"hubble1"**, panel id `81 01 03` (oscillator variant 96.5 MHz). Its VRR table
lists 120 Hz, in the high-speed clock region (HS), **only in 1080x2400 and
720x1600**. In 1440x3200 the fastest modes are **60, 52 and 48 NS** (normal
speed).

Sources, in order of authority:

1. **Samsung vendor kernel**: the table is in
   `drivers/video/fbdev/exynos/panel/s6e3hab/s6e3hab_hubble1_a3_s0_panel.h`. The
   file name, the panel id and the oscillator variant were read on a real
   SM-G980F by the *Jesvi* project (iOS port, folder
   `docs/devices/x1slte/display.md`, 2026-11), which also measured 120 Hz on
   screen in 1080x2400 and in 720x1600. **Certain.**
2. **Samsung** states it publicly: "120 Hz is not available in WQHD+, the rate
   falls back to 60 Hz". **Certain.**
3. Our own dumps do not exist yet: nothing was read on *our* device. The table
   below is therefore the expected table, not ours. The script
   [`verify/display-verify.sh`](../hw/display/verify/display-verify.sh) replaces
   it with the real one in one command.

Consequence to keep: on that panel, **120 Hz is not a rate setting, it is a
resolution change**. The two go together or not at all.

**b. The mode list of the composer.** Read by `dumpsys display` on an S20 under
One UI (2020-03), ten modes. They are the ten modes of the panel table, in driver
order:

| id | size | rate | type |
|---|---|---|---|
| 1 | 1440x3200 | 60 | NS |
| 2 | 1440x3200 | 48 | NS |
| 3 | 1080x2400 | 120 | HS |
| 4 | 1080x2400 | 96 | HS |
| 5 | 1080x2400 | 60 | NS |
| 6 | 1080x2400 | 48 | NS |
| 7 | 720x1600 | 120 | HS |
| 8 | 720x1600 | 96 | HS |
| 9 | 720x1600 | 60 | NS |
| 10 | 720x1600 | 48 | NS |

**Probable** for our build: the ids are given by the Samsung HWC, not by
Android, and can differ. The script
[`display-probe.sh`](../hw/display/probe/display-probe.sh) and
[`verify/display-verify.sh`](../hw/display/verify/display-verify.sh) read the
real list. The reference table, with a source column per row, is
[`configs/modes.tsv`](../hw/display/configs/modes.tsv): it is filled in, not a
template.

**c. The `floating_feature.xml` file.** The keys
`SEC_FLOATING_FEATURE_LCD_CONFIG_HFR_*` describe the HFR, but **their reader is
the Samsung framework** (`SemFloatingFeature`). It is absent from this ROM:
changing them changes nothing. Detail and values:
[`configs/floating_feature.md`](../hw/display/configs/floating_feature.md).

### 2.2 What the vivo framework decides

Two layers, and they compete for priority.

**a. AOSP `DisplayModeDirector`.** It collects *votes*: minimum and maximum rate
asked by the apps, user setting, preferred mode, then chooses a mode of the
composer list. The useful keys:

| Key | Type | Effect |
|---|---|---|
| `peak_refresh_rate` | `Settings.System`, float | maximum allowed rate |
| `min_refresh_rate` | `Settings.System`, float | minimum rate; equal to `peak` = fixed rate |
| `match_content_frame_rate` | SF policy | adaptation to the content (video 24/48) |

**Certain** (AOSP keys, `Settings.java`, present up to Android 17).

**b. The vivo `rms` service.** OriginOS does not settle for AOSP: a refresh rate
service runs in `system_server` (`com.vivo.services.rrm.RefreshRateAdjuster`, in
`vivo-services.jar`), fed by `com.vivo.rms.common.RefreshRateRequester` over
binder. It casts its own votes, with priorities and "config bits" (for example
the bit that cuts DC dimming). **Probable**: the name and the path come from
community tooling on OriginOS, not from a reading of our X500 image.

Practical consequence, and it is the trap of this port: **a high-priority `rms`
vote can ignore `peak_refresh_rate`.** The AOSP setting can be accepted by the
framework and overridden one second later by vivo. That is why the test plan asks
for a reboot then a re-read, not just a `settings put`.

### 2.3 Forcing 120 Hz: by property, by setting, from below

In order of real authority. The first three lines are to be tried in that order.

| Means | Command | Scope | Risk |
|---|---|---|---|
| preferred mode (AOSP) | `cmd display set-user-preferred-display-mode 1080 2400 120` | chosen for the session, lost at reboot | low, reversible |
| rate bounds | `settings put system peak_refresh_rate 120.0` + `min_refresh_rate 120.0` | persistent, but a vivo vote can win | low |
| SurfaceFlinger | `service call SurfaceFlinger 1035 i32 3` | forces mode 3 | **medium**: after that call, SurfaceFlinger ignores the requests of DisplayManager until reboot |
| kernel (root) | `echo <index> > /sys/class/panel_drv/panel_drv_0/display_mode` | direct, outside the framework | **high**: wrong index = black screen, to recheck at each build |
| build property | see below | at boot | low, a single value |

**What a property can do, and what it cannot.** No Samsung property puts the
panel at 120 Hz: the mode is chosen at run time. A build property can only
change what the framework *proposes*:

- `ro.surface_flinger.enable_frame_rate_override=true`: lets an app ask for a
  rate through `Surface.setFrameRate`. **Certain** in AOSP. On Android 12+ the
  feature is already active by default: the line adds nothing.
- `persist.vivo.phone.fps_max`: key really present in a vivo `build.prop`
  (Funtouch 12 dump: `fps_max=60`, `fps_default=1`, `screen_size=60`).
  **Certain** for the name, **not checked** for the effect on OriginOS 7: it is
  the best candidate on the vivo side, not a guarantee. The dump values come
  from an entry-level MTK phone: do not copy them.
- `config_defaultPeakRefreshRate`: a **resource** of `framework-res.apk`, not a
  property. `120` is the right value there, provided the resource can be
  replaced (RRO if vivo marks it *overlayable*, otherwise an APK patch). See
  [`configs/framework-res.md`](../hw/display/configs/framework-res.md).

**The most honest:** the path with a chance to hold is `peak/min_refresh_rate`
at 120 plus a chosen 1080x2400 mode, and a check after reboot. If `rms` takes
over, the vivo framework must be patched — smali on a signed jar, to redo at each
build. It is not in this folder.

### 2.4 What breaks if the vivo framework does not talk to the Samsung HAL

Five distinct failures, with their symptom. It is the list to keep at hand
during the first boot.

| Failure | Cause | Symptom | Where to see it |
|---|---|---|---|
| empty mode list | composer not declared, VINTF, SELinux | black screen after the logo, or 60 Hz only | `01-modes.txt`, `10-hal.txt` |
| requested mode absent | Samsung ids different from the ones written in a script | `setActiveConfig` fails, rate unchanged | `01c-dumpsys-display.txt` |
| vivo votes on absent config bits | `rms` expects modes the Exynos 990 does not announce | rate stuck at 60, repeated error messages | `11-errors.txt` |
| unstable HS/NS switch | the panel changes clock region | flicker, snow, frozen screen until locking | visual test |
| AOD at 60 NS | the AOD forces the AID/60 region | back to 60 Hz after each AOD | visual test + `08-aod-doze.txt` |

Two points of method:

1. A screen that comes up at 60 Hz does not prove that 120 Hz is broken. It
   proves that the framework did not ask for the mode. The mode list decides.
2. One change per build. A mode and a density together, and nobody knows any
   more which one broke the display.

### 2.5 Forcing the FHD resolution: the only way to 120 Hz

On this model, 120 Hz exists only in FHD (1080x2400) or HD+ (720x1600). Two
things are needed, and they must not be confused:

1. **The panel mode**: `cmd display set-user-preferred-display-mode 1080 2400 120`,
   or the mode by id through the HWC. That changes the real resolution and
   enables 120 Hz.
2. **The render size**: `wm size 1080x2400`. It is not the same thing: `wm size`
   changes the logical size of the render, not the panel mode, and enables no
   rate. It helps if the vivo framework composites at 1440 while the panel is at
   1080, which gives a rescaled image and a slightly shifted touch.

Then the density, otherwise the interface is too large or too small: 1080 px
wide need 420 dpi for about 411 dp. See §3.4.

### 2.6 Forcing FHD 120 Hz at boot: the service

Four files in [`hw/display/force/`](../hw/display/force/), one service started by
init after `sys.boot_completed`.

| File | Destination | Role |
|---|---|---|
| `force/originos-display.rc` | `/product/etc/init/` | declares the service `originos-display`, `oneshot`, `disabled`, started by `on property:sys.boot_completed=1` |
| `force/originos-display.sh` | `/product/bin/` | the script: reads the modes, applies, watches, falls back to 60 Hz if needed |
| `force/sepolicy/originos_display.te` | vendor policy, **not in the image** | domain `originos_display` of the service; without it, init refuses the `seclabel`. Where to wire it: §8.2 |
| `force/file_contexts.add` | product `file_contexts` | the two `product_file` label lines for the files above |
| `force/install.sh` | — | installs the first two with exact mode and owner, checks, and prints the summary of the image |

**What the script does, in order.**

1. It reads the list of modes the composer publishes (`dumpsys display`). That is
   the only truth: neither a property nor a setting adds a mode.
2. If `1080x2400` at 120 Hz is not there, it stops and leaves 60 Hz. Status
   `no_120_mode`. No use insisting: the problem is on the `vendor` side.
3. Otherwise it applies: `peak_refresh_rate` and `min_refresh_rate` at `120.0`,
   then the AOSP preferred mode (`set-user-preferred-display-mode 1080 2400 120`,
   with a fallback on the mode id). It reads the active mode again. The id is
   **read** in the list, never hard-coded: the HWC assigns it.
4. It watches for 90 s, one check every 5 s. That is the part that answers the
   vivo `rms` service: if the rate falls back, each drift is logged and
   re-applied, 8 times at most.
5. If the mode is **never** accepted, or if the 8 writes are used up, it returns
   to 60 Hz (`clear-user-preferred-display-mode`, bounds at `60.0`) and stops.
   Status `fallback_60`. Better a screen at 60 Hz than a switch loop or a mode
   half applied.

**Idempotent.** Each step re-reads the state before acting. A second run writes
the same values, sees the right mode active already and changes nothing. A lock in
`/data/local/tmp/originos-display/running` prevents two instances. The script
exits `0` on all paths: a failure here must never block the boot.

**Logging.** `adb logcat -s OriginDisplay` and
`/data/local/tmp/originos-display/display.log`. The final state is in
`/data/local/tmp/originos-display/state.txt` and in the properties:

| Property | Value |
|---|---|
| `persist.sys.originos_display.status` | `ok`, `fallback_60`, `no_120_mode`, `disabled`, `skipped` |
| `persist.sys.originos_display.actions` | number of mode writes during this boot |
| `persist.sys.originos_display.enable` | `0` = kill switch, empty = active |

**Why a service and not two lines in the `.rc`.** The mode is chosen through the
framework (`cmd display`, `settings put`), so a shell is needed. And a loop with
a delay is needed to see a takeover by `rms`: `write` and `setprop` in a `.rc`
cannot wait 5 s and decide again.

**What that mechanism cannot do.** It does not patch the vivo framework. If `rms`
rejects the mode at each cycle, the result is a log that says how many times it
had to be re-applied, and a screen that stays at 120 Hz thanks to the
re-applications. An `rms` that wins after the end of the 90 s of watching is not
covered: that is what the `--reboot` test of the checker measures, and what will
decide whether a second, later pass is needed, or a framework patch.

### 2.7 Check in one command

```sh
bash hw/display/verify/display-verify.sh          # état maintenant
bash hw/display/verify/display-verify.sh --reboot # + est-ce que ça tient
```

It answers the four questions of the request, in that order:

1. **available modes**: the table of the composer, the id of the target mode
   marked `<- FHD 120 Hz, the target`, and the active mode marked `(active)`;
2. **current mode**: id, size, announced rate, plus the kernel node
   `/sys/class/panel_drv/panel_drv_0/display_mode` if it exists;
3. **real measured frequency**: SurfaceFlinger keeps the last 128 presentation
   timestamps of each layer. The script reads three series one second apart and
   takes the **median of the interval between two presented frames**. 8.33 ms =
   120 Hz, 16.67 ms = 60 Hz. It is not the value announced by the framework: it
   is the real rate of the presented frames. The script shows both, and says
   which one it measured;
4. **hold after reboot**: `--reboot` saves the state, reboots, waits for the end
   of the watch loop of the service (up to 120 s), measures again and compares.
   It prints `HELD` or `NOT HELD` and exits `5` if the mode fell back.

Options: `--no-input` (the script sends no gesture: by default it may do a small
swipe if the screen stayed still, to get fresh frames), `--out DIR` (output
folder, `display-report/` by default). Exit codes: `0` report produced, `2` no
`adb`, `3` no device, `4` no measure before/after reboot, `5` the mode did not
hold.

**Proof without a phone**: `bash hw/display/verify/selftest.sh` puts a fake `adb`
in place and checks the six cases (120 Hz, 60 Hz, no 120 mode, hold after reboot,
loss after reboot, rollback). It proves the analysis of the dumps, the arithmetic
of the measure and the logic of the verdict. It proves nothing about the panel:
the timestamps are synthetic.

### 2.8 Rollback

```sh
bash hw/display/verify/rollback.sh            # annule le forçage, garde les fichiers
bash hw/display/verify/rollback.sh --remove   # supprime aussi les deux fichiers d'installation
```

It does three things, in that order: `persist.sys.originos_display.enable=0` (the
service will do nothing more), `clear-user-preferred-display-mode` (the framework
returns to its default choice), `peak_refresh_rate` and `min_refresh_rate` at
`60.0`. After a reboot, the device is in its original boot state: WQHD+ 60 Hz,
mode 1.

`--remove` deletes `/product/etc/init/originos-display.rc` and
`/product/bin/originos-display.sh`. That needs root on the phone; the script
stops and says so if `id -u` is not `0`.

What it does not touch, on purpose: the `vendor` image, the kernel node of the
panel, the density and `wm size`. The mode was chosen by the framework; erasing
the choice is enough. No state is modified beyond the reach of a reboot.

### 2.9 What is proven without a phone

| Claim | Proof |
|---|---|
| the mode list of the S20 | vendor kernel table `s6e3hab_hubble1_a3_s0_panel.h` + `dumpsys display` of a stock S20 |
| the service starts, applies, watches, falls back | re-read by hand; syntax checked (`sh -n`), **never run** |
| the checker reads the modes and measures the rate | `verify/selftest.sh`, 6 cases, fake `adb` |
| the rollback puts 60 Hz back | `verify/selftest.sh`, case 6 |
| the install into the tree produces modes and owners | `force/install.sh --apply` on an empty tree, as uid 0 |

Everything else needs the device: that the composer really publishes `fps=120`
in 1080x2400 on *this* build, that `rms` does not override the mode, that the
screen does not flicker when the clock region changes, and that the measure on
SurfaceFlinger gives 120 on real hardware.

---

## 3. Brightness, dark mode, colours, scale

### 3.1 Brightness

| Element | Path | State |
|---|---|---|
| backlight | `/sys/class/backlight/panel0-backlight/brightness` (name **probable**, read by the script) | Samsung `vendor` |
| range | same folder, `max_brightness` | to read |
| brightness asked by the framework | `IComposer::setDisplayBrightness` (HIDL 2.4) | AOSP interface, so a bridge is possible |
| manual brightness | `Settings.System.screen_brightness` (0..255 in AOSP) | vivo `system` |
| auto mode | `Settings.System.screen_brightness_mode` | vivo `system` |
| light sensor | Samsung sensors HAL (`sensors.sensorhub.so` on `x1s`) | Samsung `vendor` |
| auto curve | AOSP code, plus the Samsung curve on the One UI side | Samsung lost |

What works: the manual slider, if the Samsung composer accepts
`setDisplayBrightness` from SurfaceFlinger. **Probable.**

What is lost: the One UI automatic brightness curve. Samsung computes it in its
framework (`SemDisplaySolutionManager`), absent here. AOSP has a generic curve,
often too dark at night and too slow. The resource
`config_automatic_brightness_available` must be `true` for the auto mode to be
offered; otherwise the slider stays alone.

A property does not fix that. A wrong range value
(`config_screenBrightnessSettingMinimum` and `Maximum`) gives a slider that
changes nothing on the last third: that is the symptom to recognise.

### 3.2 Dark mode

AOSP: `UiModeManager`, `Settings.Secure.ui_night_mode`, plus the per-app forcing
(`force_dark`). Nothing vendor. **Probable** that it works: dark mode is framework
and themes, not HAL. The two risks are visual: the vivo apps that assume their
own theme, and a white flash at rotation if the transition `config_...` is badly
set.

Test: `adb shell cmd uimode night yes`, then `no`.

### 3.3 Colours

Three different engines, which do not talk to each other:

| Engine | Who | Path | Here |
|---|---|---|---|
| SurfaceFlinger colour mode | AOSP | `IComposer::setColorMode`, `persist.sys.sf.native_mode` | **probable**: the Samsung composer handles *native / srgb / dci-p3* |
| mDNIE | Samsung | `/sys/class/mdnie/mdnie/` (`mode`, `color_temperature`, `scenario`) | present in the `vendor`; nobody writes it without the Samsung framework |
| vivo engine | vivo | `/sys/lcm/colour_gamut` and `ColorTemperatureController` (vivo kernel nodes, Qualcomm family) | **absent**: the kernel is the ArtisanROM one |

Consequence, to write in plain words: **the vivo colour temperature and display
mode sliders will probably do nothing.** They write into `/sys/lcm/*` nodes that
do not exist on this kernel. The AOSP mode stays usable; the Samsung profiles
("Vivid", "Natural") are in the Samsung framework and are lost.

The only cleanly portable colour setting is the SF mode. It is chosen through
`persist.sys.sf.native_mode` (already set by the `vendor`, **certain** in the
LineageOS exynos990 `vendor.prop`: value 2). Do not duplicate it in
`system/build.prop`.

### 3.4 Scale: density, display size, cutout

| Setting | Key or command | S20 value |
|---|---|---|
| boot density | `ro.sf.lcd_density` | 560 at 1440, 420 at 1080, 280 at 720 (**computed**, target 411 dp) |
| density at run time | `wm density` | same value |
| render size | `wm size` | 1440x3200 or 1080x2400 |
| cutout (punch hole) | `config_mainBuiltInDisplayCutout` | S20 path, **to read in the stock firmware** |
| status bar height | `config_statusBarHeight` | tied to the cutout |

The vivo density of the X500 belongs to another panel: keeping it gives an
interface too large or too small. The calculation is simple: `dp = px × 160 /
dpi`. For 411 dp wide, 1080 px need 420 dpi.

**Rule of method**: change the density alone, in one build, and check `wm
density` after boot. A wrong density does not block the boot but hides all the
other defects.

The cutout is the most visible visual defect of a port: the vivo status bar is
drawn for another hole, so the clock passes under the punch hole. The correct
value is read in the `framework-res.apk` of the stock S20 firmware (`aapt2 dump
resources`), not in this repository. Do not invent a path.

---

## 4. Always-on display (AOD)

### 4.1 Why two separate services

The AOD is not an app: it is a **screen state**. Three things are needed
together: the panel in partial sleep, the touch controller awake on one area, and
a layer that draws the clock. Samsung and vivo split them differently, and
neither set is complete here.

| Role | Samsung (One UI) | vivo (OriginOS) | Present here? |
|---|---|---|---|
| app / drawing | `com.samsung.android.app.aodservice` | `com.vivo.nightpearl` | none |
| system arbitration | `AODManagerService` in the Samsung `services.jar` | vivo service + `rms` in `vivo-services.jar` | none (the `services.jar` is the vivo one) |
| screen state | `Display.STATE_DOZE` through `PowerManager` | same, plus kernel nodes | AOSP, if `config_dozeComponent` exists |
| touch in AOD | TSP commands `aod_enable`, `set_aod_rect` on `/sys/class/sec/tsp/cmd` | `/sys/lcm/*` nodes | Samsung, `vendor` |
| panel | AOD region of the Samsung DDIC, 60 Hz/AID | `qcom,smart-aod-support` (vivo devicetree) | Samsung |
| setting keys | `aod_mode`, `aod_tap_to_show_mode` (`Settings.System`) | `vivo_keyguard_aod_type` (`Settings.Secure`) | none |

The two services are separate because each assumes **its** framework and **its**
kernel: Samsung assumes `AODManagerService` and the Samsung TSP, vivo assumes the
vivo kernel and its `/sys/lcm` nodes. The port has the vivo framework and the
Samsung kernel: each half misses the other.

### 4.2 The four leads, with their chances

| Lead | What it needs | Chance | Cost |
|---|---|---|---|
| **A. AOSP Doze** | `config_dozeComponent` (SystemUI `DozeService`), `doze_always_on`, a panel that holds `STATE_DOZE` | **medium** | a setting + maybe a RRO |
| **B. Samsung service reused** | `com.samsung.android.app.aodservice` + `AODManagerService` + Samsung signature permissions | **none** | — |
| **C. third-party app** | `SYSTEM_ALERT_WINDOW`, `KEEP_SCREEN_ON`, minimum window brightness | **high, but bad** | an app to preinstall |
| **D. workaround through properties / `sysfs`** | `echo aod_enable,1 > /sys/class/sec/tsp/cmd` alone | **low** | root |

**A. AOSP Doze.** It is the only clean lead. AOSP knows how: locked screen,
`WAKEFULNESS_DOZE`, `Display.STATE_DOZE`, `setDozeOverrideFromDreamManager` for
the brightness, and a `config_dozeComponent` resource that names the component.
LineageOS runs it on Samsung hardware by enabling the AOD with an overlay, with an
explicit warning: only if the panel is frugal in `DOZE`/`DOZE_SUSPEND`. **Certain**
for AOSP and for the LineageOS warning, **probable** for the S20 (community
tooling on `x1s` describes a working AOD switch under AOSP, with flicker as the
main defect).

Two conditions to check on the image, before believing it:

1. Is `config_dozeComponent` still set in the vivo `framework-res`? If vivo
   replaced SystemUI and removed `DozeService`, the lead is closed.
2. Does the Samsung composer accept putting the panel in `STATE_DOZE` without
   the Samsung `AODManagerService`? The only way to know is to try.

**B. Samsung service.** No. The Samsung AOD app is signed with the Samsung
platform key, it asks for `AODManagerService` in `services.jar` (which is vivo),
its watch face providers and signature permissions. The signature cannot be
faked, and the `services.jar` of a vivo system cannot be replaced. Same verdict
as for the Samsung camera app.

**C. Third-party app.** "Always On AMOLED", "AOA" and equivalents work on any
ROM: a full-screen window, black, with the window brightness at minimum, and a
`WakeLock`. **Certain** for the mechanism. But it is not doze: the screen stays
on, the SoC does not sleep. The real consumption is around 1 %/h, sometimes 3 to
7 %/h according to the reports, against about 0.6 %/h for the native Samsung AOD.
On a demo phone that is acceptable; on a daily phone, no.

**D. Properties and `sysfs`.** Writing `aod_enable,1` into the TSP puts the touch
controller in AOD mode. It does not put the panel in partial sleep and draws
nothing: without `PowerManager`, the screen stays black or turns off completely.
No AOD property was found in the vivo dumps (`persist.sys.aod*`: absent). The
lead does not work alone.

### 4.3 Clear answer

- **Without the Samsung framework, only one lead can give a real AOD: lead A
  (AOSP Doze).** Medium chance. It depends on no Samsung code above the `vendor`,
  and the `vendor` already provides the panel and the TSP.
- **Lead C almost certainly works, but it is not an AOD**: it is a night light.
  To keep for a demo.
- **Lead B is impossible**, lead D is not enough.
- To write in `docs/ETAT-DES-FONCTIONS.md` only after a test: the current state "hard" is
  correct.

---

## 5. Double tap, lift to wake, proximity

The split is clear: the **gesture** is in the `vendor`, the **setting** is in the
system. That is the good news of this section.

| Feature | `vendor` side (Samsung) | System side (vivo) | AOSP bridge | Chance |
|---|---|---|---|---|
| double tap to wake | TSP command `aot_enable,1` on `/sys/class/sec/tsp/cmd`, written by the power HAL | `Settings.Secure.DOUBLE_TAP_TO_WAKE`, Settings page | `nativeSetPowerMode(DOUBLE_TAP_TO_WAKE)` | **good** |
| lift to wake | `Sensor.TYPE_PICK_UP_GESTURE` (25) of the Samsung sensor hub | `doze_pulse_on_pick_up`, `config_dozePulsePickup` | `SensorManager`, AOSP doze path | **medium** |
| proximity in call | `TYPE_PROXIMITY` (sensor hub and `sensors.grip.so`) | vivo Phone app | `PROXIMITY_SCREEN_OFF_WAKE_LOCK` | **medium to good** |

**Double tap.** AOSP routes the setting like this:
`Settings.Secure.DOUBLE_TAP_TO_WAKE` (guarded by `config_supportDoubleTapWake`)
→ `PowerManagerService.nativeSetPowerMode` → power HAL `setFeature`. On Samsung,
the power HAL writes `aot_enable,1` or `aot_enable,0` into the TSP. **Certain**:
that is exactly what a LineageOS commit does for another Samsung. So if the
ArtisanROM power HAL is present and the vivo framework calls
`nativeSetPowerMode`, double tap works **without one line of Samsung framework**.
The two unknowns: the value of `config_supportDoubleTapWake` in the vivo
`framework-res`, and the existence of a settings page. If the page is missing,
the command `settings put secure double_tap_to_wake 1` stays a valid test.

Careful: vivo files that gesture under "Smart Motion", and its service reads
vivo properties (`persist.vivo.motion_raise2wake=enable` seen in a dump). That
service will write into vivo nodes absent here. So the gesture can work through
AOSP and **not** through the vivo screen. Do not conclude from the menu to the
hardware.

**Lift to wake.** AOSP uses `Sensor.TYPE_PICK_UP_GESTURE`, a motion sensor, not
the proximity one. The `config_dozePulsePickup` resource and the
`doze_pulse_on_pick_up` key enable it. The point to check is that the Samsung
sensors HAL really exposes that type: on `x1s`, LineageOS replaced the old
`SamsungDoze` app with the AOSP implementation "that uses the lift sensor", so
the sensor exists on the `vendor` side. **Probable.** The risk is on the system
side: if vivo removed the AOSP doze page, there is no switch.

**Proximity.** It is not a display service: the Phone app takes a
`PROXIMITY_SCREEN_OFF_WAKE_LOCK`, `PowerManagerService` passes it on,
`DisplayPowerController` turns the screen off. **Certain.** Two ways to break it:
the vivo Phone app asks a vivo sensor extension instead of `SensorManager` (not
checked, but plausible), or no proximity sensor is exposed (then
`isWakeLockLevelSupported` answers false and the screen stays on). On `x1s` the
sensors HAL is `sensors.sensorhub.so` / `sensors.grip.so`, not
`sensors.exynos990.so`: it is the first name to look for in the report.

---

## 6. What will stay broken

To write in plain words, so as not to discover it after the flash.

1. **1440x3200 at 120 Hz: impossible.** The VRR table of the S6E3HAB "hubble1"
   panel lists 120 Hz (HS) only in 1080x2400 and 720x1600; in 1440x3200 the
   fastest modes are 60, 52 and 48 NS. **Certain**, `vendor` kernel table. No
   property, no resource, no setting adds a mode: the composer publishes only
   what the driver announces. The choice is FHD 120 Hz or WQHD 60 Hz, never both.
   Forcing it would be kernel work (new panel table, new PPS DSC), not ROM work.
2. **The vivo display settings (colour temperature, modes, DC dimming) will
   probably do nothing.** They write into `/sys/lcm/*`, nodes of the vivo kernel.
3. **The Samsung colour profiles are lost.** mDNIE stays present but nobody
   writes it without the Samsung framework.
4. **The automatic brightness curve will be generic**, not the One UI one.
5. **The AOD has one chance in two of working**, and it often flickers on that
   panel (HS/NS switch). If it works, it can force 60 Hz.
6. **The cutout and the status bar will be wrong** until the resource is
   replaced: the clock under the punch hole is the symptom.
7. **Double tap depends on a setting vivo may not have in its menu.** The
   property can work, the button can be missing.
8. **None of this is measured on a phone.**

---

## 7. Test plan, summary

The script does the readings; the checklist says what to look at.

```sh
bash hw/display/probe/display-probe.sh display-cold

# 1. le point go / no-go : la liste des modes
grep -E "fps=|mSupportedModes" display-cold/01-modes.txt

# 2. le mode actif et le taux réel
grep -iE "activeMode|refresh|fps" display-cold/02-framerate.txt

# 3. le HAL est-il le Samsung, et est-il déclaré ?
grep -iE "composer|graphics" display-cold/10-hal.txt
```

Then, in order: 60 Hz stable, density, brightness, dark mode, 120 Hz, AOD,
double tap, lift, proximity. Detail and expected values:
[`hw/display/probe/display-checklist.md`](../hw/display/probe/display-checklist.md).

---

## 8. What to apply in the build

Section to copy into the build chat. None of it is in `ci/` today, and this
repository does not touch `ci/`.

| # | File | Content | Destination |
|---|---|---|---|
| 1 | [`props/10-display-port.prop`](../hw/display/props/10-display-port.prop) | display properties, none active | added by the `patch_prop` pattern of `ci/brand.sh` |
| 2 | [`configs/framework-res.md`](../hw/display/configs/framework-res.md) | list of the resources to set | RRO or `framework-res.apk` patch, **after** the first boot |
| 3 | [`configs/modes.tsv`](../hw/display/configs/modes.tsv) | mode table to fill | documentation, after the probe |
| 4 | [`configs/floating_feature.md`](../hw/display/configs/floating_feature.md) | Samsung HFR keys | **documentation only**, nothing to apply |
| 5 | `probe/display-probe.sh` + `display-checklist.md` | diagnosis | on the PC, with adb |
| 6 | [`force/originos-display.rc`](../hw/display/force/originos-display.rc) + `force/originos-display.sh` | FHD 120 Hz forcing service at boot | copied by `force/install.sh`, plus the `file_contexts` entries |
| 7 | [`force/sepolicy/originos_display.te`](../hw/display/force/sepolicy/originos_display.te) | domain of the service | `vendor` policy, **not in the image** (§8.2) |
| 8 | [`verify/display-verify.sh`](../hw/display/verify/display-verify.sh) + `rollback.sh` | check and rollback | on the PC, no file in the image |

### 8.1 The single line for the build chat

One line, once, after extracting the product tree and before packing:

```sh
sh hw/display/force/install.sh "$W/vivo/root" --apply
```

`$W/vivo/root` is the tree of `ci/brand.sh`: it holds `product/`, `system/`,
`vendor/`. Without `--apply`, the command only describes what it would do.

| Source in this repository | Destination in the image | Mode | Owner | SELinux label |
|---|---|---|---|---|
| `hw/display/force/originos-display.rc` | `product/etc/init/originos-display.rc` | `0644` | `root:root` | `u:object_r:product_file:s0` |
| `hw/display/force/originos-display.sh` | `product/bin/originos-display.sh` | `0755` | `root:root` | `u:object_r:product_file:s0` |
| `hw/display/force/file_contexts.add` | two lines to merge into the product `file_contexts` | — | — | — |
| `hw/display/force/sepolicy/originos_display.te` | **outside the image**: `vendor` policy, §8.2 | — | — | — |

`install.sh` checks after copying (`stat -c '%a %u:%g'`) and shows `FAIL` if a
mode or an owner is wrong. A `.rc` at `0600`, or a script without the executable
bit, is a service that does not start.

### 8.2 The SELinux policy, and why it does not go in the image

The `originos_display` domain must exist in the **compiled** policy. A `.te`
copied into an image does nothing: `vendor/etc/selinux/precompiled_sepolicy` is a
binary file, a rule cannot be added to it.

Three steps, in the build tree that produces the `vendor` image:

```sh
# 1. la règle va dans la source de la politique vendor du device tree
cp hw/display/force/sepolicy/originos_display.te \
   device/samsung/exynos990/sepolicy/originos_display.te

# 2. la ligne exacte à avoir dans device/samsung/exynos990/BoardConfig.mk
BOARD_VENDOR_SEPOLICY_DIRS += device/samsung/exynos990/sepolicy

# 3. recompiler, puis réemballer vendor
m vendor_sepolicy
```

If your device tree names that folder differently, put the file in the folder
already listed in `BOARD_VENDOR_SEPOLICY_DIRS`. Do not add a second policy
folder.

**Without those three steps**: the phone boots normally, the service stops on
`cannot setexeccon` (`dmesg`, and `logcat -s OriginDisplay`), and the screen stays
at 60 Hz. The logic of the script stays checkable before the policy, in the
`shell` domain, which is exactly what `adb shell` can do:

```sh
adb shell sh /product/bin/originos-display.sh
```

Recommended order: one run without the service, then the checker, then the
service alone, then one line at a time. Do not flash the service and a density
change together: nobody would know any more which one broke the screen.

---

## 9. Next concrete action

1. Flash the zip with the service installed (`force/install.sh "$TREE" --apply`),
   and reach the first boot.
2. `bash hw/display/verify/display-verify.sh`. One screen, four answers.
   - section 1 without a `1080x2400 @ 120` mode: the problem is HWC, VINTF or
     SELinux. Read `probe/10-hal.txt` and `11-errors.txt`. Change nothing else.
   - section 3 under 110 Hz while section 2 announces 120: the framework asks
     120, the panel does not follow. Clock region change, so `vendor` side.
3. `bash hw/display/verify/display-verify.sh --reboot`. It is the test that
   counts for the request: the mode must hold after a reboot, with `HELD` in the
   output and the `ok` status of the service.
4. Fill `configs/modes.tsv` (`seen_in_dump` and `chosen_ok` columns) with the real
   ids and the real measure. Replace the "Probable" mention of
   `docs/DISPLAY.md` §2.1 with the measure.
5. If the status is `fallback_60` with a mode that is published anyway, the
   culprit is `rms`: read the service log (number of re-applications), then
   decide between a later second pass and a framework patch. The second pass is
   a setting; the patch is another job.
6. Only after that, the AOD: check `config_dozeComponent`, then
   `doze_always_on=1`, then lock the screen. If the screen turns off completely,
   lead A is dead and the night light is what is left.
7. Update `docs/ETAT-DES-FONCTIONS.md` and `docs/ETAT-DES-FONCTIONS.md` with the real results. This
   document does not replace them.
