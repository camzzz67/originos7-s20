# Fingerprint on the x1s port: what exists, and whether it can work

Measured on 2026-12-14 from the two images that will run on the phone: the
factory `vendor` of the `x1s` and the vivo OriginOS 7 system. Every number
below comes from a file that was read here, not from a ROM sheet.

The short answer is in section 6. Read section 7 before you plan any work.

## 1. What was measured, and how

| Image | Bytes | SHA-256 |
|---|---:|---|
| `OriginOS7-base-x1s.zip` (release `base-v1.0.0`) | 938 658 370 | `6e8dd54c7eb9ad2e8906f0b5829e42f892f9a88b6303f0485e917f305b249f22` |
| `vendor.img` from that zip | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` |
| `odm.img` from that zip | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` |
| vivo `system.img` (OTA `PD2609`, 2026-09-19) | 9 803 005 952 | `63764f191d1fa43021f262375019478eb30da596ebadb94cf8b3bb05dbad62d3` |
| vivo `system_ext.img` | 357 175 296 | `5b60383b102257b080bb2acabd0ca552ac8b0452489351912fa512950337f902` |
| vivo `product.img` | 398 643 200 | `a27190ef81d845c4f196c59241950530cfaa16f8b91b0aca138449415098617c` |

The vivo images come from the OTA payload, rebuilt by HTTP ranges with
`work/vivo-stream.py`. All 293 operations of `system` matched their SHA-256 in
the payload manifest, and the image hash is the one the manifest declares, so
the bytes are vivo's.

The system identifies itself as
`vivo/PD2609/PD2609:17/CP2A.260605.016/260919185055:user/release-keys`,
SDK 37, Android 17.

Both images are EROFS. They were read in place with `dump.erofs` 1.8.6, no
root, no loop mount, no extraction:

```sh
sh hw/fingerprint/measure.sh --vendor work/base/vendor.img \
                             --system work/vivo/system.img
```

`measure.sh` prints every path, size, mode, owner and SHA-256 below, and opens
each service's `NEEDED` list against both images. It writes nothing.

## 2. The vendor of the x1s: what it offers

### 2.1 VINTF declaration

`/etc/vintf/manifest.xml`, 17 795 bytes, SHA-256
`73e17976374463e007219e36d98c1e8466abdf8f746aecf39f977bff61a425bb`.
The 35 fragments in `/etc/vintf/manifest/` do not mention the sensor.

```xml
<hal format="hidl">
    <name>android.hardware.biometrics.fingerprint</name>
    <transport>hwbinder</transport>
    <version>2.1</version>
    <interface>
        <name>IBiometricsFingerprint</name>
        <instance>default</instance>
    </interface>
    <fqname>@2.1::IBiometricsFingerprint/default</fqname>
</hal>
```

and the Samsung extension, at lines 291-300:

```xml
<hal format="hidl">
    <name>vendor.samsung.hardware.biometrics.fingerprint</name>
    <transport>hwbinder</transport>
    <version>3.0</version>
    <interface>
        <name>ISehBiometricsFingerprint</name>
        <instance>default</instance>
    </interface>
    <fqname>@3.0::ISehBiometricsFingerprint/default</fqname>
</hal>
```

So the vendor serves **HIDL 2.1**, plus a Samsung HIDL 3.0 extension. It
declares **no AIDL fingerprint HAL**: `IFingerprint/default` appears nowhere in
the vendor, in any version.

### 2.2 Files

| Path in the vendor | Bytes | Mode | Owner | SHA-256 |
|---|---:|---|---|---|
| `/bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service` | 27 192 | 0755 | 0:2000 | `da741abe250218c2e127a2d76f1d596a86f5fc5b9bc149b1169458c1e74cdb70` |
| `/lib64/vendor.samsung.hardware.biometrics.fingerprint@3.0.so` | 99 000 | 0644 | 0:0 | `213f0cc502ec8ad80f309cafcabf94eb21569d9ff753bb4fc4f3f2467262ecf2` |
| `/lib64/libbauthserver.so` | 497 912 | 0644 | 0:0 | `cc8f25f896a89f313a59f0c2b73fa543ba8cc188f8a50d4df93b15051d9da5e5` |
| `/lib64/libbauthtzcommon.so` | 36 616 | 0644 | 0:0 | `aba6fc5d833e24bca1bd4f46e27219445fe54f9d2765d73963e44eb2db00d78b` |
| `/lib64/hw/fingerprint.default.so` | 11 680 | 0644 | 0:0 | `00c10b18a0e2daa4dfc00c0ead105537dc084515f2ac2f9dfce43dfc30008b27` |
| `/lib/hw/fingerprint.default.so` | 5 716 | 0644 | 0:0 | `80d71903a064ace8877bcea4a8e6b38969594bb0059fb2323a0b075726c3c578` |
| `/etc/init/vendor.samsung.hardware.biometrics.fingerprint@3.0-service.rc` | 335 | 0644 | 0:0 | `540a3c78b3c4b78e03fa608f357c101ef06af595fe41f604ffc9beca0828e14e` |
| `/etc/init/fingerprint_common.rc` | 1 588 | 0644 | 0:0 | `99f4907ee47f486ecb19f117f901cb12aa2e31bc48fb1daff9cf07250e43dca9` |
| `/etc/init/init.fingerprint.rc` | 1 588 | 0644 | 0:0 | `99f4907ee47f486ecb19f117f901cb12aa2e31bc48fb1daff9cf07250e43dca9` |

`init.fingerprint.rc` and `fingerprint_common.rc` are the same file, byte for
byte. There is **no** `/etc/permissions` file for the sensor in the vendor.

The service is a 64-bit AArch64 ELF (`DYN`, stripped, BuildID
`abc7a8e1edd2ae6a3a485f787ac6249a`). Its `NEEDED` list:

```
libcutils.so
liblog.so
libhidlbase.so
libhardware.so
libutils.so
android.hardware.biometrics.fingerprint@2.1.so
vendor.samsung.hardware.biometrics.fingerprint@3.0.so
libc++.so
libc.so
libm.so
libdl.so
```

Ten of the eleven are in the vendor or in the vivo system. The eleventh,
`android.hardware.biometrics.fingerprint@2.1.so`, is in neither: it is the one
missing file, and `hw/fingerprint/fetch.sh` now supplies it.

### 2.3 Init, node, SELinux

```sh
service vendor.fps_hal /vendor/bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service
    class late_start
    user system
    group system input
```

`fingerprint_common.rc` sets the node on boot:

```sh
on boot
    chmod 0660 /dev/esfp0
    chown system system /dev/esfp0
```

`libbauthserver.so` opens `/dev/esfp0`, `/dev/goodix_fp`, `/dev/qbt2000_fd`,
`/dev/qbt2000_ipc` and `/dev/vfsspi`; `/dev/esfp0` is the Exynos sensor of this
phone.

Labels and rules, read in the vendor policy:

```
vendor_file_contexts:89   /(vendor|system/vendor)/bin/hw/vendor\.samsung\.hardware\.biometrics\.fingerprint@3\.0-service  u:object_r:hal_fingerprint_default_exec:s0
vendor_file_contexts:272  /dev/esfp[0-9]  u:object_r:fp_sensor_device:s0
vendor_hwservice_contexts vendor.samsung.hardware.biometrics.fingerprint::ISehBiometricsFingerprint  u:object_r:hal_fingerprint_hwservice:s0
cil: (allow hal_fingerprint_default fp_sensor_device (chr_file (ioctl read write getattr lock append map open watch watch_reads)))
cil: (allow hal_fingerprint_default tee_device_30_0 (chr_file (ioctl read write getattr lock append map open watch watch_reads)))
```

The service is allowed to open the sensor node and the TEE. Nothing has to be
added on the vendor side.

## 3. The vivo system: what the framework asks for

### 3.1 No fingerprint file at all in `/system`

`/system/lib64` has 1 254 entries. **Zero** of them match `fingerprint` or
`biometric`. Same in `/system/lib`, `/system/bin`, `/system/framework`,
`/system/etc/permissions`, and in `system_ext` and `product`. There is no
`android.hardware.biometrics.fingerprint@*.so`, no `-V3-ndk.so`, no
`fingerprintd`, no vivo fingerprint jar, and no permission XML that declares
the `android.hardware.fingerprint` feature.

The HIDL runtime itself is present, which is what the vendor HAL needs:

| File | Bytes |
|---|---:|
| `/system/lib64/libhidlbase.so` | 710 992 |
| `/system/lib64/libhwbinder.so` | 35 336 |
| `/system/lib64/libhidltransport.so` | 35 336 |
| `/system/lib64/libutils.so` | 168 816 |
| `/system/lib64/libcutils.so` | 118 744 |
| `/system/lib64/liblog.so` | 137 720 |
| `/system/lib64/libhardware.so` | 35 680 |
| `/system/lib64/libc++.so` | 1 152 760 |
| `/system_ext/bin/hwservicemanager` | 136 760 |

### 3.2 The compatibility matrices

Six matrices ship in `/system/etc/vintf`. This is what the framework says it
needs, version by version:

| File | Fingerprint entry |
|---|---|
| `compatibility_matrix.7.xml` | HIDL `2.1-3` `IBiometricsFingerprint/default` **and** AIDL `2` `IFingerprint/default` |
| `compatibility_matrix.8.xml` | AIDL `3` `IFingerprint/default` and `/virtual` |
| `compatibility_matrix.202404.xml` | AIDL `3-4`, `/default` and `/virtual` |
| `compatibility_matrix.202504.xml` | AIDL `3-5`, `/default` and `/virtual` |
| `compatibility_matrix.202604.xml` | AIDL `3-5`, `/default` and `/virtual` |
| `compatibility_matrix.device.xml` | AIDL `3` `IFingerprint/default`, plus vivo HIDL `3.1` and `3.0` `IBiometricsFingerprintExt/default` |

Two facts follow.

1. The framework still accepts the HIDL HAL: level 7 asks for `2.1-3`, and the
   vendor serves `2.1`.
2. Vivo's own device is an **AIDL v3** device: its device matrix requires
   `IFingerprint/default` v3, and its vendor also serves a vivo HIDL 3.1
   extension. The HIDL 2.1 entry in the level 7 matrix is the compatibility
   path for older devices, not the path vivo uses.

A missing AIDL entry does not stop the boot: `init` of this generation does not
link `libvintf`, and no VINTF check runs at boot (measured in
[`VENDOR-GAPS.md`](VENDOR-GAPS.md) section 6). The matrices matter for what the
framework *looks for*, not for a boot gate.

### 3.3 The framework code

`/system/framework/services.jar`, 38 433 461 bytes, SHA-256
`92b124462bc0a177dda7e87ebcb400d2d87f64688b4a0efeb1ca1f48f05cf57a`, four dex
files. Strings read in the dex:

| String | Count |
|---|---:|
| `HidlToAidlSensorAdapter` | 25 |
| `HidlToAidlSessionAdapter` | 7 |
| `HidlToAidlCallbackConverter` | 3 |
| `android/hardware/biometrics/fingerprint/V2_1/IBiometricsFingerprint` | 4 |
| `android/hardware/biometrics/fingerprint/V2_3/IBiometricsFingerprint` | 3 |
| `android/hardware/biometrics/fingerprint/V2_2/IBiometricsFingerprintClientCallback` | 3 |
| `android/hardware/biometrics/fingerprint/IFingerprint` | 4 |
| `VivoFingerprintProvider`, `VivoFingerprintService`, `IVivoFingerprintProvider` | 1 to 3 each |

So the framework carries **both** clients: the HIDL 2.1/2.2/2.3 classes with
the AOSP adapters that wrap a HIDL HAL into the AIDL shape, and the AIDL
`IFingerprint` classes. It also carries a vivo layer of its own.

### 3.4 The sensor configuration

`/system/framework/framework-res.apk`, 52 435 373 bytes, SHA-256
`0292f1c51e89c8cf633f90f365053165ada08703ba4475fd8e3fa76e63b1b6a2`:

```json
{"resource": "array/config_biometric_sensors", "found": true,
 "id": "0x01070035", "values": ["0:2:15", "1:8:4095"]}
```

`0:2:15` is sensor 0, modality 2 (fingerprint), strength 15. The array
`config_fingerprintAidlInstances` is **absent** from this APK.

`config_biometric_sensors` is the array `AuthService` reads to register HIDL
sensors; the AIDL instances come from `FingerprintService.getDeclaredInstances()`
instead. Both paths exist in AOSP 17, and the HIDL one is still supported: the
interface file `biometrics/fingerprint/2.3/IBiometricsFingerprint.hal` is still
in the `android17-release` branch, marked "new use is strongly discouraged".

## 4. The one missing file

`android.hardware.biometrics.fingerprint@2.1.so`, 190 984 bytes, SHA-256
`f5be5187cf0bc821f2742cdde42d53975d2894f1c438c47745c85ba4ce3c4225`, ELF64
AArch64, `SONAME` exact, four `getService` symbols. It is the AOSP interface
library, taken from the LineageOS 18.1 GSI of 2024-01-21 and checked byte for
byte by `hw/fingerprint/fetch.sh`.

Its own dependencies are all in the vivo system: `libhidlbase`, `liblog`,
`libutils`, `libcutils`, `libc++`, `libc`, `libm`, `libdl`. So adding this one
file closes the link table of the Samsung service:

| `NEEDED` of the service | In the vendor | In vivo `/system/lib64` |
|---|---|---|
| `libcutils`, `liblog`, `libhidlbase`, `libhardware`, `libutils`, `libc++`, `libc`, `libm`, `libdl` | no | yes |
| `vendor.samsung.hardware.biometrics.fingerprint@3.0.so` | yes | no |
| `android.hardware.biometrics.fingerprint@2.1.so` | no | **no, until it is added** |

## 5. What is proven, and what is not

**Proven by the files.**

- The vendor serves HIDL 2.1 `IBiometricsFingerprint/default` and a Samsung
  HIDL 3.0 extension. It serves no AIDL fingerprint HAL.
- The vendor service, its `.rc`, its SELinux labels and rules, and the sensor
  node `/dev/esfp0` are all in place.
- The vivo framework carries the HIDL 2.1/2.2/2.3 client classes and the AOSP
  adapters that turn a HIDL HAL into the AIDL shape it now uses internally.
- The vivo system has the HIDL runtime (`libhidlbase`, `hwservicemanager`) but
  no fingerprint library at all, and no AIDL fingerprint service to talk to.
- The framework's level 7 matrix accepts HIDL `2.1-3`; the vendor offers 2.1.
- The sensor resource already contains `0:2:15`; no overlay is needed.
- Exactly one library is missing from the link table, and it is now available.

**Hypothesis, not proven.**

- That the framework registers the HIDL sensor at runtime. AOSP's
  `FingerprintService.getDeclaredInstances()` always adds a `virtual` AIDL
  instance, so the AIDL list is never empty even on a HIDL-only device. AOSP
  adds the HIDL sensors as well, but a fork can differ, and vivo's own
  `VivoFingerprintProvider` layer sits on top. Only logcat can settle this.
- That the vivo framework does not require its own
  `vendor.vivo.hardware.biometrics.fingerprint` 3.1 service. The device matrix
  names it; the framework jar does not call it by name.
- That `/dev/esfp0` exists under the port kernel and `dtbo`. The vendor expects
  it; the kernel is ArtisanROM's.

**Not tested at all.** No S20 has booted this port. Nothing here is a
statement about a running phone.

## 6. Verdict

**Unknown, leaning yes.** The fingerprint can work on this port, and the
evidence is stronger than a guess: the vendor speaks the version the framework
still accepts, the sensor resource is already set, SELinux already allows the
node, and the only missing link is one AOSP library that is now fetched and
verified.

What keeps it at "unknown" is one thing only: whether the vivo framework
actually registers the HIDL sensor. That is a runtime decision inside a signed
jar. It cannot be read from strings, and it cannot be settled without the
phone.

The AIDL HAL that vivo's own device uses is **not** the answer here: the
Samsung vendor has none, and writing one is a large job (section 7).

## 7. If the AIDL HAL is needed: is an adapter realistic?

An adapter would be a native service that implements
`android.hardware.biometrics.fingerprint.IFingerprint` v3 and forwards to the
Samsung HIDL 2.1 HAL. It is possible, and it is expensive.

| Part | Work |
|---|---|
| AIDL v3 surface | `getSensorProps`, `createSession`, `enroll`, `authenticate`, `detectInteraction`, `enumerateEnrollments`, `getEnrollmentTotalTimeEstimate`, `revokeChallenge`, `onPointerDown`, `onPointerUp`, `ISession` callbacks |
| Mapping to HIDL 2.1 | `preEnroll`, `enroll`, `postEnroll`, `authenticate`, `setActiveGroup`, `enumerate`, `remove`, `cancel`, `getAuthenticatorId` |
| Token conversion | HIDL delivers a 69-byte `uint8_t[69]`; AIDL wants a `HardwareAuthToken` message. Every field must be filled from the real token, never invented |
| Session and lockout | AIDL v3 is session based, HIDL is not. The adapter must hold the state the framework expects |
| Build | AIDL v3 headers, `libbinder_ndk`, built for an Android 11 vendor. Binder NDK exists there, so it links |
| Integration | a new `.rc`, a SELinux domain, a VINTF manifest entry, and a `vendor` image rebuild |

Cost: about 2 000 to 3 000 lines of C++, three to six weeks of careful work,
and a high chance of subtle failures in enrollment and lockout. It also
duplicates what AOSP already does in Java: `HidlToAidlSensorAdapter` is in the
vivo jar, 25 references.

So the honest order is:

1. Flash the port with the one library added, and read logcat. If the framework
   registers the HIDL sensor, the job is done and no adapter is needed.
2. If it does not, the cheaper fix is on the framework side, not the vendor
   side: the project already patches `services.jar` with
   [`hw/framework-patch/`](../hw/framework-patch/README.md). Forcing the HIDL
   branch there is a much smaller change than a native AIDL service, but it is
   a real code patch in a signed vivo jar, not a one-line edit.
3. Only if both fail is the AIDL adapter worth its cost.

## 8. What to test on the phone

After the first boot, with `adb`:

```sh
# 1. the library is in place
adb shell ls -l /system/lib64/android.hardware.biometrics.fingerprint@2.1.so

# 2. the vendor service registered its interface
adb shell lshal | grep -i fingerprint
#    expected: android.hardware.biometrics.fingerprint@2.1::IBiometricsFingerprint/default

# 3. the service is alive, or why it died
adb shell ps -A | grep fps_hal
adb logcat -b all -d | grep -iE 'fps_hal|fingerprint|HidlToAidl|No sensors'

# 4. what the framework registered
adb shell dumpsys biometric
#    "No sensors found" means the framework ignored the HIDL sensor
```

The failure signature to look for is `No sensors found` in `dumpsys biometric`
while `lshal` shows the interface: that is the case where section 7 applies.

## 9. Reproduce

```sh
# the vendor and the odm, from the release
curl -L -o work/base/base.zip \
  https://github.com/camzzz67/originos7-s20/releases/download/base-v1.0.0/OriginOS7-base-x1s.zip
unzip -o -q work/base/base.zip vendor.img odm.img -d work/base

# the vivo system, by HTTP ranges, without the 13 GB payload
OTA_URL='<the vivo OTA link>' python3 work/vivo-stream.py --part system --out work/vivo

# the inventory
sh hw/fingerprint/measure.sh --vendor work/base/vendor.img --system work/vivo/system.img

# the missing library
sh hw/fingerprint/fetch.sh out/
```

`dump.erofs` must be 1.8 or later: `--ls`, `--cat` and `--path` are what the
script uses. `erofs-utils` 1.5, the version in Debian bookworm, cannot read a
file by path.

## 10. The S20+ reference port (`y2s`): what it brings

The question was whether the reference port of the S20+ can be used for the
fingerprint. It was read on 2026-12-14, by HTTP ranges, without downloading the
whole package.

### 10.1 The package

`OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip`, from
`pixeldrain.com/api/file/Ue82KWZf`, 5 920 663 078 bytes, ZIP64, 98 entries.
Every entry is stored, not deflated, so a range read reaches any byte of any
image.

| Entry | Bytes |
|---|---:|
| `images/boot.img` | 61 865 984 |
| `images/vendor.img.gz` | 909 534 871 |
| `images/system.img.gz` | 4 486 410 610 |
| `extras/apks/` (9 APKs: Play Store, Firefox, OpenCamera, Fossify, BBKWeather, VivoGallery, BBKCalculator) | 381 000 000 approx. |
| `extras/libs/` (BBKWeather, VivoGallery) | 250 000 000 approx. |
| `META-INF/com/google/android/update-binary` | 3 588 |
| `META-INF/com/google/android/updater-script` | 45 |

There is **no** fingerprint file at the zip level: no library, no `.rc`, no
patch, no note. The installer (`update-binary`, a shell script) writes
`boot.img`, `vendor.img` and `system.img` to their partitions, then stages
`extras/` in `/data` for a first-boot install. It says nothing about the
fingerprint.

### 10.2 The vendor of the port

`images/vendor.img.gz` was decompressed in one range read: 1 054 269 440 bytes,
EROFS. The fingerprint files it holds:

| Path | Bytes | SHA-256 |
|---|---:|---|
| `/bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service` | 27 192 | `da741abe…4cdb70` |
| `/lib64/vendor.samsung.hardware.biometrics.fingerprint@3.0.so` | 99 000 | `213f0cc5…62ecf2` |
| `/lib64/hw/fingerprint.default.so` | 11 680 | `00c10b18…008b27` |
| `/apex/com.samsung.android.biometrics.fingerprint.signed.apex` | 322 291 | `6c7128a5…6c4150` |
| `/etc/init/vendor.samsung.hardware.biometrics.fingerprint@3.0-service.rc` | 335 | `540a3c78…28e14e` |
| `/etc/init/fingerprint_common.rc`, `/etc/init/init.fingerprint.rc` | 1 588 each | `99f4907e…43dca9` |

**These are the same files as ours, byte for byte.** The service, the Samsung
3.0 library, the shim and the APEX have the same SHA-256 as the `x1s` vendor in
section 2.2. The manifest declares the same HIDL `2.1` and Samsung `3.0`
entries. The APEX is a 322 291-byte stub whose payload is 270 336 bytes; ours is
identical.

The vendor of the port holds **no** `android.hardware.biometrics.fingerprint@2.1.so`
anywhere. Its service has the same eleven `NEEDED` entries as ours, the missing
library included.

### 10.3 The system of the port

`images/system.img.gz` is 4.48 GB compressed. It was not downloaded: the stream
was decompressed and searched as it arrived, and nothing was written to disk.
The names found in the decompressed stream:

| Name | Occurrences |
|---|---:|
| `android.hardware.biometrics.fingerprint@2.1.so` | 11 |
| `android.hardware.biometrics.fingerprint@2.2.so` | 5 |
| `vendor.vivo.hardware.biometrics.fingerprint` | 22 |

So the port **does** ship the 2.1 library in its system image, and a 2.2 one
next to it. That is the difference with our build: the vivo system we use has
none of them (section 3.1).

What this scan does **not** prove: the path of the file, its size and its
SHA-256. The image is 9 to 10 GB once decompressed, and the machine that read
it had 6.9 GB free, so the file could not be extracted. The name count is
consistent with one directory entry plus references from binaries, but that is
an inference, not a measurement.

### 10.4 What the port brings us

**Nothing new, and one confirmation.**

- The vendor side is identical. There is no AIDL adapter, no framework patch, no
  SELinux rule, no extra `.rc` that we do not already have.
- The library it ships is the AOSP interface library, the same one
  `hw/fingerprint/fetch.sh` fetches and pins. The port adds it to `system/lib64`,
  which is exactly what `hw/fingerprint/install-lib.sh` does in our build.
- The port also ships a 2.2 library. Our service does not need it: its `NEEDED`
  list names 2.1 only. It is not worth adding.
- The port makes **no claim** about the fingerprint. The installer does not
  mention it, and the page that describes the port
  ([`REFERENCE-PORT-S20PLUS.md`](REFERENCE-PORT-S20PLUS.md)) does not mention it
  either. So the port is not evidence that the fingerprint works on this
  vendor; it is evidence that a working port of the same family puts the same
  library in the same place.

That last point is the useful one. It raises the confidence of the plan in
section 6 without changing it: the missing file is the right file, and
`system/lib64` is the right place. The runtime question of section 5 stays
open, and only the phone can answer it.

## 11. Decision tree, once the phone has booted

Run `sh tools/device/fingerprint-check.sh` from the PC, with the phone booted
and `adb` authorised. It pushes `hw/fingerprint/probe.sh` to the phone, runs it,
pulls the report to `runs/fingerprint-<date>/report.txt`, and prints one
`VERDICT` line. The probe collects five blocks on the phone: the library in
`/system/lib64`, the properties, `dumpsys`, `lshal` and `logcat`. The wrapper
reads the library block and takes the expected size and sha256 from
`hw/fingerprint/lib64.sha256`, the same file the build checks use. Change the
pin there, in one place only.

This table is the only code table of the check: the script header, the runbook
and this section say the same thing.

| Code | Meaning | First action |
|---|---|---|
| 0 | the sensor is registered and the framework answers for it | test enrollment on the phone, section 8 |
| 1 | the library is absent from `/system/lib64`, or it is not the pinned file | check the zip and the build step: `verify/check-lib.sh` |
| 2 | the library is in place, the vendor service is not registered | read the service process, logcat and dmesg |
| 3 | the service is registered, but the framework reports no sensor | framework side: sections 7 and 5 |
| 4 | the check could not run | fix the PC, the cable or the phone state, then run again |

### Code 4 — the check did not run

Nothing about the phone was read, or the report never arrived. Look at the
message:

- `unknown option`: the script takes only `--serial`, `--out` and `--help`.
- `adb is not on PATH`: install Android platform-tools.
- `no device answers adb`: start the phone, connect the cable, check the
  authorisation prompt on the phone screen.
- `the phone is in 'recovery', not in Android`: the check needs a booted
  system. Run `hw/fingerprint/probe.sh` directly when Android does not boot.
- `cannot push`, `did not run`, `cannot pull`: the probe or the transfer failed.
  Read the message, check the free space in `/sdcard`, and run again.
- `missing` or `no pin`: `hw/fingerprint/probe.sh` or
  `hw/fingerprint/lib64.sha256` was not read. Run the script from a full
  checkout.

Next action: fix the cause, run again. Do not read a code 4 as a result about
the fingerprint.

### Code 1 — the library is absent or different

Cause: the zip does not carry the file, or carries another copy. The most
likely reason is a build that did not run `hw/fingerprint/install-lib.sh` before
`ci/build9.sh`, or a zip built before that step existed.

Next action:

1. On the PC, in the tree: `sh hw/fingerprint/verify/check-lib.sh --tree out`.
2. In the image on the phone: `adb shell ls -l /system/lib64/android.hardware.biometrics.fingerprint@2.1.so`.
3. Rebuild with the step of PR #5, or put the file in the tree with
   `sh hw/fingerprint/install-lib.sh --tree <tree> --apply` and repack.

No SELinux rule and no code can fix this code: the service cannot link without
the file.

### Code 2 — the service is not registered

The library is in place, so the file is not the problem. The service
`vendor.fps_hal` either did not start or died before it registered.

Next action, in this order:

1. `adb shell ps -A | grep fps_hal` — is the process alive?
2. `adb shell logcat -b crash -d` and `adb shell logcat -b all -d | grep -iE 'fps_hal|fingerprint|linker|HIDL_FETCH'`.
3. Check the init script is in the image:
   `adb shell ls -l /vendor/etc/init/vendor.samsung.hardware.biometrics.fingerprint@3.0-service.rc`.
4. Check the node and the TEE: `adb shell ls -l /dev/esfp0`, and the lines
   `avc: denied` in `dmesg`.

What to look for, and what to add:

- `avc: denied` for `hal_fingerprint_default` on `fp_sensor_device` or on
  `tee_device_30_0`: the vendor rules of section 2.3 already cover both. If the
  denial names another type, add the exact rule to
  `hw/fingerprint/sepolicy/fingerprint_vendor.te`, along the lines of
  `allow hal_fingerprint_default <type>:chr_file { open read write ioctl getattr map };`,
  and only for the type the denial names.
- `avc: denied` for `system_server` on `hal_fingerprint_hwservice` or
  `hal_fingerprint`: add `hal_client_domain(system_server, hal_fingerprint)` to
  the same `.te` file. That rule is for the client side, not the HAL side.
- `cannot locate symbol` or `library ... not found` in logcat: a second missing
  library. Run `adb shell ` and `readelf -d` on the service, then add the name
  to `hw/fingerprint/verify/check-needed.sh` and to the tree.
- `HIDL_FETCH` or `service not found`: the manifest entry does not match. Check
  `adb shell cat /vendor/etc/vintf/manifest.xml` for the HIDL `2.1` block of
  section 2.1.

### Code 3 — the service is registered, no sensor

This is the case the whole project was waiting for. The HAL runs and is
visible to `lshal`, and the framework still reports no sensor.

Next action, in this order:

1. Confirm the registration and the interface name:
   `adb shell lshal | grep -i fingerprint`. Expected:
   `android.hardware.biometrics.fingerprint@2.1::IBiometricsFingerprint/default`.
2. Read the `dumpsys` block of the report: `No sensors found`, or a sensor
   line. `adb shell dumpsys biometric` gives the wider view of all modalities.
3. Read the framework's own lines:
   `adb shell logcat -b all -d | grep -iE 'FingerprintService|SensorConfigurations|AuthService|HidlToAidl|No sensors'`.
4. Check the two inputs the framework reads, both measured in section 3:
   - the array `config_biometric_sensors` in
     `/system/framework/framework-res.apk` (contains `0:2:15`);
   - the AIDL instance list: `adb shell dumpsys fingerprint | grep -i -A3 instance`.
5. Check the matrix the framework uses:
   `adb shell cat /system/etc/vintf/compatibility_matrix.7.xml | grep -i -A4 biometrics.fingerprint`.

What it means:

- If `dumpsys fingerprint` or `dumpsys biometric` prints `No sensors found`
  while `lshal` shows the interface, the vivo framework does not register the
  HIDL sensor. No SELinux rule changes that: the decision is inside
  `services.jar`.
- The next step is then the framework side, not the vendor side: see section 7,
  step 2. A patch of `services.jar` with `hw/framework-patch/` that forces the
  HIDL branch is the smallest change.
- Write the native AIDL adapter only if that patch fails. The symptom that
  justifies it is exactly this code 3 with `lshal` green and
  `HidlToAidlSensorAdapter` absent from logcat.

### Code 0 — the sensor is registered and answers

Nothing to fix on the HAL side. Continue with the phone steps of section 8:
Settings, Security, Fingerprint, enroll, then lock and unlock. Send the output
of `dumpsys biometric`, `dumpsys fingerprint`, `lshal` and the logcat lines
back to the project.

### What this tree does not promise

A code is a measurement at one moment. Code 1 and code 2 have a clear fix
path. Code 3 is the open question of section 5: it means the library and the
HAL are fine, and the answer belongs to the framework. No step above is a
guarantee that the fingerprint will work.
