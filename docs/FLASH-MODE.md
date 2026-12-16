# Flash partition by partition

This page describes `hw/flash/`, a separate manual tool. The ROM zip
`OriginOS7-S20.zip` does not use it: its installer writes `super.img` whole with
its table, then `boot`, then `dtbo` (`assets/update-binary`, which also saves
`boot` and `dtbo` to `/sdcard/OriginOS7-backup/`; `assets/install-logical.sh`,
which writes `super.img` and reads it back). `hw/flash/` writes each partition to
its own device so the user can choose the images.

None of this ran on a real S20. The scripts ran only against ordinary files on
the build machine.

## 1. Why not rewrite `super`

`super` is a container, not a data partition. Its head carries the liblp metadata
(two copies of the table, logical partition list and extents). A whole
`super.img` rewrites the table and then the data. If it stops midway, the table is
half written and the data is mixed. That produced `E1001: system failed` here:
no usable `system` remained in the table, the phone was blocked, and no zip could
write anything until the table was restored.

Writing partition by partition leaves the table intact. If a logical partition
is half written, run the tool again: `/dev/block/mapper/system` still points to
the same extent. The S20+ port uses the same method; see
[REFERENCE-PORT-S20PLUS.md](REFERENCE-PORT-S20PLUS.md).

## 2. Written and protected partitions

The tool writes these partitions, each only when its image is present: `boot`
(`by-name/boot`), then `system`, `vendor`, `odm`, `system_ext`, `product` through
`mapper/<name>`, with `by-name/<name>` as fallback.

This tool never writes or opens `super`, `vbmeta`, `dtbo`, the GPT table, the
bootloader, `recovery`, the modem, EFS, `metadata`, `persist`, `keydata`, `prism`
or `optics`. A `*.img` outside the list (`dtbo.img`) is ignored and the tool says
so.

## 3. Refusals

A refusal writes nothing.

| Code | Refusal | Reason |
|---|---|---|
| `E1000` / 2 | incomplete command line | no flash on a typo |
| `E1010` / 10 | missing folder, or no known image in it | nothing to write |
| `E1016` / 16 | `super.img` or `vbmeta.img` in the folder | the tool does not write them and does not accept them |
| `E1011` / 11 | missing device | the logical partition does not exist (empty table) |
| `E1012` / 12 | device size unreadable | cannot prove the image fits |
| `E1013` / 13 | empty image | 0 byte would overwrite the start |
| `E1014` / 14 | image larger than the partition | `dd` would stop at the end and truncate the partition |
| `E1015` / 15 | `sha256sum` missing | no write without read-back |
| `E1017` / 17 | backup impossible | no copy of `boot` and `vendor` means no rollback |
| `E1018` / 18 | `dd` failed | stop and do not reboot |
| `E1019` / 19 | read-back differs from the image | written bytes are not the file bytes |
| `E1020` / 20 | `--root` is not a folder | test option used incorrectly |

After each write, the tool reads the partition back and compares its SHA256 with
the image. A difference stops at once.

`restore.sh` uses the same checks before writing: missing backup (20), no
`sha256.txt` (21), file outside the manifest (22), different size (23),
different SHA256 (24), missing device (25), partition too small (26), failed `dd`
(27), different read-back (28), empty backup (29).

## 4. Prepare the files

On the computer, at the repository root:

```sh
adb push hw/flash /sdcard/hw-flash
adb push /tmp/rom /sdcard/rom     # boot.img system.img vendor.img ...
```

Without a computer, use `Advanced` > `Terminal` in TWRP. Save the two scripts
from `hw/flash/` into `/sdcard/hw-flash`. The images come from the build.

## 5. Enter TWRP

1. Power off. Hold `Volume Up` + `Power` until the logo, then release.
2. At the decryption prompt, `Cancel` is enough to flash, but `/sdcard` can stay
   unreadable.
3. `Mount` > tick `Internal Storage`. If `/sdcard` stays empty, run `Wipe` >
   `Format Data` (section 8), then return here.
4. Open `Advanced` > `Terminal`.

## 6. Check the plan without writing

```sh
sh /sdcard/hw-flash/write-partitions.sh --check --images /sdcard/rom
```

The output must say `plan: 6 partition(s), every image fits its device`, then
one line per partition with a positive `free after`, and end with
`check only: nothing was written`. A `skip` line means the image is missing and
that partition will not be written.

## 7. Write

```sh
sh /sdcard/hw-flash/write-partitions.sh --apply --images /sdcard/rom
```

Each write prints capacity, image size, free space after the write, then
`written: before N o, after M o  sha256 ...  read back ok`. The tool backs up
`boot` and `vendor` into `/sdcard/OriginOS7-backup/flash-<date>/` with
`sha256.txt`, then prints the rollback command.

## 8. Format and boot

`Wipe` > `Format Data` > type `yes`, then `Reboot` > `System`. This erases
`/data`; the internal card remains. The old `/data` keeps the encryption of the
other ROM.

## 9. Rollback

```sh
sh /sdcard/hw-flash/restore.sh --check --backup /sdcard/OriginOS7-backup/flash-20261213-101500
sh /sdcard/hw-flash/restore.sh --apply --backup /sdcard/OriginOS7-backup/flash-20261213-101500
```

`restore.sh` writes `boot` and `vendor` only and checks SHA256 before writing.
If that is not enough, use stock firmware with Odin or `hw/base/`. `--apply` has
no state: running it again writes the same bytes, so an interrupted flash is
repaired by running the same command again.

## 10. Self-test and limits

`sh hw/flash/selftest.sh` builds a fake `/dev/block` in ordinary files and checks
with `cmp`: `--check` changes no byte; `--apply` writes exactly the image to each
partition and preserves the bytes after it; `super` and `vbmeta` stay identical;
a second pass gives the same bytes; oversized image, empty image and missing
device are refused without writing; `super.img` and `vbmeta.img` are refused;
`super` and `vbmeta` in `chmod 000` do not disturb `--apply`; `restore.sh`
refuses a missing, manifest-less or damaged backup and restores the right bytes.
Measured on 2026-12-13: 58 passed, 0 failed.

Not proven:

- The scripts ran on files only. On a block device, `conv=fsync,notrunc` and the
  `/sys/class/block/<name>/size` fallback remain to be confirmed. `sha256sum`,
  `mktemp` and `head -c` come from toybox (TWRP 3.7; not guaranteed elsewhere).
- Write time is not measured. A 6.7 GiB `system` takes several minutes, with no
  resume after a power cut.
- The `super` table must exist. The tool writes into logical partitions and does
  not create them. A new phone or broken table produces `E1011`, then the table
  must be written once.
- `boot` is not linked to `vbmeta` here. It boots only when AVB verification is
  already off (`vbmeta` patched by ArtisanROM).
- The tool checks that written bytes equal the file bytes, not that the image
  boots.
