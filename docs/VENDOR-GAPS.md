# Gaps between the LineageOS 24.0 `vendor` and an Android 17 system

What is missing between the LineageOS 24.0 `x1s` `vendor` and an Android 17
system: exact names, version, `required` or `optional`, then the fix and its test
on the real images. All values come from extracted files, not from a ROM sheet.
Tools: [`hw/vendor/gaps/`](../hw/vendor/gaps/README.md).

## 0. What was read, and what was not

| Object | Source | Size | Identity |
|---|---|---|---|
| LineageOS 24.0 `x1s` `vendor` | `lineage-24.0-20261211-nightly-x1s-signed.zip` | 253 452 288 B | sha256 `6c2103a1…95246a` |
| matrices and manifest of the `vendor` | `vendor/etc/vintf/` extracted (EROFS) | 1 matrix, 1 manifest, 31 fragments | see §1 |
| LineageOS 24.0 `system` (Android 17) | same zip, `system.new.dat.br` → `system.img` | 1 197 543 424 B | ext4, `ro.build.version.sdk=37` |
| matrices of the system | `system/etc/vintf/compatibility_matrix.7.xml` | 223 512 B, 99 `<hal>` | `level="7" type="framework"` |
| manifest of the system | `system/etc/vintf/manifest.xml` + 10 fragments | 18 entries after the level filter | `type="framework"` |

**The vivo Android 17 system is readable since 2026-12-13.** `PD2609` OTA of
2026-09-19, read by HTTP ranges, never whole: 36 444 B of header and manifest,
then 882 723 429 B of operations (35 out of 12 971 539 606, 6.8 % of the
payload). Read on the vivo side:

| vivo object | Read | Proof |
|---|---|---|
| `system/etc/vintf/manifest.xml` + 15 fragments | yes, whole | `/system/etc/vintf/manifest/` |
| `system_ext/etc/vintf/manifest.xml` + 2 fragments | yes, whole | `/etc/vintf/manifest/` |
| `/system/bin`, `/system_ext/bin` | 396 binaries | `--framework-root` of the tool |
| `hwservicemanager` | yes, whole (136 760 B) | `system_ext/bin/hwservicemanager` |
| names of `/system/lib64` | 1 256 names | listing only, files not read |
| `compatibility_matrix.*.xml` of vivo | **no** | block compression not decoded, see §9.10 |

The LineageOS 24.0 system was the substitute that validated the tool before the
vivo system was readable: §1 and §3 describe that pair, §2bis and §8ter the real
one.

## 1. The two matrices, in figures

| | LineageOS `vendor` (device matrix) | Android 17 system (framework matrix) |
|---|---|---|
| File | `vendor/etc/vintf/compatibility_matrix.xml` | `system/etc/vintf/compatibility_matrix.7.xml` |
| Root | `<compatibility-matrix version="9.0" type="device">` | `<compatibility-matrix version="9.0" type="framework" level="7">` |
| `target-level` | absent (it is in `manifest.xml`, `target-level="7"`) | 7 |
| `<hal>` entries | 9, all `required` | 99 elements, **0 `optional`** |
| Entries after split by interface | 9 | 127 |
| `<system-sdk>` | `37` | met: the system manifest declares 29 to 37 |
| `<vendor-ndk>` | absent on both sides | absent |
| `<kernel>` | absent | `4.14.336` and `4.19.325` per config |

The `vendor` manifest is `<manifest version="9.0" type="device" target-level="7">`:
13 entries in `manifest.xml`, 31 fragments in `manifest/`, 83 in total.
`target-level="7"` is the smallest level for which an Android 17 system still
ships a matrix. **Settled**: it is why LineageOS was chosen in
[`VENDOR.md`](VENDOR.md).

## 2. Direction 1 — the `vendor` requires, the system does not serve

Nine entries are `required`. The system serves three:
`android.frameworks.sensorservice@1.0::ISensorManager/default` (HIDL,
`max-level="8"`), `android.hidl.memory@1.0::IMapper/ashmem` and
`android.system.wifi.keystore@1.0::IKeystore/default` (`max-level="7"`).
**Five are not served, and the sixth is:**

| Required entry | Version | State | Proof on the system side |
|---|---|---|---|
| `android.frameworks.displayservice@1.0::IDisplayService/default` | 1.0 | **required**, not served | no `android.frameworks.displayservice*` library in `system/lib64`, no binary, no offer |
| `android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default` | 1.0 | **required**, not served | no library, no binary, no offer |
| `android.hardware.graphics.composer@2.1::IComposer/vr` | 2.1 | **required**, not served | no manifest declares `/vr`; the `vendor` has `2.4/default` |
| `android.hidl.allocator@1.0::IAllocator/ashmem` | 1.0 | **required**, not served | no service registers it, in `system/bin` or `system_ext/bin` |
| `android.hidl.manager@1.0::IServiceManager/default` | 1.0 | **required, served** | symbols `android::hidl::manager::V1_0::IServiceManager` in `hwservicemanager` |
| `android.hidl.token@1.0::ITokenManager/default` | 1.0 | **required**, not served | `hwservicemanager` refuses it — see §2bis |

Two corrections, measured: `hidl.manager` is **served** by `hwservicemanager`
(symbols `V1_0`, string `Failed to register hwservicemanager with itself.`), and
`hidl.token` is **not** served (`Not registering android.hidl.token service
because it is no longer supported`). Detail in §2bis.

## 3. Direction 2 — the system requires, the `vendor` does not declare

Matrix 7 marks 127 entries (99 elements) mandatory. The `vendor` manifest covers
42. **85 are not declared.** The figure is high because matrix 7 is a full
template, requiring almost every HAL, automotive, TV and UWB included; no device
image meets it whole. The ones that touch that phone:

| Entry required by matrix 7 | Version | Declared by the `vendor`? |
|---|---|---|
| `android.hardware.gatekeeper@1.0::IGatekeeper/default` | 1.0 | no — AIDL `android.hardware.gatekeeper.IGatekeeper/default` |
| `android.hardware.nfc@1.2::INfc/default` | 1.2 | no — AIDL `android.hardware.nfc.INfc/default` |
| `android.hardware.radio@1.5-6::IRadio/slot1`, `slot2`, `slot3` | 1.5 to 1.6 | no — AIDL `radio.network`, `radio.data`, … `slot1`/`slot2`, no `slot3` |
| `android.hardware.radio@1.2::ISap/slot1`, `slot2` | 1.2 | no — AIDL `radio.sap.ISap/slot1`, `slot2` |
| `android.hardware.sensors@1.0,2.0-1::ISensors/default` | 1.0, 2.0-2.1 | no — AIDL `android.hardware.sensors.ISensors/default` v3 |
| `android.hardware.thermal@2.0::IThermal/default` | 2.0 | no — AIDL `android.hardware.thermal.IThermal/default` v3 |
| `android.hardware.usb@1.0-3::IUsb/default` | 1.0 to 1.3 | no — AIDL `android.hardware.usb.IUsb/default` v3 |
| `android.hardware.wifi@1.3-6::IWifi/default` | 1.3 to 1.6 | no — AIDL `android.hardware.wifi.IWifi/default` |
| `android.hardware.security.keymint.IKeyMintDevice/default` | 1-2 | no — `android.hardware.keymaster@4.0` |
| `android.hardware.health.storage.IStorage/default` | 1 | no |
| `android.hardware.power.IPower/default` | 2-3 | AIDL `v7`: **higher** than the required range |
| `android.hardware.light.ILights/default` | 1-2 | not declared |
| `android.hardware.vibrator.IVibratorManager/default` | 1-2 | not declared (`IVibrator/default` v2 instead) |

The full list of the 85 is in the JSON report (§6), with `atrace`, `automotive.*`,
`tv.*`, `uwb`, `weaver`, `broadcastradio`, `contexthub`, `dumpstate`, `oemlock`,
`rebootescrow`, `renderscript`, `media.omx`, `media.c2@1.0`, `soundtrigger3`,
`secure_element`, `authsecret`, `confirmationui`, `identity`, `input.processor`,
`ir`, `neuralnetworks`, `biometrics.face`, `biometrics.fingerprint@2.1-3`,
`boot@1.2`, `gnss.IGnss` (AIDL), `graphics.allocator` (AIDL),
`camera.provider@2.4-7` (HIDL) and `radio.config`.

## 4. Direction 3 — the system serves, the `vendor` does not ask

Fourteen HAL of the system are asked for by no entry of the device matrix. None
is a problem: a `vendor` does not claim a HAL it does not need. Warnings only.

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

With five aliases checked by hand, **no** declared entry is left without an
implementation:

| Declared package | Binary that serves it, in `vendor/bin/hw/` |
|---|---|
| `android.hardware.radio`, `android.hardware.radio.sap` | `rild` |
| `vendor.samsung.hardware.radio.*` | `sehradiomanager` |
| `android.hardware.graphics.composer3` | `android.hardware.composer.hwc3-service.slsi` |
| `android.hardware.media.c2` | `samsung.hardware.media.c2-service` |

Without those aliases, the tool reports 33 entries: 31 of radio (one binary
carries the whole package) and 2 whose binary does not carry the package name.
Limit of the search by name, not an absence of service.

## 2bis. The six entries, on the real pair (vivo system + LineageOS `vendor`)

Pair measured on 2026-12-13: LineageOS 24.0 `x1s` `vendor` (`vendor.img`,
253 452 288 B, sha256 `6c2103a1…95246a`) and vivo `PD2609` Android 17 system from
the OTA. **The device matrix of the `vendor` requires those six entries, not the
system**; the system serves or refuses them.

| Required entry | Declared by vivo? | Served by a vivo binary? | Action | Risk |
|---|---|---|---|---|
| `android.frameworks.displayservice@1.0::IDisplayService/default` | **no**: none of the 19 vivo manifests names it, no library in the 1 256 names of `/system/lib64` | no: no binary carries the package name | **remove** | no consequence: no `vendor` binary links the library |
| `android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default` | **no**: same finding | no | **remove** | no consequence: same reason |
| `android.hardware.graphics.composer@2.1::IComposer/vr` | **no**: no vivo manifest declares `composer`, neither `2.1` nor the instance `vr` | no: see the limit of §9.10 | **remove** | no consequence for `/vr`; the `vendor` display goes through AIDL `hwc3`, not measured |
| `android.hidl.allocator@1.0::IAllocator/ashmem` | **yes**: fragment `etc/vintf/manifest/android.hidl.allocator@1.0-service.xml`, `max-level="8"` | declared; vivo announces the `ashmem` service | **serve** | no more risk: vivo declares the service the `vendor` requires |
| `android.hidl.manager@1.0::IServiceManager/default` | **yes**, at 1.2: `etc/vintf/manifest.xml`, `@1.2::IServiceManager/default` | yes: `hwservicemanager` carries `V1_2` and "Failed to register hwservicemanager with itself." | **serve** (the tool writes `remplacer 1.2`, §9.10) | nil: 1.2 covers a requirement of 1.0 |
| `android.hidl.token@1.0::ITokenManager/default` | **yes**: `etc/vintf/manifest.xml`, `@1.0::ITokenManager/default`, `max-level="8"` | **no**: "Not registering android.hidl.token service because it is no longer supported" | **remove** (declared, refused at run time) | the `vendor` links `lib64/libmedia_omx.so`; that failure exists before any change |

What the real pair changes:

1. **`hidl.allocator` is declared by vivo.** The zip system did not serve it; the
   refusal of §9.8 falls. The only `vendor` client
   (`bin/hw/android.hardware.neuralnetworks@1.3-service.eden-drv`) finds a service.
2. **`hidl.token` is declared by vivo, and refused by vivo.** The manifest
   announces `@1.0::ITokenManager/default`, `hwservicemanager` holds `Not
   registering android.hidl.token service because it is no longer supported`. The
   declaration is stale: VINTF says "served", the binary refuses. Same conclusion
   as on LineageOS, one proof more. Since 2026-12-13 the tool reads that refusal
   before the offer: the action is **remove**, not serve.
3. **`displayservice` and `schedulerservice` stay absent on both sides.**
4. **`composer@2.1/vr` stays moot.** No vivo manifest declares the `vr` instance.

Proofs by file, on the LineageOS 24.0 pair, kept for the record:

| Entry | Code present? | Who calls it? | Can it be served? |
|---|---|---|---|
| `frameworks.displayservice@1.0` | **no**: no `android.frameworks.displayservice*` library in `system/lib64`, no binary, no manifest entry | nobody: no `vendor` file cites it outside the matrix (`grep -a` on the whole tree) | **no**: the code left AOSP and the `vendor` does not ship it |
| `frameworks.schedulerservice@1.0` | **no**: same, no library, no binary | nobody: `compatibility_matrix.xml` alone names the package | **no**: same reason |
| `composer@2.1::IComposer/vr` | yes, not that instance: the `vendor` serves `android.hardware.graphics.composer@2.4::IComposer/default` (`manifest.xml`) and AIDL `android.hardware.graphics.composer3` v3 (`manifest/hwc3-default.xml`). `android.hardware.composer.hwc3-service.slsi` links `composer@2.4`, `composer@2.1-resources`, `composer@2.2-resources` | nobody: no `vr` instance in a manifest, and `hwc3` asks `default` only | **no, and moot**: `/vr` is the headset instance, on no path of that phone |
| `hidl.allocator@1.0::IAllocator/ashmem` | the library exists on both sides (`vendor/lib64` **and** `system/lib64`), but no service registers it: no `*allocator*` binary in `system/bin` or `system_ext/bin`, and `hwservicemanager` does not declare it | `lib{64}/hw/android.hardware.soundtrigger@2.3-impl.so` and `bin/hw/android.hardware.neuralnetworks@1.3-service.eden-drv` link it in `DT_NEEDED` | **no**: interface present, answering service not |
| `hidl.manager@1.0::IServiceManager/default` | **yes**: `hwservicemanager` (link `system/bin` → `system_ext/bin`), symbols `android::hidl::manager::V1_0::IServiceManager`, string "register hwservicemanager with itself" | every HIDL client, so the whole `vendor`: 49 HIDL HAL | **yes, served already**: the entry is legitimate and stays `required` |
| `hidl.token@1.0::ITokenManager/default` | the binary says the opposite: `Not registering android.hidl.token service because it is no longer supported`, plus `Failed to register ITokenManager with hwservicemanager.` | `lib{64}/libgui.so`, `lib{64}/libmedia_omx.so`, `libstagefright_bufferqueue_helper.so` link `android.hidl.token@1.0-utils.so` | **no**: Android 17 explicitly refuses to register it |

Three consequences the first version missed:

1. **`hidl.manager` is served.** The old tool counted it as blocking because it
   reads the manifests only; `optional="true"` worked around a requirement met
   already.
2. **`hidl.token` is not served.** Opposite of the note of §2, and the proof is a
   string in the binary, not a deduction.
3. **`composer@2.1/vr` makes no sense on that phone.** The `vendor` declares
   `2.4/default`, matrix 7 asks `default` only. `/vr` comes from the common
   `universal9830` tree, copied into the matrix and never served.

So the "six entries not served" of §2 is **five** not served, and **one** served
but invisible to a tool that reads manifests only. On the real vivo pair the last
reading gives **four** removals, **four** declared services and **one** useless
version rewrite (§8quater).

## 6. What stops the boot, and what does not

The fear of [`VENDOR.md`](VENDOR.md) §5 — "if the vivo system does not serve those
HAL, the check fails in the other direction" — **is not confirmed as a boot block
by the measure.** On the real LineageOS 24.0 pair (`vendor` + `system`):

| Measured fact | Value |
|---|---|
| `system/bin/init`, linked libraries | 19 `NEEDED`: `libbase`, `libcutils`, `libext4_utils`, `libfs_mgr`, `libgsi`, `liblog`, `liblogwrap`, `liblp`, `libprocessgroup*`, `libselinux`, `libunwindstack`, `libutils`, `libvendorsupport`, `libc++`, `libc`, `libm`, `libdl` — **not `libvintf`** |
| string `vintf` in `init` | none |
| `system/bin/checkvintf` | **absent** |
| `system/bin/vintf` | present, linked to `libvintf`: the manual tool |
| line `vintf` in `system/etc/init/*.rc` | none |
| does the system manifest serve the entries of §2? | no (4 served, 5 not) |
| is that pair published? | yes, the official `x1s` LineageOS build |

So the **cross check of `libvintf` is not in the boot path of that generation.**
The code exists (`system/libvintf/VintfObject.cpp`, `checkCompatibility()` treats
both directions as `INCOMPATIBLE`), but `init` does not call it and no check
binary starts at boot. The check runs at build time, when an OTA package is
generated, and in the VTS tests.

Consequence: the 5 entries not served of §2 and the 85 of §3 **do not block the
boot**. The fix of §7 stays useful — compliant pair if a strict check runs, at one
line per entry — but no boot must be expected from it. §2bis shows one entry needs
no change: `hidl.manager` is served.

What can really stop the boot, by probability:

| # | Cause | Why | State of the proof |
|---|---|---|---|
| 1 | **SELinux policy** | the `vendor` carries `etc/selinux/precompiled_sepolicy` tied to the hash `ff3041d3…e51ad` of *its* system. The vivo system has another hash, so the precompiled policy is refused; `init` must rebuild from `vendor_sepolicy.cil` (423 637 B, present) and the vivo platform policy. | probable, to measure |
| 2 | **HIDL runtime on the system side** | 49 of the `vendor` HAL are HIDL. They need `hwservicemanager` and `libhidlbase`/`libhwbinder` on the system. Lineage has them; vivo may have removed them. | to check: `ls /system/bin/hwservicemanager` and `getprop ro.boot.hardware` |
| 3 | **Samsung HAL replaced** | the Lineage `vendor` is not the Samsung one: audio, camera, fingerprint, radio and composer are AOSP/Lineage. The vivo framework calls its own services. | see §8 |
| 4 | **`odm`** | no `odm` partition in the `super` table of the build; the Android 11 `odm` left in place serves nothing and can get in the way. | written already in `VENDOR.md` |

## 7. The fix

[`hw/vendor/gaps/fix-vendor-matrix.py`](../hw/vendor/gaps/fix-vendor-matrix.py)
reads the device matrix, finds the `required` entries that the system manifest
does not serve, and makes them non-blocking. It touches nothing else: no version,
no interface, no comment, no indentation.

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

Guarantees:

- `--check` modifies nothing and exits 3 when an entry blocks;
- `--apply` keeps the original in `<file>.orig` and writes `<file>.gapfix.json`
  (hashes, mode, exact list of entries);
- after writing it reads the file again: valid XML, expected number of entries,
  changed set equal to the planned set, no entry outside the target changed;
- `--expect "a, b, c"` fails if the changed list is not exactly that one;
- `--revert` restores the original and checks its sha256;
- `--manifest` exists too, in `--remove` mode only (a manifest entry cannot be
  `optional`).

A second tool, [`vintf_matrix.py`](../hw/vendor/gaps/vintf_matrix.py), produces the
comparison in the four directions and a JSON report. It produced the figures here.

## 7bis. `serve-required.py`: serve first, remove next

[`hw/vendor/gaps/serve-required.py`](../hw/vendor/gaps/serve-required.py) replaces
the approach of §7. For each `required` entry, it chooses an action in order:

| Order | Action | Condition, read in the files |
|---|---|---|
| 1 | `servir` | the system manifest offers the entry, compatible version (HIDL/AOSP rule) |
| 2 | `remplacer` | the system offers the same name, interface and instance at another version: the `<version>` line is rewritten to the one offered |
| 3 | `retirer` | a system binary refuses the service explicitly (`Not registering <package> service…`), or no manifest declares the instance, or no implementation exists |
| 4 | `servir` | a system binary carries the package, in clear or mangled (`7android4hidl7manager`) |

Each `retirer` risk is not guessed: the tool reads the `DT_NEEDED` of the whole
`vendor` tree (ELF analysis in Python, no `readelf`) and names the files that link
the interface. Three verdicts, never "uncertain":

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

- `--check` modifies nothing and exits 3 as soon as an entry is not served;
- `--apply` keeps the original in `<file>.orig` and writes
  `<file>.serve-required.json` (hashes, actions, risks);
- before writing it reads the result again: valid XML, number of entries equal to
  `before - removals`, replaced version really offered, no other entry changed,
  **no entry still required without offer or implementation**;
- it refuses `--apply` without `--framework-root`: an absence of proof in a
  partial tree is not a proof of absence;
- `--revert` restores the original and checks its sha256.

`fix-vendor-matrix.py` stays intact: it is the comparison, and its `optional` mode
stays available for the entries of §3.

## 8. Test on the real image

Real files, no write on the phone.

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

## 8bis. `serve-required.py` on the real images

Same files, same day. `vendor.img` listed again: 253 452 288 B, sha256
`6c2103a1…95246a`. Real output, not retouched:

```
exit 3
entrees 9, requises 9 - 4 servir, 5 retirer
A CHANGER 5 entree(s) : 5 retiree(s), 0 remplacee(s)
```

Those four `servir` lines (`sensorservice`, `hidl.manager`, `hidl.memory`,
`wifi.keystore`) are the complete output, not a summary. `--apply` on the real
matrix:

```
$ python3 hw/vendor/gaps/serve-required.py $ARGS --apply
exit 0
ECRIT work/v/root/etc/vintf/compatibility_matrix.xml
  sauvegarde  work/v/root/etc/vintf/compatibility_matrix.xml.orig
  etat        work/v/root/etc/vintf/compatibility_matrix.xml.serve-required.json
  sha256      eefdf0657bcbfd19 -> 8573bdc181ec9b40
  entrees     9 -> 4 (5 retiree(s), 0 remplacee(s))
VERIFY OK

$ python3 hw/vendor/gaps/serve-required.py $ARGS --check
exit 0
SERVED toutes les entrees requises sont servies - rien a changer
```

The same file, old tool, read only: `BLOCKING 6`, exit 3. The two tools differ,
and that is the point: the old one counts `hidl.manager` as missing (manifests
only), the new one sees it served in the binary and keeps it. On the other five
they agree: nothing to serve. Since §8quater, on that pair too,
`composer@2.1::IComposer/vr` goes from `servir` to `retirer`. Not measured again.

## 8ter. `serve-required.py` on the real pair, by the tool and by the images

LineageOS 24.0 `vendor` and vivo system, extracted to a tree first, then read
directly in the images. Real output, vivo tree (manifests in `/system/etc/vintf`
and `/etc/vintf`, 396 binaries scanned), **not retouched**, after the two fixes of
2026-12-13:

```
exit 3
entrees 9, requises 9
ENTREE                                                                     ACTION     RISQUE
android.frameworks.displayservice@1.0::IDisplayService/default             retirer    retiree, sans consequence pour l'affichage (evenements d'ecran) : aucun binaire du vendor ne la lie
android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default  retirer    retiree, sans consequence pour l'audio (priorite des threads audio) : aucun binaire du vendor ne la lie
android.frameworks.sensorservice@1.0::ISensorManager/default               servir     servie - aucun changement
android.hardware.graphics.composer@2.1::IComposer/vr                       retirer    retiree, sans consequence pour l'affichage : cette instance n'existe pas ici, le vendor declare android.hardware.graphics.composer@2.4::IComposer/default
android.hidl.allocator@1.0::IAllocator/ashmem                              servir     servie - aucun changement
android.hidl.manager@1.0::IServiceManager/default                          remplacer  remplacee par la version 1.2 que le systeme sert - le bus HIDL (hwservicemanager) recoit cette version
android.hidl.memory@1.0::IMapper/ashmem                                    servir     servie - aucun changement
android.hidl.token@1.0::ITokenManager/default                              retirer    retiree, casse probablement le partage de tampons graphiques (libgui, libmedia_omx) (lib64/libmedia_omx.so) - cet echec existe deja avant le retrait
android.system.wifi.keystore@1.0::IKeystore/default                        servir     servie - aucun changement

A CHANGER 5 entree(s) : 4 retiree(s), 1 remplacee(s)
```

And the same **reading the images**, without extracting 9.8 GB:

```sh
python3 hw/vendor/gaps/serve-required.py \
    --system-img work/system.img --system-img work/system_ext.img \
    --vendor-img work/vendor/vendor.img --check
```

Same table, to the byte (`diff` empty), code 3, in 51 s on 9.8 GB + 0.36 GB +
0.25 GB of images. `--matrix`, `--device-manifest` and `--framework-manifest` are
not given: the tool reads them in the images.

Two false positives of the previous version, fixed, held by tests (§8quater):

- `composer@2.1::IComposer/vr` was judged `servir` because a binary held
  `android.hardware.graphics.composer`. Two carry it: `system_ext/bin/aee_aed`,
  the vivo crash log tool, and `system/bin/surfaceflinger`, which calls
  `getHwComposer` as a client. Neither serves the HAL. A binary counts only if it
  also carries the interface name and a method name; both names are excluded
  explicitly, with the reason in the code;
- `hidl.token` was judged `servir` because the vivo manifest declares it, while
  the vivo `hwservicemanager` refuses to register it. The refusal is now read
  before the offer: a manifest no longer saves a HAL that the registering process
  refuses.

## 8quater. The two false positives, fixed on 2026-12-13

Two verdicts of §2bis came from the tool, not from the files. Both are fixed, and
nine tests hold them
([`test-serve-required.py`](../hw/vendor/gaps/test-serve-required.py),
`python3 hw/vendor/gaps/test-serve-required.py`, 9 tests, `OK`).

### `composer@2.1::IComposer/vr`

The tool counted a binary as an implementation as soon as it held the package
name. Two vivo binaries hold it: `system_ext/bin/aee_aed` (crash log tool, which
copies the HAL names it collects) and `system/bin/surfaceflinger` (display
compositor, which calls `getHwComposer` as a **client**). Neither serves the HAL.

Rule now: the package name is not enough, the binary must also carry the
interface name and a method name (`getHwComposer` for `IComposer`, `getSensorList`
for `ISensorManager`, …). Two names stay excluded in all circumstances, reason in
the code: `aee_aed` and `surfaceflinger`. The verdict becomes **retirer**, and the
reason is right: the `vendor` declares `2.4::IComposer/default`, never `/vr`.

Tests: `test_package_name_alone_is_not_a_client` (name only → remove),
`test_interface_without_a_method_is_not_a_client` (package + interface → not a
server), `test_a_real_client_carries_the_method` (all three → serve),
`test_crash_log_that_only_names_the_package_is_not_a_client` (aee_aed excluded),
`test_the_display_compositor_is_a_client_not_a_server` (surfaceflinger excluded),
`test_the_vendor_instance_is_still_the_reason_to_remove`.

### `hidl.token@1.0::ITokenManager/default`

The manifest offer was read before all the rest and won, while the vivo
`hwservicemanager` says: "Not registering android.hidl.token service because it
is no longer supported".

Rule now: an explicit refusal of a binary comes before the offer. A HAL declared
but refused at run time is removed like a useless HAL, with the risk named
(`lib64/libmedia_omx.so` links it). The verdict becomes **retirer**, proof
`system_ext/bin/hwservicemanager refuse explicitement ce service`.

Tests: `test_refusal_beats_the_manifest_offer` (offer + refusal → remove),
`test_without_the_refusal_the_offer_still_serves` (same offer, no refusal →
serve).

### What does not change

`hidl.manager@1.0` stays **remplacer 1.2**: that is what the boot list asks, even
if the AOSP rule makes the rewrite useless (§9.11).
`test_manager_keeps_the_version_rewrite` pins it.

### Next: the boot list

The output above is in
[`hw/vendor/gaps/boot-services.tsv`](../hw/vendor/gaps/boot-services.tsv), and
[`apply-gaps.sh`](../hw/vendor/gaps/apply-gaps.sh) applies it to a tree or reads
the image. Detail, guarantees and limit:
[`VENDOR-BOOT-SERVICES.md`](VENDOR-BOOT-SERVICES.md).

## 9. What stays broken, even after the fix

1. **The 85 entries of §3.** The `vendor` does not declare them. The fix of §7
   does not create them: it only makes the `vendor` side less demanding. If a
   strict check runs one day, that direction fails, not the other.
2. **The Samsung HAL replaced.** The Lineage `vendor` ships `rild` (AIDL v2),
   `android.hardware.camera.provider-service.samsung`,
   `android.hardware.biometrics.fingerprint-service.samsung`,
   `android.hardware.composer.hwc3-service.slsi`, AOSP audio and AIDL fingerprint
   v4. Not the Samsung services of Android 11. All the vivo framework expects
   from a Samsung `vendor` (extensions `vendor.samsung.*`, Samsung `sepolicy`,
   `ro.vendor.*`) is replaced by Lineage. The port must target a system that
   accepts an AOSP layer.
3. **`ro.board.api_level`.** The Lineage `vendor` sets it to `202604` (measured in
   `build.prop`), but `ro.vendor.api_level` stays absent. An Android 17 system
   reads it to decide compatibilities; without it, it falls back on
   `ro.board.api_level`.
4. **`odm`.** No Android 17 `odm`. Leaving the Android 11 `odm` in place is the
   least risky choice, and it is what the zip of `hw/vendor/` does.
5. **The VINTF check itself.** On the vivo system, whether a strict check runs at
   boot is unknown (vivo may have added its own). The fix covers that case; it
   proves nothing.
6. **The boot.** Nothing here replaces a try on the phone.
7. **The vivo system.** Its manifests and 396 binaries are read (§2bis, §8ter).
   Unread: its compatibility matrices, and the binaries whose LZ4 blocks do not
   decode (§9.10). An "absent" verdict rests on the manifests and the decoded
   binaries, not on the whole `/system/bin`.
8. **`hidl.allocator` and `hidl.token`.** The allocator is no longer a removal:
   vivo declares it (§2bis), the risk falls. The token stays refused by vivo
   itself, and the `vendor` links it (`lib64/libmedia_omx.so`). What is not proven
   is what a client does at run time; the measure stops at the files.
9. **`composer@2.1/vr`.** The removal is proven harmless for the `vr` instance,
   not for the display in general. Display depends on AIDL `hwc3` v3 and on
   `composer@2.4/default`, two paths not tested here.
10. **Three reading limits, named.** (a) The vivo matrices
    (`compatibility_matrix.{7,8,202404,202504,202604,device}.xml`) are not
    decoded: EROFS block compression with indexes compacted on 2 bytes, which the
    reader of those tests could not undo. They do not serve the verdict, which
    uses the manifests only. (b) 213 files of the `vendor` and part of
    `/system/bin` have "shifted" LZ4 blocks the reader did not undo; the tool
    counts them absent while they exist. (c) The vivo `/system/lib64` libraries
    for those interfaces are known by name only
    (`android.hidl.allocator@1.0.so`, `android.hidl.token@1.0.so`,
    `android.hidl.memory@1.0.so`, `android.hardware.graphics.composer@2.1.so` to
    `@2.4.so`), not by content.
11. **`hidl.manager`: the tool writes 1.2.** AOSP wants an offer `@1.2` to cover a
    requirement `@1.0`. `vintf_matrix.satisfies` reads the range only when the
    matrix writes `1.0-1.2`; on `1.0` alone it concludes a rewrite. The action is
    useless but harmless: the matrix would ask 1.2, which vivo serves. Not fixed
    here, so the figures of §1, §3 and §8 do not change.

## 10. Reproducing

Extraction really used on 2026-12-13 (Linux, no root):

```sh
curl -L -o lineage.zip https://mirrorbits.lineageos.org/full/x1s/20261211/lineage-24.0-20261211-nightly-x1s-signed.zip
sha256sum lineage.zip        # e2ad35f2…465480, identique au §0
unzip -o lineage.zip vendor.new.dat.br vendor.transfer.list system.new.dat.br system.transfer.list system_ext.new.dat.br system_ext.transfer.list
python3 -c 'import brotli,sys; open(sys.argv[2],"wb").write(brotli.decompress(open(sys.argv[1],"rb").read()))' vendor.new.dat.br vendor.new.dat
python3 sdat2img.py vendor.transfer.list vendor.new.dat vendor.img
sha256sum vendor.img         # 6c2103a1…95246a, identique au §0
fsck.erofs --extract=work/vendor/root vendor.img        # erofs-utils 1.7.1, deb extrait sans root
debugfs -R "rdump /system/etc/vintf root/etc/vintf" system.img   # ext4, lecture seule
debugfs -R "cat /system/etc/vintf/manifest.xml" system.img
debugfs -R "cat /bin/hwservicemanager" system_ext.img > hwservicemanager
```

`hwservicemanager` is not in `system.img`: `/system/bin/hwservicemanager` is a
link to `/system/system_ext/bin/hwservicemanager`. `system_ext.img` is needed to
read the binary that decides `hidl.manager` and `hidl.token`.

On the vivo side, the OTA is read by ranges and by blocks, without the 13 GB:

```sh
# 1. l'en-tête et le manifeste du payload (36 444 o), pour connaître les
#    opérations et leurs plages
curl -r 61-36504 -o payload-hdr.bin '<lien OTA vivo>'

# 2. une seule opération, quand un fichier tombe dedans
curl -r <61+36444+offset>-<…+longueur-1> -o op.bin '<lien OTA vivo>'
zstd -d -c op.bin > op.raw          # l'opération est REPLACE_ZSTD (type 14)

# 3. les images reconstruites se lisent directement avec l'outil
python3 hw/vendor/gaps/serve-required.py \
    --system-img work/system.img --system-img work/system_ext.img \
    --vendor-img work/vendor/vendor.img --check
```

Blocks are EROFS blocks of 4 096 B. Files are either in clear (`layout 2`, inline
data) or compressed by LZ4 blocks (`layout 3`). Measures of 2026-12-13: 35
operations, 882 723 429 B out of 12 971 539 606 (6.8 %), that is 0.88 GiB with the
header and a 64 MiB probe. A run in image mode on the three images takes 51 s.

The first-boot configuration applies without measure:

```sh
bash hw/vendor/gaps/apply-gaps.sh --check  --tree <vendor extrait>
bash hw/vendor/gaps/apply-gaps.sh --apply  --tree <vendor extrait>
bash hw/vendor/gaps/apply-gaps.sh --revert --tree <vendor extrait>
bash hw/vendor/gaps/apply-gaps.sh --check  --vendor-img vendor.img \
    --system-img system.img --system-img system_ext.img
```

Then:

```sh
bash hw/vendor/fetch-vendor.sh                    # vendor.img, 253 Mo, vérifié
# extraire l'image (EROFS) puis :
python3 hw/vendor/gaps/vintf_matrix.py \
    --device-matrix        <extrait>/etc/vintf/compatibility_matrix.xml \
    --device-manifest      <extrait>/etc/vintf/manifest.xml \
    --framework-manifest   <système>/etc/vintf/manifest.xml \
    --framework-matrix     <système>/etc/vintf/compatibility_matrix.7.xml \
    --vendor-root          <extrait> --device-level 7 \
    --alias android.hardware.radio=rild \
    --alias vendor.samsung.hardware.radio=sehradiomanager \
    --alias android.hardware.radio.sap=rild \
    --alias android.hardware.graphics.composer3=android.hardware.composer.hwc3-service.slsi \
    --alias android.hardware.media.c2=samsung.hardware.media.c2-service \
    --json rapport.json --check
```

To rebuild `vendor.img` after the fix, `mkfs.erofs` is needed (`erofs-utils`
1.9.4):

```sh
mkfs.erofs -zlz4hc,12 --mount-point=/vendor \
    --file-contexts=<extrait>/etc/selinux/vendor_file_contexts \
    vendor-fixed.img <extrait>
```

The size obtained must stay below 1 072 431 104 B, the room the `super` table gives
to `vendor`. The fix adds a few bytes only.

## 10. Our pair: vivo Android 17 system and factory `x1s` vendor

What decides the port is not the VINTF level, it is the list of HAL that the
system binaries call: vivo `PD2609` system (Android 17) and factory `x1s` vendor
(Android 11, `target-level` 4, VNDK 30) that `ci/build15.sh` ships.

### 10.1 The 18 HAL that count

Vendor source: `VENDOR-LEVEL.md` §2 and §3. System source: `HAL-HIDL-ET-AIDL.md`
§2, which reads matrix 7 line by line, and the measures in `/system/lib64`,
`service-wifi.jar` and `libbluetooth_jni.so`.

| HAL | `x1s` vendor | HIDL adapter in the vivo image | Verdict |
|---|---|---|---|
| `graphics.allocator` | HIDL 2.0 | yes, chosen on the mapper version (`AFFICHAGE-HIDL.md` §3.2) | good |
| `graphics.composer` | HIDL 2.3 | yes, `HidlComposerHal.cpp` kept | good |
| `graphics.mapper` | HIDL 2.1 passthrough | yes, `Gralloc2Mapper` | good |
| `audio` | HIDL 6.0 | yes at level 7 (`HAL-HIDL-ET-AIDL.md` §2) | good at level 7, absent from the 202604 matrix |
| `power` | AIDL `IPower` | — (AIDL already) | good |
| `keymaster` 4.0 | HIDL 4.0 | yes, `keystore2` via `km_compat` (`FINGERPRINT.md` §1) | good |
| `gatekeeper` 1.0 | HIDL 1.0 | yes, matrix level 7 `:242-244` | good |
| `sensors` 2.0 | HIDL 2.0 | yes, matrix `:632-635` | good |
| `bluetooth` 1.0 | HIDL 1.0 | yes, 54 strings `HIDL::IBluetoothHci` | good |
| `wifi` 1.4 | HIDL 1.4 | yes, classes `WifiHalHidlImpl` | good, subject to the supplicant |
| `drm` 1.3 | HIDL 1.3 | yes, matrix `:223-225` | good |
| `camera.provider` 2.6 | HIDL 2.6 | yes, matrix `:176-178` | good on the HAL side, vivo app lost |
| `fingerprint` 2.1 | HIDL 2.1 | yes, matrix level 7 | HAL reachable, vivo TA absent from the Exynos TEE |
| `neuralnetworks` 1.3 | HIDL 1.3 | unknown | not decided at boot |
| `media.c2` 1.0 | HIDL 1.0 | unknown, the system has AIDL `software` too | not decided at boot |
| `vibrator` | AIDL `IVibrator`, HIDL 2.2 | partial: `IVibratorManager` absent | simple vibration probable, manager absent |
| `health` 2.0/2.1 | HIDL 2.0 and 2.1 | **no**, matrix `:315-321` AIDL only | **lost: battery gauge** |
| `radio` `IRadio` 1.5 | HIDL 1.5 + 1.2 | **no**, matrix `:506-560` AIDL, only `ISap` stays HIDL | **lost: mobile data and calls** |

(Illustration: two entries of that table, the display and the radio.)

### 10.2 What is proven, what is assumed

- **Proven by the files**: 13 of the 18 HAL have a HIDL path accepted by matrix 7,
  or an AIDL path served already by the vendor (`power`). `gatekeeper`, `sensors`,
  `bluetooth`, `wifi`, `drm`, `audio`, `camera` and `keymaster`.
- **Proven by the files**: two HAL have no HIDL client in the system, `health` and
  `radio`. The battery gauge and the mobile data have no counterpart.
- **Assumed**: that the vivo system applies matrix 7 line by line. Its own matrix
  was not extracted (`HAL-HIDL-ET-AIDL.md` §8).
- **Decidable only at boot**: `neuralnetworks`, `media.c2`, the Wi-Fi HIDL
  supplicant against the vivo one, and `IVibratorManager`.

### 10.3 The verdict

On 18 critical HAL: **13 reachable**, **2 lost** (`health`, `radio`), **1 partial**
(`vibrator`), **2 not decided** (`neuralnetworks`, `media.c2`). Chance of reaching
the home screen with that vendor: **40 to 50 %**. If the system reaches the
screen: display and touch probable, Wi-Fi probable, Bluetooth probable, sound
probable, vivo camera lost, fingerprint unlikely, screen lock to check, **no
mobile data**, battery gauge absent.

Those two numbers are a reading of files, not a measure on a phone. The next step
is a boot: `lshal`, `logcat` filtered on `init`, `vold`, `keystore2` and
`system_server`, then the three points of `DIAGNOSTIC-PREMIER-BOOT.md` §0bis.
