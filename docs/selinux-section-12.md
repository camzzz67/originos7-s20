## 12. The SELinux policy: what compiles, and what does not

Status: 14 December 2026. English section. No phone was flashed, and the pinned
`boot.img` was not touched.

`init` loads one policy before any Android process starts. If the policy does
not build, the phone stops on `Unable to open SELinux policy`
(`system/core/init/selinux.cpp:424`, cited by `hw/sepolicy/precompiled.sh`),
before `logcat` exists.

### 12.1 The sources, and which of them are in hand

| File | Partition | Size | Here | Real copy lives in |
|---|---|---|---|---|
| `plat_sepolicy.cil` | `system` | not measured | **no** | the vivo `system.img`, 7 313 661 952 bytes |
| `mapping/30.0.cil` | `system` | 123 876 bytes | **yes** (`hw/sepolicy/mapping/30.0.cil.b64`) | taken from the `y2s` reference image |
| `mapping/30.0.compat.cil` | `system` | 2 759 bytes | **yes** | same source |
| `system_ext_sepolicy.cil` | `system_ext` | not measured | **no** | `system_ext.img`, 357 175 296 bytes |
| `product_sepolicy.cil` | `product` | not measured | **no** | `product.img`, 587 452 416 bytes |
| `vendor_sepolicy.cil` | `vendor` | not measured | **no**: a 584-byte fixture only | the factory `vendor.img`, 1 072 431 104 bytes |
| `plat_pub_versioned.cil` | `vendor` | not measured | **no** | same image (594 560 bytes in the Lineage image) |
| `precompiled_sepolicy` | `vendor` | not measured | **no** | same image: the Android 11 binary policy |

Measured here on 14 December 2026: `30.0.cil` decompresses to 123 876 bytes,
sha256 `006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd`,
2 214 lines, 80 `(type …)` declarations, 1 084 `expandtypeattribute`
statements. `30.0.compat.cil` has 35 lines.

### 12.2 The compiler used, and its ceiling

Debian `secilc` **3.4-1** (`deb.debian.org/debian/pool/main/s/secilc/`). It is
the CIL compiler that AOSP builds from `external/selinux`. What matters is the
policy version it can write, and that was measured:

```
-c 33   accepted
-c 34   Policy version must be between 15 and 33
-c 37   Policy version must be between 15 and 33
```

So the range is **15 to 33**. Android 13 asks for 33: enough for that target.
The vivo platform is Android 17, and `init` runs the system's own
`/system/bin/secilc`, so a policy built here could not become the phone's
precompiled policy even with complete inputs.

### 12.3 The four runs, and their exact output

| Run | Command | Exit | First line of `stderr` |
|---|---|---|---|
| A | `secilc -c 33 -o a.bin 30.0.cil` | 254 | `Failed to resolve expandtypeattribute statement at 30.0.cil:83` |
| B | `secilc -c 33 -o b.bin 30.0.cil 30.0.compat.cil vendor_sepolicy.cil` | 254 | same line as A |
| C | `secilc -c 33 -o c.bin vendor_sepolicy.cil` (the fixture) | 254 | `Failed to resolve typeattributeset statement at vendor_sepolicy.cil:7` |
| D | `secilc -c 30 -o d.bin vendor_sepolicy.cil` | 254 | same line as C |

Each run also prints `Failed to resolve AST` and `Failed to compile cildb: -2`,
and writes no output file.

### 12.4 What the errors are, and are not

**Not a policy version mismatch.** Run D repeats run C with `-c 30` and gives
the same text. Runs A and B accept `-c 33` without a word about the version. No
line of any run names `policyvers`.

**Missing definitions, in two places.**

- `30.0.cil:83` is `(expandtypeattribute (DockObserver_service_30_0) true)`.
  That type is declared in `plat_pub_versioned.cil`, on the vendor side, which
  is absent.
- `vendor_sepolicy.cil:7` is `(typeattributeset domain (hal_audio_default))`.
  The `domain` attribute comes from the platform policy.

**The mapping is an overlay.** It declares 80 platform types and adjusts 1 084
attributes, then expects the platform policy and the versioned public CIL to
exist. Alone it is not a policy, and no command turns it into one.

### 12.5 The verdict

**The policy does not compile from the sources available here.** No
`precompiled_sepolicy` was produced, so its size, sha256, policy version and
rules per class **do not exist**. None is invented.

What is missing, in the order the compile needs it:

1. `plat_sepolicy.cil` (vivo platform policy), system partition.
2. `system_ext_sepolicy.cil`, system_ext partition.
3. `product_sepolicy.cil`, product partition.
4. `vendor_sepolicy.cil` and `plat_pub_versioned.cil` (factory `x1s` vendor),
   vendor partition.
5. A `secilc` that writes the policy version the vivo `init` asks for.

None of the five is downloadable: the system image is 7.3 GB and unpublished,
and the release that holds the vendor image has no asset on the active account.

### 12.6 The option kept: compile on the phone, not here

`init` already compiles when it finds no usable `precompiled_sepolicy`
(`selinux.cpp:250`, then `:263`). On the phone every input exists, because they
come from the partitions. The only missing file is
`system/etc/selinux/mapping/30.0.cil`, and this repository ships it and
`ci/build16.sh` refuses to build without it.

The factory vendor carries a policy built for its own Android 11 system; its
hash sidecars cannot match the vivo hashes, so `init` rejects it and compiles.
Make that path explicit:

```sh
sh hw/sepolicy/precompiled.sh --check  --tree work/vivo/root   # read only
sh hw/sepolicy/precompiled.sh --apply  --tree work/vivo/root   # move the rejected file aside
sh hw/sepolicy/precompiled.sh --revert --tree work/vivo/root   # put it back
```

`--apply` moves a hash-rejected file to `.sepolicy-precompiled-backup/`. It
disables nothing: the policy is still loaded, and still enforced.

Expected result, and its limit: this shape compiled once already. The `y2s`
reference, an Android 17 system with an Android 11 vendor, produced a policy of
1 534 334 bytes, and 1 553 746 bytes with `30.0.compat.cil`
(`hw/sepolicy/mapping/README.md`). `PD2609` is not `y2s`: a reason to expect
success, not a proof.

### 12.7 Why permissive is not the answer to this failure

- `androidboot.selinux=permissive` does not skip the compile. The mode applies
  after a policy is loaded; when the load fails, `init` stops at `:424`.
- It would need a new `boot.img`. The pin carries
  `androidboot.hardware=exynos990 loop.max_part=7` and no SELinux flag. This
  work does not touch the pinned image.
- `hw/sepolicy/02-vendor-permissive.sh` writes `(typepermissive …)` for vendor
  domains *inside* a loaded policy. That is for chasing refusals after a first
  boot, never for a policy that fails to load. While it is applied, a refusal
  leaves no blocking trace, so it is temporary and `--revert` comes before any
  claim that a function works.

### 12.8 What would close this for good

1. Extract `etc/selinux/plat_sepolicy.cil`, the `system_ext` and the `product`
   policy text from the vivo `system.img`.
2. Extract `vendor_sepolicy.cil` and `plat_pub_versioned.cil` from the factory
   `vendor.img`.
3. Run the four commands of 12.3 with a `secilc` that reaches the vivo policy
   version, then record size, sha256, version and rules per class.
4. Compare the recomputed hash with the platform's
   `plat_sepolicy_and_mapping.sha256`, the way `precompiled.sh` does.

### 12.9 What this section does not prove

- The compile on the phone never ran here: no policy of this ROM exists, in any
  size.
- 1 534 334 bytes is the `y2s` result, on another device.
- 33 is the ceiling of the compiler used here, not what the vivo system asks
  for.
