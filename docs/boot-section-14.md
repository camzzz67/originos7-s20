## 14. The `system_ext` mapping, and the two HIDL libraries

Status: 14 December 2026. English section. No phone was flashed, `boot.img`
and the zip were not touched, and `super.img` was not rebuilt.

Section 13.4 left one gap: the vivo `system_ext` has no `mapping/30.0.cil`.
This section tried to close it, and it reports what the source actually holds.

### 14.1 The result in four lines

1. The `y2s` package **has no `system_ext` image**. It holds four images only:
   `boot`, `vendor`, `system`, plus apps. So `system_ext/mapping/30.0.cil`
   cannot be taken from it.
2. The build places no `system_ext` mapping today, and no script expects one:
   `install-mapping.sh` writes `system/etc/selinux/mapping/` only, and
   `ci/build16.sh` gates that one file only.
3. The statement in section 13.4 that this file exists in the `y2s` reference
   was wrong. It is corrected here.
4. Nothing was added to the build. A policy file is not invented.

### 14.2 The package, read without downloading it

The reference is
`OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip`, served at
`pixeldrain.com/api/file/Ue82KWZf`, 5 920 663 078 bytes, ZIP64, 98 entries.
The end-of-central-directory and the central directory were read by HTTP
`Range` requests; four requests, no full download.

The four image members, as the directory lists them (method `0`, stored):

| Member | Compressed | Uncompressed | Offset |
|---|---:|---:|---:|
| `images/boot.img` | 61 865 984 | 61 865 984 | 65 |
| `images/vendor.img.gz` | 909 534 871 | 909 534 871 | 61 866 122 |
| `images/system.img.gz` | 4 486 410 610 | 4 486 410 610 | 97 140 071 |
| `extras/apks/…`, `extras/libs/…`, `META-INF/…` | the other 94 entries | — | — |

There is no `images/system_ext.img.gz`, no `images/product.img.gz`, no
`super.img`, and no member whose name contains `system_ext`. The search covered
all 98 entries, by name.

### 14.3 Where such a file would have to go, and what it would rebuild

The path `init` builds comes from the vendor's declared version: with
`plat_sepolicy_vers.txt` = `30.0`, the system-side files it reads are

```
/system/etc/selinux/mapping/30.0.cil
/system_ext/etc/selinux/mapping/30.0.cil     if the build creates it
```

Inside the build tree, that is `$T/system_ext/etc/selinux/mapping/30.0.cil`
(the vivo tree is nested: `$T/system_ext/system_ext/...` when the inner folder
exists, which `ci/build16.sh` already handles for the flat tree).
`hw/sepolicy/install-mapping.sh` carries its destination in one variable,
`REL="system/etc/selinux/mapping"`, and copies the same two source files. A
second destination would need a second `REL`, or a small loop over the two
partitions. That is a two-line change, and it is **not** applied, because the
bytes do not exist here.

What a real file would force:

- `system_ext.img` rebuilt (it carries the file, and its file contexts).
- `super.img` rebuilt, because `system_ext` is one of its logical partitions.
- The `odm` precompiled policy stays rejected either way: its `system_ext` hash
  was computed by the Android 11 build and cannot match a vivo platform.

None of that was done, and none of it is needed while the file is absent.

### 14.4 Why the risk may be small, and why it is still unknown

The `system_ext` policy of the vivo system is built together with the platform
policy, at the same version (`202604`). A mapping file describes how types of
*older* interface versions map onto the current ones. A same-version
`system_ext` policy normally compiles against its own platform without one.

The mapping matters when the *vendor* asks for an older interface, and here the
vendor asks for 30.0. Whether `secilc` then needs `system_ext`'s 30.0 names to
resolve the combination is exactly what nobody has measured.

So the status of section 13.4 does not change: **unknown**, with a reason to
think it is harmless and no proof either way. What would settle it in one
command, on a machine that holds the images:

```sh
fsck.erofs --extract=se work/vivo/system_ext.img --path=/etc/selinux/mapping
ls -l se/etc/selinux/mapping
```

If `30.0.cil` appears there, it is already in the image and the build needs
nothing. If it does not, the file must come from an image that has a
`system_ext` partition built for an Android 11 vendor — not from this package.

### 14.5 `libhidlbase.so` and `libhwbinder.so`: not measured

I cannot answer this one with the files in hand, and I will not write sizes I
did not read.

What is known: the vivo `/system/lib64` holds 1 256 entries, and that listing
was read once (`docs/VENDOR-GAPS.md`, section 0: "listing seul, fichiers non
lus"). The listing itself is not stored in this repository, and the two
libraries are not named anywhere in it.

What would answer it, on a machine that holds the vivo `system.img`:

```sh
fsck.erofs --extract=l64 work/vivo/system.img --path=/system/lib64
ls -l l64/libhidlbase.so l64/libhwbinder.so
sha256sum l64/libhidlbase.so l64/libhwbinder.so
```

The same two commands on `system_ext.img` with `/system_ext/lib64` would cover
the second location. `libvintf.so` and `libselinux.so` were left alone on
purpose: `init` links `libselinux` (row 8 of section 11.2 depends on that
binary starting at all), and `libvintf` is not on the boot path
(`docs/VENDOR-GAPS.md`, section 6). Neither is a doubt worth opening here.

What the absence of the two libraries would break, if they are absent:

- `hwservicemanager` is present (`system_ext/bin/hwservicemanager`,
  136 760 bytes) and links `libhidlbase` and `libhwbinder`. Without them it does
  not start, and the phone reports `CANNOT LINK EXECUTABLE` at the first
  service start, after `logcat` exists.
- Every one of the 49 HIDL HALs of the vendor needs those two libraries, both in
  its own binary and through `hwservicemanager`. No service would register, and
  the screen would stay black even with a correct first stage.

That is the same failure this project expects from a missing VNDK 30, and the
same sentence appears in `logcat`. It is the reason this item stays on the list
of open points, not a reason to guess an answer.

### 14.6 The correction to section 13.4

Section 13.4 said that the file "exists in the `y2s` reference image, next to
the `30.0.cil` already in this repository". That sentence is false: the
package has no `system_ext` image. The `30.0.cil` in
the repository came from `/system/etc/selinux/mapping/` of the `system` image,
which is a different partition. Section 13.4 keeps its conclusion (the file is
absent in our images) and loses its suggested source.

### 14.7 What this section does not prove

- No `system_ext` mapping was added, so the boot compile is as unproven as it
  was after section 13.
- The absence of the two libraries is not proven either; only the absence of a
  measurement.
- The package listing proves what the package holds, not what a device built
  from it runs: a `system_ext` partition can exist on a phone even when the ROM
  zip does not ship one.
