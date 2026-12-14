# First-boot diagnosis — kernel, EROFS and script appendix

Appendix of [`DIAGNOSTIC-PREMIER-BOOT.md`](DIAGNOSTIC-PREMIER-BOOT.md): the
measurements on `boot.img`, what stays unchecked, and the scripts by hash.

## 1. Kernel of `boot.img`

I downloaded only `boot.img` in `OriginOS7-base-x1s.zip` (release `base-v1.0.0`)
by HTTP `Range` requests: the zip entry is deflated (20 580 947 bytes), the file
obtained is 67 108 864 bytes.

| Check | Value read | Repository reference | Result |
|---|---|---|---|
| Size of `boot.img` | 67 108 864 bytes | `reports/last-run.md` line 302, `images.sha256` of the release | identical |
| SHA256 of `boot.img` | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` | same line, and `images.sha256` | identical |
| Header name | `SRPSI19A018KU` | `kernel/build-kernel.sh`, `docs/KERNEL.md` | identical |
| Kernel size | 43 888 656 bytes | no separate value in the repository | computed |
| SHA256 of the kernel | `3ca643d8e76e0d680875565acf5985f231eed635e64c4b5d39b201506e9bd9e9` | no separate value in the repository | computed |
| Kernel version | `4.19.325-cip119-st3-ArtisanKRNL-v4.0.1` | `docs/KERNEL.md`, base `x1s` | identical |

The repository stores no separate kernel hash: it pins the hash of `boot.img`
and `kernel/verify-boot.py` checks that the kernel section is the compiled
`Image`. Header version 2, pages of 2 048 bytes, cmdline
`androidboot.hardware=exynos990 loop.max_part=7`, kernel at offset 2 048, build
string `Android (8490178, based on r450784d) clang version 14.0.6`.

To check the installed boot, in TWRP:

```
dd if=/dev/block/by-name/boot bs=1M count=64 | sha256sum
```

The hash must be `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243`.

## 2. EROFS and LZ4

Exact lines read in the embedded configuration (`IKCONFIG`) of the kernel:

```
CONFIG_EROFS_FS=y
CONFIG_EROFS_FS_XATTR=y
CONFIG_EROFS_FS_POSIX_ACL=y
CONFIG_EROFS_FS_SECURITY=y
CONFIG_EROFS_FS_ZIP=y
CONFIG_EROFS_FS_PCPU_KTHREAD=y
CONFIG_EROFS_FS_PCPU_KTHREAD_HIPRI=y
CONFIG_LZ4_COMPRESS=y
CONFIG_LZ4_DECOMPRESS=y
```

`CONFIG_EROFS_FS_ZIP` selects `LZ4_DECOMPRESS` in the EROFS `Kconfig`, and both
options are also set directly. `LZ4_COMPRESS` serves compression, not mounting.
There is no `CONFIG_EROFS_FS_ZIP_LZMA`: this 4.19 branch knows only LZ4 for
EROFS, which fits our image.

`fs/erofs/erofs_fs.h` defines `EROFS_FEATURE_INCOMPAT_LZ4_0PADDING` as
`0x00000001`, and `EROFS_ALL_FEATURE_INCOMPAT` as the union of that bit with
`EROFS_FEATURE_INCOMPAT_COMPR_CFGS` and
`EROFS_FEATURE_INCOMPAT_BIG_PCLUSTER`. `fs/erofs/super.c` refuses only the
unknown bits, with the message `unidentified incompatible feature %x, please
upgrade kernel version`. The `0x1` bit is therefore known, and
`fs/erofs/decompressor.c` calls `LZ4_arm64_decompress_safe` or
`LZ4_arm64_decompress_safe_partial` on the `support_0padding` path.

Blocks of 4 KiB pass too: the superblock uses `blkszbits = 12`, `super.c`
refuses only a value greater than `PAGE_SHIFT`, and the kernel has
`CONFIG_ARM64_4K_PAGES=y`, so `PAGE_SHIFT` is 12. The xattr, security and ACL
options are on, so the labels written by `mkfs.erofs --file-contexts` are read.

**Conclusion: yes.** This kernel mounts a valid EROFS LZ4 image, in 4 KiB
blocks, with `incompat 0x1`. What can still fail is the image itself (magic,
checksum, another `incompat` bit), the logical partition (missing mapper, size,
no `system` entry in `super`) or the written file (truncation, other hash).

## 3. Lines to look for if the mount fails

Prefix in `dmesg` and `last_kmsg`: `erofs: (device dm-N):`.

| Exact text | Meaning |
|---|---|
| `unidentified incompatible feature 1, please upgrade kernel version` | The kernel does not know the `0x1` bit. Must not happen here. |
| `cannot read erofs superblock` | Superblock read impossible: mapper or size. |
| `cannot find valid erofs superblock` | Invalid magic or superblock. |
| `try to load compressed fs when compression is disabled` | Kernel without `CONFIG_EROFS_FS_ZIP`. |
| `try to load compressed fs with unsupported algorithms 1` | LZ4 algorithm absent. |
| `failed to decompress ...` | Damaged LZ4 block or truncated image. |
| `blkszbits 12 isn't supported on this platform` | Block size incompatible with the page. |
| `init: Failed to mount /system: Invalid argument` | Line of `first_stage_mount.cpp`. |
| `Failed to mount /system` | Same message in `logcat`, tag `init` or `fs_mgr`. |

That mount happens before `logcat`, so look first in `dmesg` and `last_kmsg`.
`premier-demarrage.sh` puts the lines found in a block
`>>> ALERTE PRIORITAIRE : MONTAGE EROFS / SYSTEM` at the head of the file.

`pstore` is wired by `lib/debug-snapshot-pstore.c`: `ramoops` on the region
`log_pstore`, `record_size = mem_size / 2`, `pmsg_size = mem_size / 2`, no
`console_size`. Kernel options: `CONFIG_PSTORE=y`, `CONFIG_PSTORE_RAM=y`,
`CONFIG_PSTORE_CONSOLE=y`, `CONFIG_PSTORE_PMSG=y`, `CONFIG_PSTORE_COMPRESS=y`,
`CONFIG_PSTORE_COMPRESS_DEFAULT="deflate"`, `CONFIG_DEBUG_SNAPSHOT=y`,
`CONFIG_SEC_DEBUG_LAST_KMSG=y`, `CONFIG_IKCONFIG=y`, `CONFIG_IKCONFIG_PROC=y`.

| Expected file | Content |
|---|---|
| `/proc/last_kmsg` | Log of the previous boot, clear text, from `log_kernel`. Read it first. |
| `/sys/fs/pstore/dmesg-ramoops-0` | Kernel log written on panic/oops. Can be `.enc.z`. |
| `/sys/fs/pstore/pmsg-ramoops-0` | `pmsg` messages. Can be `.enc.z`. |
| `/sys/fs/pstore/console-ramoops-0` | Absent: no console region in this driver. |

An empty `pstore` does not mean "no log": the bootloader can have disabled
`log_pstore`, or the failed boot did not panic (a service loop does not panic).

To read the configuration again on the PC, the repository command uses
`IKCFG_ST` and `IKCFG_ED` as markers, `zlib.decompressobj(31)`, and a filter on
`CONFIG_EROFS`, `CONFIG_LZ4`, `CONFIG_PSTORE`, `CONFIG_DEBUG_SNAPSHOT`,
`CONFIG_IKCONFIG` and `CONFIG_SEC_DEBUG_LAST_KMSG`. It produced the lines of
section 2.

## 4. What I could not check

- **No run on a real S20.** The scripts pass `dash -n` and run on a fake TWRP
  root (seven dummy images, identical fingerprints then deliberately wrong,
  EROFS alert). The real case, with `lpdumpd`, KernelSU and an encrypted
  `/data`, was not tried.
- **The `system.img` image.** Not downloaded (about 7.5 GiB). The fields
  `-zlz4hc`, 4 KiB blocks and `incompat 0x1` come from your description: the
  kernel part is proven, the superblock of the image is not.
- **The real mount** on the phone, and **the decryption of `/data`** by TWRP.
- **`lpdump -s` in this TWRP.** The binary is a client of `lpdumpd`; the script
  starts the service if it is missing, but I did not see the real output.
- **The markers of the new installer.** The script looks for `E1001`, `E3004`,
  `E500x`, `Flashing`, `Done` and `failed`, then copies the last 100 lines.
- **The activation of `log_pstore`** by the bootloader, and **a kernel hash in
  the repository**: there is none, it pins the hash of `boot.img`.

Checked: the `boot.img` of `base-v1.0.0` (size, SHA256, name `SRPSI19A018KU`,
kernel of 43 888 656 bytes, version 4.19.325); its EROFS/LZ4/pstore
configuration; the `incompat 0x1` support in source and binary; `lpdump`,
`lpdumpd`, `lptools`, `sha256sum`, `getprop`, `gzip` and `unzip` in the TWRP
ramdisk; the syntax and the behavior of the scripts on a fake root.

## 5. The scripts, by hash

| Script | Bytes | Lines | SHA256 |
|---|---:|---:|---|
| [`diag-avant-flash.sh`](../tools/boot-diag/diag-avant-flash.sh) | 8 201 | 285 | `1684849248460f6dc2b787c06e3eba0188135003e7f8d7c123b2b13111411e92` |
| [`diag-apres-flash.sh`](../tools/boot-diag/diag-apres-flash.sh) | 13 371 | 436 | `cecfcf040d2b088db184a1019263cf1007a0d8c92f564763d23ba848a6d8171a` |
| [`premier-demarrage.sh`](../tools/boot-diag/premier-demarrage.sh) | 16 880 | 586 | `22f8fba25e8bf5817d777761c1d2c1490fc398ebbd958d79a2ac09fda6c15174` |
| [`analyze-diag.sh`](../tools/boot-diag/analyze-diag.sh) | 18 086 | 405 | `89ed279bd75060281e397c71374055b83c86e6584bd91901a51aab219c16c6b2` |

These scripts keep their French comments and the French labels they print. The
labels are `ERREUR`, `modele`, `ETAT_SUPER`, `== IDENTITE ==`,
`== RESULTAT ==`, `FLASH: COMPLET`, `FLASH: DIFFERENT`, `FLASH: INCOMPLET`,
`FLASH: ECHEC`, `PARTIEL` and `>>> ALERTE PRIORITAIRE`.
