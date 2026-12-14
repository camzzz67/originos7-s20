# The `vendor`: what blocks, what replaces it

The port keeps the Samsung `vendor` to run the vivo Android 17 system. This
document measures that `vendor`, says what Android 17 requires, gives the
possible sources, compares the paths and recommends one.

Everything below was measured on 2026-12-12 by extracting the images. The
measurements refer to the files of this document.

This document decides: it compares the sources and recommends one path. The raw
values, line by line, are in [`VENDOR-LEVEL.md`](VENDOR-LEVEL.md) (sections 0
to 5). Where the two documents repeat each other, the numbers are the same: they
come from the same images.

## 1. The current `vendor`, measured

Source: `OriginOS7-base-x1s.zip` of the `base-v1.0.0` release (938 658 219
bytes), which contains `vendor.img` and `odm.img` in clear.

```sh
unzip -o OriginOS7-base-x1s.zip vendor.img odm.img -d work/current
# vendor.img 1 072 431 104 bytes, sha256 1c08aef3...8c321a2
# odm.img       540 672 bytes, sha256 3036ebe2...3c8fdad
work/local/usr/bin/fsck.erofs --extract=work/x/current-vendor work/current/vendor.img
```

Both images are EROFS (LZ4, 4 KiB blocks).

| Value | Current `vendor` (ArtisanROM Aether 4.0.2) |
|---|---|
| `ro.vendor.build.version.sdk` | **30** |
| `ro.vendor.build.version.release` | 11 |
| `ro.vendor.build.id` | `RP1A.200720.012` |
| `ro.vendor.build.version.incremental` | `G981BXXSNHYB1` |
| `ro.vendor.build.fingerprint` | `samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys` |
| `ro.vendor.build.security_patch` | 2025-03-01 |
| `ro.vendor.build.date` | `Thu Feb 27 09:56:40 KST 2025` |
| VINTF manifest | `<manifest version="2.0" type="device" target-level="4">` |
| `ro.vndk.version` | **30** |
| `lib/vndk` | present |
| `<hal>` entries (manifest alone / with fragments) | 48 / 92 |
| Samsung APEX in `vendor/apex` | 5 (authfw, face, fingerprint, camera unihal, wifi broadcom) |
| partition size | 1 072 431 104 bytes |

The diagnosis is therefore confirmed: **an Android 11 `vendor`, SDK 30,
target-level 4**, with VNDK 30. The security patch is recent (2025-03-01), but
the generation of the image is not.

`odm.img` (540 672 bytes, 10 files) holds only properties and a precompiled
Android 11 SELinux policy:

```
odm/etc/build.prop
odm/etc/selinux/precompiled_sepolicy
odm/etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256
...
```

## 2. What Android 17 requires

The VINTF level of each Android version is written in libvintf:

```cpp
// system/libvintf/include/vintf/Level.h, branch android17-release
O = 1, O_MR1 = 2, P = 3, Q = 4, R = 5,
S = 6, T = 7, U = 8,
V = 202404, B = 202504, C = 202604, D = 202704,
```

`T` = Android 13 = **7**. The framework repository of Android 17 ships the
following matrices:

```
# hardware/interfaces/compatibility_matrices/Android.bp, android17-release
SYSTEM_MATRIX_DEPS_A17 = [ 7, 8, 202404, 202504, 202604, device.xml ]
```

7 is therefore the oldest matrix shipped by the Android 17 framework, and the
level 4 matrix is no longer shipped. That does not mean a level 4 `vendor` does
not boot: `checkvintf` refuses the pair, and that check is not on the path of
`init`. The `y2s` reference boots with a level 4 `vendor`
(`REFERENCE-VENDOR-VINTF.md` section 6).

What `checkDeprecation()` does, in `system/libvintf/VintfObject.cpp`:

```cpp
// matrices whose level == deviceLevel
if (targetMatrices.empty()) {
    *error = "Cannot find framework matrix at FCM version " + to_string(deviceLevel) + ...
    return NAME_NOT_FOUND;
}
```

The check therefore fails with `Cannot find framework matrix at FCM version 4`.
It keeps only the matrices of the exact level, and the filling of a matrix with
no `level` attribute happens later, in `CompatibilityMatrix::combine()`
(`CompatibilityMatrix.cpp:348-352`): that is why the level 4 matrix of the port
must carry `level="4"`. The matrices of a level **higher** than the device are
added as optional (`addAllAsOptional`), which is why a level 7 `vendor` stays
valid on a 17 system.

A correction on VNDK, to stay exact: VNDK is deprecated since AOSP 15, but our
system is Android 17 and the VNDK APEX **30 to 34 are still shipped** for the
existing `vendor`s (`packages/modules/vndk/apex/Android.bp` on `main`). The
VNDK 30 of the current `vendor` is therefore not the first block. Level 4 is not
one either: the first measured block is the link of the HALs, which the VNDK 30
APEX handles (`VNDK-APEX.md`, preflight `C15`), then the interfaces that the
17 framework asks for and that this vendor does not serve.

## 3. Stock Android 13 source for SM-G980F

### What exists

| Item | Value |
|---|---|
| Build | `G980FXXSNHYB1` (CSC `G980FOXMNHYB1`, OXM multi-CSC, XEF included) |
| Version | One UI 5.1, Android 13, SDK 33 |
| Security patch | 2025-03-01 |
| Bootloader | bit `N` (23), no going back |
| Announced size | 6.9 GB (SamFW); 7 412 218 216 bytes (archive.org) |

Links:

| Host | Link | Constraint |
|---|---|---|
| archive.org (third-party mirror, same build) | <https://archive.org/download/fwatlas-samsung-sm-g980f-g980fxxsnhyb1/SM-G980F_G980FXXSNHYB1_G980FOXMNHYB1.zip> | no account, HTTP Range, resume with `-C -` |
| SamFW | <https://samfw.com/firmware/SM-G980F/XEF/G980FXXSNHYB1> | link generated on click, valid 2 h |
| SamFrew | <https://samfrew.com/download/Galaxy__S20__/bh3j/XEF/G980FXXSNHYB1/G980FOXMNHYB1> | captcha, no resume |
| SamMobile | <https://www.sammobile.com/samsung/galaxy-s20/firmware/SM-G980F/XEF/download/G980FXXSNHYB1/1913349/> | account required |
| Samsung FUS | `samloader-rs` / Bifrost | tool, no direct link |

Metadata read on archive.org on 2026-12-12
(`https://archive.org/metadata/fwatlas-samsung-sm-g980f-g980fxxsnhyb1`), not
copied from a forum:

```
SM-G980F_G980FXXSNHYB1_G980FOXMNHYB1.zip  7412218216  md5 6e77df8acde092389c5489f82a98338d
                                                      sha1 f81ae5f8a600b1c40ebae50cb913401271e9084f
6 fichiers dans le zip
```

### AP structure: the `vendor` is not a file

List of the entries of the AP tar of this build:

```
boot.img.lz4  recovery.img.lz4  dtbo.img.lz4  super.img.lz4 (5,5 Go)
userdata.img.lz4  vbmeta.img.lz4  vbmeta_samsung.img.lz4
dqmdbg.img.lz4  misc.bin.lz4  meta-data/fota.zip
```

There is **neither `vendor.img.lz4` nor `odm.img.lz4`**: on this phone with
dynamic partitions, `vendor` and `odm` are logical partitions inside
`super.img.lz4`.

### Exact procedure, on a machine with 15 GB free

```sh
# 1. download (7.4 GB, resume possible)
curl -L -C - -O https://archive.org/download/fwatlas-samsung-sm-g980f-g980fxxsnhyb1/SM-G980F_G980FXXSNHYB1_G980FOXMNHYB1.zip
sha1sum SM-G980F_G980FXXSNHYB1_G980FOXMNHYB1.zip   # f81ae5f8a600b1c40ebae50cb913401271e9084f

# 2. open the zip, read the five tars
unzip SM-G980F_G980FXXSNHYB1_G980FOXMNHYB1.zip
tar -tvf AP_G980FXXSNHYB1_G980FXXSNHYB1_MQB93107064_REV01_user_low_ship_MULTI_CERT_meta_OS13.tar.md5

# 3. take super.img out
tar -xf AP_G980FXXSNHYB1_..._meta_OS13.tar.md5 super.img.lz4
lz4 -d super.img.lz4 super.img
file super.img                      # "sparse" -> simg2img, otherwise raw
simg2img super.img super.raw        # only if the file is sparse

# 4. take the two logical partitions out
lpunpack --partition=vendor super.raw out/
lpunpack --partition=odm    super.raw out/
```

Static `lpmake`/`lpunpack`: `Rprop/aosp15_partition_tools` (see
[docs/SOURCES.md](SOURCES.md)). `lz4`: `lz4` package. `simg2img`:
`android-sdk-libsparse-utils`.

### What to measure right after extraction

```sh
ls -l out/vendor.img out/odm.img
sha256sum out/vendor.img out/odm.img
dump.erofs out/vendor.img | head            # or fsck.erofs --extract=dir
grep -a -o 'target-level="[0-9]*"' out/vendor.img
grep -a -o 'ro.vendor.build.version.sdk=[0-9]*' out/vendor.img
```

Two numbers decide:

1. `target-level` must be **7** (`ro.vendor.build.version.sdk=33`).
2. the size of `vendor.img` must stay **≤ 1 072 431 104 bytes**, the room the
   `super` table of the ROM gives to `vendor`. Above that, a new `super` table is
   needed, so the whole ROM has to be rebuilt.

### Why it is not downloaded here

7.4 GB for two images, and no way to check the `vendor` without extracting the
whole 5.5 GB `super`. The archive.org mirror answers, but a read test in HTTP
Range on its central index took more than 3 minutes. The procedure above is
therefore the clean path on a local machine.

## 4. LineageOS 24.0 `x1s` source: obtained and measured

LineageOS 24.0 (Android 17) is the current official version for `x1s`, and it
boots on this phone with the stock Android 13 firmware.

| Item | Value |
|---|---|
| File | `lineage-24.0-20261211-nightly-x1s-signed.zip` |
| Size | 1 222 111 228 bytes |
| SHA256 | `e2ad35f2f789182b351649c0c3b017ef1c65eb2a5d485fd66f16749b02465480` |
| URL | <https://mirrorbits.lineageos.org/full/x1s/20261211/lineage-24.0-20261211-nightly-x1s-signed.zip> |
| `vendor` in the zip | `vendor.new.dat.br` 171 582 813 bytes + `vendor.transfer.list` |

Extraction (script [`hw/vendor/fetch-vendor.sh`](../hw/vendor/fetch-vendor.sh)):

```sh
bash hw/vendor/fetch-vendor.sh
# brotli -d vendor.new.dat.br -> vendor.new.dat
# sdat2img vendor.transfer.list vendor.new.dat vendor.img
```

Measured result:

| Value | LineageOS 24.0 `vendor` |
|---|---|
| size | **253 452 288 bytes** |
| SHA256 | `6c2103a13647cba3166ba19744908745ea0db5bb876f116261b48d653195246a` |
| `ro.vendor.build.version.sdk` | **37** (release 17) |
| `ro.vendor.build.id` | `CP2A.260605.016` |
| VINTF manifest | `<manifest version="9.0" type="device" target-level="7">` |
| `ro.vndk.version` | absent (no `lib/vndk` directory) |
| `<hal>` entries (manifest alone / with fragments) | 13 / 61 |
| `odm` | a 28 KB directory in `vendor/odm`, no partition |
| `super` table of the build | `system`, `vendor`, `product`, `system_ext` (no `odm`) |

Metadata read in `META-INF/com/android/metadata` of the zip:

```
post-build=samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys
post-build-incremental=68fb09925d
post-sdk-level=37
post-security-patch-level=2026-12-01
ota-type=BLOCK
pre-device=x1s
```

Both `vendor` images come from the same Samsung `x1s` blobs, but the LineageOS
one is built for Android 17.

## 5. Honest comparison

| Criterion | Stock Android 13 | LineageOS 24.0 | Current (Android 11) |
|---|---|---|---|
| `target-level` | 7 | 7 | **4** |
| Generation | Android 13 | **Android 17** | Android 11 |
| 17 framework matrix | 7 = the oldest accepted | 7 = the oldest accepted | **none** |
| `vendor` size | unknown, often > 1.1 GB | **253 MB, fits everywhere** | 1 072 431 104 |
| matching `odm` | yes (partition) | no (directory in `vendor`) | yes (Android 11) |
| download | 7.4 GB | 1.2 GB | already there |
| Samsung HALs | complete (APEX included) | AOSP + `x1s` blobs, 61 entries | complete |

Points that count, including against the recommended solution:

- **The LineageOS device matrix requires system HALs.**
  `vendor/etc/vintf/compatibility_matrix.xml` (version 9.0) declares as
  **required**: `android.frameworks.displayservice`,
  `android.frameworks.schedulerservice`, `android.frameworks.sensorservice`,
  `android.hardware.graphics.composer`, `android.hidl.allocator`,
  `android.hidl.manager`, `android.hidl.memory`, `android.hidl.token`,
  `android.system.wifi.keystore`. These framework HIDL HALs are gone from recent
  systems: if the vivo 17 system does not serve them, the check fails the other
  way round. The ArtisanROM matrix marks them all `optional`, precisely.
  Consequence: with the LineageOS `vendor`, expect to replace
  `vendor/etc/vintf/compatibility_matrix.xml` with a version where those entries
  are `optional`, so expect to rebuild `vendor.img` with `mkfs.erofs`.
- **SELinux.** The LineageOS `vendor` carries a precompiled policy tied to *its*
  system policy (`precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` =
  `ff3041d3…e51ad`). The vivo system has other hashes. The precompiled policy of
  the `vendor` will therefore not be loaded as it is. The current `vendor` does
  not even have a precompiled policy: it provides only `vendor_sepolicy.cil`.
  That is a separate piece of work, whatever the source.
- **`odm`.** No reliable Android 17 source for the partition `odm`. The current
  `odm` holds only a precompiled Android 11 policy; writing it next to a 17
  `vendor` makes no sense. Leaving `odm` in place is the least risky choice, and
  it is what the zip described below does.
- **Stock Android 13 `vendor`.** It is the cleanest answer on the VINTF side
  (7 is exactly the smallest shipped matrix, and Samsung matrices usually mark
  the old framework HALs as `optional`). But its size is unknown, its download
  is 7.4 GB, and it stays one generation 13 behind the 17 system: no interface
  was updated for 17.

## 6. Recommendation

**Take the `vendor` of LineageOS 24.0 `x1s` as the hardware layer of the port.**
It is the only source obtained and measured that ticks the three hard boxes:
target-level 7, same generation as Android 17, and 253 MB that fit in the
existing `super` table (1 072 431 104 bytes for `vendor`).

The stock Android 13 `vendor` stays the **documented fallback**, not the first
choice: it needs 7.4 GB, its size may exceed the room available (and would force
a new `super` table), and it brings an Android 13 layer into a 17 system.

The work order:

1. Flash `OriginOS7-vendor-x1s.zip` (section 7) over the current base.
2. Read `logcat` and `dmesg`. If VINTF names `android.frameworks.*` or
   `android.hidl.*`, replace the device matrix with an `optional` version and
   rebuild `vendor.img` (`mkfs.erofs -zlz4hc,12 --mount-point=/vendor
   --file-contexts=…`).
3. If the LineageOS `vendor` does not boot, extract the stock Android 13
   `vendor` (section 3), measure its size, and test it only if it fits in
   1 072 431 104 bytes.
4. Go back at any time with `OriginOS7-base-x1s.zip` (release `base-v1.0.0`).

## 7. The replacement zip

[`hw/vendor/`](../hw/vendor/README.md) builds `OriginOS7-vendor-x1s.zip`.

| Item | Value |
|---|---|
| Writes | `vendor` **alone** by default (no verified Android 17 `odm`) |
| Writes if provided | `odm`, when `work/vendor/odm.img` is present and checked |
| Never writes | `boot`, `dtbo`, `super`, GPT table, bootloader, recovery, `vbmeta`, modem, EFS |
| Checks | model `SM-G980F`/`SM-G981B` + `x1s`, SHA256 and size of the images, real size of the partitions before the first write, read-back after the write |
| Backup | current `vendor` into `/sdcard/OriginOS7-backup/` if the room allows it |

```sh
bash hw/vendor/fetch-vendor.sh
bash hw/vendor/build-vendor-zip.sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-vendor-x1s.zip
sh hw/vendor/selftest.sh out/OriginOS7-vendor-x1s.zip
```

Result measured on 2026-12-12:

| Item | Value |
|---|---|
| File | `out/OriginOS7-vendor-x1s.zip` |
| Size | 194 916 615 bytes |
| SHA256 | `b52520df39b43eb0450badb84196e337b87d92471d77419b8fa38edc4d6f4d3a` |
| Audit | `VERDICT: PASS`, 24 checks, 0 warning |
| Selftest | 15 / 15 (wrong model, missing image, damaged image, partition too small, full installation, audit) |

The zip is not in the repository: `.gitignore` refuses `*.zip` and `*.img`. It
rebuilds identically (`build-vendor-zip.sh` fixes the dates) and is published
as a release asset, for example
`gh release upload vendor-v1.0.0 out/OriginOS7-vendor-x1s.zip`.

`audit-zip.sh` recognises this package as a **vendor package**: it requires
`vendor.img`, `check-vendor.sh`, the two `META-INF` files, `images.sha256` and
`FLASH-INFO.txt`, refuses the presence of `boot.img`, `dtbo.img`, `super.img`,
`check-base.sh` and `check-super.sh`, and allows writes to `vendor` and `odm`
only.

## 8. What is not verified

- The LineageOS `vendor` and a stock Android 13 `vendor` have no measurement on
  a phone. The zip is checked, not flashed.
- The size of the stock Android 13 `vendor` is not known: it decides whether
  that path is possible.
- The matrix of the vivo 17 system is not known: the system is not downloaded
  here. So it cannot be said whether the HALs required by the LineageOS matrix
  exist on the system side.
- The SELinux behaviour of the two precompiled policies is not measured.
