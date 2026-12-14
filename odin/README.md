# ArtisanROM Odin pack for `x1s`

The Odin pack is the base step. On a stock Galaxy S20 it writes TWRP and the
correct `vbmeta` image. The port zip then writes the system, and the ArtisanROM
`vendor`, `odm`, `boot` and `dtbo`.

| Item | Value |
|---|---|
| File | `ArtisanROM_SM-G980F_SM-G981B_20260202.tar` |
| Size | 69 021 696 bytes (65.8 MiB) |
| SHA256 | `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d` |
| Download | <https://pixeldrain.com/u/J9kMZ5zY> |
| Direct link | <https://pixeldrain.com/api/file/J9kMZ5zY?download> |
| Source | [ArtisanROM Aether 4.0.2 release](https://github.com/ArtisanROM/ArtisanROM/releases/tag/v4.0.2) |
| Odin slot | **AP** |

The file stays out of Git. GitHub accepts it, but a 66 MiB binary in the
history is not useful; the link is the download. Check it after download:

```sh
sha256sum ArtisanROM_SM-G980F_SM-G981B_20260202.tar
```

## What it contains

Read with `tar -tvf`:

| File | Size | Role |
|---|---|---|
| `recovery.img` | 69 009 408 bytes | TWRP for `x1s` |
| `vbmeta.img` | 9 936 bytes | `vbmeta` with verification disabled |

The pack does **not** contain `vendor`, `boot`, `dtbo` or the system. The port
takes `vendor`, `odm`, `boot` and `dtbo` from the ArtisanROM ROM zip during the
build; they are inside `OriginOS7-S20.zip`. `system`, `product` and
`system_ext` come from the vivo OTA.

## What it is for

- Install TWRP on a stock S20 without a separate recovery image.
- Write the `vbmeta` image that disables verification. Without it, a custom
  recovery and a custom `boot` fail to start (`error verifying vbmeta image`).
- Give the phone the same base as the hardware layer used by the port.

Do this step once, before the port zip. If TWRP is already installed and
working, you can skip the pack.

## How to install with Odin

Prerequisites: Windows PC, Samsung USB driver, Odin 3.14 or later, unlocked
bootloader, battery above 50 %. The phone must be **SM-G980F** or **SM-G981B**.

1. On the phone, enable `OEM unlock` in developer settings and unlock the
   bootloader. Let the phone wipe and boot once, and finish the setup wizard.
   The KG state must not be `Prenormal`.
2. Power the phone off.
3. Hold `Volume Down` + `Volume Up`, then connect the USB cable. The download
   screen appears; press `Volume Up` to continue.
4. Open Odin. Check that the phone appears in a COM port.
5. Press **AP** and select `ArtisanROM_SM-G980F_SM-G981B_20260202.tar`.
6. Leave `Auto Reboot` and `F. Reset Time` ticked. Do **not** tick
   `Repartition`, and do not load a PIT file.
7. Press **Start**. Wait for `PASS`. The phone reboots by itself.
8. Hold `Volume Up` + `Power` to boot to TWRP. Install
   `OriginOS7-S20.zip` from there. See [docs/INSTALL.md](../docs/INSTALL.md).

If Odin fails at `vbmeta`, or the phone shows `SVB FAIL`, flash the stock
firmware for your exact model first (AP + BL + CP + CSC), let it boot, then
repeat from step 1.

## Rollback

The pack does not touch `/data`, but TWRP and a disabled `vbmeta` stay. To go
back to a fully stock state, flash the stock firmware of your exact model with
Odin (AP + BL + CP + CSC). This also restores the stock recovery and `vbmeta`.

## Size note

The pack is 66 MiB, so it fits a GitHub release asset. It is not published in
this repository's release: this project does not re-host other authors' files.
Use the ArtisanROM link above.
