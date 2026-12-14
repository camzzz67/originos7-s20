# The VNDK APEX: the file, its place, its link

The factory `vendor` of the `x1s` declares `<vendor-ndk><version>30</version></vendor-ndk>`
in `vendor/etc/vintf/manifest.xml`, and its `/default.prop` carries
`ro.vndk.version=30`. Its 48 HAL are built against VNDK 30. Without
`com.android.vndk.v30`, none of them links, and the screen itself depends on the
composer of the `vendor`.

## 0. The conclusion, in three lines

1. **`com.android.vndk.v30.apex` is needed** in `/system/apex`, exact name, and a
   manifest **without** a `vndkVersion` field: measured, the file of the reference
   does not have it (§7), and `ro.vndk.version=30` is in place already.
2. **We have** the file, identified: 114 761 728 B, sha256
   `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b`,
   manifest `com.android.vndk.v30` version 1, signed by a self-signed "Android"
   certificate.
3. **So yes, it is feasible**, on one condition: the build downloads it itself
   with the pinned hash and stops if it does not match (§9). No binary enters the
   repository.

**Firm conclusion (§12.4): the APEX placed in `/system/apex` before packing is
enough, because `apexd` always mounts before `linkerconfig` generates its file,
and because nothing else — neither the `linker.config.pb` of vivo nor an absent
`ld.config` — can turn the `vndk` namespace off.**

## 1. `base-v1.0.0`: measured, no VNDK

Asset `OriginOS7-base-x1s.zip` of release `base-v1.0.0`, 938 658 219 B. Central
directory read: 9 entries, not one more.

| Entry | Bytes |
|---|---|
| `boot.img` | 67 108 864 |
| `dtbo.img` | 8 388 608 |
| `vendor.img` | 1 072 431 104 |
| `odm.img` | 540 672 |
| `check-base.sh` / `images.sha256` / `FLASH-INFO.txt` | 2 138 / 340 / 998 |
| `META-INF/com/google/android/update-binary` / `updater-script` | 7 523 / 412 |

No `system.img`, no `super.img`, not one `*.apex`. `FLASH-INFO.txt`: "This zip
writes FOUR partitions and nothing else". `images.sha256` gives again `vendor.img`
`1c08aef3b437…48c321a2` and `odm.img` `3036ebe2d526…3c8fdad`.

## 2. `vendor.img` and `odm.img` of the original `x1s`

- `odm.img`: whole content listed, `etc/` only (`NOTICE.xml.gz`, `build.prop`,
  `fs_config_dirs`, `fs_config_files`, `group`, `passwd`, `selinux/`). No APEX,
  no `apex/`.
- `vendor.img`: only `/etc/vintf`, `/etc/selinux`, `/build.prop`, `/default.prop`
  were read. The image was not kept, so the absence of `vendor/apex/` is not
  proven.

## 3. The vivo system has none

Its 36 APEX of `/system/apex` are `adbd`, `adservices`, `apex.cts.shim`,
`appsearch`, `art`, `bt`, `configinfrastructure`, `conscrypt`, `crashrecovery`,
`devicelock`, `extservices`, `healthfitness`, `i18n`, `ipsec`, `media`,
`media.swcodec`, `mediaprovider`, `neuralnetworks`, `npumanager`,
`ondevicepersonalization`, `os.statsd`, `permission`, `profiling`, `resolv`,
`rkpd`, `runtime`, `scheduling`, `sdkext`, `telephonycore`, `tethering`,
`tzdata`, `uprobestats`, `uwb`, `virt`, `webapp`, `wifi`. No `vndk`.

## 4. Is a preinstalled APEX acceptable? Yes

Yes, and without a key store. The trust key of a preinstalled APEX is the one it
carries itself:

- `apex_file_repository.cpp:456-474` (`GetPublicKey`): if the name is known, it
  returns `return it->second.GetBundledPublicKey();`; otherwise
  `No preinstalled apex found for package`.
- `apex_file_repository.cpp:144-156`: the store is built by scanning the
  partitions; only the same name with two different keys is fatal —
  `LOG(FATAL) << "Public key of apex package " … "has unexpectedly changed"`.
- `apexd.cpp:443-445`: "for APEXes in immutable partitions, we don't need to
  mount them on dm-verity … However, note that we don't skip verification to
  ensure that APEXes are correctly signed." Only the dm-verity mount is skipped.

The two remaining conditions are in the file: the name, which `apexd.cpp:178-181`
builds as `"com.android.vndk.v" + ro.vndk.version`, and the absence of
`vndkVersion` on a partition that is neither `Vendor`, nor `Odm`, nor `Product`
(`VerifyVndkVersion`, `apexd.cpp:635-663`).

The vivo system does not keep those keys elsewhere: `/system/etc/security` =
`cacerts`, `cotacerts.zip`, `fsverity`, `otacerts.zip`; `/system/etc/apexd` =
`empty_erofs.img` alone. Nothing is missing, the mechanism does not need it.

## 5. What it costs without the VNDK

Without `com.android.vndk.v30`, the 48 HAL of the `vendor` do not link. What
follows comes from the manifest of the `vendor` and from the VNDK rule, not from
a device.

**Will not work:**

| Piece of the `vendor` | What falls |
|---|---|
| `android.hardware.graphics.composer@2.3` | no composer → SurfaceFlinger has no screen to drive, nothing shows |
| `android.hardware.audio@6.0` (+ effects) | no sound, no microphone |
| `camera.provider@2.6`, `camera.device@*` | no camera |
| sensors (`sensors@*`, `vendor.samsung.hardware.sensors`) | no rotation, no auto brightness, no pedometer |
| `wifi`, `bluetooth`, `gnss` | no wireless network, no location |
| radio, `telephony` (`vendor.samsung.hardware.radio*`) | no mobile network, no IMEI |
| `keymaster@4.0`, `gatekeeper` | no key store, no screen lock |
| `vibrator`, `lights`, `thermal`, `memtrack`, `power` | no haptic feedback, no backlight, no thermal management |
| `gralloc` / `allocator` | no graphics allocation, even in software |

**Can work anyway:** the kernel, first and second stage `init`, partition
mounting, SELinux (the policy compiles with `mapping/30.0.cil`, 1 534 334 B),
`apexd`, the APEX on the system side, `adbd` over USB, `logcat`, a shell,
`fastboot` and the recovery. `zygote` and `system_server` start, but their
services fall one by one.

## 6. The five APEX of the reference

Measured in `system.img` of the `y2s` reference (7 585 669 120 B, ext4),
extracted by `debugfs`, then erased.

| File | Bytes | SHA256 |
|---|---|---|
| `com.android.vndk.v30.apex` | 114 761 728 | `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b` |
| `com.android.vndk.v31.apex` | 41 906 176 | `ce99aef450485c9a4e92594a0d69790654879e06388857cb67e78cc286794635` |
| `com.android.vndk.v32.apex` | 42 008 576 | `dbe99c82afaecd4610c2fe731f27685a2d1bb19d74ed7970b9987eeddae0dec1` |
| `com.android.vndk.v33.apex` | 47 661 056 | `31ff4ae851793037f5f81bb253b3e6caf450fa68bd2395c95b4b41278ab7e455` |
| `com.android.vndk.v34.apex` | 42 319 872 | `dcfbe3a942dd63d6d98855936dcee4dbe4e89e8bb6801ea951526071aea94df6` |

**`v30` only serves that `vendor`.** `apexd.cpp:178-181` asks only for
`"com.android.vndk.v" + ro.vndk.version`, and the vendor declares 30.

## 7. The manifest of v30: no `vndkVersion`

`apex_manifest.pb` is 24 bytes, all included:

```
0a 14 63 6f 6d 2e 61 6e 64 72 6f 69 64 2e 76 6e 64 6b 2e 76 33 30 10 01
```

Decoded: field 1 (string, 20 B) = `com.android.vndk.v30`, field 2 (varint) = `1`.
**No other field: `vndkVersion` is absent.**

## 8. Signature: what we know, what we do not know

- v1 signature: `META-INF/CERT.RSA` (2 373 B), `CERT.SF` (779 B), `MANIFEST.MF`
  (644 B).
- Self-signed certificate, subject and issuer:
  `C=US, ST=California, L=Mountain View, O=Android, OU=Android, CN=com.android.vndk, emailAddress=android@android.com`.
- Embedded key `apex_pubkey`: 1 032 B, sha256
  `19d2131d80d4238098af9969233ab821199f0cfd059d817bc01c028ddf03e2f1`.

A preinstalled one is checked against its own key (§4): nothing to do. **I cannot
conclude** that it is exactly the AOSP key: no comparison with a published key,
and the v2/v3 signature of the archive was not checked.

## 9. Import: the file, its place, the command

### 9.1 Where the build puts it

`system/apex/com.android.vndk.v30.apex` in the system tree, or
`/system/apex/com.android.vndk.v30.apex` in `system.img`. Nothing else: no
`.sha256` next to it, no VINTF configuration. Room in `super`: 114 761 728 B.

### 9.2 Checks before placing it

1. size exactly 114 761 728 B;
2. sha256 exactly `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b`;
3. manifest: `com.android.vndk.v30`, version 1, **no** `vndkVersion`;
4. free margin of `super` above 114 761 728 B (`lpdump`).

### 9.3 Fetch at build time, without a binary in the repository

```
sh hw/vndk/fetch.sh out/
```

The script chains, and nothing else:

```sh
set -eu
ZIP=https://pixeldrain.com/api/file/Ue82KWZf
DATA=971401169            # premier octet de images/system.img.gz
CSIZE=4486410610
SHA=af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b
OUT=${1:-out}

python3 hw/vndk/pdl.py "$OUT/system.img.gz" "$ZIP" "$DATA" "$CSIZE"
gzip -dc "$OUT/system.img.gz" > "$OUT/system.img"
debugfs -R "dump /system/apex/com.android.vndk.v30.apex $OUT/com.android.vndk.v30.apex" \
        "$OUT/system.img"
echo "$SHA  $OUT/com.android.vndk.v30.apex" | sha256sum -c - || {
    echo "REFUSED: vndk v30 does not match the pinned sha256" >&2; exit 1; }
```

`pdl.py` downloads in chunks of 4 MiB, 8 connections, sparse file, state of the
finished chunks to resume. `fetch.sh` erases the two images on exit and returns
1 if the hash does not match.

### 9.4 What it costs, measured

| Step | Duration |
|---|---|
| 632 MiB at 33 MiB/s, then HTTP 403 (too many connections) | 20 s |
| the rest, 8 to 32 connections, ~2.5 MiB/s | 1 640 s |
| total, 4 486 410 610 B, 0 chunk missing | **1 660 s** |
| `gzip -dc` to 7 585 669 120 B | 63 s |
| `debugfs` on the five APEX | < 1 s |

The four minutes announced are not reached: the server limits after a peak.
Count half an hour.

## 10. Linking after mount: what v30 provides, and who looks for it where

### 10.1 What `v30` holds, measured

Payload `apex_payload.img`: 114 651 136 B, ext4. Mounted by `apexd` on
`/apex/com.android.vndk.v30/`. Content:

- `/lib64`: **286** `.so` libraries; `/lib`: **286** too (32-bit). They appear at
  `/apex/com.android.vndk.v30/lib64/<name>.so` and
  `/apex/com.android.vndk.v30/lib/<name>.so`.
- `/etc/`: five lists.

| List | Bytes | Entries |
|---|---|---|
| `llndk.libraries.30.txt` | 335 | **22** |
| `vndkcore.libraries.30.txt` | 8 124 | **254** |
| `vndkprivate.libraries.30.txt` | 65 | **5** |
| `vndksp.libraries.30.txt` | 854 | **36** |
| `vndkproduct.libraries.30.txt` | 0 | 0 |

The 36 of `vndk-sp`: `android.hardware.common-V1-ndk_platform.so`,
`android.hardware.graphics.common-V1-ndk_platform.so`,
`android.hardware.graphics.common@1.0`, `@1.1`, `@1.2`,
`android.hardware.graphics.mapper@2.0`, `@2.1`, `@3.0`, `@4.0`,
`android.hardware.renderscript@1.0`, `android.hidl.memory.token@1.0`,
`android.hidl.memory@1.0-impl`, `android.hidl.memory@1.0`,
`android.hidl.safe_union@1.0`, `libRSCpuRef`, `libRSDriver`, `libRS_internal`,
`libbacktrace`, `libbase`, `libbcinfo`, `libblas`, `libc++`, `libcompiler_rt`,
`libcutils`, `libgralloctypes`, `libhardware`, `libhidlbase`, `libhidlmemory`,
`libion`, `libjsoncpp`, `liblzma`, `libprocessgroup`, `libunwindstack`,
`libutils`, `libutilscallstack`, `libz` (all as `.so`).

The 22 of `llndk`: `libEGL`, `libGLESv1_CM`, `libGLESv2`, `libGLESv3`, `libRS`,
`libandroid_net`, `libbinder_ndk`, `libc`, `libcgrouprc`,
`libclang_rt.asan-aarch64-android`, `libclang_rt.asan-arm-android`, `libdl`,
`libft2`, `liblog`, `libm`, `libmediandk`, `libnativewindow`,
`libneuralnetworks`, `libselinux`, `libsync`, `libvndksupport`, `libvulkan`.

Sizes of the libraries you cite, read in `/lib64`: `libui.so` 289 200 B,
`libcutils.so` 70 344 B, `libbase.so` 254 048 B, `libutils.so` 122 920 B,
`libbinder.so` 551 736 B.

`libui.so` **is not** in the VNDK: it is in `vndkcore` (254 names) and therefore
appears at `/apex/com.android.vndk.v30/lib64/libui.so`, looked up through the
`vndk` namespace. `libcutils.so` is in `vndk-sp` and in `lib64` both. `libc.so`,
`liblog.so`, `libbinder_ndk.so` are LLNDK: they are links to the system, not
files of the payload.

### 10.2 The linking condition, and the lines

The only place that decides is the linker configuration file, produced at boot
by `linkerconfig`. Three facts, three lines:

1. **Does a VNDK exist on the device?**
   `system/linkerconfig/contents/context/context.cc:87`, `IsVndkAvailable()`:

   ```cpp
   for (auto& apex : GetApexModules()) {
     if (StartsWith(apex.name, "com.android.vndk.")) {
       return true;
     }
   }
   return false;
   ```

   One APEX named `com.android.vndk.*` in the list of mounted APEX is enough. That
   is our case as soon as the file is in `/system/apex`.

2. **Does the partition have a VNDK version?** `context.cc:113`,
   `IsSectionVndkEnabled()`: `IsVndkAvailable()`, then
   `IsVendorVndkVersionDefined()` for the `vendor` section. The latter reads
   `ro.vndk.version`, which the `vendor` of the `x1s` sets to `30` in
   `/default.prop`.

3. **The path is then added** —
   `system/linkerconfig/contents/namespace/vndk.cc:82`:

   ```cpp
   // 2. VNDK APEX
   ns.AddSearchPath("/apex/com.android.vndk.v" + vndk_version + "/${LIB}");
   ```

   That is exactly `/apex/com.android.vndk.v30/lib64` for a 64-bit process. LLNDK
   is wired just after, `contents/common/system_links.cc:64-74`,
   `AddLlndkLibraries` → `AddRequires(LLNDK_LIBRARIES_VENDOR)`, list read in
   `/apex/com.android.vndk.v30/etc/llndk.libraries.30.txt`.

On the binary side, the linker chooses its configuration file in that order
(`bionic/linker/linker.cpp:3589-3620`): config specific to the APEX, then
`/system/etc/ld.config.<arch>.txt`, then **`/linkerconfig/ld.config.txt`**
(`kLdGeneratedConfigFilePath`), then `get_ld_config_file_vndk_path()`
(`:3546-3557`), which inserts the VNDK version in the name —
`/system/etc/ld.config.30.txt` —, and finally `/system/etc/ld.config.txt`.

### 10.3 What the vivo system has, measured

- `/system/etc` holds **no** `ld.config*` file: neither `ld.config.txt`, nor
  `ld.config.30.txt`, nor `ld.config.arm64.txt`.
- `/linkerconfig` exists but is **empty** in the image: it is the mount point
  filled at boot by `linkerconfig`.
- `/system/etc/linker.config.pb` exists: 1 610 B. It is the input of
  `linkerconfig` for the platform (decoded in §11).
- `/system/lib64` holds **no** folder `vndk-30`, `vndk-sp-30` or `vndk`, and no
  `lib64/vndk*`.
- `ro.vndk.version` in `system/build.prop`: **not read**. The file is in an EROFS
  compressed layout that our reader does not decompress. The property is
  provided by the `vendor` in any case (`vendor/default.prop`,
  `ro.vndk.version=30`).

Conclusion for the link: the linker of this system will not use
`/system/etc/ld.config.30.txt`, which does not exist; it will use the generated
file `/linkerconfig/ld.config.txt`, and that file will have the path
`/apex/com.android.vndk.v30/lib64` only if `IsVndkAvailable()` is true when
`linkerconfig` runs, that is, if the APEX is mounted already.

### 10.4 Conclusion in one sentence

With `com.android.vndk.v30.apex` placed in `/system/apex`, **yes, the HAL of the
vendor link**: the VNDK is found by the presence of the APEX alone, the path is
added by `linkerconfig` (`vndk.cc:82`), and the `ro.vndk.version=30` of the
vendor is enough. What could still be missing is neither another version, nor an
absent `ld.config`, nor a matrix: it is that `linkerconfig` of the vivo system
still knows how to handle a VNDK (the AOSP `main` code does, the exact vivo
branch was not read), and that the APEX is present **before** `linkerconfig`
generates its file, that is, in the image, not added after the boot.

## 11. The `linker.config.pb` of vivo, decoded

File read in `system.img`: 1 610 B, sha256
`697dec5f23ac06f522f896c1d8abaf46793bb4d93592a6dc14a9b928bbfab4dc`.
The format is given by `platform/build/soong/linkerconfig/proto/linker_config.proto`:

```proto
message LinkerConfig {
  repeated string permittedPaths = 1;   // chemins permis en plus
  bool visible = 2;                     // force le namespace de l'APEX visible
  repeated string provideLibs = 3;      // bibliothèques fournies
  repeated string requireLibs = 4;      // bibliothèques demandées
}
```

Decoding, field by field, on the 1 610 bytes:

| Field | Present | Content |
|---|---|---|
| 1 `permittedPaths` | **no** | — |
| 2 `visible` | **no** | — |
| 3 `provideLibs` | yes | **61** entries: 41 `.so` and 20 `.so.hbtf` |
| 4 `requireLibs` | yes | **23** entries, all `.so` |

No other field, no nesting. The 20 `.hbtf` of `provideLibs` are profiles
(`libui.so.hbtf`, `libgui.so.hbtf`, `libbase.so.hbtf`, …). The 23 of
`requireLibs` are the ones the platform expects from the APEX: `libandroidicu`,
`libdexfile`, `libdexfiled`, `libicu`, `libjdwp`, `libnativebridge`,
`libnativehelper`, `libnativeloader`, `libsigchain`, `libicui18n`, `libicuuc`,
`libnetd_resolv`, `libnetd_updatable`, `libstatspull`, `libstatssocket`,
`libadb_pairing_auth`, `libadb_pairing_connection`, `libadb_pairing_server`,
`libcom.android.media.swcodec.apexcodecs`, `libcom.android.npumanager`, `libavf`,
`libcom.android.tethering.connectivity_native`, `libneuralnetworks` (all `.so`).

### 11.1 Who reads that file, and what it does with it

- `system/linkerconfig/main.cc:230-236`: `system_config_path = args.root +
  "/system/etc/linker.config.pb"`, `ParseLinkerConfig(...)`, then
  `ctx.SetSystemConfig(*system_config)`. Nothing else.
- `modules/basecontext.cc:69-77`, `SetSystemConfig`: fills only
  `system_provide_libs_` (`config.providelibs()`) and `system_require_libs_`
  (`config.requirelibs()`).
- Those two lists serve `AddProvides`/`AddRequires` on the platform namespaces:
  `contents/namespace/system.cc:39-40` and
  `contents/namespace/systemdefault.cc:111-112`. It is the list of libraries that
  the `system` namespace declares to provide or expect, so that the linker knows
  which stub to take.
- `permittedPaths` is read for APEX only: `modules/apex.cc:170-171`
  (`linker_config->permittedpaths()`), never for the system file.

### 11.2 Can it stop the `vndk` namespace from turning on? No

No, and it is mechanical. The file touches only the library attributes of the
`system` and `systemdefault` namespaces. It cannot:

- turn the VNDK off: `IsVndkAvailable()` (`context.cc:87`) and
  `IsSectionVndkEnabled()` (`context.cc:113`) read neither the file nor
  `SetSystemConfig`; they look only at the APEX list and `ro.vndk.version`;
- remove the VNDK path: `vndk.cc:82` adds it as soon as the section is
  VNDK-active, without consulting the configuration;
- remove a permitted path: `permittedPaths` is absent from the file, and that
  field adds paths to APEX only.

Its scope is therefore narrow: it describes what the platform provides (61) and
what it expects from the APEX (23). At worst, a wrong entry makes a stub
invisible and a library is not found; at worst only, and not for `vndk`.

## 12. The mount order: `apexd` before `linkerconfig`

Read in `system/core/rootdir/init.rc` (AOSP `main`, 1 340 lines):

| Line | Content |
|---|---|
| `init.rc:65-68` | writes an **empty** `ld.config.txt` in `/linkerconfig/bootstrap` and `/linkerconfig/default` |
| `init.rc:71` | `mount none /linkerconfig/bootstrap /linkerconfig bind rec` |
| `init.rc:81` | `exec_start apexd-bootstrap` |
| `init.rc:82` | `perform_apex_config --bootstrap` |
| `init.rc:732-733` | `on post-fs-data`: `setprop apexd.status ""` then `restart apexd` (all APEX) |
| `init.rc:998-999` | `wait_for_prop apexd.status activated` then `perform_apex_config` |

`perform_apex_config` calls `do_perform_apex_config`
(`system/core/init/builtins.cpp:1235-1262`), which calls
`do_update_linker_config` → `GenerateLinkerConfiguration()`
(`builtins.cpp:1180-1198`) and starts:

```cpp
const char* linkerconfig_binary = "/apex/com.android.runtime/bin/linkerconfig";
const char* arguments[] = {linkerconfig_binary, "--target", "/linkerconfig"};
```

`linkerconfig` therefore lives itself in an APEX: it cannot run before
`apexd-bootstrap` has mounted `/apex`. The order is **mount, then generate**, and
it is repeated twice: a bootstrap pass right after the mounting of the critical
APEX, a complete pass after `apexd.status=activated`.

### 12.1 What `linkerconfig` sees at the second pass

`main.cc:214-221`, `ScanActiveApexes(args.root)` reads `/apex/apex-info-list.xml`,
published by `apexd`. Only the APEX that have `has_bin` or `has_lib` enter the
list (`main.cc:219`). Our `v30` has `.so` in `/lib64`: it enters.

### 12.2 Can an unfavourable order leave the HAL without a path?

Not by the order: the generation always comes after the mounting. The only case
where the HAL stay without a path is a **mount failure**, not an order: APEX
missing, wrong name, signature refused by `apexd`, or `v30` placed after the boot
(in `/data`, not in the image). In those cases `IsVndkAvailable()` stays false,
and it is the mounting that failed, not the generation.

### 12.3 The `linker.config.pb` changes nothing in that order

It is read by `linkerconfig` (`main.cc:230`), therefore after the mounting, and
it speaks only of library lists. It can neither advance, nor delay, nor prevent
the mounting.

### 12.4 Firm conclusion

**The APEX placed in `/system/apex` before packing is enough, and here is why:**

1. `apexd` mounts the preinstalled APEX before any generation — `init.rc:81`
   `exec_start apexd-bootstrap`, then `init.rc:82` `perform_apex_config`, and
   `builtins.cpp:1181` shows that `linkerconfig` is itself in
   `/apex/com.android.runtime`;
2. the presence of an APEX `com.android.vndk.*` is enough to turn the VNDK on —
   `context.cc:87` (`StartsWith(apex.name, "com.android.vndk.")`);
3. the path is then written in the generated file — `vndk.cc:82`
   `ns.AddSearchPath("/apex/com.android.vndk.v" + vndk_version + "/${LIB}")`; and
   the `linker.config.pb` of vivo (61 provided, 23 expected, no `permittedPaths`)
   touches the `system` namespaces only, never `vndk`.

## 13. The honest limit

None of all this was loaded by a phone. The file is measured, its manifest is
read, its key is read; what `apexd` and `linkerconfig` will do with it on a device
is not measured. The code lines cited come from AOSP `main`, not from the exact
branch of the vivo system: neither its `init.rc` nor its `linkerconfig` was read.
The `linker.config.pb` of vivo was read (1 610 B, decoded in §11) — it is the only
file of that chain I have in front of me. The 48 HAL were not checked one by one,
and the `init.rc` order cited is the one of AOSP, not the possibly modified one
of vivo.
