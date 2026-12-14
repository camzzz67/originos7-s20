# Flash procedure, rollback, and what is not proven

Complement of [`FLASH-MODE.md`](FLASH-MODE.md): why the write goes partition by
partition, and what the tool refuses.

## 1. Prepare the files

On the computer, at the root of the repository:

```sh
adb push hw/flash /sdcard/hw-flash
adb push /tmp/rom /sdcard/rom     # boot.img system.img vendor.img ...
```

Without a computer, `Advanced` > `Terminal` of TWRP takes the two scripts too:
save them from the `hw/flash/` folder of the repository, into
`/sdcard/hw-flash`. The images always come from the build.

## 2. Enter TWRP

1. Power off. `Volume Up` + `Power` until the logo, then release.
2. Decryption password: `Cancel` is enough to flash, but `/sdcard` can stay
   unreadable.
3. `Mount` > tick `Internal Storage`. If `/sdcard` stays empty: `Wipe` >
   `Format Data` (section 5), then come back here.
4. `Advanced` > `Terminal`.

## 3. Read the plan, without writing anything

```sh
sh /sdcard/hw-flash/write-partitions.sh --check --images /sdcard/rom
```

The output must say `plan: 6 partition(s), every image fits its device`, then one
line per partition with a positive `free after`, and end with
`check only: nothing was written`. A `skip` line means the image is missing: that
partition will not be written.

## 4. Write

```sh
sh /sdcard/hw-flash/write-partitions.sh --apply --images /sdcard/rom
```

Each write prints the capacity, the size of the image, the free space after,
then `written: before N o, after M o  sha256 ...  read back ok`.
`boot` and `vendor` are backed up into
`/sdcard/OriginOS7-backup/flash-<date>/` (`sha256.txt`), and the output gives the
rollback command.

## 5. Format and boot

`Wipe` > `Format Data` > type `yes`, then `Reboot` > `System`. That erases
`/data` and leaves the internal card: the old `/data` keeps the encryption of the
other ROM.

## 6. Rollback

```sh
sh /sdcard/hw-flash/restore.sh --check --backup /sdcard/OriginOS7-backup/flash-20261213-101500
sh /sdcard/hw-flash/restore.sh --apply --backup /sdcard/OriginOS7-backup/flash-20261213-101500
```

`restore.sh` writes `boot` and `vendor` only, and checks the SHA256 **before**
writing. If that is not enough: stock firmware with Odin, or `hw/base/`. `--apply`
has no state: run again, it writes the same bytes, so an interrupted flash is
repaired by running the same command again.

## 7. Selftest, and the honest limit

`sh hw/flash/selftest.sh` builds a fake `/dev/block` in ordinary files and proves,
with `cmp`: `--check` changes no byte; `--apply` puts exactly the image on each
partition and leaves what follows intact; `super` and `vbmeta` stay identical; a
second pass gives the same bytes; oversized image, empty image, missing device
are refused without writing anything; `super.img` and `vbmeta.img` are refused;
`super` and `vbmeta` in `chmod 000` do not disturb `--apply` (the tool does not
open them); `restore.sh` refuses a missing, manifest-less or damaged backup, then
restores the right bytes. Measured on 2026-12-13: **58 passed, 0 failed**.

What is not proven:

- **Those scripts ran on files only.** On a block device, `conv=fsync,notrunc`
  and the `/sys/class/block/<name>/size` fallback remain to be confirmed;
  `sha256sum`, `mktemp` and `head -c` come from toybox (TWRP 3.7, nothing
  guaranteed elsewhere).
- **The write time is not measured**: a `system` of 6.7 GiB takes several
  minutes, with no resume after a power cut.
- **The `super` table must exist**: the tool writes into the logical partitions,
  it does not create them. New phone or broken table: `E1011`, then the table
  must be written once.
- **`boot` is not linked to `vbmeta` here**: it boots only when AVB verification
  is already off (`vbmeta` patched by ArtisanROM).
- **The content of the images is not judged**: the tool proves that the bytes
  written are those of the file, not that the file boots.
