# The `y2s` reference vendor: VINTF and SELinux, measured

Question: the OriginOS 7 port for the S20+ (`y2s`) that boots uses an Android 11
`vendor`, exactly the configuration we had blamed. **Is the `target-level` of the
vendor really what blocks our boot?**

Answer: **no.** The reference vendor declares `target-level="4"` and boots under
an Android 17 system. On the VINTF and SELinux side, it does no better than ours:
it does simpler.

Where each value comes from, without exception:

- **y2s reference**: read here, on `images/vendor.img.gz` of the zip
  `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip`, by HTTP Range
  requests only (see §1).
- **LineageOS 24.0 `x1s`**: read by other work, taken from
  [`VENDOR-GAPS.md`](VENDOR-GAPS.md), [`SEPOLICY.md`](SEPOLICY.md) and
  [`SEPOLICY-VENDOR.md`](SEPOLICY-VENDOR.md).
- **original `x1s` (Android 11, Samsung)**: taken from [`VENDOR.md`](VENDOR.md)
  §1, plus the A11 `odm` measured in [`SEPOLICY-PROBE.md`](SEPOLICY-PROBE.md).
  Those values were not read again today.

## 1. How the vendor was read

No download of the zip (5 920 663 078 bytes). The ZIP64 central directory is at
the end; it gives one stored entry (method 0):

```
images/vendor.img.gz  909 534 871 octets, données à l'offset 61 866 200 du zip
```

The `.gz` is decompressed as a stream, in slices of 1 MiB read in Range, with
`zlib.decompressobj` and a limit of 32 MiB in memory per call:

```
909 534 871 octets compressés  ->  1 054 269 440 octets d'image, eof=True
magic EROFS à l'offset 1024 : 0xe0f5e1e2   (14,7 s)
```

The decompressed image did not touch the disk: it stayed in shared memory
(`/dev/shm`), was read with `fsck.erofs --extract` on three paths only
(`/etc/vintf`, `/etc/selinux`, `/build.prop`, `/default.prop`), then deleted. No
complete image is written into the repository.

## 2. VINTF: what the reference declares

`vendor/etc/vintf/manifest.xml` (17 795 bytes):

```xml
<manifest version="2.0" type="device" target-level="4">
```

- **`manifest.version` = `2.0`**, **`target-level` = `4`** (line 26).
- 48 `<hal format=…>` entries in `manifest.xml`, 84 in total with the 35
  fragments of `vendor/etc/vintf/manifest/` (almost all HIDL 1.x–6.0, Samsung
  and AOSP: `vendor.samsung.hardware.*`, `android.hardware.audio@6.0`,
  `camera.provider@2.6`, `keymaster@4.0`, `graphics.composer@2.3`, etc.).
- The manifest also carries its SELinux policy version:

```xml
<sepolicy>
    <version>30.0</version>
</sepolicy>
```

`vendor/etc/vintf/compatibility_matrix.xml` (3 423 bytes):

```xml
<compatibility-matrix version="2.0" type="device">
```

- **12 `<hal>` entries, all `optional="true"`, zero `required`** (checked:
  `grep -c 'required'` = 0).
- `<vendor-ndk><version>30</version></vendor-ndk>` and
  `<system-sdk><version>29</version></system-sdk>`.
- No `target-level` attribute on the root: it exists in the manifest only.

That is the point that counts: the device matrix of the reference requires
**nothing**. The check "the vendor requires, the system serves" therefore cannot
fail, whichever system is in front.

## 3. SELinux: the reference ships no precompiled policy

Measured content of `vendor/etc/selinux/` (13 files, 2 904 927 bytes):

| File | Bytes | SHA256 |
|---|---|---|
| `plat_sepolicy_vers.txt` | 5 (`30.0`) | `166983be04e2ab39…` |
| `plat_pub_versioned.cil` | 954 205 | `949fc9346888dba3…` |
| `vendor_sepolicy.cil` | 1 470 342 | `2575ead56e640eb2…` |
| `vendor_sepolicy_version` | 211 | `9529cc8740d04ed9…` |
| `vendor_file_contexts` | 115 305 | — |
| `vendor_mac_permissions.xml` | 244 061 | — |
| `vendor_hwservice_contexts` | 10 970 | — |
| `vendor_property_contexts` | 11 508 | — |
| `vendor_seapp_contexts` | 6 358 | — |
| `vendor_service_contexts` | 3 388 | — |
| `vndservice_contexts` | 663 | — |
| `selinux_denial_metadata` | 1 459 | — |
| `sk/authorize.xml` | 86 452 | — |

**Absent, and it is the central fact:**

- no `precompiled_sepolicy`;
- no `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` (nor `system_ext`,
  nor `product`);
- no `plat_sepolicy.cil`;
- no `mapping/`;
- no `odm_sepolicy.cil`.

There is therefore **no hash to compare**: the rule `cat plat_sepolicy.cil
mapping/<version>.cil | sha256sum` does not apply here, for lack of a precompiled
policy. `init` cannot meet a load refusal: it always compiles, at each boot, with
the mapping its system provides for `30.0`.

That means the system of the reference (its `system.img`, read by other work) must
provide `/system/etc/selinux/mapping/30.0.cil`. Our vivo `x1s` system **does not
have it**: its mappings are `202404`, `202504`, `202604`, `31.0`, `32.0`, `33.0`,
`34.0` (`SEPOLICY-PROBE.md` §1.1). A `30.0` vendor put on our system would
therefore fail at the compilation, not at the load.

Detail of the same firmware family:

```
vendor_sepolicy_version
VE=SEPF_SM-G986B_12_0001
HS=d39d98c3051408c417fc69bb1f77122297a254cd081b1f5dfc080d6eda588609
PA=a6c32777c9bd98039bf618b2b1fba4248b45a1deee4693df78ffa9eeb1fd443a
BD=Thu Feb 27 10:17:41 2025
```

`HS=` is exactly the SHA256 of the precompiled policy of the Android 11 `odm` of
the `x1s` that we had measured (`SEPOLICY-PROBE.md` §1.4). The two vendors come
out of the same generation of Samsung Android 11 policy.

## 4. Properties: where that vendor comes from

`vendor/build.prop` (5 696 bytes) and `vendor/default.prop` (845 bytes):

```
ro.vendor.build.version.sdk=30
ro.vendor.build.version.release=11
ro.vendor.build.version.release_or_codename=11
ro.vendor.build.id=RP1A.200720.012
ro.vendor.build.version.incremental=G986BXXSNHYB1
ro.vendor.build.fingerprint=samsung/y2sxxx/y2s:11/RP1A.200720.012/G986BXXSNHYB1:user/release-keys
ro.vendor.build.date=Thu Feb 27 09:58:32 KST 2025
ro.vendor.build.security_patch=2025-03-01
ro.product.vendor.device=y2s
ro.product.vendor.model=SM-G986B
ro.product.vendor.name=y2sxxx
ro.product.vendor.brand=samsung
ro.product.vendor.manufacturer=samsung
ro.product.board=exynos990
ro.board.platform=universal990
ro.product.first_api_level=29
ro.vndk.version=30          (dans /default.prop)
ro.vendor.product.cpu.abilist=arm64-v8a
```

It is identifiable without doubt: Samsung official firmware **G986BXXSNHYB1** for
the Galaxy S20+ 5G (SM-G986B, Exynos 990), Android 11, built on 27 February 2025,
security patch 2025-03-01. It is not a vendor rebuilt for the port: it is the
factory vendor, put as it is under a modified Android 17 system.
`ro.vendor.api_level` is absent (it does not exist in Android 11).

Our original `x1s` (`docs/VENDOR.md`) is the brother of the same day:
`G981BXXSNHYB1`, `Thu Feb 27 09:56:40 KST 2025`, same patch, same
`RP1A.200720.012`.

## 5. The three vendors, one line per property

| Property | `y2s` reference (measured here) | LineageOS 24.0 `x1s` | original `x1s` (A11 Samsung) |
|---|---|---|---|
| `ro.vendor.build.version.sdk` | **30** | **37** (Android 17) | **30** |
| `ro.vendor.build.version.release` | **11** | 17 (not read here) | **11** |
| `ro.vndk.version` | **30** (`/default.prop`) | absent from the matrix | **30** |
| `ro.product.device` (vendor) | `y2s` (`ro.product.vendor.device`) | `x1s` | `x1s` |
| `ro.vendor.build.fingerprint` | `samsung/y2sxxx/y2s:11/…/G986BXXSNHYB1` | Lineage build hash (not read here) | `samsung/x1sxxx/x1s:11/…/G981BXXSNHYB1` |
| `ro.vendor.product.*` | `brand=samsung`, `model=SM-G986B`, `name=y2sxxx` | not read here | `brand=samsung` (model not read here) |
| `ro.vendor.build.security_patch` | 2025-03-01 | — | 2025-03-01 |
| `manifest.version` | **2.0** | **9.0** | **2.0** |
| `target-level` of the manifest | **4** | **7** | **4** |
| `<hal>` of the manifest / total | 48 / 84 | 13 / 83 | 48 / 92 |
| `compatibility_matrix.xml` (root) | 2.0 `type="device"` | 9.0 `type="device"` | 2.0 `type="device"` |
| `required` HAL of the device matrix | **0** (12 `optional`) | **9** | 0 (12 `optional`) |
| `<vendor-ndk>` of the matrix | 30 | absent | 30 |
| `<system-sdk>` of the matrix | 29 | 37 | 29 |
| `plat_sepolicy_vers.txt` | **`30.0`** | **`202604`** | `30.0` (A11 generation) |
| `precompiled_sepolicy` | **absent** | **951 840 B** + 3 `.sha256` | precompiled in the `odm` (`d39d98c3…`) |
| `plat_sepolicy.cil` / `mapping/` in the vendor | **absent / absent** | absent / absent | absent / absent |
| platform hash compared | **none** (nothing to compare) | `ff3041d3…` ≠ system `0756670a…` | `ce604792…` ≠ system `0756670a…` |
| what `init` does | always compiles | compiles (hash refused) | compiles (hash refused) |

Sources of column 2: `VENDOR-GAPS.md` §1 (manifest 9.0, `target-level` 7, 83 HAL,
matrix 9.0, `system-sdk` 37) and `SEPOLICY.md` §1 (policy `202604`, precompiled
951 840, hashes). Sources of column 3: `VENDOR.md` §1 (properties, `target-level`
4, VNDK 30, 48/92 HAL) and `SEPOLICY-PROBE.md` §1.4 (precompiled of the `odm`).

## 6. Verdict

**The AOSP rule is certain, the consequence at boot is not.** The rule: Android 17
ships no matrix below level 7, so a manifest in `target-level="4"` fails the
compatibility check (`VENDOR-LEVEL.md` §4). The consequence: it is not measured.
The reference is in `target-level="4"`, with an Android 11 vendor and a VNDK 30,
and the documentation of the port says it boots under Android 17; no log of that
boot is available here, so it is not a proof.

What the measurement allows to state: the `target-level` is not the wall that
stops an Android 17 system on an Android 11 vendor. The wall is the list of the
served HALs (see `VENDOR-GAPS.md` §10).

What the reference does differently, on the VINTF and SELinux side, and which is
measurable:

1. **Its device matrix requires no HAL**: 12 entries, all `optional="true"`. The
   compatibility check cannot fail. The LineageOS vendor we had kept requires
   9 HAL, of which 6 that an Android 17 system does not serve
   (`VENDOR-GAPS.md` §2). It is not the `target-level` that fails, it is a HAL
   requirement.
2. **It ships no precompiled SELinux policy**: no binary, no hash, no mapping.
   Nothing can be refused at load; `init` compiles at each boot with the `30.0`
   mapping of its system. Our vendor ships a precompiled policy built for another
   system: it is refused and `init` compiles too — but a stale file stays on the
   partition, and the `odm` of the `x1s` still carries one, Android 11.

In other words: the reference does not win on VINTF or SELinux through its
generation. It wins because its system was built around it (level 4 matrix,
`30.0` mapping) and because it requires nothing. The `target-level` is a symptom,
not the cause.

## 7. What I could not read

- **The `system.img` of the reference** (4 486 410 610 compressed bytes), which
  belongs to other work. Without it, I cannot show that its `/system` provides
  `compatibility_matrix.4.xml` and `mapping/30.0.cil`: that is the proof missing
  to explain fully why level 4 is accepted there.
- **The `boot.img`** of the reference: out of scope here.
- **The LineageOS vendor and the original `x1s` vendor** were not read again
  today: their columns come from the measurements already published, cited in
  §5.
- The files say what `init` will read; they do not say what the kernel will do
  next.
