# Flash partition by partition, without rewriting `super`

This document describes `hw/flash/`, a separate tool. The ROM zip
`OriginOS7-S20.zip` does not use it: its installer writes `super.img` whole,
table included, then `boot`, then `dtbo` (`assets/update-binary:98-101`,
`assets/install-logical.sh:92-120`). `hw/flash/` is the manual way, to choose
every image yourself.

`hw/flash/` writes each partition to its own device. The TWRP procedure, the
rollback and the selftest are in
[`FLASH-MODE-PROCEDURE.md`](FLASH-MODE-PROCEDURE.md).

**None of this ran on a real S20**: the scripts were played only against ordinary
files, on the build machine.

## 1. Why not rewrite `super`

`super` is a container, not a data partition: its head carries the liblp metadata
(two copies of the table, the list of logical partitions and their extents). A
whole `super.img` rewrites the table **then** the data; cut in the middle, it
leaves the table half written and the data mixed.

That is what gave **`E1001: system failed`** here: no usable `system` left in the
table, phone blocked, and no zip can write anything more until the table is put
back.

Writing by partition never touches the table, so that path cannot break it. A
half written logical partition is repaired by running the tool again:
`/dev/block/mapper/system` still points to the same extent. It is the method of
the S20+ port, which never rewrites `super`
(see [`REFERENCE-PORT-S20PLUS.md`](REFERENCE-PORT-S20PLUS.md)).

## 2. What is written, what never is

Written, and only when the image is in the folder: `boot` (`by-name/boot`), then
`system`, `vendor`, `odm`, `system_ext`, `product` through `mapper/<name>`
(fallback `by-name/<name>`).

Never written nor opened: `super`, `vbmeta`, `dtbo`, the GPT table, the
bootloader, `recovery`, the modem, EFS, `metadata`, `persist`, `keydata`,
`prism`, `optics`. A `*.img` outside the list (`dtbo.img`) is ignored, and the
tool says so.

## 3. What the installer refuses, and why

One refusal only and **nothing** is written.

| Code | Refusal | Why |
|---|---|---|
| `E1000` / 2 | incomplete command line | no flash on a typo |
| `E1010` / 10 | missing folder, or no known image in it | nothing to write |
| `E1016` / 16 | `super.img` or `vbmeta.img` in the folder | the tool does not write them, and will not let that be believed |
| `E1011` / 11 | missing device | the logical partition does not exist (empty table) |
| `E1012` / 12 | device size unreadable | impossible to prove that the image fits |
| `E1013` / 13 | empty image | 0 byte would overwrite the start |
| `E1014` / 14 | image bigger than the partition | the `dd` would stop at the end: truncated partition |
| `E1015` / 15 | `sha256sum` missing | without a read-back, nothing is written |
| `E1017` / 17 | backup impossible | without a copy of `boot` and `vendor`, no way back |
| `E1018` / 18 | the `dd` failed | stop, "do not reboot" |
| `E1019` / 19 | read-back different from the image | the bytes written are not those of the file |
| `E1020` / 20 | `--root` that is not a folder | test option used the wrong way |

After each write, the tool reads the partition back and compares its SHA256 with
the one of the image; a difference stops at once, a phone stopped with a message
is better than a half written image.

`restore.sh` refuses in the same way, before writing: missing backup (20), no
`sha256.txt` (21), file outside the manifest (22), different size (23), different
SHA256 (24), missing device (25), partition too small (26), failed `dd` (27),
different read-back (28), empty backup (29).
