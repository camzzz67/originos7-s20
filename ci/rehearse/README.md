# Rehearsal test doubles

`ci/rehearse/bin` contains test doubles for the CI chain. They let the full
chain run on a small fake tree on a machine without root or real filesystem
tools.

These are test doubles. Each image they write has a minimal, real EROFS header
that `tools/erofs-compat/erofs_check_419.py` accepts, followed by a tar of the
source files. No kernel mounts these images. The doubles prove the stage order,
wiring and data flow, not the filesystem format.

Put `ci/rehearse/bin` first on `PATH`; every stage then finds the doubles.

`mkimg.py pack <out.img> <srcdir>` writes the 8 KiB header (block 4096,
superblock at 1024, root inode FLAT_INLINE with `.` and `..`) and a tar of the
source. `mkimg.py unpack <img> <outdir>` reads that tar back.

| Double | Contract |
|---|---|
| `mkfs.erofs` | The last argument is the source directory; the one before it is the output image. It ignores `-zlz4hc`, `-E legacy-compress`, `--mount-point=` and `--file-contexts=`. It calls `mkimg.py pack`. |
| `fsck.erofs` | Accepts `IMG`, `--extract=DIR IMG` and `--extract=DIR --path=P IMG`. It unpacks with `mkimg.py`. With `--path`, it keeps only that file, trying `/P`, `/system/P` and `P` without its `system/` prefix, then a `find` by base name. It exits 1 when the file is not in the image. |
| `lpmake` | Reads `--output`, counts `--partition`, writes 1 MiB + 8 KiB per partition (at least 2 MiB) of zeros, and writes the liblp magic `61 6c 44 67` at offset 4096. Exit 0. |
| `lpunpack` | `lpunpack <super.img> <dir>` creates the directory, extracts nothing and exits 0. |
| `payload-dumper-go` | `-p a,b -o DIR <zip>` unzips entries `<part>.img` into `DIR`. Exit 1 when a requested part is missing. |
| `brotli` | `-d -f -o OUT IN` copies `IN` to `OUT`; `-d -f IN` copies to `IN` without `.br`. |
| `getfattr` | `-n security.selinux --only-values F` prints `u:object_r:system_file:s0`; `-d -m -` prints one `security.selinux=` line. |
| `setfiles` | Exits 0 and writes no label. |
| `sudo` | `exec "$@"`. The machine sets `no new privileges`, and the rehearsal tree is owned by the user. |
| `mkfs.ext4` | Writes a 1 MiB zero file at the last argument. |

## What a fake tree must provide

The build no longer converts ArtisanROM sparse vendor data. `ci/build15.sh`
writes the factory vendor and odm and skips the step under `REHEARSE=1`, so the
fake tree provides `out/vendor.img` and `out/odm.img`.

The fake OTA zip must hold `payload.bin` for `ci/build12.sh` to detect it, and
the entries `system.img`, `product.img` and `system_ext.img` for
`payload-dumper-go`. Without `system_ext.img`, `ci/build12.sh` rebuilds it from
the tree with `mkfs.erofs`, which the rehearsal doubles emulate.
