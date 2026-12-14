## 8bis. `serve-required.py` on the real images

Same real files, same day. The `vendor.img` was downloaded and listed again:
253 452 288 B, sha256 `6c2103a1…95246a`, identical to §0. The system is the
LineageOS 24.0 Android 17 of the same zip. Real output, not retouched:

```
exit 3
entrees 9, requises 9 - 4 servir, 5 retirer
A CHANGER 5 entree(s) : 5 retiree(s), 0 remplacee(s)
```

The full table, line by line with proof and risk, is in §2bis. The four `servir`
lines (`sensorservice`, `hidl.manager`, `hidl.memory`, `wifi.keystore`) are the
complete output of the tool, not a summary.

`--apply` on the real matrix:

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

The same file, with the old tool, read only:

```
$ python3 hw/vendor/gaps/fix-vendor-matrix.py --matrix … --framework-manifest … --check
BLOCKING 6
exit 3
```

The two tools do not say the same thing, and that is the point: the old one
counts `hidl.manager` as missing (it reads the manifests only), the new one sees
it served in the binary and keeps it. On the other five, they agree: there is
nothing to serve.

That run dates from before the fixes of §8quater. Since then, on that pair too,
`composer@2.1::IComposer/vr` would go from `servir` to `retirer`: the binary in
question is the same `surfaceflinger`. It is not measured again here.

## 8ter. `serve-required.py` on the real pair, by the tool and by the images

Two runs on the same pair: LineageOS 24.0 `vendor` (`vendor.img`) and vivo system
extracted to a tree first, then read directly in the images.

Real output, vivo tree (manifests read in `/system/etc/vintf` and `/etc/vintf`,
396 binaries scanned), **not retouched**, after the two fixes of 2026-12-13
(§8quater):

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

The command, without prior extraction:

```sh
python3 hw/vendor/gaps/serve-required.py \
    --matrix           work/vendor/root/etc/vintf/compatibility_matrix.xml \
    --device-manifest  work/vendor/root/etc/vintf/manifest.xml \
    --framework-manifest work/vivo/framework/system/etc/vintf/manifest.xml \
    --framework-manifest work/vivo/framework/etc/vintf/manifest.xml \
    --framework-root   work/vivo/framework \
    --vendor-root      work/vendor/root --check
```

And the same thing **reading the images**, without extracting 9.8 GB:

```sh
python3 hw/vendor/gaps/serve-required.py \
    --system-img work/system.img --system-img work/system_ext.img \
    --vendor-img work/vendor/vendor.img --check
```

Real output of the second command: the same table, to the byte (`diff` empty),
code 3, in 51 s on 9.8 GB + 0.36 GB + 0.25 GB of images. `--matrix`,
`--device-manifest` and `--framework-manifest` are not given: the tool reads them
in the images.

Two false positives of the previous version, fixed and held by tests (§8quater):

- `composer@2.1::IComposer/vr` was judged `servir` because a binary held the
  string `android.hardware.graphics.composer`. Two binaries carry it:
  `system_ext/bin/aee_aed`, the vivo crash log tool, and
  `system/bin/surfaceflinger`, which calls `getHwComposer` as a client. Neither
  serves the HAL. A binary counts only if it also carries the interface name and
  the name of a method, and those two names are excluded explicitly, with the
  reason written in the code;
- `hidl.token` was judged `servir` because the vivo manifest declares it, while
  the vivo `hwservicemanager` refuses to register it. The refusal is now read
  before the offer: the manifest no longer saves a HAL that the process which
  would register it refuses.

## 8quater. The two false positives, fixed on 2026-12-13

Two verdicts of §2bis came from the tool, not from the files. Both are fixed,
and nine tests hold them ([`test-serve-required.py`](../hw/vendor/gaps/test-serve-required.py),
`python3 hw/vendor/gaps/test-serve-required.py`, 9 tests, `OK`).

### `composer@2.1::IComposer/vr`

The tool counted a binary as an implementation as soon as it held the package
name. Two vivo binaries hold it: `system_ext/bin/aee_aed` (the crash log tool,
which copies the HAL names it collects) and `system/bin/surfaceflinger` (the
display compositor, which calls `getHwComposer` as a **client**). Neither serves
the HAL.

The rule is now: the package name is not enough. The binary must also carry the
interface name and the name of a method (`getHwComposer` for `IComposer`,
`getSensorList` for `ISensorManager`, …). Two names stay excluded in all
circumstances, with the reason written in the code: `aee_aed` and
`surfaceflinger`. The verdict becomes **retirer**, and the reason is the right
one: the `vendor` declares `2.4::IComposer/default`, never `/vr`.

Tests: `test_package_name_alone_is_not_a_client` (name only → remove),
`test_interface_without_a_method_is_not_a_client` (package + interface → not a
server), `test_a_real_client_carries_the_method` (all three → serve),
`test_crash_log_that_only_names_the_package_is_not_a_client` (aee_aed excluded),
`test_the_display_compositor_is_a_client_not_a_server` (surfaceflinger
excluded), `test_the_vendor_instance_is_still_the_reason_to_remove`.

### `hidl.token@1.0::ITokenManager/default`

The offer of the manifest was read before all the rest. It won, while the vivo
`hwservicemanager` says, in its own text: "Not registering android.hidl.token
service because it is no longer supported".

The rule is now: an explicit refusal of a binary comes before the offer. A HAL
declared but refused at run time is removed like a useless HAL, with the risk
named (`lib64/libmedia_omx.so` links it). The verdict becomes **retirer**, proof
`system_ext/bin/hwservicemanager refuse explicitement ce service`.

Tests: `test_refusal_beats_the_manifest_offer` (satisfying offer + refusal →
remove), `test_without_the_refusal_the_offer_still_serves` (guard: same offer, no
refusal → serve).

### What does not change

`hidl.manager@1.0` stays **remplacer 1.2**: it is what the boot list asks, even
if the AOSP rule makes that rewrite useless (§9.11). The test
`test_manager_keeps_the_version_rewrite` pins it.

### Next: the boot list

The output above is written in
[`hw/vendor/gaps/boot-services.tsv`](../hw/vendor/gaps/boot-services.tsv), and
[`apply-gaps.sh`](../hw/vendor/gaps/apply-gaps.sh) applies it to a tree or reads
the image. The detail, the guarantees and the limit are in
[`VENDOR-BOOT-SERVICES.md`](VENDOR-BOOT-SERVICES.md).

## 9. What stays broken, even after the fix

1. **The 85 entries of §3.** The `vendor` does not declare them. The fix of §7
   does not create them: it can only make the `vendor` side less demanding. If a
   strict check runs one day, it is that direction that will fail, not the other
   one.
2. **The Samsung HAL replaced.** The Lineage `vendor` ships `rild` (AIDL v2),
   `android.hardware.camera.provider-service.samsung`,
   `android.hardware.biometrics.fingerprint-service.samsung`,
   `android.hardware.composer.hwc3-service.slsi`, the AOSP audio and the AIDL
   fingerprint v4. They are not the Samsung services of Android 11. All that the
   vivo framework expects from a Samsung `vendor` (extensions
   `vendor.samsung.*`, Samsung `sepolicy`, Samsung `ro.vendor.*` properties) is
   replaced by Lineage. The port must therefore target a system that accepts an
   AOSP layer.
3. **`ro.board.api_level`.** The Lineage `vendor` sets it to `202604` (measured
   in `build.prop`), but the property `ro.vendor.api_level` stays absent. An
   Android 17 system reads it to decide compatibilities; without it, it falls
   back on `ro.board.api_level`.
4. **`odm`.** No Android 17 `odm`. Leaving the Android 11 `odm` in place is the
   least risky choice, and it is what the zip of `hw/vendor/` does.
5. **The VINTF check itself.** On the vivo system, whether a strict check is
   started at boot is not known (vivo may have added its own). The fix covers
   that case; it proves nothing.
6. **The boot.** Nothing in this document replaces a try on the phone.
7. **The vivo system.** Its manifests and 396 of its binaries are read (§2bis,
   §8ter). What stays unread: its compatibility matrices, and the binaries whose
   LZ4 blocks do not decode (§9.10). An "absent" verdict therefore rests on the
   manifests and on the set of decoded binaries, not on the whole of
   `/system/bin`.
8. **`hidl.allocator` and `hidl.token`.** The allocator is no longer a removal:
   vivo declares it (§2bis), the announced risk falls. The token stays refused by
   vivo itself, and the `vendor` links it (`lib64/libmedia_omx.so`). What is not
   proven is what a client does at run time; the measure stops at the files.
9. **`composer@2.1/vr`.** The removal is proven harmless for the `vr` instance,
   not for the display in general. The display depends on AIDL `hwc3` v3 and on
   `composer@2.4/default`, two paths that this document does not test.
10. **Three reading limits, named.** (a) The vivo matrices
    (`compatibility_matrix.{7,8,202404,202504,202604,device}.xml`) are not
    decoded: they are compressed in EROFS blocks with indexes compacted on
    2 bytes, and the reader of those tests could not undo them. They do not serve
    the verdict, which uses the manifests only. (b) 213 files of the `vendor` and
    part of `/system/bin` have LZ4 blocks "shifted" that the reader did not undo;
    they are counted absent by the tool, while they exist. (c) The libraries of
    the vivo `/system/lib64` for those interfaces are known by name only
    (`android.hidl.allocator@1.0.so`, `android.hidl.token@1.0.so`,
    `android.hidl.memory@1.0.so`, `android.hardware.graphics.composer@2.1.so` to
    `@2.4.so`), not by their content.
11. **`hidl.manager`: the tool writes 1.2.** The AOSP rule wants an offer `@1.2`
    to cover a requirement `@1.0`. `vintf_matrix.satisfies` reads the range only
    when the matrix writes `1.0-1.2`; on `1.0` alone, it concludes a rewrite. The
    action is useless but harmless: the matrix would then ask for 1.2, which
    vivo serves. It is not fixed here so as not to change the figures of §1, §3
    and §8.

## 10. Reproducing

Extraction really used on 2026-12-13 (Linux, without root):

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
link to `/system/system_ext/bin/hwservicemanager`. `system_ext.img` is therefore
needed to read the binary that decides `hidl.manager` and `hidl.token`.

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

The blocks are EROFS blocks of 4 096 B. The files are either in clear (`layout
2`, inline data) or compressed by LZ4 blocks (`layout 3`). Measures of
2026-12-13: 35 operations, 882 723 429 B out of 12 971 539 606 (6.8 %), that is
0.88 GiB with the header and a 64 MiB probe. A run in image mode on the three
images takes 51 s.

The configuration of the first boot, for its part, applies without measure:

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

The size obtained must stay below 1 072 431 104 B, the room that the `super`
table gives to `vendor`. The fix adds a few bytes only.

## 10. Our pair: vivo Android 17 system and factory `x1s` vendor

The question that decides the port is not the VINTF level, it is the list of HAL
that the system binaries call. What follows applies to our two images: the vivo
`PD2609` system (Android 17) and the factory vendor of the `x1s` (Android 11,
`target-level` 4, VNDK 30) that `ci/build15.sh` ships.

### 10.1 The 18 HAL that count

Vendor source: `VENDOR-LEVEL.md` §2 and §3. System source:
`HAL-HIDL-ET-AIDL.md` §2, which reads the AOSP level 7 matrix line by line, and
the measures in `/system/lib64`, `service-wifi.jar` and `libbluetooth_jni.so`.

| HAL | `x1s` vendor | HIDL adapter in the vivo image | Verdict |
|---|---|---|---|
| `graphics.allocator` | HIDL 2.0 | yes, chosen on the mapper version (`AFFICHAGE-HIDL.md` §3.2) | good |
| `graphics.composer` | HIDL 2.3 | yes, `HidlComposerHal.cpp` kept | good |
| `graphics.mapper` | HIDL 2.1 passthrough | yes, `Gralloc2Mapper` | good |
| `audio` | HIDL 6.0 | yes at level 7 (`HAL-HIDL-ET-AIDL.md` §2) | good at level 7, absent from the 202604 matrix |
| `power` | AIDL `IPower` | — (AIDL already) | good |
| `keymaster` 4.0 | HIDL 4.0 | yes, `keystore2` through `km_compat` (`FINGERPRINT.md` §1) | good |
| `gatekeeper` 1.0 | HIDL 1.0 | yes, matrix level 7 `:242-244` | good |
| `sensors` 2.0 | HIDL 2.0 | yes, matrix `:632-635` | good |
| `bluetooth` 1.0 | HIDL 1.0 | yes, 54 strings `HIDL::IBluetoothHci` | good |
| `wifi` 1.4 | HIDL 1.4 | yes, classes `WifiHalHidlImpl` | good, subject to the supplicant |
| `drm` 1.3 | HIDL 1.3 | yes, matrix `:223-225` | good |
| `camera.provider` 2.6 | HIDL 2.6 | yes, matrix `:176-178` | good on the HAL side, vivo app lost |
| `fingerprint` 2.1 | HIDL 2.1 | yes, matrix level 7 | HAL reachable, vivo TA absent from the Exynos TEE |
| `neuralnetworks` 1.3 | HIDL 1.3 | unknown | not decided at boot |
| `media.c2` 1.0 | HIDL 1.0 | unknown, the system has the AIDL `software` too | not decided at boot |
| `vibrator` | AIDL `IVibrator`, HIDL 2.2 | partial: `IVibratorManager` absent | simple vibration probable, manager absent |
| `health` 2.0/2.1 | HIDL 2.0 and 2.1 | **no**, matrix `:315-321` AIDL only | **lost: battery gauge** |
| `radio` `IRadio` 1.5 | HIDL 1.5 + 1.2 | **no**, matrix `:506-560` AIDL, only `ISap` stays HIDL | **lost: mobile data and calls** |

### 10.2 What is proven, what is assumed

- **Proven by the files**: 13 of the 18 HAL have a HIDL path accepted by the
  level 7 matrix, or an AIDL path served already by the vendor (`power`).
  `gatekeeper`, `sensors`, `bluetooth`, `wifi`, `drm`, `audio`, `camera` and
  `keymaster` are in that case.
- **Proven by the files**: two HAL have no HIDL client in the system, `health`
  and `radio`. The battery gauge and the mobile data therefore have no
  counterpart.
- **Assumed**: that the vivo system applies the AOSP level 7 matrix line by
  line. Its own matrix was not extracted (`HAL-HIDL-ET-AIDL.md` §8).
- **Decidable only at boot**: `neuralnetworks`, `media.c2`, the Wi-Fi HIDL
  supplicant against the vivo one, and `IVibratorManager`.

### 10.3 The verdict

On 18 critical HAL: **13 reachable**, **2 lost** (`health`, `radio`), **1
partial** (`vibrator`), **2 not decided** (`neuralnetworks`, `media.c2`).

- Chance of reaching the home screen with that vendor: **40 to 50 %**.
- If the system reaches the screen: display and touch probable, Wi-Fi probable,
  Bluetooth probable, sound probable, vivo camera lost, fingerprint unlikely,
  screen lock to check, **no mobile data**, battery gauge absent.

Those two numbers are a reading of files, not a measure on a phone. The next step
is a boot: `lshal`, `logcat` filtered on `init`, `vold`, `keystore2` and
`system_server`, then the three points of `DIAGNOSTIC-PREMIER-BOOT.md` §0bis.
