# Build

The build runs on GitHub Actions. No local machine needed.

## Cloud build

1. Open `Actions` in the repository.
2. Select **Build Origin OS 7 for S20**.
3. `Run workflow` with:
   - `ota_url`: direct link to the vivo OriginOS 7 OTA
   - `artisan_url`: direct link to the ArtisanROM `x1s` zip
4. Wait 20 to 40 minutes.
5. Download the `originos7-s20-build` artifact.

The job writes `reports/last-run.md` into the repository, so every run leaves a
trace readable without the log page.

## Inputs

| Input | Needed | Where to find it |
|---|---|---|
| `ota_url` | yes | VOTA Firmfinder, `Full OTA`, Android 17 |
| `artisan_url` | yes | ArtisanROM releases page |

The vivo link can expire. Copy it when you start the run.

## Pipeline

```
download OTA ....... vivo OriginOS 7 payload, 12.5 GB
extract partitions . system, product, system_ext
extract tree ....... fsck.erofs as root, keeps SELinux labels
debloat ............ ci/debloat.txt
rebuild system ..... mkfs.erofs -zlz4hc
download Artisan ... vendor, odm, boot, dtbo
```

## Kernel first

The zip of the ROM carries the kernel built here, not the one of ArtisanROM.
Two steps before the ROM build:

1. **Actions > Build S20 kernel (Exynos 990) > Run workflow**, inputs
   `model=x1s`, `oc=none`, `uv=0`.
2. Download the artifact, take `boot.img`, and pin it:

   ```bash
   bash ci/kernel-boot.sh --pin kernel/out/<tag>/boot.img
   ```

`ci/kernel-boot.sh` downloads the artifact of the last green run and refuses a
`boot.img` whose size or sha256 differs from the pin. `ci/build12.sh` refuses
any `boot.img` bigger than the `boot` partition of the phone: **61 865 984
bytes** (59 MiB). See [IMAGES.md](IMAGES.md) section 6.

## Local build

Needs 60 GB free, Linux, and the same tools:

```bash
bash ci/build2.sh
# also in ci/: build17.sh (full zip), kernel-boot.sh (pins boot.img from the kernel run), make-super.sh (builds super.img)
bash ci/build4.sh
```

## Tools

| Tool | Use |
|---|---|
| `payload-dumper-go` | unpacks the vivo OTA |
| `fsck.erofs` | extracts erofs images |
| `mkfs.erofs` | rebuilds the system image |
| `lpmake` / `lpunpack` | builds and splits `super` |
| `brotli` | unpacks ArtisanROM `.new.dat.br` files |

`lpmake` and `lpunpack` come from
[Rprop/aosp15_partition_tools](https://github.com/Rprop/aosp15_partition_tools).

## Limits

- GitHub runners have about 75 GB free after cleanup.
- The vivo system must fit under the S20 budget. See [ETAT-DES-FONCTIONS.md](ETAT-DES-FONCTIONS.md).
