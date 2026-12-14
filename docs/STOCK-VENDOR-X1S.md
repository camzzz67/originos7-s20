# The recipe: factory `x1s` vendor + vivo system

Question: with the factory `x1s` vendor (`G981BXXSNHYB1`) and the vivo `PD2609`
system, can the Android 17 `init` read the SELinux policy, and which files of the
system must change?

Answer: **yes, and the real file exists.** The `system.img` of the `y2s`
reference — read here in full — holds
`/system/etc/selinux/mapping/30.0.cil` (123 876 B) and its
`30.0.compat.cil` (2 759 B). Those two files compile against the **vivo** policy
and give a more complete policy than the workaround of the previous round. The
second missing file, `compatibility_matrix.4.xml`, **does not exist in the
reference either**, which boots anyway: it does not block the boot.

## 1. The vivo `PD2609` system: what exists, what is missing

Read on `system.img` of the vivo OTA `17.0.14.9.W10.V000L1` (9 803 005 952 B).

### 1.1 `/system/etc/selinux/mapping/` — 13 files, **without `30.0.cil`**

| File | Bytes |
|---|---|
| `202404.cil` | 167 343 |
| `202404.compat.cil` | 572 |
| `202504.cil` | 170 261 |
| `202504.compat.cil` | 1 742 |
| `202604.cil` | 234 191 |
| `31.0.cil` | 142 585 |
| `31.0.compat.cil` | 347 |
| `32.0.cil` | 142 693 |
| `32.0.compat.cil` | 347 |
| `33.0.cil` | 150 573 |
| `33.0.compat.cil` | 1 090 |
| `34.0.cil` | 156 924 |
| `34.0.compat.cil` | 1 317 |

**Missing: `29.0.cil`, `30.0.cil`, `30.0.compat.cil`.** The oldest mapping by
version is `31.0` (Android 12).

Reader check: `/system/etc/selinux/plat_sepolicy.cil` is 3 306 141 B, sha256
`6192f5c5d84fda70…4dcbd`, the same value as the measurement on the full image.

### 1.2 `/system/etc/vintf/` — 7 entries, **without `compatibility_matrix.4.xml`**

| File | Bytes |
|---|---|
| `compatibility_matrix.7.xml` | 103 664 |
| `compatibility_matrix.8.xml` | 100 167 |
| `compatibility_matrix.202404.xml` | 59 657 |
| `compatibility_matrix.202504.xml` | 60 859 |
| `compatibility_matrix.202604.xml` | 23 115 |
| `compatibility_matrix.device.xml` | 58 511 |
| `manifest.xml` | 2 718 |
| `manifest/` | folder |

**Missing: `.4.xml`, `.5.xml`, `.6.xml`.**

### 1.3 `/system/apex` — 36 APEX, **no `com.android.vndk.*`**

`adbd`, `adservices`, `apex.cts.shim`, `appsearch`, `art`, `bt`,
`configinfrastructure`, `conscrypt`, `crashrecovery`, `devicelock`,
`extservices`, `healthfitness`, `i18n`, `ipsec`, `media`, `media.swcodec`,
`mediaprovider`, `neuralnetworks`, `npumanager`, `ondevicepersonalization`,
`os.statsd`, `permission`, `profiling`, `resolv`, `rkpd`, `runtime`,
`scheduling`, `sdkext`, `telephonycore`, `tethering`, `tzdata`, `uprobestats`,
`uwb`, `virt`, `webapp`, `wifi`.

## 2. The factory `vendor` and `odm` of the `x1s`

Source: `OriginOS7-base-x1s.zip`, release `base-v1.0.0` (938 658 219 B), images in
the clear:

- `vendor.img`: 1 072 431 104 B, sha256 `1c08aef3b437…48c321a2`
- `odm.img`: 540 672 B, sha256 `3036ebe2d526…3c8fdad`

### 2.1 `vendor/etc/vintf` — identical to the reference, to the bit

| File | Bytes | SHA256 | Identical to `y2s` |
|---|---|---|---|
| `manifest.xml` | 17 795 | `73e17976374463e007219e36d98c1e8466abdf8f746aecf39f977bff61a425bb` | **yes** |
| `compatibility_matrix.xml` | 3 423 | `7c32e35722958fb94e7962121b9572fbcad8ec35db1f296a5f2b099e67098d59` | **yes** |

Content: `<manifest version="2.0" type="device" target-level="4">`, 48 `<hal>`
(84 with the 35 fragments), `<sepolicy><version>30.0</version>`; matrix
`version="2.0" type="device"`, 12 HAL all `optional="true"`, **0 `required`**,
`<vendor-ndk>30</vendor-ndk>`, `<system-sdk>29</system-sdk>`.

### 2.2 `vendor/etc/selinux` — identical to the reference, except one line

13 files, 2 904 927 B. `plat_pub_versioned.cil` (954 205 B, `949fc934…`),
`vendor_sepolicy.cil` (1 470 342 B, `2575ead5…`), the 7 context files,
`vendor_mac_permissions.xml`, `selinux_denial_metadata`, `sk/authorize.xml`,
`plat_sepolicy_vers.txt` (`30.0`, `166983be…`): **all identical** to the
reference. Only `vendor_sepolicy_version` differs: `VE=SEPF_SM-G981B_12_0001`
(reference `SM-G986B`), `BD=Thu Feb 27 10:12:10 2025` (reference `10:17:41`);
`HS`, `PA`, `MP`, `MV` identical.

**No `precompiled_sepolicy`** in that `vendor`, no `.sha256`, no `mapping/`.
`init` therefore always compiles.

### 2.3 `odm` — an A11 policy, no VINTF

`odm/etc` = `NOTICE.xml.gz`, `build.prop`, `fs_config_dirs`, `fs_config_files`,
`group`, `passwd`, `selinux/`. `odm/etc/selinux` = `precompiled_sepolicy`
(994 310 B, sha256 `d39d98c3…`, the `HS=` value of the `vendor`) and three
`.sha256`:

```
plat        ce604792a5d11583da397cdeed1a82a7ca4871b12b626997ca4d7032b0e74078
system_ext  91879628b93e72ae66d7341f1fae021985e5c6759f98cb8193d7a85fd1fe779d
product     e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
```

`odm/etc/build.prop`: SDK 30, release 11, `G981BXXSNHYB1`,
`Thu Feb 27 09:56:40 KST 2025`. No `odm/etc/vintf`, no `odm_sepolicy.cil`. The
precompiled policy is never loaded: `ce604792…` ≠ the hash of the system, so
`init` refuses it (`selinux.cpp:180`) and compiles.

## 3. Reference against factory `x1s`, line by line

| Property | `y2s` reference | factory `x1s` | Equal |
|---|---|---|---|
| `ro.vendor.build.version.sdk` / release | 30 / 11 | 30 / 11 | yes |
| `ro.vendor.build.id` | `RP1A.200720.012` | `RP1A.200720.012` | yes |
| `ro.vendor.build.version.incremental` | `G986BXXSNHYB1` | `G981BXXSNHYB1` | no (model) |
| `ro.vendor.build.date` | `Thu Feb 27 09:58:32 KST 2025` | same | yes |
| `ro.vendor.build.security_patch` | 2025-03-01 | 2025-03-01 | yes |
| `ro.product.vendor.device` / `model` | `y2s` / `SM-G986B` | `x1s` / `SM-G981B` | no (model) |
| `ro.vndk.version` / `first_api_level` | 30 / 29 | 30 / 29 | yes |
| `manifest.xml` | sha `73e17976…` | sha `73e17976…` | **yes** |
| `target-level`, `<hal>`, `<sepolicy><version>` | 4, 48/84, 30.0 | same | yes |
| `compatibility_matrix.xml` | sha `7c32e357…`, 0 `required` | same | **yes** |
| `plat_sepolicy_vers.txt` | `30.0` | `30.0` | yes |
| `vendor_sepolicy.cil` | sha `2575ead5…` | sha `2575ead5…` | **yes** |
| `precompiled_sepolicy` in the vendor | absent | absent | yes |
| `vendor_sepolicy_version` `VE=` | `SEPF_SM-G986B_12_0001` | `SEPF_SM-G981B_12_0001` | no |

Only the model, the hash and two version fields differ.

## 4. Can `init` read the policy?

Chain read in `system/core/init/selinux.cpp` of Android 17: `init` builds
`/system/etc/selinux/mapping/<vers>.cil` (`:279`), adds `<vers>.compat.cil` when
it exists, then calls `secilc` (`:355`). It does not test whether the file
exists. Missing → `LOG(FATAL) << "Unable to open SELinux policy"` (`:424`), no
policy to the kernel.

### 4.1 The real `30.0.cil` compiles against the vivo policy

Real compilation, Android `secilc`, options of `init` (`-m -M true -G -N -c 33`),
vivo policy + `system_ext` + `product` + `plat_pub_versioned.cil` +
`vendor_sepolicy.cil` of the `x1s`:

| Platform mapping | Result |
|---|---|
| no `30.0.cil` (state of the vivo system) | **`init` stops**: missing file |
| `31.0.cil` (vivo) | failure: `expandtypeattribute … 31.0.cil:58` |
| `34.0.cil` (vivo) | failure: `expandtypeattribute … 34.0.cil:23` |
| `202604.cil` (vivo) | success, 1 430 971 B |
| `202604.cil` (vivo) copied as `30.0.cil` | success, 1 430 971 B, 594 ms |
| **`29.0.cil` (reference)** | failure: `expandtypeattribute … 29.0.cil:94` |
| **`202604.cil` (reference)** | failure: `typeattributeset … 202604.cil:1072` |
| **`30.0.cil` (reference)** | **success, 1 534 334 B** |
| **`30.0.cil` + `30.0.compat.cil` (reference)** | **success, 1 553 746 B** |

Measured conclusion: the `30.0.cil` of the reference resolves against the **vivo**
platform, while the `202604.cil` of the same reference does not. The file is the
one of Android 11 → 30.0 indeed. It compiles better than the copy of
`202604.cil`: 1 534 334 B of policy against 1 430 971 B, and 1 553 746 B with its
`.compat.cil`. The workaround of the previous round is dropped, the real file is
what stays.

The two files are versioned in `hw/sepolicy/mapping/`, with their provenance and
their licence in `hw/sepolicy/mapping/README.md`.

## 5. `compatibility_matrix.4.xml`: absent from both systems

The `system.img` of the reference, read in full, has **no** occurrence of
`compatibility_matrix.4.xml`: its `etc/vintf` holds exactly `7.xml`, `8.xml`,
`202404.xml`, `202504.xml`, `202604.xml`, `manifest.xml` (2 119 B,
`<manifest version="9.0" type="framework">`, **without `target-level`**) and the
`manifest/` folder. It has no `compatibility_matrix.device.xml` either, unlike
the vivo system.

The reference boots anyway. The level 4 matrix is therefore not a condition of
the boot: it serves the VINTF check, which then reports that the `vendor`
(`target-level="4"`) has no matrix of its level, but does not block `init`. The
recipe of the previous round is corrected on that point: do not add an invented
matrix.

## 6. The corrected recipe

1. Keep `system`, `system_ext`, `product` of the vivo `PD2609` system as they are.
2. Keep `vendor.img` and `odm.img` of the `base-v1.0.0` zip, unmodified.
3. Put the two files of `hw/sepolicy/mapping/` — `30.0.cil` (123 876 B, sha256
   `006abf97…`) and `30.0.compat.cil` (2 759 B, sha256 `b4801a3a…`), extracted
   from the `system.img` of the `y2s` reference — into
   `/system/etc/selinux/mapping/` of the vivo system:
   `sh hw/sepolicy/install-mapping.sh --apply --tree work/vivo/root`.
4. Do not add `compatibility_matrix.4.xml`: the reference has none and boots. The
   level 4 VINTF error stays possible, not blocking.
5. Remove `odm/etc/selinux/precompiled_sepolicy` and its three `.sha256`
   (`sh hw/sepolicy/precompiled.sh --apply`), then read `dmesg`:
   `Compiling SELinux policy` must appear, `Unable to open SELinux policy` must
   not appear.

## 7. What the recipe does not settle: the VNDK

The vivo system has **no** `com.android.vndk.*` APEX (36 APEX, none carries
`vndk`). The reference has the five:

| APEX | Bytes |
|---|---|
| `com.android.vndk.v30.apex` | 114 761 728 |
| `com.android.vndk.v31.apex` | 41 906 176 |
| `com.android.vndk.v32.apex` | 42 008 576 |
| `com.android.vndk.v33.apex` | 47 661 056 |
| `com.android.vndk.v34.apex` | 42 319 872 |

The `vendor` declares `<vendor-ndk><version>30</version></vendor-ndk>`: its 48
HAL are built against VNDK 30. Without `com.android.vndk.v30.apex`, none of them
binds. The system can compile its policy and boot without them; it will not work
(audio, camera, wifi, radio).

Copying the five APEX of the reference into `/system/apex` of the vivo system is
the only direct lead. **Not measured**: an APEX is signed, and `init` checks its
signature and its version against the platform. Nothing says that an APEX of the
reference is accepted on the vivo system.

The detail of the checks to make before any APEX copy is in
`docs/VNDK-APEX.md`.

Other open points:

- **SELinux refusals at run time**: the policy compiles; the Samsung rules of 2021
  can refuse services of 2026 (`hw/sepolicy/03-collect-denials.sh`).
- **Policy version** (`-c`): constant of the compilation of `init`, not read here;
  the measurement uses `-c 33`.
- **The 48 HAL of the `vendor`** were not compared one by one with the platform
  matrix.

## 8. How the files were read

- `system.img` of the reference: `images/system.img.gz` of the zip (stored entry,
  `csize` 4 486 410 610, data at the offset 971 401 169) decompressed as a stream
  by `Range` requests of 8 MiB, `zlib.decompressobj(31)`, with a state file
  (`compressed, image`) to resume. Result: 7 585 669 120 B, `eof=True`, 931.8 s,
  ratio 1.69. Check: the `decompressobj` object returned `eof=True` on the whole
  size, so the file is complete.
- The image is **ext4**, not EROFS: magic `53 ef` at 0x438, blocks of 4096 B,
  1 851 970 blocks, 21 888 inodes, features `ext_attr dir_index filetype extent
  flex_bg sparse_super large_file huge_file uninit_bg dir_nlink extra_isize`. It
  was therefore read by `debugfs` (`ls -l`, `stat`, `dump`), in read only mode.
  `/etc` there is a link to `/system/etc`.
- `vendor.img` and `odm.img`: EROFS, read by `fsck.erofs --extract`.
- vivo system: home-made EROFS reader (`work/refv/erofs.py`) on the `payload.bin`
  of the OTA, by `Range` requests; check by the sha256 of `plat_sepolicy.cil`.
- The decompressed image of the reference was erased after extraction.
- All those measurements cover the files.
