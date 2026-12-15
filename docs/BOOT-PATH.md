# Boot path: init, HIDL runtime and SELinux policy

Status: 2026-12-15. All numbers below were measured on the files named in each
section. No phone was used, no `super.img` was built, and no zip was built.

## 0. Decision

The measurements close the three open points of `docs/INIT-PATCH.md` as follows.

| Point | Measured result | Decision |
|---|---|---|
| `init` patch | Motif B occurs **0 times** in the OriginOS 7 `system/bin/init`; prefix and suffix also occur 0 times | Do **not** patch `init`. Use the targeted `typepermissive` fallback on vendor HAL domains only |
| Minimal HIDL runtime | No library from `system_ext` is required. Only `bin/hwservicemanager` and `etc/init/hwservicemanager.rc` are needed (137,257 bytes raw, 61,440 bytes as a labelled EROFS image) | Keep a minimal `system_ext` image (recommended), or fold the two files into `system` without touching the 7,033 MiB limit |
| Vendor SELinux | `vendor_sepolicy.cil` (ColorOS/Samsung Android 11) compiles against the vivo SDK 37 policy with `mapping/30.0.cil`; no domain or attribute is missing | Keep the boot-time compile route. The only failures are one host `secilc` limitation and one optional genfs conflict that is not on the real path. The 60-domain permissive fallback also compiles |

Risk **R1** (24 vendor executables needing 48 HIDL/AIDL client libraries
absent from the ColorOS vendor, the vivo `system` and the vivo `system_ext`)
is **closed** in [`HIDL-LIBS.md`](HIDL-LIBS.md): all 48 libraries were found and
measured (11,044,792 bytes raw, dependency closure 0 unresolved). 47 of the 48
names are supplied by the AOSP VNDK 30 set in the injected
`com.android.vndk.v30.apex`; only `liboemcrypto.so` (54,712 bytes, 32-bit,
Samsung `vendor`) is outside VNDK 30.

## 1. `init`: measurement and choice

### 1.1 File identity

Extracted from the OriginOS 7 `system` payload (partition `system`, path
`system/bin/init`):

| Property | Value |
|---|---|
| Size | 3,876,048 bytes |
| SHA-256 | `4de76423bd3ecc3b8ba700b29b2be531619b4ff5410d955572530ce1ae3b110e` |
| ELF | ELF64, little-endian, AArch64, PIE |
| Build ID | `c84edc0a50233344e12683d9609c79d4` |

### 1.2 Motif B scan

The MysticGSI pattern B is 20 bytes:

```text
before: BF 06 00 71 E8 07 9F 1A 08 01 16 4A 08 01 00 37 E0 03 16 2A
after : BF 06 00 71 E8 07 9F 1A 08 01 16 4A 1F 20 03 D5 00 00 80 52
```

Read-only scan of the exact vivo file:

| Pattern | Length | Occurrences | Offset |
|---|---:|---:|---|
| Motif B | 20 bytes | **0** | none |
| First 12 bytes (`bf060071e8079f1a0801164a`) | 12 bytes | **0** | none |
| Last 8 bytes (`08010037e003162a`) | 8 bytes | **0** | none |

Because the pattern is absent, there is no offset, no “before” bytes and no
“after” bytes to prove for this binary. The ColorOS 16.0.5 `init` still has
pattern B once at offset `0x19c2c8` (see `docs/INIT-PATCH.md`), but that binary
is not the one the candidate boots: the candidate keeps the vivo `system`
partition.

### 1.3 Why patching is rejected and why `typepermissive` is safer

`hexpatch()` replaces every occurrence and does not verify the ELF, the
version or the match count. With a count of zero, the patch either changes
nothing or would have to be aimed at an unmeasured offset in a 3.88 MB PIE
binary that starts `init`, mounts partitions and calls `security_setenforce`.
A wrong write there can stop the boot before any diagnostic. No byte-level
proof exists for the vivo binary, so patching it is rejected.

The fallback is `hw/sepolicy/02-vendor-permissive.sh`. It appends
`(typepermissive NAME)` statements to `vendor_sepolicy.cil` only. The platform
policy stays enforcing. It is safer because:

- the change is plain CIL text, compiled and checked by `secilc` before boot;
- only vendor HAL domains are named; `init`, `vendor_init`,
  `hwservicemanager`, `vndservicemanager`, `vold`, `zygote`,
  `system_server` and app domains remain enforcing;
- it can be reverted byte for byte with `--revert`;
- `system/bin/init` is not modified at all.

### 1.4 Exact domains to mark permissive

The list was derived from two measured sources, not from the full vendor CIL:

1. `vendor_file_contexts` labels 281 vendor ELF executables. Matching its
   patterns against the real files gives **55 `hal_*` domains** that own at
   least one executable under `vendor/bin` or `vendor/bin/hw`.
2. Five vendor-only domains own HAL or HAL-adjacent binaries without the
   `hal_` prefix: `hermesd` (weaver), `mediacodec` (OMX/C2 media HAL),
   `rild` (radio HAL), `snap_hidl` (snap AIDL HAL), `wvkprov` (Widevine
   key provisioning).

That is **60 domains**. All 60:

- are declared by `(type NAME)` and are members of the vendor `domain`
  attribute in the ColorOS `vendor_sepolicy.cil`;
- are **not** declared as types in the vivo SDK 37 `plat_sepolicy.cil`.

The script must be called with the explicit list. Its `auto` mode finds zero
domains on this CIL because the vendor `domain` typeattributeset is one very
long line, and its quick name check misses types that appear only as
`(type NAME)`. Passing `--cil-dir` pointing at the same `etc/selinux`
directory lets the script verify every name with its declaration regex:

```sh
sh hw/sepolicy/02-vendor-permissive.sh \
  --tree <coloros-vendor-tree> \
  --cil-dir <coloros-vendor-tree>/etc/selinux \
  --check \
  $(sed 's/^/--domain /' permissive-target-domains.txt)
```

Measured result of the real `--apply` on a copy of the ColorOS tree:

| Value | Before | After |
|---|---:|---:|
| `vendor_sepolicy.cil` size | 1,470,557 bytes | 1,473,020 bytes |
| SHA-256 | `6e4715a9f18b4d7a7fe09d196bac15be79259b3ab08d58a835ac6ef3b49c9dae` | `e4a7e658c0e01778a8e041f3502326be83bc489197edfa962a6a4d144c657fd2` |
| `typepermissive` statements | 0 | 60 |

`--revert` restored the original SHA-256 exactly. The list is reproduced in
Appendix A.

What is deliberately **not** in the list: the vendor `domain` attribute also
contains platform clone types ending in `_30_0`, vendor `init` rules and
non-HAL daemons. Making those permissive would open platform or core daemon
domains for no HIDL benefit. The platform-side `hwservicemanager` is also
left enforcing; the platform policy already grants its permissions.

## 2. HIDL runtime: what the vendor actually needs from `system_ext`

### 2.1 Manifest count

The brief's “47 HIDL HALs” is the stock `x1s` vendor count. The ColorOS 16.0.5
vendor that the candidate uses measures as follows:

| File | Entries | HIDL (`format="hidl"`) | AIDL (`format="aidl"`) |
|---|---:|---:|---:|
| `vendor/etc/vintf/manifest.xml` | 48 | 46 | 2 |
| 35 fragments under `vendor/etc/vintf/manifest/` | 44 | 38 | 6 |

The two AIDL entries in `manifest.xml` are `android.hardware.biometrics.face`
version 4 and `vendor.samsung.hardware.snap` (the stock vendor had face as
HIDL, hence 47 HIDL + 1 AIDL). The runtime check below covers all **281 ELF
executables under `vendor/bin`**, including the services declared by the
fragments, so it is not limited by that count.

### 2.2 Binaries required from `system_ext`

Only one executable is needed: `system_ext/bin/hwservicemanager`, 136,760
bytes. `system/bin/hwservicemanager` is a symlink whose target is
`/system/system_ext/bin/hwservicemanager`. Its init script,
`system_ext/etc/init/hwservicemanager.rc`, is 497 bytes and starts:

```text
service hwservicemanager /system/system_ext/bin/hwservicemanager
    user system
    group system readproc
    critical
    class animation
```

No vendor HAL binary is taken from `system_ext`:

- no vendor `.rc` file under `vendor/etc/init` references `/system_ext`;
- the only vendor file that contains the string `/system_ext` is
  `vendor/bin/sh` (generic shell path text);
- all vendor HAL service executables live under `vendor/bin` or
  `vendor/bin/hw`;
- no vendor manifest entry names a `system_ext` executable.

### 2.3 Libraries required from `system_ext`: none

`hwservicemanager` has 14 direct `NEEDED` libraries. All resolve in
`/system/lib64` or in the bionic APEX; none resolves in `system_ext`:

| Library | Location | Size (bytes) |
|---|---|---:|
| `android.hidl.token@1.0.so` | `/system/lib64` | 118,816 |
| `libcrypto.so` | `/system/lib64` | 1,978,640 |
| `libbase.so` | `/system/lib64` | 235,016 |
| `libhidl-gen-utils.so` | `/system/lib64` | 69,248 |
| `libselinux.so` | `/system/lib64` | 135,520 |
| `libutils.so` | `/system/lib64` | 168,816 |
| `libvintf.so` | `/system/lib64` | 704,752 |
| `libhidlbase.so` | `/system/lib64` | 710,992 |
| `liblog.so` | `/system/lib64` | 137,720 |
| `libcutils.so` | `/system/lib64` | 118,744 |
| `libc++.so` | `/system/lib64` | 1,152,760 |
| `libc.so` | `/apex/com.android.runtime/lib64/bionic` (46-byte symlink) | — |
| `libm.so` | `/apex/com.android.runtime/lib64/bionic` (46-byte symlink) | — |
| `libdl.so` | `/apex/com.android.runtime/lib64/bionic` (47-byte symlink) | — |

For the vendor side, an ELF dependency scan of the 281 executables under
`vendor/bin` found **0 `NEEDED` names resolved in `system_ext`**. A second
check compared all 244 `system_ext/lib64` library basenames against the string
tables of every vendor ELF: **0 of 244 names appear**. The vendor `system_ext`
libraries are therefore not part of the HIDL closure, and the 235 MB
`system_ext/lib64` tree has no need to stay.

### 2.4 Policies

The policy side is also not required for the vendor compile:

- `plat_sepolicy.cil` already defines `hwservicemanager` and
  `hwservicemanager_exec` and labels
  `/(system_ext|system/system_ext)/bin/hwservicemanager` as
  `hwservicemanager_exec`.
- `system_ext_hwservice_contexts` (208 bytes) has only two vivo entries
  (`vendor.vivo.hardware.frameworkmessager::IFrameworkMessager` and
  `vendor.factory.hardware.vivoatcmd::IVivoAtcmd`). The ColorOS
  `vendor_hwservice_contexts` has 108 entries; the overlap is **0**.
- Compiling the full policy **without** `system_ext_sepolicy.cil` succeeds
  (section 3, row D), and `init` explicitly tests and skips a missing
  `system_ext_sepolicy.cil`.
- `system_ext_file_contexts` (23,041 bytes, 330 lines) names 198 types, of
  which **166 are not declared in the vivo platform CIL**. Therefore, if any
  `system_ext_file_contexts` is kept, the matching `system_ext_sepolicy.cil`
  must be kept too. The functional minimum below avoids all system_ext
  contexts instead.

### 2.5 Minimal file list and budgets

Two placements are possible. **Option A is recommended** because it preserves
the existing `/system/system_ext` mount point, the `/system/bin/hwservicemanager`
symlink and the platform file-contexts rule without editing the system tree.

#### Option A: keep a minimal `system_ext` image

Functional minimum (2 files):

| Path in `system_ext` | Bytes |
|---|---:|
| `bin/hwservicemanager` | 136,760 |
| `etc/init/hwservicemanager.rc` | 497 |
| **Total raw** | **137,257** |

Built with `mkfs.erofs` 1.7.1 using
`-zlz4hc,12 --mount-point=/system_ext --all-root --file-contexts=<vivo plat_file_contexts> -T 0`:

| Variant | Files | Raw bytes | EROFS image bytes | SHA-256 of measured image |
|---|---:|---:|---:|---|
| Functional minimum | 2 | 137,257 | **61,440** | `40b11570966d3f380257c1f948cc795bb643c1cfcbb7d147033dde853b2198d4` |
| Policy-consistent variant | 11 | 1,143,968 | **237,568** | `a7bc10652712c9c837b8d30629c0bba51b75f4e30685a0b48864664fed010a9e` |

The policy-consistent variant adds the top-level `system_ext/etc/selinux`
metadata: `system_ext_sepolicy.cil` (923,920), `system_ext_file_contexts`
(23,041), `system_ext_property_contexts` (39,865),
`system_ext_service_contexts` (18,479), `system_ext_hwservice_contexts`
(208), `system_ext_seapp_contexts` (735), `system_ext_keystore2_key_contexts`
(200), `system_ext_tee_service_contexts` (198) and
`system_ext_sepolicy_and_mapping.sha256` (65). No mapping folder is needed
for vendor mapping 30.0.

The labelled functional image contains the SELinux xattr
`u:object_r:hwservicemanager_exec:s0` on `bin/hwservicemanager`.

Budget check:

| Check | Bytes |
|---|---:|
| vivo `system` image | 7,313,661,952 (6,974.85 MiB) |
| Limit in the brief (7,033 MiB) | 7,374,635,008 |
| Headroom with `system` unchanged | **60,973,056 (58.15 MiB)** |
| Four-partition sum without `system_ext` | 9,134,080,000 |
| CI ceiling for `super` (9,382,658,048) | free: 248,578,048 |
| After adding the 61,440-byte functional image | free: **248,516,608** |
| After adding the 237,568-byte policy-consistent image | free: **248,340,480** |

Both variants fit below the 7,033 MiB system limit (they do not increase
`system`) and below the CI ceiling for `super` (they add only 0.06–0.23 MB to
the four-partition sum).

#### Option B: fold the two files into `system`

This option is for a build that must keep exactly four partitions. It adds
137,257 bytes raw to the system tree, or at most the measured 61,440-byte
packed payload if the added data compresses like the standalone image:

| Check | Bytes |
|---|---:|
| `system` after raw addition | 7,313,799,209 |
| Headroom under 7,033 MiB after raw addition | **60,835,799 (58.02 MiB)** |
| `system` after packed addition of 61,440 | 7,313,723,392 |
| Headroom under 7,033 MiB after packed addition | **60,911,616 (58.09 MiB)** |

The label-preserving layout matters. In the vivo `system` image,
`/system/bin/hwservicemanager` is a symlink to
`/system/system_ext/bin/hwservicemanager`, and `/system/system_ext` is itself
a symlink to `/system_ext`. `plat_file_contexts` only labels the path
`/(system_ext|system/system_ext)/bin/hwservicemanager` as
`hwservicemanager_exec`; it has no `/system/bin/hwservicemanager` rule. To
fold the runtime into `system` without changing the platform policy:

1. put the binary under `system/system_ext/bin/hwservicemanager` in the
   system tree (replacing the `/system/system_ext -> /system_ext` symlink
   with a real directory) so the existing `/system/bin/hwservicemanager`
   symlink and the existing file-contexts rule both resolve;
2. put the init script at `system/etc/init/hwservicemanager.rc`, 497 bytes,
   with its existing path `/system/system_ext/bin/hwservicemanager`;
3. do not copy `system_ext_sepolicy.cil` or `system_ext_file_contexts` into
   `/system/etc/selinux`: `init` reads them from `/system_ext/etc/selinux`,
   not from `/system/etc/selinux`, and the platform rule already labels the
   binary.

This layout was inferred from the measured symlink targets and context rule;
no full `system.img` was rebuilt to test it in this turn. Option A remains
the measured, tested layout.

### 2.6 HIDL/AIDL client libraries: R1 closed

Status: **closed** by [`HIDL-LIBS.md`](HIDL-LIBS.md). The 48 names below were
found and measured (11,044,792 bytes raw; 45 arm64 and 3 arm; 0 unresolved
`NEEDED`). 47 of the 48 are VNDK 30 core/SP names in the injected
`com.android.vndk.v30.apex`; only `liboemcrypto.so` is outside the VNDK.

At the time of this measurement the vendor could not start 24 of its 281
executables because they link against 48 shared libraries that exist in none
of the files measured here. This is independent of `system_ext`: **none of
the 48 names is in `system_ext`**. By family:

| Service executable(s) | Missing libraries |
|---|---|
| `bluetooth@1.0-service` | `android.hardware.bluetooth@1.0.so` |
| `wifi@1.0-service`, `vendor.samsung.hardware.wifi@2.0-service` | `android.hardware.wifi@1.0..1.4.so`, `libwifi-system-iface.so` |
| `hostapd` | `android.hardware.wifi.hostapd@1.0..1.2.so`, `wifi.supplicant@1.0.so` |
| `wpa_supplicant` | `wifi.supplicant@1.0..1.3.so`, `android.system.wifi.keystore@1.0.so` |
| `vendor.samsung...camera.provider@4.0-service_64` | `android.hardware.camera.provider@2.4..2.6.so` |
| `face-service.facehal` (AIDL) | `android.frameworks.cameraservice.{common,device,service}@2.0.so`, `service@2.1.so` |
| `vendor.samsung...biometrics.face@3.0-service` | `android.hardware.biometrics.face@1.0.so` |
| `vendor.samsung...biometrics.fingerprint@3.0-service` | `android.hardware.biometrics.fingerprint@2.1.so` |
| `sec.android.hardware.nfc@1.2-service` | `android.hardware.nfc@1.0..1.2.so` |
| `rild` | `android.hardware.radio.deprecated@1.0.so` |
| `hermesd` | `android.hardware.weaver@1.0.so` |
| `android.hardware.cas@1.2-service-lazy` | `android.hardware.cas@1.1.so`, `cas@1.2.so` |
| `android.hardware.neuralnetworks@1.3-service.eden-drv` | `neuralnetworks@1.0..1.3.so` |
| `android.hardware.usb@1.3-service.coral` | `android.hardware.usb@1.0..1.2.so` |
| `android.hardware.health@2.1-service-samsung` | `android.hardware.thermal@2.0.so` |
| `android.hardware.thermal@1.0-service` (Samsung) | `android.hardware.thermal@2.0.so`, two `cameraservice.service` libs |
| `android.hardware.configstore@1.1-service` | `android.hardware.configstore@1.0.so`, `configstore@1.1.so` |
| `android.hardware.dumpstate@1.1-service-lazy` | `android.hardware.dumpstate@1.0.so`, `dumpstate@1.1.so` |
| `android.hardware.memtrack@1.0-service` | `android.hardware.memtrack@1.0.so` |
| `android.hardware.power.samsung-service` (AIDL) | `android.hardware.power-V1-ndk_platform.so` |
| `vendor.samsung...vibrator-service` (AIDL) | `android.hardware.vibrator-V1-ndk_platform.so` |
| `mppserver` (AIDL) | `android.hardware.common-V1-ndk_platform.so` |
| `wvkprov` | `liboemcrypto.so` |

The full sorted list of 48 names is in Appendix B. Their sizes, hashes, ABI,
interface versions, provenance, licences and dependencies are measured in
[`HIDL-LIBS.md`](HIDL-LIBS.md). The ColorOS 16.0.5 `system` image remained
unavailable (Google Drive 24-hour quota; no local zip), but the libraries were
sourced from Samsung `G981BXXSNHYB1`, LineageOS 24 `x1s` vendor and AOSP VNDK
v30 prebuilts. No size is guessed.

## 3. SELinux: compiling the ColorOS vendor policy against vivo SDK 37

### 3.1 Inputs and compiler

Compiler: `secilc` built from AOSP `platform/external/selinux` commit
`6f8f496eabd35f28dfa6b4be5fc82e325e1df620` (libsepol AOSP 3.7, host x86-64).
Options copied from `init`: `-m -M true -G -N -c 33`.

| Input | Bytes | SHA-256 |
|---|---:|---|
| vivo `plat_sepolicy.cil` (original) | 3,306,141 | `6192f5c5…dcbd` |
| vivo `plat_sepolicy.cil` with line 13 removed (`nofunctionfs`) | 3,306,109 | `2241edb148a56526025dcfd0afbc576a6a3f431311ddf3c8b94a1ef8074698ee` |
| `mapping/30.0.cil` | 123,876 | `006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd` |
| `mapping/30.0.compat.cil` | 2,759 | `b4801a3a99cfa52c22f557eb4ee5814d49eb1a1e0a568933ca9e6910f0960b77` |
| vivo `system_ext_sepolicy.cil` | 923,920 | `04111d592b3792c45c1bb7b3d7973a9ed3b9e134b32cebed1b77d7a555d7e93c` |
| vivo `product_sepolicy.cil` | 1 | empty policy |
| ColorOS `plat_pub_versioned.cil` | 954,205 | `949fc9346888dba3bcc7c4aea3babdffe865b03c5f3fe47b084c53a06fa4e622` |
| ColorOS `vendor_sepolicy.cil` | 1,470,557 | `6e4715a9f18b4d7a7fe09d196bac15be79259b3ab08d58a835ac6ef3b49c9dae` |

### 3.2 Results, one by one

The working command (row B):

```sh
secilc -m -M true -G -N -c 33 \
  plat_sepolicy.nofunctionfs.cil \
  mapping/30.0.cil mapping/30.0.compat.cil \
  system_ext_sepolicy.cil product_sepolicy.cil \
  vendor/plat_pub_versioned.cil vendor/vendor_sepolicy.cil \
  -o policy.bin -f /dev/null
```

| Row | Variant | Exit | Output bytes | Output SHA-256 | Result |
|---|---|---:|---:|---|---|
| A | Original plat policy (with `policycap functionfs_seclabel`) | 255 | — | — | Host `secilc` error (see A below) |
| B | `functionfs_seclabel` removed; `30.0.compat.cil` and `system_ext` included | **0** | **1,553,770** | `10358d5fc48b2ad887ff9b9a9e2b4fc6517ade8fd3965053efac3547825b13d7` | Full compile succeeds |
| C | B without `30.0.compat.cil` | **0** | 1,534,358 | `540ff198bbea5808bc1004aa37590d16e3cac23d53d0b8f0446921ee6aa48807` | Compiles; compat file changes output by 19,412 bytes |
| D | B without `system_ext_sepolicy.cil` | **0** | 1,306,834 | `085daa8eafa6fc22635ae16f37d5997e49c6ed80d9a1330807d17915e3514c67` | Compiles; system_ext policy optional for vendor |
| E | B with `plat_sepolicy_genfs_202604.cil` | 255 | — | — | Genfs conflict (see E below) |
| F | B with the 60 `typepermissive` statements from section 1.4 | **0** | **1,553,866** | `87651ae17e565b3663ce4731f1e06e36bda487d88490d5482e0bd4d3cb357747` | Fallback compiles |

#### Error A: policycap unknown to the host compiler

```text
Invalid policycap (functionfs_seclabel) at work/policy/plat_sepolicy.cil:13
Failed to verify cil database
Failed to verify cil database
Post process failed
Failed to compile cildb: -1
```

This is a compiler-version limitation, not a missing vendor domain or
attribute. `functionfs_seclabel` is a newer Android policycap; the host
`secilc` built here does not know it. The vivo image ships
`/system/bin/secilc` (403,848 bytes, mode 0700), which is the compiler that
will run on the phone, but it was not executable here (no phone). Rows B–F
therefore use the same vivo policy with only line 13 removed. No vendor
`allow`, type or attribute was changed.

#### Error E: genfs conflict, not on the real boot path

```text
Found conflicting genfscon rules
  at work/policy/vendor/vendor_sepolicy.cil:69
  at work/policy/plat_sepolicy_genfs_202604.cil:3
Problems processing genfscon rules
Failed post db handling
Post process failed
Failed to compile cildb: -1
```

The conflicting rule is the vendor `genfscon proc /sys/kernel/firmware_config`
(type `proc_fmw_config`) against the platform 202604 file's
`proc_firmware_config`. The real `init` does not reach this conflict with the
ColorOS vendor:

- `vendor/etc/selinux/genfs_labels_version.txt` is **absent** from the
  ColorOS vendor;
- `get_genfs_labels_version()` falls back to `202404` when the file is absent
  (AOSP `system/sepolicy/compat/libgenfslabelsversion/src/lib.rs`);
- the vivo system has `plat_sepolicy_genfs_202504.cil`,
  `plat_sepolicy_genfs_202604.cil` and `plat_sepolicy_genfs_202704.cil` but
  **no** `plat_sepolicy_genfs_202404.cil`;
- `init` tests `access()` on the genfs file, logs `Missing ...; skipping`,
  and omits it from the compile (`selinux.cpp:330–339`).

So the real path is row B, not row E. **Do not copy the stock vendor's
`genfs_labels_version.txt` (which says `202604`) into the ColorOS vendor
tree**: that would enable row E's conflict and make the boot-time compile fail.

### 3.3 Missing domains or attributes

There are **none** in rows B, C, D and F: every type and attribute referenced
by the ColorOS `vendor_sepolicy.cil`, `plat_pub_versioned.cil` and
`mapping/30.0.cil` resolves against the vivo platform policy. `secilc` exits
0 with no diagnostics. The fallback F compiles with all 60 `typepermissive`
statements, so no replacement for a missing type is needed.

## 4. Reproduce

```sh
# 1. init motif scan
python3 - <<'PY'
from pathlib import Path
d = Path("work/vivo/init").read_bytes()
b = bytes.fromhex("BF060071E8079F1A0801164A08010037E003162A")
print(len(d), d.count(b), d.count(b[:12]), d.count(b[12:]))
PY
# 3,876,048 0 0 0

# 2. minimal system_ext image (functional minimum)
mkdir -p min/bin min/etc/init
cp system_ext/bin/hwservicemanager min/bin/
cp system_ext/etc/init/hwservicemanager.rc min/etc/init/
mkfs.erofs -zlz4hc,12 --mount-point=/system_ext --all-root \
  --file-contexts=plat_file_contexts -T 0 min-system_ext.img min

# 3. SELinux compile (row B)
secilc -m -M true -G -N -c 33 \
  plat_sepolicy.nofunctionfs.cil mapping/30.0.cil mapping/30.0.compat.cil \
  system_ext_sepolicy.cil product_sepolicy.cil \
  vendor/plat_pub_versioned.cil vendor/vendor_sepolicy.cil \
  -o policy.bin -f /dev/null
```

## 5. Risks, ranked

| Rank | Risk | Evidence | Mitigation |
|---|---|---|---|
| **R1 — closed** | 24 vendor executables, including Bluetooth, Wi-Fi, NFC, camera, radio (`rild`), thermal, USB, neural-networks and health services, needed 48 client libraries absent from vendor, vivo `system` and vivo `system_ext` | [`HIDL-LIBS.md`](HIDL-LIBS.md): 48/48 found and measured, 11,044,792 bytes raw, 0 unresolved `NEEDED`; 47/48 are VNDK 30 names, only `liboemcrypto.so` (54,712 bytes) is outside VNDK; still fits the 248,516,608-byte margin | Copy the libraries into the `system` image as in `HIDL-LIBS.md` section 5 (or copy only `liboemcrypto.so` if the v30 APEX payload is verified), then re-run the `NEEDED` scan before packing. R1 adds no new missing dependency |
| **R2 — high** | The candidate has never been booted; AVB/verity behavior and runtime denials are unmeasured | No phone used in this turn; file-only measurements | First flash with a diagnostic boot/kmsg capture ready; keep the ability to restore `vendor.img.orig` |
| **R3 — medium** | 60 vendor HAL domains run permissive on first boot; denials are logged, not blocked | Section 1.4; F compiles | Collect denials with `03-collect-denials.sh`, write allow rules, then revert with `--revert`; platform domains stay enforcing |
| **R4 — medium** | Copying the stock `genfs_labels_version.txt` (202604) would enable the row E genfs conflict and abort the boot-time compile | Section 3.2; vendor CIL line 69 vs `plat_sepolicy_genfs_202604.cil:3` | Leave `genfs_labels_version.txt` absent in the ColorOS vendor; do not enable genfs 202604 |
| **R5 — medium** | Host `secilc` 3.7 does not accept `functionfs_seclabel`; the phone uses its own `/system/bin/secilc` and the `-c 33` option in `init` | Error A; `docs/SEPOLICY-VENDOR.md` | The device compile is the real compile; verify `secilc` exit status and policy load in kmsg on first boot |
| **R6 — medium** | VINTF level mismatch: vendor manifest `target-level="4"` vs vivo minimum matrix 7; strict `checkvintf` fails | `docs/VENDOR-GAPS.md`; `docs/VENDOR-LEVEL.md` | Not proven to stop `init` on this generation, but expect framework/HAL mismatches; keep a VINTF check as a post-first-boot diagnostic |
| **R7 — low** | Keeping `system_ext_file_contexts` without `system_ext_sepolicy.cil` leaves 166 undefined types | Section 2.4 | Use the two-file functional minimum, or the measured policy-consistent variant; never split the contexts from the CIL |
| **R8 — low** | Option B changes the `/system/system_ext` symlink and moves the `.rc` into `system/etc/init`; not built as a full image here | Section 2.5 | Prefer Option A; if Option B is used, verify the `/system/bin/hwservicemanager` symlink resolves and the binary label is `hwservicemanager_exec` before flashing |

## 6. Credits and sources

- **MysticGSI** (`tools/porting/binary.py`): the two `init` byte patterns
  measured in `docs/INIT-PATCH.md`.
- **ColorOS 16.0.5 `x1s` package**: vendor image and vendor SELinux policy;
  **stock `x1s` base vendor**: comparison for manifest counts and dependency
  closure.
- **OriginOS 7 `PD2609` OTA (vivo)**: `system/bin/init`, `system_ext` tree,
  `system/lib64`, platform policy and platform contexts.
- **AOSP** `platform/external/selinux`: host `secilc`; `system/core/init`
  and `libgenfslabelsversion`: genfs-version behavior.

## Appendix A: 60 domains for the targeted permissive fallback

```text
hal_audio_default
hal_authfw_default
hal_blockchain_default
hal_bluetooth_default
hal_camera_default
hal_cas_default
hal_configstore_default
hal_ddar_default
hal_drk_default
hal_drm_default
hal_dumpstate_default
hal_engmode_default
hal_face_default
hal_fingerprint_default
hal_gatekeeper_default
hal_geotrans_default
hal_gnss_default
hal_graphics_allocator_default
hal_graphics_composer_default
hal_hdcp_default
hal_hdm_default
hal_health_default
hal_hqm_default
hal_hyper_default
hal_iccc_default
hal_keymaster_default
hal_light_default
hal_memtrack_default
hal_mpp_default
hal_neuralnetworks_eden_drv_default
hal_nfc_default
hal_ofi_default
hal_payment_default
hal_power_default
hal_proca_default
hal_sec_inputdev_default
hal_secure_element_default
hal_securesnap_default
hal_sem_default
hal_sensors_default
hal_skpm_default
hal_snapsec_default
hal_thermal_default
hal_ucmtlc_default
hal_usb_default
hal_vendor_configstore_default
hal_vendor_eden_runtime_default
hal_vendor_epic_service_default
hal_vendor_hwcservice_default
hal_vibrator_default
hal_wifi_default
hal_wifi_hostapd_default
hal_wifi_supplicant_default
hal_wsm_default
hal_wvkprov_default
hermesd
mediacodec
rild
snap_hidl
wvkprov
```

## Appendix B: 48 unresolved `NEEDED` libraries

```text
android.frameworks.cameraservice.common@2.0.so
android.frameworks.cameraservice.device@2.0.so
android.frameworks.cameraservice.service@2.0.so
android.frameworks.cameraservice.service@2.1.so
android.hardware.biometrics.face@1.0.so
android.hardware.biometrics.fingerprint@2.1.so
android.hardware.bluetooth@1.0.so
android.hardware.camera.provider@2.4.so
android.hardware.camera.provider@2.5.so
android.hardware.camera.provider@2.6.so
android.hardware.cas@1.1.so
android.hardware.cas@1.2.so
android.hardware.common-V1-ndk_platform.so
android.hardware.configstore@1.0.so
android.hardware.configstore@1.1.so
android.hardware.dumpstate@1.0.so
android.hardware.dumpstate@1.1.so
android.hardware.memtrack@1.0.so
android.hardware.neuralnetworks@1.0.so
android.hardware.neuralnetworks@1.1.so
android.hardware.neuralnetworks@1.2.so
android.hardware.neuralnetworks@1.3.so
android.hardware.nfc@1.0.so
android.hardware.nfc@1.1.so
android.hardware.nfc@1.2.so
android.hardware.power-V1-ndk_platform.so
android.hardware.radio.deprecated@1.0.so
android.hardware.thermal@2.0.so
android.hardware.usb@1.0.so
android.hardware.usb@1.1.so
android.hardware.usb@1.2.so
android.hardware.vibrator-V1-ndk_platform.so
android.hardware.weaver@1.0.so
android.hardware.wifi.hostapd@1.0.so
android.hardware.wifi.hostapd@1.1.so
android.hardware.wifi.hostapd@1.2.so
android.hardware.wifi.supplicant@1.0.so
android.hardware.wifi.supplicant@1.1.so
android.hardware.wifi.supplicant@1.2.so
android.hardware.wifi.supplicant@1.3.so
android.hardware.wifi@1.0.so
android.hardware.wifi@1.1.so
android.hardware.wifi@1.2.so
android.hardware.wifi@1.3.so
android.hardware.wifi@1.4.so
android.system.wifi.keystore@1.0.so
liboemcrypto.so
libwifi-system-iface.so
```
