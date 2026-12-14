# SELinux: the state of the `vendor`, the permissive first boot, the collection

The `vendor` of the port becomes the one of LineageOS 24.0 `x1s`. That `vendor`
carries a precompiled SELinux policy made for *its* system. The vivo system has
another policy. This document measures both sides, says what stops the boot and
what does not, and gives four tools to pass the first boot and then return to
`enforcing`.

The tools are in [`hw/sepolicy/`](../hw/sepolicy/README.md).

The values below are measured in the files; the behaviour of a real boot is
deduced from the `init` code, not observed.

## 0. What was read, and how

On 2026-12-13, from the official zip:

```sh
curl -LO https://mirrorbits.lineageos.org/full/x1s/20261211/lineage-24.0-20261211-nightly-x1s-signed.zip
# 1 222 111 228 bytes
# sha256 e2ad35f2f789182b351649c0c3b017ef1c65eb2a5d485fd66f16749b02465480
unzip -o lineage-24.0-20261211-nightly-x1s-signed.zip vendor.new.dat.br vendor.transfer.list
# 171 582 813 bytes -> brotli -> 253 452 288 bytes -> sdat2img
```

| Item | Measured value |
|---|---|
| `vendor.img` | 253 452 288 bytes, sha256 `6c2103a13647cba3166ba19744908745ea0db5bb876f116261b48d653195246a` |
| file system | EROFS, 4096 block, `LZ4_0PADDING` (`feature_incompat=0x1`), 60 698 blocks |
| `/vendor/etc/selinux` | 20 files, listed in section 1 |

The sha256 is the one of `hw/vendor/vendor-images.sha256`: it is indeed the image
the docs describe. `01-state.sh` reproduces those values and adds the following
ones.

Limit of that measurement, on 13 December: the files stored with the EROFS
"compact layout" are LZ4 compressed and could not be decompressed then
(`erofs-utils` was not available). Their **size** was measured, their **content**
not. The content was read later, and [`SEPOLICY-PROBE.md`](SEPOLICY-PROBE.md) and
[`SEPOLICY-VENDOR.md`](SEPOLICY-VENDOR.md) carry those readings. The command that
finished the work, on a machine with `erofs-utils`:

```sh
fsck.erofs --extract=work/x/lvend work/vendor/vendor.img
sha256sum work/x/lvend/etc/selinux/*
```

## 1. The measured state of the policy

Files of `/vendor/etc/selinux` in the LineageOS 24.0 `vendor`:

| File | Bytes | What it is |
|---|---|---|
| `plat_sepolicy_vers.txt` | 7 | expected platform policy version: **`202604`** |
| `genfs_labels_version.txt` | 7 | `202604` |
| `precompiled_sepolicy` | 951 840 | ready-made binary policy, for its own system |
| `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` | 65 | expected: `ff3041d3a7edff36c930712e8b316d1746f0d9bb178cba6215705d64257e51ad` |
| `precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256` | 65 | expected: `265b8dffa67596afc5835589bd0e982c41c7c3cd4dc001381722850bae0363bb` |
| `precompiled_sepolicy.product_sepolicy_and_mapping.sha256` | 65 | expected: `75a11da44c802486bc6f65640aa48a730f0f684c5c07a42ba3cd1735eb3fb070` |
| `plat_pub_versioned.cil` | 594 560 | versioned public interfaces |
| `vendor_sepolicy.cil` | 423 637 | source of the `vendor` policy, compiled at boot |
| `vendor_file_contexts` | 49 496 | file labels |
| `vendor_service_contexts` | 3 845 | AIDL service labels |
| `vendor_hwservice_contexts` | 1 373 | HIDL service labels |
| `vndservice_contexts` | 938 | vnd services |
| `vendor_property_contexts` | 3 748 | property labels |
| `vendor_mac_permissions.xml` | 2 059 | `mac_permissions` |
| `vendor_keystore2_key_contexts` | 171 | keystore2 keys |
| `vendor_tee_service_contexts` | 169 | TEE services |
| `selinux_denial_metadata` | 0 | empty |
| `vendor_seapp_contexts` | 0 | empty |

Hashes of the files this machine could read in full:

| File | sha256 |
|---|---|
| `plat_sepolicy_vers.txt` | `9ccf1380024ff3eada859a5835f3358166aa75c36cb0b2c16dcfccad7131940a` |
| `genfs_labels_version.txt` | `9ccf1380024ff3eada859a5835f3358166aa75c36cb0b2c16dcfccad7131940a` |
| `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` | `152105f88754b281b2400f2ad367095d8e9e38dceaed41532ef7ed811842a3f9` |
| `precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256` | `c98c99fa2b3d41ab22c78d3d6c4beb76670203bb62af4b678968c443d04b9561` |
| `precompiled_sepolicy.product_sepolicy_and_mapping.sha256` | `c94f4b432da8b59c46dc555a91b033ff28fca1e2b5a1ecdadf56fd59f96e2c1e` |
| `vendor_hwservice_contexts` | `e643d319fe1440df0ee43fe27838eadc7ca7aa7c17fdde3e4d80f771c03842b3` |
| `vendor_property_contexts` | `0bed15b9c71a09533c4cff75f2da6319d269bfdb439712c830d829000e3ac46d` |
| `vendor_service_contexts` | `f0970924607f02e70c45ebab5dd49b75d88657a0b187fa8999627d8126b095ab` |

The content of `vendor_service_contexts` and `vendor_hwservice_contexts` shows
that this `vendor` still serves the Samsung extensions:
`vendor.samsung.hardware.keymint.ISehKeyMintFactory`,
`vendor.samsung.hardware.radio.bridge.ISehRadioBridge`,
`vendor.samsung.hardware.biometrics.fingerprint::ISecBiometricsFingerprint`.
The `vendor` is Lineage, but the Samsung blobs are there.

## 2. In which mode the phone boots

**`enforcing`, always.** It is not a setting: it is the build of `init`.

- `system/core/init/selinux.cpp`: `IsEnforcing()` reads
  `androidboot.selinux=permissive` only if `ALLOW_PERMISSIVE_SELINUX` is true.
- `system/core/init/Android.bp`: that constant is `1` only for `debuggable`
  builds, so `userdebug` and `eng`. A `user` build sets it to `0` and ignores the
  kernel command line.

The Lineage `vendor` adds nothing: no `etc/selinux` file makes a domain
permissive, and no property changes the mode. A `setenforce 0` from `adb shell`
fails, for lack of the `security setenforce` permission.

Consequence: "boot permissive" is not obtained by a boot option here. It has to
be written into the policy (section 4).

## 3. What the vivo system must provide

`init` chooses between two paths, and that is the only thing that decides the
boot.

### 3.1 The precompiled policy, if the hashes match

`init` reads `/system/etc/selinux/plat_sepolicy_and_mapping.sha256` and compares
it with the text of the `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256`
file of the `vendor`. Same principle for `system_ext` and `product`. Those hashes
are the ones of the system the `vendor` was built for. The vivo system changes
its platform policy, so its hash will differ from `ff3041d3…e51ad`: **the
precompiled policy of the `vendor` will be refused.**

### 3.2 The compilation at boot, otherwise

`init` then starts `/system/bin/secilc` with, in this order:

```
/system/etc/selinux/plat_sepolicy.cil
/system/etc/selinux/mapping/202604.cil        <- the version comes from the vendor
[/system_ext/etc/selinux/system_ext_sepolicy.cil]
[/product/etc/selinux/product_sepolicy.cil]
/vendor/etc/selinux/plat_pub_versioned.cil    <- required
/vendor/etc/selinux/vendor_sepolicy.cil       <- required
[/odm/etc/selinux/odm_sepolicy.cil]
```

Two conditions therefore live **on the system side**, and the `vendor` cannot
fill them:

1. `/system/etc/selinux/mapping/202604.cil` must exist. It is the version that
   `plat_sepolicy_vers.txt` asks for. An Android 17 system built on the same
   AOSP revision provides it; an older system does not. It is present in the
   vivo system: 234 191 bytes, sha256
   `34f9db1571f43aab25ee785130fb2a080c99a49bd87a8a8a4f5c574969b5365e`
   (`SEPOLICY-PROBE.md` section 1.1).
2. `plat_sepolicy.cil` must accept, with `plat_pub_versioned.cil`, the types the
   `vendor` refers to.

### 3.3 The two failures, and what they do

| Failure | What `init` does | What it gives |
|---|---|---|
| the `mapping/202604.cil` file is missing, or `secilc` refuses a type | `init: /system/bin/secilc: …`, then `init: Unable to open SELinux policy`, then `LOG(FATAL)` | boot loop **before** any Android log. No `avc:` appears: no policy was loaded. |
| the policy compiles, but services are refused | the policy is loaded, the refusals are traced | black screen, or a frozen interface, with `avc: denied` all over `dmesg` |

Permissive mode covers only the second failure. On the first it changes nothing:
with no policy loaded, there is no refusal to allow.

### 3.4 The `odm`: read before the `vendor`

`init` reads `/odm/etc/selinux/precompiled_sepolicy` **before** the one of the
`vendor`. The `odm` of this port is still the Android 11 image, and it holds a
precompiled policy (`docs/VENDOR.md` section 1). `init` compares its three
hashes with the ones of the vivo system, logs the difference, and compiles.

The `odm` holds no `odm_sepolicy.cil`: `init` tests that file and skips it when
it is missing, so there is nothing to compile on the `odm` side, and the Android
11 policy is never loaded (`SEPOLICY-PROBE.md` section 1.4). The `odm` has one
effect only: `init` looks at it first.

## 4. The fix: permissive on the `vendor` only

### 4.1 What it writes

`02-vendor-permissive.sh` adds to `vendor_sepolicy.cil` a block of
`typepermissive` declarations, one per domain:

```
; --- OriginOS7 first-boot permissive (hw/sepolicy/02-vendor-permissive.sh)
(typepermissive hal_audio_default)
(typepermissive hal_camera_default)
```

The CIL keyword is `typepermissive`, not `permissive`: `(permissive x)` is a
syntax error and would fail the compilation, so the boot.

By default, the list holds only the domains **declared by the `vendor` itself**
(`(typeattributeset domain (…))` in its CIL): no name is invented, so the
compilation cannot fail on an unknown type. To cover the hardware domains of the
platform, they must be named:

```sh
sh hw/sepolicy/02-vendor-permissive.sh --tree work/x/lvend \
    --domain-preset hal --allow-unknown --apply
```

A type name that does not exist fails **the whole** compilation, so the boot.
That is why the script refuses by default a name it does not find, and why
`--allow-unknown` is needed to override it.

Why that block is active: `init` reads `vendor_sepolicy.cil` only when it
compiles (section 3.2). As the hashes do not match (section 3.1), that is the
case. If the precompiled policy were accepted one day, the block would be
ignored without an error.

### 4.2 The risk, in one sentence

During that permissive first boot, every SELinux refusal becomes an access
granted with no blocking trace: a service may read or write what it should not,
and the failure may simply move further along the boot.

### 4.3 Return to `enforcing`

```sh
sh hw/sepolicy/02-vendor-permissive.sh --img work/vendor/vendor.img --revert
```

`--apply` keeps the original image as `vendor.img.orig`. `--revert` copies it
back in place and checks its sha256: the return is identical to the byte. In
`--tree` mode, the original CIL is kept as `vendor_sepolicy.cil.orig` and the
return is checked the same way.

The moment to return: when `03` and `04` no longer produce a `permissive=0`
refusal that counts.

### 4.4 What it does not do

- It does not make a boot that fails the compilation permissive (section 3.3).
- It touches neither the platform, nor `odm`, nor `boot`.
- It does not replace a correct rule with a broad one.

## 5. Collecting the evidence

```sh
sh hw/sepolicy/03-collect-denials.sh --wait 240 --out reports/selinux-1
```

`--wait` waits for the phone to answer, to be there at the first boot. The script
reads only `getprop`, `getenforce`, `dmesg`, `logcat` and
`/data/misc/audit/audit.log`. It writes:

| File | Content |
|---|---|
| `raw/props.txt` | real mode, `policyvers`, build type |
| `raw/dmesg.txt` | kernel log, where the `avc:` lines arrive |
| `raw/logcat.txt` | all the buffers |
| `denials.raw` | every `avc:` line, as it is |
| `denials.tsv` | one line per distinct refusal, counted, sorted |
| `denials.txt` | the same, readable, first 40 |
| `REPORT.md` | summary and next command |

The permissions of one refusal vary from line to line (`read` then `open`): they
are merged, not counted twice. `pid`, `comm`, `path`, `ino` and the timestamp are
dropped, otherwise a refusal in a loop counts as a thousand different refusals.

`dmesg` needs root on a `user` build: `adb root` or Magisk. Without it, the
script says so and goes on with `logcat`.

## 6. From refusals to candidate rules

```sh
python3 hw/sepolicy/04-gen-allow.py --input reports/selinux-1/denials.raw \
    --out reports/selinux-1/rules
```

Output: `candidate.te` and `REPORT.md`. One rule per (source, target, class)
triple, permissions gathered, sorted by frequency. Example on a test entry:

```
# 3 hit(s), 3 denied, 0 permissive=1
# WARNING: target `vendor_configs_file` is a whole class of files: narrow it
allow hal_audio_default vendor_configs_file:file { open read };
```

**Warnings the tool gives.** A broad `allow` rule hides a real problem: it makes
a broken service work and removes the trace of the cause. The tool therefore
flags:

- a source on the boot path (`init`, `ueventd`, `vold`, `system_server`): the
  rule moves the failure, it does not repair it;
- a target that is too broad (`vendor_file`, `sysfs`, `device`…): a dedicated
  type is needed;
- a sensitive class (`security`, `property_service`, `capability`): the rule
  changes what the domain can do on the whole phone;
- ten permissions and more;
- `write` on a shared type;
- the lines already in `permissive=1`: the access happened, only the trace is
  missing;
- a nearby `allow` already present in a policy given with `--policy-text`.

Method: **one rule, one boot, one collection.** A rule that comes back is not the
rule that was missing.

## 7. The camera policy: compiled or not?

Measured answer for the repository: **no, it is compiled nowhere.**

- `hw/camera/gcam/sepolicy/gcam_config.te` declares `gcam_config` and uses it as
  `u:r:gcam_config:s0` in `product/etc/init/gcam-first-boot.rc`.
- That file is not in the device tree of LineageOS: it is in this repository, so
  absent from the LineageOS 24.0 `vendor`.
- No file of `ci/` or `.github/` names `sepolicy`, `secilc`, `BOARD_SEPOLICY` or
  `gcam_config` (checked by search in both folders). Nothing compiles it in the
  current ROM.

Run-time consequence: `init` refuses to start the `gcam-first-boot` service
(domain does not exist), writes an error, and the `copy`/`symlink` lines of its
`.rc` run anyway. The application can get its configuration file over `adb`.

`01-state.sh` checks the other half:

```sh
sh hw/sepolicy/01-state.sh --tree work/x/lvend --check-type gcam_config
# WARN gcam_config: MISSING from the compiled vendor policy
```

The day it answers `compiled into vendor_sepolicy.cil`, the policy is really in
the image.

**How to install it.** Three paths, from the cleanest to the riskiest:

1. Compile the policy with the file: put `gcam_config.te` in the device tree
   (`device/samsung/exynos990-common/sepolicy/vendor/`), build `vendor.img`,
   check with `01-state.sh`. It is the only path that produces a consistent
   policy.
2. Add the equivalent CIL by hand into `vendor_sepolicy.cil`. Possible, because
   the `.te` macros (`init_daemon_domain`, `unix_socket_connect`) are already
   expanded in that CIL. Do it with `secilc` at hand to check the compilation: a
   syntax error here stops the boot.
3. Do not install the policy and let the `.rc` do its copies: the service fails,
   the rest works. No risk to the boot.

`vendor_file_contexts` has no entry for `/product/bin/gcam-first-boot.sh` either:
the file keeps `product_file`, which is enough to read it. No change is needed
there.

## 8. What remains uncertain without a phone

| Point | Why | How to settle it |
|---|---|---|
| the platform policy version of the vivo system | its image is not published | `adb shell cat /system/etc/selinux/plat_policy_vers.txt`, and `ls /system/etc/selinux/mapping/` |
| the presence of `mapping/202604.cil` | it is the condition of section 3.3 | same command; measured since: present, see `SEPOLICY-PROBE.md` |
| does `init` really compile? | deduced from the hashes, not observed | `dmesg` must show `Compiling SELinux policy` or `init: /system/bin/secilc` |
| the content of `vendor_sepolicy.cil` | read later, see `SEPOLICY-PROBE.md` section 1.3 | `fsck.erofs -x` then `head` |
| the domain names of the `vendor` | they are in that CIL | `grep typepermissive`/`grep typeattributeset` after extraction |
| the effect of the permissive block | no policy was compiled at the time of this page | a boot, then `dmesg | grep avc` |
| the behaviour of the Android 11 `odm` | measured since: its policy is never loaded, see `SEPOLICY-PROBE.md` section 1.4 | `dmesg` at boot, or empty `odm/etc/selinux` |

None of those points is settled by one line in this repository: the phone is
needed, or the image of the vivo system.
