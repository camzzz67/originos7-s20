# Kernel build for the Galaxy S20 (Exynos 990)

Builds ArtisanKRNL for `x1s` / `x1slte` and repacks a flashable `boot.img`. Read
[`../docs/KERNEL.md`](../docs/KERNEL.md) for the DVFS tables, overclock limits
and rollback.

## Files

| File | Content |
|---|---|
| `build-kernel.sh` | clone, patch, build, repack `boot.img`, verify, zip |
| `patches/0001-oc-big-2834.patch` | big cluster cap 2730 → 2834 MHz |
| `patches/0002-oc-big-3016.patch` | big cluster cap 2730 → 3016 MHz |
| `patches/0003-uv-big-margin.patch` | default voltage margin of the big cluster |
| `config/oc.config` | options for overclock and log recovery |
| `config/erofs.config` | `CONFIG_EROFS_FS=y`, `CONFIG_EROFS_FS_ZIP=y`: the driver required by the EROFS `system` |
| `verify-boot.py` | offline checks on the produced images |

## Run

```bash
MODEL=x1s OC=none UV=0 bash kernel/build-kernel.sh
MODEL=x1s OC=2834 UV=0 bash kernel/build-kernel.sh
MODEL=x1s OC=3016 UV=2 bash kernel/build-kernel.sh
```

Output goes to `kernel/out/`:

- `ArtisanKRNL-<model>-<tag>-<date>.zip` — TWRP zip; writes `boot` only;
- `dtbo-<model>-<tag>-<date>.img` — rebuilt overlays; the zip does not flash it;
- `<tag>/boot.img`, `<tag>/Image`, `<tag>/verify.txt`, `<tag>/report.txt`.

The zip contains `boot.img`, the `update-binary` of the kernel tree and its
`updater-script`. It flashes in TWRP like the ArtisanKRNL releases.

Before packing the zip, the build reads the configuration from the produced
`boot.img` (`scripts/extract-ikconfig`). It exits 7 unless `CONFIG_EROFS_FS=y`
and `CONFIG_EROFS_FS_ZIP=y` are present. The lines are written to
`<tag>/ikconfig.txt` and `report.txt`; they prove the shipped file, not the
tree file.

The `boot` partition of `x1s` holds 61 865 984 bytes (59 MiB). The build exits 8
and `verify-boot.py` prints `FAIL` when `boot.img` is larger. The limit is
`BOOT_MAX`, default `61865984`. `report.txt` records the image size, the limit
and the remaining space. The size comes from
[`../hw/partitions/device-layout.tsv`](../hw/partitions/device-layout.tsv).

## Patches

Each patch is a plain `git diff` against branch `KERNEL_REF` (default `bpf111`).
`build-kernel.sh` runs `git apply --check` first and stops if the tree moved.
Regenerate a patch by editing the tree and running:

```bash
git -C kernel/src diff > kernel/patches/0001-oc-big-2834.patch
```

## Limits

- The script does not flash and does not touch `dtbo`, `vbmeta`, `system` or
  `userdata`.
- It does not verify that the phone boots, that a frequency is real, or that an
  undervolt is stable. Those checks need the device.
- It does not edit the ECT table or ACPM firmware. DVFS levels and per-level
  voltages come from the bootloader blob at `0x90000000`.
