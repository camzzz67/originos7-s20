# SELinux at the first boot: the decisive measurement

Question: **with the LineageOS 24.0 `x1s` `vendor`, can the vivo Android 17
system compile its SELinux policy at boot?**

Answer: **yes.** Every file that `init` gives to `secilc` is present in the real
vivo system, including the part that decided everything,
`/system/etc/selinux/mapping/202604.cil`. The compilation was run here with
those real files, and it produces a binary policy.

Nothing is deduced from an argument: everything below comes from the published
images, and the compilation was started here.

## 0. The three measured images

| Item | Source | Size | SHA256 |
|---|---|---|---|
| vivo `system` | vivo OTA `17.0.14.9.W10.V000L1` | 9 803 005 952 | `63764f191d1fa43021f262375019478eb30da596ebadb94cf8b3bb05dbad62d3` |
| vivo `system_ext` | same OTA | 357 175 296 | `5b60383b102257b080bb2acabd0ca552ac8b0452489351912fa512950337f902` |
| vivo `product` | same OTA | 398 643 200 | `a27190ef81d845c4f196c59241950530cfaa16f8b91b0aca138449415098617c` |
| LineageOS 24.0 `vendor` | nightly `20261211` | 253 452 288 | `6c2103a13647cba3166ba19744908745ea0db5bb876f116261b48d653195246a` |
| Android 11 `odm` | `OriginOS7-base-x1s.zip`, `base-v1.0.0` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` |

How they were obtained, without unpacking more than needed:

```sh
# the vivo OTA: payload.bin is stored without compression at offset 61 of the zip
curl -r 61-12971539666 -o payload.bin \
  https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip
# payload.bin 12 971 539 606 bytes, sha256 f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1
payload-dumper-go -p system,system_ext,product payload.bin   # 9.8 GB + 357 MB + 399 MB

# the LineageOS vendor
unzip lineage-24.0-20261211-nightly-x1s-signed.zip vendor.new.dat.br vendor.transfer.list
brotli -d vendor.new.dat.br && sdat2img vendor.transfer.list vendor.new.dat vendor.img

# the policy files only, with erofs-utils
fsck.erofs --extract=sysx --path=/system/etc/selinux system.img
fsck.erofs --extract=vendx --path=/etc/selinux vendor.img
fsck.erofs --extract=odmx --path=/etc/selinux odm.img
```

Trap met: in the vivo `system` image, `/etc` is a **symbolic link** to
`/system/etc`. `fsck.erofs --path=/etc/selinux` fails (`failed to lookup`). The
path to read is `/system/etc/selinux`.

## 1. What is present, value by value

### 1.1 `/system/etc/selinux` of the vivo system

| File | Bytes | SHA256 |
|---|---|---|
| `plat_sepolicy.cil` | 3 306 141 | `6192f5c5d84fda7027b53d64db536d10ae1cee31c52ba38ed3d673b75c14dcbd` |
| `plat_sepolicy_and_mapping.sha256` | 65 | `fd73d5f61b57c5a5b40a747d391d4b9a61007122def418a45fbd5d94350523e6` |
| `plat_sepolicy_genfs_202504.cil` | 142 | — |
| `plat_sepolicy_genfs_202604.cil` | 234 | — |
| `plat_sepolicy_genfs_202704.cil` | 303 | — |
| `mapping/202404.cil` | 167 343 | `af4552504d575dcbf1f710f434106bf1cc6af047d214fe1845f563a20bffcc5e` |
| `mapping/202404.compat.cil` | 572 | — |
| `mapping/202504.cil` | 170 261 | `12a33727f2997d6f2a0f6a58250a002d0fd97c691a80c8a8f680a4d337f6fc3d` |
| `mapping/202504.compat.cil` | 1 742 | — |
| **`mapping/202604.cil`** | **234 191** | **`34f9db1571f43aab25ee785130fb2a080c99a49bd87a8a8a4f5c574969b5365e`** |
| `mapping/31.0.cil` + `.compat.cil` | 142 585 + 347 | — |
| `mapping/32.0.cil` + `.compat.cil` | 142 693 + 347 | — |
| `mapping/33.0.cil` + `.compat.cil` | 150 573 + 1 090 | — |
| `mapping/34.0.cil` + `.compat.cil` | 156 924 + 1 317 | — |
| `plat_file_contexts` | 50 553 | — |
| `plat_property_contexts` | 127 757 | — |
| `plat_service_contexts` | 47 192 | — |
| `plat_hwservice_contexts` | 8 865 | — |
| `vivodebug_plat_sepolicy.cil` | 3 449 505 | — |

The mapping versions present: **`202404`, `202504`, `202604`, `31.0`, `32.0`,
`33.0`, `34.0`**. There is **no** `202604.compat.cil`; `init` tests that file
and ignores it when it is missing, without an error.

Raw values that count:

```
/system/etc/selinux/plat_sepolicy_and_mapping.sha256
0756670a58b2a62b3484b82538f32dc3a96d94e51018d69b029daafa5dddc29f

/system/bin/secilc   403 848 bytes, mode 0700
```

**`/system/etc/selinux/plat_sepolicy_vers.txt` does not exist.** That is not an
anomaly: the only copy `init` reads is
`/vendor/etc/selinux/plat_sepolicy_vers.txt` (`system/core/init/selinux.cpp`,
`GetVendorMappingVersion()`). The vivo system does not write that file, and
`init` does not look for it there.

### 1.2 vivo `system_ext` and `product`

| File | Bytes |
|---|---|
| `system_ext_sepolicy.cil` | 923 920 |
| `system_ext_sepolicy_and_mapping.sha256` = `962eb95a6750c6b22bc06b24b93bdbf082bccd63ba905b46930bba1b97d7980a` | 65 |
| `system_ext/mapping/202604.cil` | 28 390 |
| `product_sepolicy.cil` | 1 (one newline) |
| `product/mapping/202604.cil` | 1 |

The vivo `product` carries no policy and no `product_sepolicy_and_mapping.sha256`
hash file.

### 1.3 `/vendor/etc/selinux` of the LineageOS 24.0 `vendor`

| File | Bytes | Value / SHA256 |
|---|---|---|
| `plat_sepolicy_vers.txt` | 7 | **`202604`** |
| `genfs_labels_version.txt` | 7 | `202604` |
| `plat_pub_versioned.cil` | 594 560 | `cbd8205a1ca900502d7fa5d8c3ff4c28f2951eb3fa26c5a4b9d6076488463769` |
| `vendor_sepolicy.cil` | 423 637 | `92cb11727f28a5d3cc370d7de8fa053147cdf90b53c25c4d2a4fb1409a4320ec` |
| `precompiled_sepolicy` | 951 840 | `9e96f8ea091affc4bc4dc18144e9791265742c72bcdfac82a5cac713e36af0f3` |
| `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` | 65 | `ff3041d3a7edff36c930712e8b316d1746f0d9bb178cba6215705d64257e51ad` |
| `precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256` | 65 | `265b8dffa67596afc5835589bd0e982c41c7c3cd4dc001381722850bae0363bb` |
| `precompiled_sepolicy.product_sepolicy_and_mapping.sha256` | 65 | `75a11da44c802486bc6f65640aa48a730f0f684c5c07a42ba3cd1735eb3fb070` |

### 1.4 The Android 11 `odm`, and why it is read first

`odm.img` holds only ten files and one precompiled policy:

| File | Bytes | SHA256 |
|---|---|---|
| `etc/selinux/precompiled_sepolicy` | 994 310 | `d39d98c3051408c417fc69bb1f77122297a254cd081b1f5dfc080d6eda588609` |
| `etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` | 65 | `da13f4f748fa13de69ccba12eb00c59f83fb7a3e5311ecef2126c8233e699488` |
| `etc/selinux/precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256` | 65 | `cdb5ba6a8a2a5d276451126ced611cd57ef786d0529d28509577c5e040903d62` |
| `etc/selinux/precompiled_sepolicy.product_sepolicy_and_mapping.sha256` | 65 | `38acb15d02d5ac0f2a2789602e9df950c380d2799b4bdb59394e4eeabdd3a662` |

Content of the three hash files:

```
plat       ce604792a5d11583da397cdeed1a82a7ca4871b12b626997ca4d7032b0e74078
product    e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855   (sha256 of nothing)
system_ext 91879628b93e72ae66d7341f1fae021985e5c6759f98cb8193d7a85fd1fe779d
```

The `build.prop` of that `odm` says `ro.odm.build.version.sdk=30`, release `11`,
fingerprint `samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys`.

Two measured points, and one correction to `docs/SEPOLICY.md`:

- that `odm` **does not contain** `odm_sepolicy.cil`, nor `odm_file_contexts`,
  nor `plat_sepolicy_vers.txt`. Its policy is only the precompiled one. `init`
  tests `odm_sepolicy.cil` and ignores it when it is missing: nothing to compile
  on the `odm` side.
- `init` reads `/odm/etc/selinux/precompiled_sepolicy` **before**
  `/vendor/etc/selinux/precompiled_sepolicy` (`FindPrecompiledSplitPolicy()`,
  `access()` on both paths in that order). That is the only effect of the `odm`
  on SELinux.

Why that precompiled policy cannot be loaded: `init` keeps it only if the system
hashes equal the ones written next to it. Here:

| Part | vivo system | Next to the precompiled policy (Android 11 odm) |
|---|---|---|
| `plat` | `0756670a…c29f` | `ce604792…4078` |
| `system_ext` | `962eb95a…980a` | `91879628…779d` |
| `product` | file absent | `e3b0c442…b855` |

All three differ, and the `product` one even makes the comparison fail (`init`
returns an error when the side file exists without its system counterpart).
`init` logs the difference then compiles. The `odm` precompiled policy is
therefore a false start with no consequence, not a block.

## 2. Verdict: yes, `secilc` can produce the policy

The exact list `init` passes to `secilc` in this port, and the measured state:

| Argument of `init` | File | State |
|---|---|---|
| platform policy | `/system/etc/selinux/plat_sepolicy.cil` | present, 3 306 141 B |
| mapping of the `vendor` | `/system/etc/selinux/mapping/202604.cil` | **present, 234 191 B** |
| `plat` `.compat` mapping | `/system/etc/selinux/mapping/202604.compat.cil` | absent -> ignored by `init` |
| `system_ext` | `/system_ext/etc/selinux/system_ext_sepolicy.cil` | present, 923 920 B |
| `system_ext` mapping | `/system_ext/etc/selinux/mapping/202604.cil` | present, 28 390 B |
| `product` | `/product/etc/selinux/product_sepolicy.cil` | present, empty |
| `product` mapping | `/product/etc/selinux/mapping/202604.cil` | present, empty |
| versioned public interfaces | `/vendor/etc/selinux/plat_pub_versioned.cil` | present, 594 560 B |
| `vendor` policy | `/vendor/etc/selinux/vendor_sepolicy.cil` | present, 423 637 B |
| `odm` | `/odm/etc/selinux/odm_sepolicy.cil` | absent -> ignored by `init` |
| genfs labels | `/system/etc/selinux/plat_sepolicy_genfs_202604.cil` | present |
| the compiler | `/system/bin/secilc` | present, 403 848 B |

Real compilation, with the same option line as `init` (`-m -M true -G -N`):

```sh
secilc -m -M true -G -N -c 33 -o policy \
  plat_sepolicy.cil mapping/202604.cil \
  system_ext_sepolicy.cil mapping/202604.cil product_sepolicy.cil mapping/202604.cil \
  plat_pub_versioned.cil vendor_sepolicy.cil plat_sepolicy_genfs_202604.cil
# EXIT=0, policy of 1 139 690 bytes
```

Result: **no error, no unknown type, no refused rule.** The Lineage `vendor`
policy and the vivo platform compile together.

Two bench differences, which do not change the conclusion:

1. The Debian `secilc` (libsepol 3.12) **cannot** read `(nlmsg …)`, the
   `allowxperm` extension of Android 17 (`app_neverallows.te`, `auditctl.te`).
   The compilation above therefore uses a `secilc` built from
   `platform/external/selinux` (AOSP libsepol, which knows `nlmsg`).
2. That libsepol does not know the `(policycap functionfs_seclabel)` of the vivo
   system yet. One line removed for the test (`cil_verify` refuses a *capability*
   name unknown to the library). It is not a type, not a rule: it cannot create
   or hide a conflict between `vendor` and platform.

The real `init` of the phone has neither of those two problems: its `secilc` is
the one of the vivo image, built with the same libsepol as its policy.

## 3. If a part were missing: the options, ranked

None is missing here. The order stays useful the day the system changes.

### Option 1 — remove the precompiled policy of the `odm` (no risk)

Delete `odm/etc/selinux/precompiled_sepolicy` and its three `.sha256` files.

- What it breaks: nothing at run time. `init` skips the `odm` and goes to the
  `vendor`, whose precompiled policy is also refused by the hashes, then
  compiles.
- For a first boot: acceptable, and even clean. It removes one error line and
  one ambiguity. Here it is useless (the hashes already reject it), so keep it
  for another day.
- What not to do, on the other hand: delete only one `.sha256`. `init` then
  returns a read error, still with no consequence, but the diagnostic becomes
  false.

### Option 2 — copy `mapping/202604.cil` from a LineageOS 24.0 system (dangerous)

- What it breaks: the mapping is not a neutral file. It is computed from the
  platform policy: it links the old type names to the ones of the platform. The
  Lineage mapping describes the Lineage types, not the vivo ones. At best
  `secilc` refuses (`type in mapping not defined`), at worst it compiles and the
  `vendor` policy applies to the wrong types.
- For a first boot: no. It is the false good idea of this file: it looks like it
  fills a missing part while it breaks a present one.

### Option 3 — change the version declared in the `vendor` (useless here)

Write `202504` in `/vendor/etc/selinux/plat_sepolicy_vers.txt` to take the
`202504` mapping of the system.

- What it breaks: `plat_pub_versioned.cil` of the `vendor` is built for
  `202604`. `init` passes it anyway, and the version 202604 types the `vendor`
  policy refers to do not exist in the 202504 mapping -> compilation failure,
  so an `init` panic. `genfs_labels_version.txt` would also stay on `202604`:
  `init` would take `plat_sepolicy_genfs_202604.cil` with a 202504 mapping, so
  labels of a newer revision than the compiled policy.
- For a first boot: no. It is good only if the `vendor` is rebuilt for the
  chosen version.

## 4. `probe.sh`: the answer in one line

`hw/sepolicy/probe/probe.sh` applies the tests of `init`, in its order, and
writes one line only: `OK` or `MANQUE: <file>`.

```sh
# on a tree (system/, vendor/, odm/)
sh hw/sepolicy/probe/probe.sh --root work/vivo/root

# directly on the images, with erofs-utils in PATH
sh hw/sepolicy/probe/probe.sh --img work/vivo/out

# the same, with the detail on stderr
sh hw/sepolicy/probe/probe.sh --root work/vivo/root -v
```

Results measured on the real files of this page:

| Case | Output |
|---|---|
| vivo system + Lineage 24.0 `vendor` + Android 11 `odm` | `OK` |
| the same without `mapping/202604.cil` | `MANQUE: system/etc/selinux/mapping/202604.cil` |
| the same without `vendor/etc/selinux/plat_sepolicy_vers.txt` | `MANQUE: vendor/etc/selinux/plat_sepolicy_vers.txt` |

Exit codes: `0` OK, `1` MANQUE, `2` the tool could not look (usage, missing
image, missing `erofs-utils`). A `2` is not a verdict.

What it does not do: it does not compile. It checks the files and the hashes,
not the type conflicts. The compilation of section 2 is the proof that those
files compile; `probe.sh` says whether we may still try.

Preflight: `probe.sh` is not wired into `tools/preflight/`. That task was
limited to `hw/sepolicy/probe/` and to this document. The wiring is one line in
`tools/preflight/checks.tsv` plus one call, to be done in a separate task.

## 5. What is not verified

- **No real boot.** The policy compiles; the kernel may still refuse it (kernel
  policy version), and a service may be refused at run time. The first `dmesg`
  remains the only proof.
- The `policycap functionfs_seclabel` was not compiled (absent from the libsepol
  used here).
- The `-c` of `init` is a constant of its own build, which cannot be read in the
  files. The compilation goes from `-c 30` to `-c 33`; above that, it is the
  libsepol of the bench that refuses, not the policy.
- `system_dlkm` and `vendor_dlkm` have no policy of their own; not looked at.
