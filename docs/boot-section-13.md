## 13. The compile on the phone: the files, the hashes, the failure

Status: 14 December 2026. English section. Every size and hash below was read
in an image, not guessed. No phone was flashed.

Section 12 showed that the policy cannot be built here. This section tests the
other path: `init` builds it on the phone. Two questions decide it. Are the
input files in the five images? And will `init` really skip the factory
precompiled policy?

### 13.1 What `init` compares, and what it compiles

The vendor declares its policy version in `/vendor/etc/selinux/plat_policy_vers.txt`
(`GetVendorMappingVersion()`, `system/core/init/selinux.cpp`). For the factory
`x1s` this file holds `30.0`. The compile then passes these files to `secilc`:

```
/system/etc/selinux/plat_sepolicy.cil
/system/etc/selinux/mapping/30.0.cil
/system/etc/selinux/mapping/30.0.compat.cil        if it exists
/system_ext/etc/selinux/system_ext_sepolicy.cil
/system_ext/etc/selinux/mapping/30.0.cil          if init finds it
/product/etc/selinux/product_sepolicy.cil
/vendor/etc/selinux/plat_pub_versioned.cil
/vendor/etc/selinux/vendor_sepolicy.cil
/odm/etc/selinux/odm_sepolicy.cil                  if it exists
```

Before that, it looks for a precompiled policy, `/odm` first, then `/vendor`,
and keeps it only when the hashes match. A hash is
`sha256(<part>_sepolicy.cil + <part>/mapping/<vers>.cil)`, computed at build
time and stored in `<part>_sepolicy_and_mapping.sha256`.

### 13.2 The list, file by file, in our five images

Sizes and hashes come from the vivo OTA image `17.0.14.9.W10.V000L1`
(`system.img` 9 803 005 952 bytes) and from the factory `vendor.img`
(1 072 431 104 bytes, sha256 `1c08aef3…`) and `odm.img` (540 672 bytes,
sha256 `3036ebe2…`) of `base-v1.0.0`. Measured in `docs/STOCK-VENDOR-X1S.md`
sections 1 and 2, and `docs/SEPOLICY-PROBE.md` section 1.

| File `init` passes | Image | State | Size | SHA256 |
|---|---|---|---|---|
| `system/etc/selinux/plat_sepolicy.cil` | system | **present** | 3 306 141 | `6192f5c5d84fda70…4dcbd` |
| `system/etc/selinux/mapping/30.0.cil` | system | **absent from vivo**, put there by the build | 123 876 | `006abf977df3…58fd` |
| `system/etc/selinux/mapping/30.0.compat.cil` | system | **absent from vivo**, put there by the build | 2 759 | `b4801a3a99cf…0b77` |
| `system/etc/selinux/plat_sepolicy_genfs_30.0.cil` | system | **absent** (vivo has `202504`, `202604`, `202704`) | — | — |
| `system_ext/etc/selinux/system_ext_sepolicy.cil` | system_ext | **present** | 923 920 | not measured |
| `system_ext/etc/selinux/mapping/30.0.cil` | system_ext | **absent** (vivo has `202404`, `202504`, `202604`) | — | — |
| `product/etc/selinux/product_sepolicy.cil` | product | **present, empty** (1 byte) | 1 | — |
| `product/etc/selinux/mapping/30.0.cil` | product | **absent** (vivo has `202604`, 1 byte) | — | — |
| `vendor/etc/selinux/plat_pub_versioned.cil` | vendor | **present** | 954 205 | `949fc934…` |
| `vendor/etc/selinux/vendor_sepolicy.cil` | vendor | **present** | 1 470 342 | `2575ead5…` |
| `vendor/etc/selinux/plat_sepolicy_vers.txt` | vendor | **present**, holds `30.0` | 7 | `166983be…` |
| `odm/etc/selinux/odm_sepolicy.cil` | odm | **absent** | — | — |
| `system/bin/secilc` | system | **present** | 403 848 | not measured |

The vendor image holds 13 files in `etc/selinux`, 2 904 927 bytes, and **no**
`precompiled_sepolicy`, **no** `.sha256` file and **no** `mapping/` directory.
The `odm` holds one policy and three sidecars, and no `odm_sepolicy.cil`.

The four files the build adds are the mapping pair of `hw/sepolicy/mapping/`,
placed in `/system/etc/selinux/mapping/` by `hw/sepolicy/install-mapping.sh` and
refused by `ci/build16.sh` when absent.

A caveat on the sizes: they were read on the OTA image, and the build's
`system.img` is 7 313 661 952 bytes because apps are removed. `etc/selinux` is
not touched by that trim, but nobody re-read `plat_sepolicy.cil` inside the
packed image.

### 13.3 The rejection of the factory precompiled policy, proven

`odm/etc/selinux/precompiled_sepolicy` is 994 310 bytes, sha256 `d39d98c3…`.
Its three sidecars were written by the Android 11 build of this `odm`. `init`
compares them with the files the vivo platform carries:

| Part | Value next to the precompiled policy | Value of the vivo system | Same? |
|---|---|---|---|
| `plat` | `ce604792a5d11583…b0e74078` | `0756670a58b2a62b…5dddc29f` | **no** |
| `system_ext` | `91879628b93e72ae…7fd1fe779d` | `962eb95a6750c6b2…1b97d7980a` | **no** |
| `product` | `e3b0c44298fc1c14…51b7852b855` (sha256 of nothing) | the system has no product hash file | **no** |

Three differences, and the third one is not even a comparison: `init` returns
an error when a sidecar exists and its system counterpart does not. It then
prints the difference and compiles (`selinux.cpp:180`, then `:263`).

The `vendor` has no precompiled policy at all, so there is no second candidate
to match. **The compile is not a hope: nothing else can happen.**

The limits of this proof, stated plainly: the values are the ones measured in
the images, and the vivo hash `0756670a…` was written by the vivo build over
its own `plat_sepolicy.cil` plus its `mapping/202604.cil` — a mapping our
vendor does not ask for. Even if a comparison were possible, the version is
not the same, so the pair cannot match by construction.

### 13.4 The one gap this section found: `system_ext/mapping/30.0.cil`

The vivo `system_ext` carries `mapping/202404.cil`, `202504.cil` and
`202604.cil`, and no `30.0.cil`. The build ships `30.0.cil` for `/system`
only. So `init` will hand `secilc` a `system_ext` policy written against a
2026 platform, without the 30.0 mapping that would rename its types.

What happens then is **not measured**: either `secilc` accepts it (the
`system_ext` policy may only use types that never changed), or it stops on an
unknown type, and the boot stops at 13.6. The same file exists in the `y2s`
reference image, next to the `30.0.cil` already in this repository; extracting
it is the direct fix, and it is not done here.

A related, smaller item: the `product` policy of vivo is a single newline, so
its missing mapping cannot matter.

### 13.5 What `hw/sepolicy/precompiled.sh --apply` moves, exactly

The tool reads the tree, takes the candidates in the order of `init` (`odm`,
then `vendor`), and for each candidate compares the three sidecars. When a
comparison fails, it moves these files:

```
<tree>/odm/etc/selinux/precompiled_sepolicy
<tree>/odm/etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256
<tree>/odm/etc/selinux/precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256
<tree>/odm/etc/selinux/precompiled_sepolicy.product_sepolicy_and_mapping.sha256
```

to `<tree>/.sepolicy-precompiled-backup/odm/`, and prints one `INIT:` line. In
our tree that is four files; nothing comes from `vendor`, which has none.
`--check` writes nothing; `--apply` is idempotent; `--revert` moves the files
back from the backup directory and removes it when empty. The tool refuses to
touch a candidate whose hashes match, so it cannot drop a policy `init` would
have kept. It disables nothing: the compile still happens, and the policy is
still enforced.

Running it is optional here, because the hashes already reject the file. Its
value is that the `INIT:` line says which path the phone will take.

### 13.6 If the compile fails on the phone

Order of events, from `system/core/init/selinux.cpp`:

1. `init` finds the `/odm` policy, prints the hash difference.
2. It prints `Compiling SELinux policy` (`:263`).
3. A file is missing, or `secilc` refuses the CIL. `secilc` writes its own line,
   with the file and the line number.
4. `init` prints `Unable to open SELinux policy` and stops (`LOG(FATAL)`, `:424`).

On the screen: the boot logo stays, the animation never starts, and no Android
log exists. On some units the phone restarts after the bootloader watchdog.
Nothing on the screen tells the cause apart from a mount failure or a kernel
stop; `last_kmsg` or `pstore` holds the two lines above, and that is what
`tools/boot-diag/twrp-collect.sh` copies first.

A refusal that looks similar but is not: `avc: denied` lines mean the policy
**did** load. Those come later, after `logcat` exists.

### 13.7 `hwservicemanager`: present

Read in the vivo system: `system_ext/bin/hwservicemanager`, **136 760 bytes**,
entire file (`docs/VENDOR-GAPS.md`, section 0). So the HIDL service manager of
this system exists, and the 49 HIDL HALs of the vendor have a place to
register. This closes the third unknown of section 11.4 for the binary.

What stays open: the presence of `libhidlbase` and `libhwbinder` in
`/system/lib64`. Only the 1 256 names of that directory were listed, not the
files. If the two libraries are absent, a HAL fails at link time with
`CANNOT LINK EXECUTABLE`, and that is visible in `logcat`, not before it.

### 13.8 What this section does not prove

- The compile on the phone never ran: the `system_ext` mapping of 13.4 is
  absent, and its effect is unmeasured.
- The reference compile that succeeded (`docs/SEPOLICY-PROBE.md` section 2,
  1 139 690 bytes) used the LineageOS vendor and `mapping/202604.cil`. It
  proves that a vivo platform accepts an Android 11 vendor policy; it does not
  exercise our `30.0` path.
- No start was seen, so 13.6 describes what the source code will print, not
  what a phone printed.
