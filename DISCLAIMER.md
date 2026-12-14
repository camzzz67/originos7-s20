# Disclaimer

This project is an unofficial port. It is not approved, supported or linked to
vivo, Samsung, Google or ArtisanROM.

**This zip is a pre-release.** It writes the five logical partitions and
`boot` / `dtbo` of the `x1s`, and nothing else. No function is guaranteed.

Flashing an unsigned image voids the warranty, trips Knox and can make the
phone unusable. A mistake can erase all data, including photos. You flash at
your own risk, and you alone are responsible for your device.

Never tick `Nand Erase` or `Re-Partition` in Odin without the exact `PIT` file
of your model. Never flash a firmware or an image meant for another model.

The bootloader is unlocked and `vbmeta` is patched: Play Integrity refuses the
device, and some banking or Google applications will not work. That is not a
setting to fix.

No proprietary vivo, Samsung or Google file is stored in this repository.
Those files remain the property of their owners and are not covered by the
GPL-3.0 licence of the code. See [`LICENSE`](LICENSE).

No warranty is given, including that the phone will boot again.
