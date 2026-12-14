# SELinux: the hash of the `vendor` precompiled policy, and the boot

Question: the precompiled SELinux policy of the LineageOS 24.0 `x1s` `vendor`
carries a different hash from the one of the vivo `PD2609` system (OriginOS 7,
Android 17). **Does that difference stop the boot?**

Answer: **no.**

Verdict in one sentence: the hash difference does not stop the boot, because it
is exactly the test that makes `FindPrecompiledSplitPolicy()` fail — `init` logs
the difference and compiles the `.cil` files on the fly; the only possible stop
is a failure of that compilation, not the difference itself.

Everything below comes from the real images, and both fix paths were tried on
files. The verdict rests on the `init` code and on those files: that is the
limit of this page.

## 1. The hash formula, and its proof

The hash is not a digest of the binary policy: it is a SHA256 computed over the
**CIL sources**. The build rule is in `system/sepolicy/Android.bp` (branch
`android17-release`), target `plat_sepolicy_and_mapping.sha256_gen`:

```
srcs : [ ":plat_sepolicy.cil", ":plat_mapping_file" ]
cmd  : "cat $(in) | sha256sum | cut -d' ' -f1 > $(out)"
```

So `plat_sepolicy_and_mapping.sha256` = SHA256 of the bytes of `plat_sepolicy.cil`
**followed** by the ones of `mapping/<version>.cil`. Same rule for `system_ext`
and `product`. The `<version>` is the one of the `vendor`:
`/vendor/etc/selinux/plat_sepolicy_vers.txt`, here `202604`.

Recomputed on the files of the vivo system, with the exact command:

| Files hashed (in that order) | SHA256 obtained | File of the system |
|---|---|---|
| `plat_sepolicy.cil` + `mapping/202404.cil` | `73e15abe510729475274b2d169ceac7dccc23365c2af44c5f9b86e56620e3b06` | no |
| `plat_sepolicy.cil` + `mapping/202504.cil` | `6c59d6ca9017634ce19deee8dbace9f427810a8368db5fd446beed50bc407c6b` | no |
| **`plat_sepolicy.cil` + `mapping/202604.cil`** | **`0756670a58b2a62b3484b82538f32dc3a96d94e51018d69b029daafa5dddc29f`** | **yes, identical** |
| `system_ext_sepolicy.cil` + `system_ext/mapping/202604.cil` | `962eb95a6750c6b22bc06b24b93bdbf082bccd63ba905b46930bba1b97d7980a` | yes, identical |

The formula is therefore reproduced to the bit, and it names without ambiguity
the mapping version used: `202604`. That is the value `init` compares with the
copy stored next to the precompiled policy.

## 2. The exact difference, part by part

The three values, as they are, on the measured images (`system`/`system_ext`/
`product` = vivo OTA `17.0.14.9.W10.V000L1`; `vendor` = LineageOS 24.0 nightly
`20261211`; `odm` = Android 11 base):

```
plat        système     0756670a58b2a62b3484b82538f32dc3a96d94e51018d69b029daafa5dddc29f
plat        vendor      ff3041d3a7edff36c930712e8b316d1746f0d9bb178cba6215705d64257e51ad
plat        odm         ce604792a5d11583da397cdeed1a82a7ca4871b12b626997ca4d7032b0e74078

system_ext  système     962eb95a6750c6b22bc06b24b93bdbf082bccd63ba905b46930bba1b97d7980a
system_ext  vendor      265b8dffa67596afc5835589bd0e982c41c7c3cd4dc001381722850bae0363bb
system_ext  odm         91879628b93e72ae66d7341f1fae021985e5c6759f98cb8193d7a85fd1fe779d

product     système     (aucun fichier)
product     vendor      75a11da44c802486bc6f65640aa48a730f0f684c5c07a42ba3cd1735eb3fb070
product     odm         e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  (= sha256 de rien)
```

The difference is total: over the 256 bits of each hash, none shares a prefix
with the one of the system. It is not a mapping version shift (a nearby version
would give `73e15abe…` or `6c59d6ca…`, not `ff3041d3…`): the `vendor` was built
against **another platform policy**, the LineageOS one, and not against the vivo
one.

Three findings that change the conclusion:

1. `init` reads **the `odm` first** (`/odm/etc/selinux/precompiled_sepolicy`),
   before the `vendor` (`selinux.cpp:141-146`). On this phone, the `odm` has a
   precompiled policy: that is the one `init` examines, and it is refused too
   (`ce604792…` ≠ `0756670a…`).
2. The `product` of the vivo system **has no** hash file, while both precompiled
   policies carry one. `init` treats that case as an error (`selinux.cpp:163`),
   so the comparison fails even if the `plat` matched.
3. The `odm` precompiled policy dates from Android 11
   (`ro.odm.build.version.sdk=30`). It must never be loaded on Android 17: the
   refusal by hash is a protection here, not a defect.

## 3. The line of code that decides, and the real consequence

It is not `libselinux` that refuses the precompiled policy: `libselinux` only
receives bytes and passes them to the kernel (`security_load_policy()`,
`selinux.cpp:650`). The hash test is in **`init`**, file
`system/core/init/selinux.cpp`, branch `android17-release` (read on 2026-12-13).

```cpp
// selinux.cpp:141
if (access(odm_precompiled_sepolicy, R_OK) == 0) {          // /odm first
// selinux.cpp:180
    return Error() << actual_id_path << " and " << precompiled_id_path << " differ";
// selinux.cpp:250
if (auto res = FindPrecompiledSplitPolicy(); res.ok()) {    // equal hashes
// selinux.cpp:258
} else { LOG(INFO) << res.error(); }                        // the difference is logged
// selinux.cpp:263
LOG(INFO) << "Compiling SELinux policy";                    // then we compile
// selinux.cpp:424
LOG(FATAL) << "Unable to open SELinux policy";              // the real stop
// selinux.cpp:651
PLOG(FATAL) << "SELinux:  Could not load policy";           // or here
```

The chain, as it runs on this phone:

1. `init` opens `/odm/etc/selinux/precompiled_sepolicy`.
2. It reads `/system/etc/selinux/plat_sepolicy_and_mapping.sha256`
   (`0756670a…`) and the copy of the `odm` (`ce604792…`): line 180, `differ`.
3. `FindPrecompiledSplitPolicy()` returns an error; line 258, `init` writes it
   into the log (`INFO`, not `FATAL`).
4. Line 263, `init` compiles: `/system/bin/secilc` with `plat_sepolicy.cil`,
   `mapping/202604.cil`, `system_ext`, `product`, `plat_pub_versioned.cil`,
   `vendor_sepolicy.cil`, the genfs labels.
5. The kernel receives a **complete** policy (line 650).

So there is neither an empty policy nor a permissive policy: either a complete
policy, or `init` stops (`FATAL`, lines 424 or 651) and the phone does not boot.
The hash difference alone never produces that case.

## 4. The fix: two paths, measured

### Path A — rebuild the precompiled policy: measured, **rejected**

The CIL sources of the `vendor` are there (`vendor_sepolicy.cil`,
`plat_pub_versioned.cil`), and compiling the whole set from the vivo policy
succeeds. Measurement, with `secilc` built from `platform/external/selinux`
(libsepol AOSP 3.7):

```sh
secilc -m -M true -G -N -c 33 \
  plat_sepolicy.cil mapping/202604.cil \
  system_ext_sepolicy.cil system_ext/mapping/202604.cil \
  product_sepolicy.cil product/mapping/202604.cil \
  plat_pub_versioned.cil vendor_sepolicy.cil plat_sepolicy_genfs_202604.cil \
  -o policy -f /dev/null
# 3 runs: EXIT=0, 528 / 530 / 581 ms, policy of 1 139 690 bytes
# sha256 b580855dea6474d8285c68ef6182904df808226253d540a1d20b006ddc77a768 (identical over the 3 runs)
```

Why it is rejected despite that success:

1. The compiler of the machine **cannot read the vivo policy as it is**:
   `plat_sepolicy.cil:13` carries `(policycap functionfs_seclabel)`, which this
   libsepol refuses (`Invalid policycap`). One line had to be removed to
   compile. A precompiled policy obtained by removing a line of the policy is
   not the policy of the phone.
2. The value of `-c` that `init` passes is a constant of its own build, not a
   file of the image: impossible to read it here. A wrong `-c` makes the kernel
   refuse the policy (`Could not load policy`, line 651), that is, a stop at
   boot, exactly what we want to avoid.
3. A host `secilc` (x86, libsepol 3.7) is not the one of the phone
   (`/system/bin/secilc`, 403 848 bytes, mode 0700). Nothing proves that both
   produce the same policy, and no phone is here to check it.
4. Even perfect, that precompiled policy would **not be read**: `init` takes the
   `odm` first. It would also have to be removed from the `odm`, so we fall back
   on path B for half of the problem.

### Path B — remove the precompiled policy: **retained**

It is the safe path, because it is already what `init` does today: the hash
difference forces it to compile. The fix makes that path **deliberate** instead
of accidental, and removes an Android 11 policy that must never be loaded.

Measured cost: one compilation per boot. On this x86 machine, **0.53 s** and
**1 139 690 bytes** of output (see the measurement of path A: same command,
same inputs). On an S20, the duration is not measured; the compiler of the phone
is the one of the vivo image, so closer to its policy than ours.

What is needed on the phone, and is present: `/system/bin/secilc` (403 848 B,
mode 0700), `plat_sepolicy.cil` (3 306 141 B), `mapping/202604.cil`
(234 191 B), `system_ext_sepolicy.cil` (923 920 B), `vendor_sepolicy.cil`
(423 637 B), `plat_pub_versioned.cil` (594 560 B), the genfs labels `202604`.

The tool: `hw/sepolicy/precompiled.sh`.

```sh
sh hw/sepolicy/precompiled.sh --check  --tree work/vivo/root   # touches nothing
sh hw/sepolicy/precompiled.sh --apply  --tree work/vivo/root   # removes what cannot match
sh hw/sepolicy/precompiled.sh --revert --tree work/vivo/root   # puts everything back
```

`--check` applies the tests of `init` in its order, recomputes the hash from the
CIL files (the formula of section 1) and writes an `INIT:` line. Outputs measured
on the real tree:

```
odm  precompiled_sepolicy  plat=differ  system_ext=differ  product=differ  -> init rejects it (selinux.cpp:180)
vendor  precompiled_sepolicy  plat=differ  system_ext=differ  product=differ  -> init rejects it (selinux.cpp:180)
plat: hash 0756670a…c29f, recomputed from the CIL: same
system_ext: hash 962eb95a…980a, recomputed from the CIL: same
INIT: compile (odm/etc/selinux/precompiled_sepolicy rejected)
OK: the compile has its 6 files, mapping 202604
```

`--apply` removes only the precompiled policies that the hashes reject (a
precompiled policy whose three hashes match is kept: it is faster than a
compilation). It stores the files under
`<tree>/.sepolicy-precompiled-backup/<partition>/`. Two runs in a row give
`nothing to drop, already applied`, and `--revert` puts the tree back
**identical to the bit** (`diff -r` empty): the three commands are idempotent
and reversible.

For the build: run `--apply` on the extracted `vendor/` + `odm/` tree before
packing. No binary enters the repository: the tool only moves files in the work
tree.

## 5. What remains uncertain

- **The verdict is the one of the `init` code and of the real files.** The first
  `dmesg` is what will confirm it on a phone: it must show
  `Compiling SELinux policy`, then the absence of `Unable to open SELinux policy`
  and of `Could not load policy`.
- The compilation time on the device is not measured. 0.53 s is the value of
  this x86 machine, with a `secilc` different from the one of the phone. It is
  an order of magnitude, not a measurement of the S20.
- The `(policycap functionfs_seclabel)` line of the vivo policy was not compiled
  here; it is absent from the libsepol of the bench. `init`, on its side, uses a
  `secilc` of the same version as its policy: that problem does not exist on the
  phone.
- The kernel must accept the policy version produced (`-c`), and a service may
  still be refused at run time. Those are other measurements, with a phone.

## 6. The files

| File | Role |
|---|---|
| `hw/sepolicy/precompiled.sh` | `--check`, `--apply`, `--revert` on a tree; hash recomputation; idempotent |
| `docs/SEPOLICY-VENDOR.md` | this page |
| `docs/SEPOLICY-PROBE.md` | the previous measurement: the compilation is possible, piece by piece |
| `hw/sepolicy/probe/probe.sh` | the same answer in one line (`OK` / `MANQUE: <file>`) |
