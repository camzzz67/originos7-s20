# Gaps between the LineageOS 24.0 `vendor` and an Android 17 system

This document measures what is missing between the LineageOS 24.0 `x1s` `vendor`
and an Android 17 system. It gives the exact names, the version, the `required`
or `optional` flag, then the fix and its test on the real images.

All the values below come from extracted files, not from a ROM sheet. The tools
are in [`hw/vendor/gaps/`](../hw/vendor/gaps/README.md).

## 0. What was read, and what was not

| Object | Source | Size | Identity |
|---|---|---|---|
| LineageOS 24.0 `x1s` `vendor` | `lineage-24.0-20261211-nightly-x1s-signed.zip` | 253 452 288 B | sha256 `6c2103a1…95246a` |
| matrices and manifest of the `vendor` | `vendor/etc/vintf/` extracted (EROFS) | 1 matrix, 1 manifest, 31 fragments | see §1 |
| LineageOS 24.0 `system` (Android 17) | same zip, `system.new.dat.br` → `system.img` | 1 197 543 424 B | ext4, `ro.build.version.sdk=37` |
| matrices of the system | `system/etc/vintf/compatibility_matrix.7.xml` | 223 512 B, 99 `<hal>` | `level="7" type="framework"` |
| manifest of the system | `system/etc/vintf/manifest.xml` + 10 fragments | 18 entries after the level filter | `type="framework"` |

**The vivo Android 17 system is readable since 2026-12-13.** It comes from the
`PD2609` OTA of 2026-09-19, downloaded by HTTP ranges, never whole: 36 444 B of
header and manifest, then 882 723 429 B of operations (35 out of 12 971 539 606,
that is 6.8 % of the payload). What was read on the vivo side:

| vivo object | Read | Proof |
|---|---|---|
| `system/etc/vintf/manifest.xml` + 15 fragments | yes, whole | `/system/etc/vintf/manifest/` |
| `system_ext/etc/vintf/manifest.xml` + 2 fragments | yes, whole | `/etc/vintf/manifest/` |
| `/system/bin`, `/system_ext/bin` | 396 binaries | `--framework-root` of the tool |
| `hwservicemanager` | yes, whole (136 760 B) | `system_ext/bin/hwservicemanager` |
| names of `/system/lib64` | 1 256 names | listing only, files not read |
| `compatibility_matrix.*.xml` of vivo | **no** | block compression not decoded, see §9.10 |

The LineageOS 24.0 substitute stays useful for one point: it served to validate
the tool before the vivo system was readable. The figures of §1 and §3 describe
that pair. §2bis and §8ter below describe the real pair: LineageOS 24.0
`vendor` and vivo system.

## 1. The two matrices, in figures

| | LineageOS `vendor` (device matrix) | Android 17 system (framework matrix) |
|---|---|---|
| File | `vendor/etc/vintf/compatibility_matrix.xml` | `system/etc/vintf/compatibility_matrix.7.xml` |
| Root | `<compatibility-matrix version="9.0" type="device">` | `<compatibility-matrix version="9.0" type="framework" level="7">` |
| `target-level` | absent (it is in `manifest.xml`, `target-level="7"`) | 7 |
| `<hal>` entries | 9, all `required` | 99 elements, **0 `optional`** |
| Entries after split by interface | 9 | 127 |
| `<system-sdk>` | `37` | satisfied: the system manifest declares 29 to 37 |
| `<vendor-ndk>` | absent on both sides | absent |
| `<kernel>` | absent | `4.14.336` and `4.19.325` according to the config |

The manifest of the `vendor` is `<manifest version="9.0" type="device" target-level="7">`:
13 entries in `manifest.xml`, 31 fragments in `manifest/`, 83 entries in total.
`target-level="7"` is exactly the smallest level for which an Android 17 system
still ships a matrix. **That point is settled**: it is the reason for the
LineageOS choice in [`VENDOR.md`](VENDOR.md).

## 2. Direction 1 — the `vendor` requires, the system does not serve

Nine entries are `required` in the device matrix. Three are served by the
Android 17 system: `android.frameworks.sensorservice@1.0::ISensorManager/default`
(HIDL, `max-level="8"`), `android.hidl.memory@1.0::IMapper/ashmem` and
`android.system.wifi.keystore@1.0::IKeystore/default` (`max-level="7"`).

**Five are not served, and the sixth is:**

| Required entry | Version | State | Proof on the system side |
|---|---|---|---|
| `android.frameworks.displayservice@1.0::IDisplayService/default` | 1.0 | **required**, not served | no `android.frameworks.displayservice*` library in `system/lib64`, no binary, no offer |
| `android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default` | 1.0 | **required**, not served | no library, no binary, no offer |
| `android.hardware.graphics.composer@2.1::IComposer/vr` | 2.1 | **required**, not served | no manifest declares `/vr`; the `vendor` has `2.4/default` |
| `android.hidl.allocator@1.0::IAllocator/ashmem` | 1.0 | **required**, not served | no service registers it, neither `system/bin` nor `system_ext/bin` |
| `android.hidl.manager@1.0::IServiceManager/default` | 1.0 | **required, served** | symbols `android::hidl::manager::V1_0::IServiceManager` in `hwservicemanager` |
| `android.hidl.token@1.0::ITokenManager/default` | 1.0 | **required**, not served | `hwservicemanager` refuses to register it — see §2bis |

Two corrections on that table, with measures to back them: `hidl.manager` is in
reality **served** by `hwservicemanager` (symbols `V1_0`, string `Failed to
register hwservicemanager with itself.`), and `hidl.token` is **not** served
(string `Not registering android.hidl.token service because it is no longer
supported`). The detail, entry by entry, is in §2bis.

## 3. Direction 2 — the system requires, the `vendor` does not declare

The framework matrix 7 marks 127 entries (99 elements) as mandatory. The
manifest of the `vendor` covers 42 of them. **85 are not declared.** That figure
looks high, and it is: the AOSP 17 matrix 7 is a complete template, which
requires almost all the HAL, including automotive, TV and UWB. No device image
meets it in full. The LineageOS `vendor` does not declare 85 of them.

The most important ones, those that touch that phone:

| Entry required by matrix 7 | Version | Declared by the `vendor`? |
|---|---|---|
| `android.hardware.gatekeeper@1.0::IGatekeeper/default` | 1.0 | no — the `vendor` has the AIDL `android.hardware.gatekeeper.IGatekeeper/default` |
| `android.hardware.nfc@1.2::INfc/default` | 1.2 | no — AIDL `android.hardware.nfc.INfc/default` |
| `android.hardware.radio@1.5-6::IRadio/slot1`, `slot2`, `slot3` | 1.5 to 1.6 | no — AIDL `radio.network`, `radio.data`, … `slot1`/`slot2`, no `slot3` |
| `android.hardware.radio@1.2::ISap/slot1`, `slot2` | 1.2 | no — AIDL `radio.sap.ISap/slot1`, `slot2` |
| `android.hardware.sensors@1.0,2.0-1::ISensors/default` | 1.0, 2.0-2.1 | no — AIDL `android.hardware.sensors.ISensors/default` v3 |
| `android.hardware.thermal@2.0::IThermal/default` | 2.0 | no — AIDL `android.hardware.thermal.IThermal/default` v3 |
| `android.hardware.usb@1.0-3::IUsb/default` | 1.0 to 1.3 | no — AIDL `android.hardware.usb.IUsb/default` v3 |
| `android.hardware.wifi@1.3-6::IWifi/default` | 1.3 to 1.6 | no — AIDL `android.hardware.wifi.IWifi/default` |
| `android.hardware.security.keymint.IKeyMintDevice/default` | 1-2 | no — the `vendor` has `android.hardware.keymaster@4.0` |
| `android.hardware.health.storage.IStorage/default` | 1 | no |
| `android.hardware.power.IPower/default` | 2-3 | AIDL `v7`: **higher** than the required range |
| `android.hardware.light.ILights/default` | 1-2 | not declared |
| `android.hardware.vibrator.IVibratorManager/default` | 1-2 | not declared (the `vendor` has `IVibrator/default` v2) |

The full list of the 85 is in the JSON report produced by the tool (§6). It also
holds `atrace`, `automotive.*`, `tv.*`, `uwb`, `weaver`, `broadcastradio`,
`contexthub`, `dumpstate`, `oemlock`, `rebootescrow`, `renderscript`,
`media.omx`, `media.c2@1.0`, `soundtrigger3`, `secure_element`, `authsecret`,
`confirmationui`, `identity`, `input.processor`, `ir`, `neuralnetworks`,
`biometrics.face`, `biometrics.fingerprint@2.1-3`, `boot@1.2`, `gnss.IGnss`
(AIDL), `graphics.allocator` (AIDL), `camera.provider@2.4-7` (HIDL) and
`radio.config`.

## 4. Direction 3 — the system serves, the `vendor` does not ask

Fourteen HAL of the system are not asked for by any entry of the device matrix.
None is a problem: a `vendor` does not have to claim a HAL it does not need. They
are warnings only.

```
android.system.net.netd@1.1::INetd/default
android.system.net.netd.INetd/default v1
android.system.suspend.ISystemSuspend/default v1
android.system.vold.IVold/default v1
android.system.keystore2.IKeystoreService/default v6
android.frameworks.stats.IStats/default v2
android.frameworks.cameraservice.service@2.2::ICameraService/default
android.frameworks.cameraservice.service.ICameraService/default v3
android.frameworks.devicestate.IDeviceStateService/default v1
android.frameworks.location.altitude.IAltitudeService/default v2
android.frameworks.vibrator.IVibratorControlService/default v1
android.hardware.media.c2@1.2::IComponentStore/software
android.hardware.media.c2.IComponentStore/software v2
netutils-wrapper 1.0
```

## 5. Direction 4 — the `vendor` declares, but nothing implements

With five aliases checked by hand, **no** declared entry is without an
implementation. The aliases are real, not convenient exceptions:

| Declared package | Binary that serves it, present in `vendor/bin/hw/` |
|---|---|
| `android.hardware.radio`, `android.hardware.radio.sap` | `rild` |
| `vendor.samsung.hardware.radio.*` | `sehradiomanager` |
| `android.hardware.graphics.composer3` | `android.hardware.composer.hwc3-service.slsi` |
| `android.hardware.media.c2` | `samsung.hardware.media.c2-service` |

Without those aliases, the tool reports 33 entries: 31 of radio (a single binary
carries the whole package) and 2 whose binary does not carry the package name.
That is a limit of the search by name, not an absence of service.

## 2bis. The six entries, on the real pair (vivo system + LineageOS `vendor`)

Pair measured on 2026-12-13: LineageOS 24.0 `x1s` `vendor` (`vendor.img`,
253 452 288 B, sha256 `6c2103a1…95246a`) and vivo `PD2609` Android 17 system
taken from the OTA. **It is not the system that requires those six entries, it
is the device matrix of the `vendor`**; the system only serves or refuses.

| Required entry | Declared by vivo? | Served by a vivo binary? | Action | Risk |
|---|---|---|---|---|
| `android.frameworks.displayservice@1.0::IDisplayService/default` | **no**: none of the 19 vivo manifests names it, no library in the 1 256 names of `/system/lib64` | no: no binary carries the package name | **remove** | no consequence: no binary of the `vendor` links the library |
| `android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default` | **no**: same finding | no | **remove** | no consequence: same reason |
| `android.hardware.graphics.composer@2.1::IComposer/vr` | **no**: no vivo manifest declares `composer`, neither `2.1` nor the instance `vr` | no: see the limit of §9.10 | **remove** | no consequence for `/vr`; the display of the `vendor` goes through AIDL `hwc3`, not measured |
| `android.hidl.allocator@1.0::IAllocator/ashmem` | **yes**: fragment `etc/vintf/manifest/android.hidl.allocator@1.0-service.xml`, `max-level="8"` | declared; the `ashmem` service is therefore announced by vivo | **serve** | no more risk: vivo declares the service the `vendor` requires |
| `android.hidl.manager@1.0::IServiceManager/default` | **yes**, but at version 1.2: `etc/vintf/manifest.xml`, `@1.2::IServiceManager/default` | yes: `hwservicemanager` carries the symbols `V1_2` and the string "Failed to register hwservicemanager with itself." | **serve** (the tool writes `remplacer 1.2`, see §9.10) | nil: version 1.2 covers a requirement of 1.0 |
| `android.hidl.token@1.0::ITokenManager/default` | **yes**: `etc/vintf/manifest.xml`, `@1.0::ITokenManager/default`, `max-level="8"` | **no**: the same binary says "Not registering android.hidl.token service because it is no longer supported" | **remove** (declared, but refused at run time) | the `vendor` links `lib64/libmedia_omx.so`; that failure exists before any change |

What the real pair changes against the LineageOS system:

1. **`hidl.allocator` is declared by vivo.** The system of the zip did not serve
   it; the refusal announced in §9.8 falls. The only client of the `vendor`
   (`bin/hw/android.hardware.neuralnetworks@1.3-service.eden-drv`) will find a
   service.
2. **`hidl.token` is declared by vivo, and refused by vivo.** The vivo manifest
   announces `@1.0::ITokenManager/default`; its `hwservicemanager` holds the
   string `Not registering android.hidl.token service because it is no longer
   supported`. The declaration is therefore stale: VINTF says "served", the
   binary refuses. It is the same conclusion as on LineageOS, with one more
   proof, on the vivo side this time. Since 2026-12-13, the tool reads that
   refusal before the offer: the action is **remove**, not serve.
3. **`displayservice` and `schedulerservice` stay absent on both sides.**
   Nothing changes for them.
4. **`composer@2.1/vr` stays moot.** No vivo manifest declares the `vr`
   instance.

Proofs by file, on the LineageOS 24.0 pair (`vendor` + `system` of the zip), kept
for the record:

| Entry | Code present? | Who calls it? | Can it be served? |
|---|---|---|---|
| `frameworks.displayservice@1.0` | **no**: no `android.frameworks.displayservice*` library in `system/lib64`, no binary, no manifest entry | nobody: no file of the `vendor` cites it outside the matrix (`grep -a` on the whole tree) | **no**: the code left AOSP and the `vendor` does not ship it |
| `frameworks.schedulerservice@1.0` | **no**: same, no library, no binary | nobody: `compatibility_matrix.xml` alone names the package | **no**: same reason |
| `composer@2.1::IComposer/vr` | yes, but not that instance: the `vendor` serves `android.hardware.graphics.composer@2.4::IComposer/default` (`manifest.xml`) and AIDL `android.hardware.graphics.composer3` v3 (`manifest/hwc3-default.xml`). The binary `android.hardware.composer.hwc3-service.slsi` links `composer@2.4`, `composer@2.1-resources` and `composer@2.2-resources` | nobody: no `vr` instance in a manifest, and `hwc3` asks for `default` only | **no, and moot**: `/vr` is the headset instance, it exists on no path of that phone |
| `hidl.allocator@1.0::IAllocator/ashmem` | the library exists on both sides (`vendor/lib64` **and** `system/lib64`: `android.hidl.allocator@1.0.so`), but no service registers it: no `*allocator*` binary in `system/bin`, none in `system_ext/bin`, and `hwservicemanager` does not declare it | `lib{64}/hw/android.hardware.soundtrigger@2.3-impl.so` and `bin/hw/android.hardware.neuralnetworks@1.3-service.eden-drv`: both link it in `DT_NEEDED` | **no**: the interface is there, the service that must answer is not |
| `hidl.manager@1.0::IServiceManager/default` | **yes**: `hwservicemanager` (link `system/bin` → `system_ext/bin`), symbols `android::hidl::manager::V1_0::IServiceManager`, string "register hwservicemanager with itself" | every HIDL client, so the whole `vendor`: 49 HIDL HAL | **yes, served already**: the entry is legitimate and must stay `required` |
| `hidl.token@1.0::ITokenManager/default` | the binary exists and says the opposite: `Not registering android.hidl.token service because it is no longer supported`, plus `Failed to register ITokenManager with hwservicemanager.` | `lib{64}/libgui.so`, `lib{64}/libmedia_omx.so`, `libstagefright_bufferqueue_helper.so` link `android.hidl.token@1.0-utils.so` | **no**: Android 17 explicitly refuses to register it |

Three consequences that the first version of this document missed:

1. **`hidl.manager` is served.** The old tool counted it as blocking because it
   reads the manifests only and not the binary. Writing `optional="true"` on it
   worked around a requirement that was met already.
2. **`hidl.token` is not served.** It is the opposite of the note of §2, and the
   proof is a string in the binary, not a deduction.
3. **`composer@2.1/vr` makes no sense on that phone.** The `vendor` declares
   `2.4/default`, and the framework matrix 7 asks for `default` only. `/vr` is
   an entry inherited from the common `universal9830` tree, copied into the
   matrix and never served.

What §2 announced as "six entries not served" is therefore: **five** not served,
and **one** served but invisible to a tool that reads the manifests only. On the
real vivo pair, the last reading gives **four** removals, **four** declared
services and **one** useless version rewrite (§8quater).

## 6. What stops the boot, and what does not

The fear of [`VENDOR.md`](VENDOR.md) §5 was: "if the vivo system does not serve
those HAL, the check fails in the other direction". **The measure does not
confirm that fear as a boot block.**

What the measure shows, on the real LineageOS 24.0 pair (`vendor` + `system`):

| Measured fact | Value |
|---|---|
| `system/bin/init`, linked libraries | 19 `NEEDED`: `libbase`, `libcutils`, `libext4_utils`, `libfs_mgr`, `libgsi`, `liblog`, `liblogwrap`, `liblp`, `libprocessgroup*`, `libselinux`, `libunwindstack`, `libutils`, `libvendorsupport`, `libc++`, `libc`, `libm`, `libdl` — **not `libvintf`** |
| string `vintf` in `init` | none |
| `system/bin/checkvintf` | **absent** |
| `system/bin/vintf` | present, linked to `libvintf`: it is the manual tool |
| line `vintf` in `system/etc/init/*.rc` | none |
| does the system manifest serve the entries of §2? | no (4 served, 5 not) |
| is that pair published? | yes, it is the official `x1s` LineageOS build |

In other words: **the cross check of `libvintf` is not in the boot path of that
generation.** The code still exists (`system/libvintf/VintfObject.cpp`,
`checkCompatibility()` treats both directions as `INCOMPATIBLE`), but `init`
does not call it and no check binary is started at boot. The check takes place
at build time, when an OTA package is generated, and in the VTS tests.

Practical consequence: the 5 entries not served of §2 and the 85 of §3 **do not
block the boot**. The fix of §7 stays useful — it makes the pair compliant if a
strict check is run, and it costs one line per entry — but a boot must not be
expected from it. §2bis shows that one of those entries needs no change at all:
`hidl.manager` is served.

What can really stop the boot, in order of probability:

| # | Cause | Why | State of the proof |
|---|---|---|---|
| 1 | **SELinux policy** | the `vendor` carries `etc/selinux/precompiled_sepolicy` tied to the hash `ff3041d3…e51ad` of *its* system. The vivo system will have another hash, so the precompiled policy will be refused; `init` must then rebuild from `vendor_sepolicy.cil` (423 637 B, present) and the vivo platform policy. | probable, to measure |
| 2 | **HIDL runtime on the system side** | 49 of the HAL declared by the `vendor` are HIDL. They need `hwservicemanager` and `libhidlbase`/`libhwbinder` on the system. The Lineage system has them; the vivo one may have removed them. | to check: `ls /system/bin/hwservicemanager` and `getprop ro.boot.hardware` |
| 3 | **Samsung HAL replaced** | the Lineage `vendor` is not the Samsung `vendor`: audio, camera, fingerprint, radio and composer are AOSP/Lineage implementations. The vivo framework calls its own services. | see §8 |
| 4 | **`odm`** | no `odm` partition in the `super` table of the build; the Android 11 `odm` left in place serves nothing and can get in the way. | written already in `VENDOR.md` |

## 7. The fix

[`hw/vendor/gaps/fix-vendor-matrix.py`](../hw/vendor/gaps/fix-vendor-matrix.py)
reads the device matrix of the `vendor`, finds the `required` entries that the
system manifest does not serve, and makes them non-blocking. It touches nothing
else: no version, no interface, no comment, no indentation.

```sh
# read only, exit code 3 if a blocking entry remains
python3 hw/vendor/gaps/fix-vendor-matrix.py \
    --matrix  work/x/lv/etc/vintf/compatibility_matrix.xml \
    --framework-manifest work/x/ls/vintf/manifest.xml \
    --device-manifest work/x/lv/etc/vintf/manifest.xml --check

# write: optional="true" on each blocking entry
python3 hw/vendor/gaps/fix-vendor-matrix.py ... --apply --mode optional

# write: removal of the <hal> blocks (when the interface does not exist at all)
python3 hw/vendor/gaps/fix-vendor-matrix.py ... --apply --mode remove

# rollback
python3 hw/vendor/gaps/fix-vendor-matrix.py --matrix ... --revert
```

Guarantees of the script:

- `--check` changes nothing and exits 3 when an entry blocks;
- `--apply` keeps the original in `<file>.orig` and writes `<file>.gapfix.json`
  (hashes, mode, exact list of entries);
- after writing it reads the file again: valid XML, expected number of entries,
  changed set equal to the planned set, no entry outside the target changed;
- `--expect "a, b, c"` fails if the changed list is not exactly that one;
- `--revert` puts the original back and checks its sha256;
- `--manifest` exists too, in `--remove` mode only (a manifest entry cannot be
  `optional`).

A second tool, [`vintf_matrix.py`](../hw/vendor/gaps/vintf_matrix.py), produces
the comparison in the four directions and a JSON report. It is the one that
produced the figures of this document.

## 7bis. `serve-required.py`: serve first, remove next

[`hw/vendor/gaps/serve-required.py`](../hw/vendor/gaps/serve-required.py)
replaces the approach of §7. For each `required` entry of the device matrix, it
chooses an action in that order:

| Order | Action | Condition, read in the files |
|---|---|---|
| 1 | `servir` | the system manifest offers the entry, compatible version (HIDL/AOSP rule) |
| 2 | `remplacer` | the system offers the same name, the same interface and the same instance, at another version: the `<version>` line is rewritten to the one offered |
| 3 | `retirer` | a system binary explicitly refuses the service (`Not registering <package> service…`), or the instance is declared by no manifest, or no implementation exists |
| 4 | `servir` | a system binary carries the package, in clear or as a C++ mangled name (`7android4hidl7manager`) |

The risk of each `retirer` is not guessed: the tool reads the `DT_NEEDED` of the
whole `vendor` tree (ELF analysis in Python, without `readelf`) and names the
files that link the interface. Three possible verdicts, never "uncertain":

- `servie - aucun changement`;
- `retiree, sans consequence pour X : …`;
- `retiree, casse probablement X (fichiers)`.

```sh
ARGS="--matrix work/v/root/etc/vintf/compatibility_matrix.xml \
      --device-manifest  work/v/root/etc/vintf/manifest.xml \
      --framework-manifest work/s/root/etc/vintf/manifest.xml \
      --framework-root   work/s/root \
      --vendor-root      work/v/root"

python3 hw/vendor/gaps/serve-required.py $ARGS --list    # tableau seul
python3 hw/vendor/gaps/serve-required.py $ARGS --check   # defaut, sort 3 si la matrice doit changer
python3 hw/vendor/gaps/serve-required.py $ARGS --apply
python3 hw/vendor/gaps/serve-required.py --matrix … --revert
```

Guarantees:

- `--check` changes nothing and exits 3 as soon as an entry is not served;
- `--apply` keeps the original in `<file>.orig` and writes
  `<file>.serve-required.json` (hashes, actions, risks);
- before writing, it reads the result again: valid XML, number of entries equal
  to `before - removals`, replaced version really offered, no other entry
  changed, and **no entry still required without offer or implementation**;
- it refuses `--apply` without `--framework-root`: an absence of proof in a
  partial tree is not a proof of absence;
- `--revert` puts the original back and checks its sha256.

`fix-vendor-matrix.py` stays intact: it is the comparison, and its `optional`
mode stays available for the entries of §3.

## 8. Test on the real image

Real files: device matrix and manifest of the LineageOS 24.0 `vendor`, manifest
of the LineageOS 24.0 system. No write on the phone.

| Step, with `fix-vendor-matrix.py` | Result |
|---|---|
| `--check` before | **6 blocking entries**, code 3 |
| `--apply --mode optional` | `entries 9 -> 9`, `changed 6`, `VERIFY OK`, `BLOCKING after: 0` |
| `--check` after | code 0, `BLOCKING 0` |
| `diff` | exactly 6 lines changed, `optional="true"` added, nothing else |
| `target-level` of the manifest | **`7`**, manifest untouched (sha256 identical) |
| `--revert` | sha256 `eefdf065…829086`, identical to the original, `VERIFY OK` |
| `--apply --mode remove` on a copy | `entries 9 -> 3`, 6 blocks removed |
| `--expect` wrong / right | `VERIFY FAILED` code 2, file not written / accepted |

Hashes of the device matrix: original
`eefdf0657bcbfd194b8d7ca75282d4584e058d0a7d4dd39ae87029f33a829086`, after
`optional` `231e4abccbeb19222fc91242383dc5d7bac1f71bc0185f3ace47a29d8218f7a1`,
after `remove` `a6519214dd28531e…` (9 → 3 entries).

The three tests of `serve-required.py` on the same files are in §8bis.

