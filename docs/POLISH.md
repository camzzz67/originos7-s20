# Polish: the four defects fixed before the first boot

State on 2026-12-12. All that follows is a prepared fix, not a seen result. Each
statement carries a mark:

- **certain**: read in a source, a published file, or an AOSP schema.
- **probable**: follows from a certain fact, not seen on that device.
- **to test**: asks for the phone.

Work files: [`hw/polish/`](../hw/polish/README.md). That folder touches neither
`ci/`, nor `assets/`, nor `hw/boot/`. It **drives** the boot kit when a patch
exists in it already; it does not copy it.

---

## 1. The frame

Four rules decided each choice.

1. **Simulation by default.** Each script reads first, shows what it would do,
   and writes only with `--apply`. `--revert` puts the previous state back.
2. **One trace per write.** `<tree>/.polish/applied.tsv` keeps the action, the
   path, the SHA-256 before, the SHA-256 after, the backup and the mode bits.
   `verify-polish.sh --tree` reads those lines again and says whether the tree
   still holds.
3. **No invented property.** A key with no named reader is a dead line. It is
   the rule of [`docs/UI.md`](UI.md) and it applies here.
4. **One defect per build.** Two fixes in the same flash, and we no longer know
   which one broke what.

The delicate point of that folder: `02` holds no DEX patcher. The patcher exists,
it is tested, it is in `hw/boot/03-framework-smali.sh`. A second patcher for
`services.jar` is the fastest way to make a port non-reproducible. `02` adds what
was missing around it: the preconditions, the check, the cancel, and the warning
on the scope of `--revert`.

---

## 2. The four defects, in one table

| # | Defect | What changes | Where | Check | Cancel | Level |
|---|---|---|---|---|---|---|
| 1 | the gallery freezes | removal of the `Vivo3rdAlgoService` package | `system/system/app/` (or `system/app/`) | `check-device.sh gallery` | `01 --revert` | method **certain**, effect **to test** |
| 2 | the vibration does not stop | `VibratorController.getEffectId()` returns `0` | `system/framework/services.jar` | `02 --check`, then `check-device.sh vibration` | `02 --revert` | **probable** |
| 3 | the clock is under the punch hole | RRO: `config_mainBuiltInDisplayCutout` of the S20 | `<tree>/product/overlay/` | `check-device.sh cutout` | `03 --revert` | values **certain**, application **to test** |
| 4 | generic auto brightness | lux → nits curve | `<tree>/vendor/etc/displays/display_id_4633128672291735937.xml` | `check-device.sh brightness` | `04 --revert` | read **certain**, curve **provisional** |

---

## 3. Defect 1 — the algorithm service that freezes the gallery

### 3.1 The cause

`Vivo3rdAlgoService` (folder `system/system/app/Vivo3rdAlgoService`, sometimes
`system/app/`) binds vivo ISP algorithm libraries. They do not exist on the S20:
the service fails, loops at boot, and the gallery waits for an answer that does
not come. **Certain** for the chain, seen in a published port of that system
([1]).

### 3.2 The possible methods, compared

| Method | What it really does | Verdict |
|---|---|---|
| **Remove the folder from the image** | the package no longer exists; `bindService` fails at once, the gallery falls back to its path without the algo | **chosen** |
| Property (`persist.vivo.*`) | the key that this service reads would be needed | **refused**: no public key names it; inventing it gives a dead line, and the service runs anyway |
| RRO overlay | replaces the **text** of a resource | **refused**: an RRO cannot stop a service, nor remove a component |
| `pm disable-user --user 0` | disables after boot | **refused**: the state lives in `/data`, not in the image; the first boot is therefore not clean, and the code stays on disk |
| Empty APK with the same name | the package exists, does nothing | **refused**: it must be signed like a system app, for the same result as a removal, with a signature to manage |

### 3.3 Why removal is the safest method

1. **No invented key.** The rule of the repository is explicit: an active
   property must have a named reader. Here, there is none.
2. **Removal is already the method of a published port**, and it is reversible:
   the folder goes to `.polish/backup/`, `--revert` puts it back.
3. **No leftover code.** A disabled service can be turned on again by an app
   update or a `pm enable`; an absent service cannot.
4. **Bounded failure.** If removal was not the cause, the gallery still freezes:
   we restore, and look elsewhere. No boot risk.

Two side effects to watch at the first boot, and they are **to test**:

- a `<uses-library>` or a system permission can name the package. A
  `PackageManager` can then log an error, without blocking the boot. The read
  command is in `check-device.sh gallery`:
  `adb logcat -b all | grep -iE 'Vivo3rdAlgo|algo service'`.
- if the vivo gallery requires the service, it can show an empty screen instead
  of falling back. The rollback is then the right answer, and the defect is
  elsewhere.

### 3.4 Apply, check, cancel

```sh
# see, without writing
bash hw/polish/01-gallery-algo.sh --tree out
bash hw/polish/01-gallery-algo.sh --tree out --list

# write (the folder goes to out/.polish/backup/)
bash hw/polish/01-gallery-algo.sh --tree out --apply

# after the flash: reads only
bash hw/polish/check/check-device.sh gallery

# cancel
bash hw/polish/01-gallery-algo.sh --tree out --revert
```

The script refuses to do the same removal twice. If `hw/boot/02-vivo-services.sh`
removed the package already (it is in its `targets/vivo-services.tsv` list), `01`
detects it by `.boot-kit/applied.tsv`, says so, and touches nothing. **One state,
one backup.**

---

## 4. Defect 2 — the vibration

### 4.1 The cause

The vivo framework calls `com.android.server.vibrator.VibratorController`
`.getEffectId()I` and sends the result to the HAL as a waveform identifier. That
method **does not exist in AOSP 17**: it is a vivo addition. The identifier is
unknown to the Samsung HAL, so the vibration does not stop, or does not start.
**Probable**: the method name comes from a community source, not from a read of
our `services.jar`.

### 4.2 The fix

`getEffectId` returns `0`. The framework falls back to the generic effect, which
the Samsung HAL knows.

The source proposes another form: insert `const/4 v3, 0x0` between the call and
`int-to-long` ([1]). It is **refused** here: the register number `v3` changes at
each build and at each baksmali version. Making the method return `0` depends on
no number.

The real work is done by `hw/boot/03-framework-smali.sh --target vibration`, which
already has the full safety chain:

1. baksmali decodes the DEX, the method is chosen or the list is shown;
2. smali rebuilds the DEX;
3. the new DEX is read again by baksmali: magic `dex\n035`+, `VibratorController`
   present, instruction present;
4. the jar is rebuilt, `unzip -t` passes, the number of entries is identical;
5. the method is read again **in the final jar**, not in the temporary file.

`02-vibration.sh` adds: the refusal if the tool or the jar is missing, the list of
candidates before any write, the static check after, and the cancellation.

### 4.3 Check

Without a phone (static), after `--apply`:

```sh
bash hw/polish/02-vibration.sh --tree out --check
```

That command runs `hw/boot/verify-boot-kit.sh`: it reads the installed jar again,
finds `getEffectId`, and confirms that its first instruction returns the constant
value zero. A `FAIL` means that the jar of the tree is not the one the kit wrote.

With the phone (read only):

```sh
bash hw/polish/check/check-device.sh vibration
```

Then three gestures, expected results in the report: vibration setting, long
press on the home screen, key of the dial pad. **A short buzz, then silence.** A
buzz that does not stop, or no buzz, is a failure.

### 4.4 Cancel

```sh
bash hw/polish/02-vibration.sh --tree out --revert
```

**Careful, and it is written in the output of the script**: the tool restores the
**original** `services.jar`. If a display patch (`LogicalDisplayMapper`) is
recorded in the same jar, it goes with it. It is deliberate: the original jar is
the only coherent version. A partial rollback on a rebuilt DEX is not
reproducible.

### 4.5 What that fix does not prove

The script proves that the instruction is in the DEX. It does not prove that the
vivo framework loads that jar: signature, `dm-verity`, `dexopt`, class cache. It
does not prove either that `0` is enough for **that** HAL. Only the phone and
`dumpsys vibrator_manager` say so.

---

## 5. Defect 3 — the cutout and the status bar

### 5.1 The cause

The vivo status bar is drawn for the punch hole of a vivo phone. The S20 has a
punch hole **centred at the top** of a **1440x3200** panel. The
`config_mainBuiltInDisplayCutout` resource of the vivo `framework-res` therefore
describes the wrong hole: the clock and the icons go under it. **Certain** in
principle, **to test** for the exact gap.

### 5.2 The values, and their source

They are not estimated. They come from the LineageOS device tree of **that exact
model**, Android 17 branch:

```
android_device_samsung_x1s, lineage-24.0,
rro_overlays/FrameworkResOverlayDevice/res/values/config.xml
```

| Item | Value | Meaning |
|---|---|---|
| `config_mainBuiltInDisplayCutout` | `M 0,0 H -12 V 35 H 12 V 0 H 0 Z @dp` | 24 dp wide, 35 dp high, origin at the **centre of the top edge** |
| `config_fillMainBuiltInDisplayCutout` | `false` | the hole is physical; painting it black would draw a second, software hole |
| panel | 1440x3200 | native format of the S20 |

Origin at the centre: that is why the hole is centred by construction. A `@left`
or a `@right` at the end of the path moves the origin to a corner, and the hole
ends up at the edge. Do not add them.

Scale: at 560 dpi, 12 dp are worth 42 px and 35 dp are worth 122.5 px, that is a
hole of 84 px (about 3.8 mm). At 640 dpi, 96 px (about 4.3 mm). The real hole of
the S20 is round; the framework needs only its bounding box.

### 5.3 What is built

`hw/polish/overlay/cutout/`: a static overlay that targets `android`.

| File | Content |
|---|---|
| `AndroidManifest.xml` | `targetPackage="android"`, `isStatic="true"`, priority 1 |
| `res/values/config.xml` | the two resources of the table above |

Destination: `<tree>/product/overlay/OriginOS7CutoutOverlay.apk`, mode 0644,
root:root, SELinux label `product_file` (or `system_ext_file`). A static overlay
applies at boot, without user action.

### 5.4 Apply

```sh
bash hw/polish/03-cutout.sh --show-values          # show, without writing
bash hw/polish/03-cutout.sh                         # simulation
bash hw/polish/03-cutout.sh --tree out --apply      # build + install
```

It needs `aapt2`, `zipalign`, `apksigner` and `keytool`, or an APK already built
passed with `--apk`. The APK is signed with a throwaway key: a static overlay is
not checked against the platform key.

### 5.5 Check

```sh
bash hw/polish/check/check-device.sh cutout
```

The report gives the three lines that decide:

```sh
adb shell cmd overlay list | grep -i originos7
adb shell dumpsys window displays | grep -i -A6 cutout
adb logcat -b all | grep -iE 'overlay|not overlayable|targetName'
```

| Message | Meaning | What to do |
|---|---|---|
| `enabled` in the list | overlay read | look at the bar: the clock must be next to the hole |
| absent from the list | file in the wrong place, or lost label | check `product/overlay/`, rebuild with the `file_contexts` |
| `not overlayable` | vivo does not open the resource | the `framework-res.apk` patch remains: another job, out of that folder |
| `targetName` | the target declares a named group | add `android:targetName="<group>"` to the manifest |

### 5.6 What that overlay does not settle

- **The vivo status bar** is drawn by `SystemUI`, another overlay target. If the
  clock stays too low or too close, the next lever is an RRO on
  `com.android.systemui` (`status_bar_height`), and the real name of its resource
  must be read on the device first. **To test**, not done here: stacking two
  overlays in the same build makes the diagnosis impossible.
- **Density.** The LineageOS `x1s` tree pairs 640 dpi with 1440x3200, while
  [`docs/DISPLAY.md`](DISPLAY.md) computes 560 dpi for about 411 dp. That gap
  belongs to the display chat: it is not settled here, and the brightness file
  shipped deliberately does not touch `densityMapping`.

### 5.7 Cancel

```sh
bash hw/polish/03-cutout.sh --tree out --revert
```

The overlay is deleted **only** if its SHA-256 is still the one that was written.
A file changed by someone else is not deleted.

---

## 6. Defect 4 — auto brightness

### 6.1 The answer to the question asked

**Yes, there is a file that the system reads directly, and it does not ask for the
Samsung framework.**

The AOSP display service reads one configuration per screen:

```
/vendor/etc/displays/display_id_<physical identifier>.xml
```

reader: `com.android.server.display.DisplayDeviceConfig`. The identifier of the
S20 is `4633128672291735937`: the LineageOS `x1s` tree publishes a file **of that
exact name** (it holds only the density mapping there). It is therefore not an
invented name.

The curve tags are the ones of the AOSP schema
`services/core/xsd/display-device-config/display-device-config.xsd` (**certain**):

```xml
<autoBrightness enable="true">
  <brighteningLightDebounceMillis>2000</brighteningLightDebounceMillis>
  <darkeningLightDebounceMillis>1000</darkeningLightDebounceMillis>
  <displayBrightnessMapping>
    <displayBrightnessPoint><lux>50</lux><nits>22</nits></displayBrightnessPoint>
  </displayBrightnessMapping>
</autoBrightness>
```

`lux` is a positive integer, `nits` a decimal, the points must be increasing in
lux. `displayBrightnessMapping` is the tag name of Android 12 to 17. The most
recent AOSP `main` branch introduces another name, `luxToBrightnessMapping`; if
the log of a build does not read our block, it is the first thing to try, and the
shape is:

```xml
<autoBrightness enable="true">
  <luxToBrightnessMapping>
    <map><point><first>50</first><second>22</second></point></map>
  </luxToBrightnessMapping>
</autoBrightness>
```

### 6.2 What is shipped

| File | Content |
|---|---|
| `hw/polish/brightness/display_id_4633128672291735937.xml` | 21 points, 0 → 200 000 lux, 2 → 1200 nits, plus the two anti-flicker delays |
| `hw/polish/brightness/curve.tsv` | the same table, editable, with the provenance and the calibration procedure |

The file **carries no** `densityMapping`. If the build tree has one already, `04
--apply` keeps it and replaces the `autoBrightness` block only. A second writer for
density would make one fix cancel the other.

### 6.3 What is provisional, and why

The reading of the file is **certain** (AOSP schema, identifier of the `x1s`
tree). The **curve** is not: it is not measured.

What anchors the curve:

- 2 nits: readable floor of an AMOLED screen;
- 400 nits: approximate manual maximum of the panel in full white;
- 1200 nits: peak published by Samsung for that panel, in high brightness;
- the shape (steep between 400 and 1200 lux) comes from the usual scales, not
  from a measurement here.

What is not done, and must be:

```sh
# after the flash: did the service read the file?
adb shell dumpsys display | grep -iE 'mDisplayBrightnessMapping|nits|autoBrightness'
adb logcat -b all | grep -iE 'DisplayDeviceConfig|display config'
```

`error while reading/parsing display config file` means that the file is rejected
and that `config.xml` takes over: the curve has no effect, and the boot is not in
danger. `04 --revert` puts the previous state back.

Calibration, if the curve is read but badly set: edit `curve.tsv`, apply again on
a new tree. The detailed procedure is at the top of the `curve.tsv` file.

### 6.4 Plan B, if the file is ignored

An **RRO on `framework-res`** with the AOSP tables
(`config_autoBrightnessLevels`, `config_autoBrightnessDisplayValuesNits`,
`config_screenBrightnessNits`). It is what builders do when they do not use the
per-screen configuration. It asks that vivo marks those resources *overlayable*,
and it is another overlay, therefore another build.

What will not work, and is written already in [`docs/DISPLAY.md`](DISPLAY.md):
`SemDisplaySolutionManager` and the One UI curve are in the Samsung framework,
absent here. No `/sys/lcm/*` node exists on that kernel.

### 6.5 Cancel

```sh
bash hw/polish/04-brightness.sh --tree out --revert
```

If the kit had replaced a file, the backup comes back. If it had created it, the
file is deleted. A file changed since is not touched.

---

## 7. Hashes

`hw/polish/SHA256SUMS` covers each file shipped by that work.

```sh
cd hw/polish && bash verify-polish.sh      # reads SHA256SUMS again
bash verify-polish.sh --tree out           # reads the state written in a tree
```

What that proves: the files are the ones that were hashed, and a tree still holds
what the kit put in it. What that does not prove: that a phone boots, nor that a
defect is fixed on the screen.

---

## 8. What is proven without a phone, and what stays uncertain

### Proven without a phone

1. **The list of fixes does not touch the areas of another chat**: no write in
   `ci/`, `assets/`, `hw/boot/`.
2. **The scripts are in simulation by default**, write with `--apply`, cancel
   with `--revert`, and record each write with its SHA-256.
3. **The removal of `Vivo3rdAlgoService` is the method of a published port** of
   that system, and it is reversible.
4. **The brightness curve tags exist** in the AOSP schema
   `display-device-config.xsd`, and the file name is the one the tree of the same
   model publishes.
5. **The cutout values are the ones of the Android 17 tree of the same model**,
   not an estimate.
6. **The vibration patch keeps the check chain of the kit**: the new DEX is read
   again, the method is found in the final jar, the jar passes `unzip -t` with the
   same number of entries.
7. **The hashes of the published files are verifiable** and are so in section 7.

### Uncertain, and asking for the phone

1. **Does the gallery stop freezing** after the removal? If a `<uses-library>`
   names the package, a `PackageManager` error will appear at boot. Bounded
   failure, but to be seen.
2. **Does `getEffectId` exist under that name** in the vivo `services.jar`? The
   script stops cleanly if it does not find it; it does not guess.
3. **Is the patched jar loaded** by the vivo framework (signature, verity,
   `dexopt`)? Nothing says so without flashing.
4. **Is `0` enough for the Samsung HAL**? To be seen by hand, then in
   `dumpsys vibrator_manager`.
5. **Does vivo open `config_mainBuiltInDisplayCutout` to an overlay?** If not,
   `logcat` will say `not overlayable`, and `framework-res.apk` will have to be
   patched.
6. **Does the vivo bar read the framework cutout**, or its own dimensions in
   `SystemUI`? If it reads its own, the overlay alone will not be enough.
7. **Is the curve read**, and with which tag name, on Android 17? `dumpsys
   display` and `logcat` answer; plan B is described.
8. **The curve itself** stays provisional until a lux and nits measurement on that
   panel.
9. **The density** (560 or 640 dpi) is not settled here, and is not touched.
10. **No boot took place.** None of those four fixes is proven by a lit screen.

---

## 9. Sources

1. AndGeek, "深度解析：OriginOS 6 移植中的常见缺陷修复与底层优化指南",
   2026-07-16: removal of `Vivo3rdAlgoService`, `LogicalDisplayMapper` in
   `return-void`, `VibratorController.getEffectId` and `const/4 v3, 0x0`.
   <https://andgeek.jizhiku.net/archives/338>
2. LineageOS, device tree of the Galaxy S20, Android 17 branch:
   `android_device_samsung_x1s`, `lineage-24.0`,
   `rro_overlays/FrameworkResOverlayDevice/res/values/config.xml` (cutout),
   `configs/display/display_id_4633128672291735937.xml` (screen identifier).
3. AOSP, `services/core/xsd/display-device-config/display-device-config.xsd`:
   schema of the per-screen configuration, tags `autoBrightness`,
   `displayBrightnessMapping`, `displayBrightnessPoint`, `lux`, `nits`.
4. AOSP, `services/core/java/com/android/server/display/DisplayDeviceConfig.java`:
   path `/vendor/etc/displays/`, reading of the mapping, fallback to `config.xml`
   on error.
5. [`docs/DISPLAY.md`](DISPLAY.md): display chain, what the Samsung `vendor`
   decides, what stays broken.
6. [`docs/BOOT-PATCHES.md`](BOOT-PATCHES.md): the vibration patch, its check chain
   and what it does not prove.
