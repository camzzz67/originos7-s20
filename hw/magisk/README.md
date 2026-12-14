# hw/magisk - Magisk and KernelSU on the ArtisanROM boot image

Two tools, one for each root:

| Path | What it is |
|---|---|
| `magisk-image.sh` | turn a build `boot.img` into a Magisk-rooted boot image (`--check`, `--apply`, `--revert`) |
| `kernelsu-image.sh` | check whether KernelSU can target this image, and say why not |
| `bootimg.py` | read and check the Android boot header; GKI verdict |
| `make-test-bootimg.py` | build a fake boot image with a real header and dummy content |
| `selftest.sh` | run both tools on that fake image, including the refusals, and on the real image when it is cached |
| `magisk-boot.sh` | older path: same patch, packaged as a TWRP zip |
| `boot.sha256` | expected SHA256 of the ArtisanROM `boot.img` (measured in CI) |
| `zip/` | TWRP installer for `magisk-boot.sh` only |

Read [docs/ROOT-MAGISK.md](../../docs/ROOT-MAGISK.md) for the owner's order in
TWRP, the bootloop rollback and the list of files to keep on the phone.

The patch path and the verification run
on the build host. They run on the real `boot.img` of the base zip (release
`base-v1.0.0`, SHA256 `df86ef85…f243`), and on a synthetic image too: check,
apply and revert complete, and the revert gives the input back byte for byte.
The numbers are in [docs/ROOT-MAGISK.md](../../docs/ROOT-MAGISK.md) section 6.

## The image tool

```sh
# input checks only, writes nothing
bash hw/magisk/magisk-image.sh --check --boot work/art/boot.img

# patch, then write the image, its hash, its manifest and the stock copy
bash hw/magisk/magisk-image.sh --apply --boot work/art/boot.img --out out

# check a produced image against its manifest
bash hw/magisk/magisk-image.sh --check --image out/boot-magisk-v31.1.img

# restore the byte-identical stock image
bash hw/magisk/magisk-image.sh --revert --image out/boot-magisk-v31.1.img
```

`--apply` writes:

```
out/boot-magisk-v31.1.img            the image TWRP flashes on Boot
out/boot-magisk-v31.1.img.sha256
out/boot-magisk-v31.1.img.manifest   input hash, output hash, header facts
out/boot-stock.img                   byte copy of the input, for the rollback
out/boot-stock.img.sha256
```

The patch is Magisk's own `boot_patch.sh`, taken from the official APK
(v31.1, SHA256 pinned in the script), with the host `magiskboot` and the arm64
device binaries. It is the same patch the app applies with
"Install > Select and Patch a File". The output is an image, not a zip.

## What the image tool refuses

- a magic other than `ANDROID!`, a GKI v3/v4 image, a page size other than
  2048/4096, a zero kernel or a zero ramdisk, a truncated image;
- a readable kernel version other than 4.19 (the port's kernel);
- an input `boot.img` whose SHA256 is not the expected one;
- a Magisk APK whose SHA256 is not the pinned one;
- an output whose header, page size or kernel size changed, whose `init` is not
  `magiskinit`, or that misses `overlay.d/sbin/magisk.xz`, `init-ld.xz` or
  `.backup/.magisk`;
- an output larger than the `boot` partition, 61 865 984 bytes;
- a `--revert` where the rooted image and the stock copy do not match the
  manifest (exit 7, nothing written).

## KernelSU

`kernelsu-image.sh --check` exits 0 only for a GKI 5.10+ image. On the x1s boot
image (4.19, non-GKI) it exits 5 and names the reasons. `--apply` refuses and
writes nothing. KernelSU is not possible on this kernel without rebuilding it
with the driver inside, and Samsung Knox/RKP blocks the LKM mode. Do not install
both roots: two roots on one boot image do not boot.

## Self-check

```sh
bash hw/magisk/selftest.sh
```

It builds a v2 boot image (correct header, gzip kernel, newc cpio ramdisk,
dummy content), runs check, apply, check-output and revert, checks the hashes
and the byte-identical rollback, then runs the refusal cases, the relative-path
cases and the KernelSU verdicts.

It also runs check, apply, check-output and revert on the real x1s `boot.img`
when that file is in the cache. The image is not in the repository (44 994 560
bytes for the pinned one);
put it there to run this case:

```sh
mkdir -p hw/magisk/cache
cp boot.img hw/magisk/cache/boot-real-x1s.img
sha256sum hw/magisk/cache/boot-real-x1s.img   # df86ef85…f243
```

Or pass another copy with `REAL_IMAGE=FILE bash hw/magisk/selftest.sh`.

With the real image in the cache: 63 checks, 0 failed, 0 skipped. Without it:
48 passed and 1 clean SKIP. A cached file with another SHA256 fails the run: the
real case never passes on a different image. A pass proves the container and the
patch; it does **not** prove that a real S20 boots.

## Limits

- A ROM update overwrites `boot`: patch the new `boot.img` and flash it again
  after the first successful boot.
- The Magisk app is still needed to manage root; keep the APK on the microSD.
- Magisk alone. KernelSU is not possible on this 4.19 non-GKI kernel (see
  [docs/ROOT-GMS.md](../../docs/ROOT-GMS.md)).
