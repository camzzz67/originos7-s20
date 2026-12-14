# Test doubles for the dry run

These files let the whole CI chain run on a small fake tree, on a machine with
no root and no real filesystem tools. **They are test doubles.** The images
they write have a real, minimal EROFS header — enough for
`tools/erofs-compat/erofs_check_419.py` to say OK — and the file contents in a
tar after that header. No kernel can mount these images. They prove the order,
the wiring and the data flow of the stages, not the filesystem format.

Put `ci/rehearse/bin` first on `PATH` and every stage finds them.

`mkimg.py pack <out.img> <srcdir>` writes the 8 KiB header (block 4096,
superblock at 1024, root inode FLAT_INLINE with `.` and `..`) and a tar of the
source. `mkimg.py unpack <img> <outdir>` reads that tar back.

| Double | Contract |
|---|---|
| `mkfs.erofs` | Last argument is the source directory, the one before it is the output image. Ignores `-zlz4hc`, `-E legacy-compress`, `--mount-point=`, `--file-contexts=`. Calls `mkimg.py pack`. |
| `fsck.erofs` | `IMG`, `--extract=DIR IMG`, `--extract=DIR --path=P IMG`. Unpacks with `mkimg.py`. With `--path`, keeps only that file, trying `/P`, `/system/P` and `P` without its `system/` prefix, then a `find` by base name. Exit 1 when the file is not in the image. |
| `lpmake` | Reads `--output` and counts `--partition`. Writes 1 MiB + 8 KiB per partition (at least 2 MiB) of zeros and the liblp magic `61 6c 44 67` at offset 4096. Exit 0. |
| `lpunpack` | `lpunpack <super.img> <dir>`: creates the directory, extracts nothing, exit 0. |
| `payload-dumper-go` | `-p a,b -o DIR <zip>`: unzips the entries `<part>.img` into `DIR`. Exit 1 when a requested part is missing. |
| `brotli` | `-d -f -o OUT IN` copies `IN` to `OUT`; `-d -f IN` copies to `IN` without `.br`. |
| `getfattr` | `-n security.selinux --only-values F` prints `u:object_r:system_file:s0`; `-d -m -` prints one `security.selinux=` line. |
| `setfiles` | Exit 0, writes no label. |
| `sudo` | `exec "$@"`. This machine sets `no new privileges`, and the rehearsal tree is owned by the user. |
| `mkfs.ext4` | Writes a 1 MiB zero file at the last argument. |

## What a fake tree must provide

Nothing converts ArtisanROM sparse vendor data any more: `ci/build15.sh` writes
the factory vendor and odm (and skips under `REHEARSE=1`, so the fake tree
provides `out/vendor.img` and `out/odm.img`). The fake OTA zip must hold
`payload.bin` (so `ci/build12.sh` detects it) and the entries `system.img`,
`product.img` and `system_ext.img` for `payload-dumper-go`. Without a
`system_ext.img` there, `ci/build12.sh` rebuilds it from the tree with
`mkfs.erofs`, which the rehearsal doubles.
