# tools/audit

Three tools that judge a flash zip without a phone. They read and simulate;
they never write to a device.

The written audit, with offsets and sizes, is in
[docs/AUDIT.md](../../docs/AUDIT.md).

## `audit-zip.sh`

Takes one zip and gives a verdict.

```sh
bash tools/audit/audit-zip.sh OriginOS7-S20.zip
bash tools/audit/audit-zip.sh OriginOS7-S20.zip --deep
```

- sizes of `super.img`, `boot.img`, `dtbo.img` against the S20 partitions
  (9 437 184 000 / 61 865 984 / 8 388 608);
- refuses an image bigger than its partition;
- refuses a sparse `super.img`, or one with no liblp geometry at offset 4096;
- reads `updater-script` line by line: a write to anything other than
  `/dev/block/by-name/super`, `/boot` or `/dtbo` is a refusal;
- each write must check its result, and the size check must run before the
  first write;
- `--deep` also reads `super.img` once for its SHA256 and its zero tail.
  It reads 9 GiB: use it for the final check of a release.

A shell zip that carries `vendor.img` or `odm.img` is read as a **base
package** (`hw/base`) when it also carries `boot.img` or `dtbo.img`: it must
hold `boot.img`, `dtbo.img`, `vendor.img`, `odm.img` and `check-base.sh`, it
must **not** carry `super.img`, and only `boot`, `dtbo`, `vendor` and `odm` may
be written. The size of `vendor` and `odm` comes from `devices.conf`.

The same kind of zip without `boot.img` and `dtbo.img` is read as a **vendor
package** (`hw/vendor`): it must hold `vendor.img`, `check-vendor.sh`,
`images.sha256`, `FLASH-INFO.txt` and the two `META-INF` files, it must **not**
carry `boot.img`, `dtbo.img`, `super.img`, `check-base.sh` or `check-super.sh`,
and only `vendor` and `odm` may be written, with a backup of the current
`vendor` to `/sdcard/` before the first write. `odm.img` is optional; when it
is absent the `odm` partition is left alone.

`--device NAME --conf FILE` selects another line of `devices.conf`. `TEST` is
a small fake device for the self-test only.

Exit code: 0 PASS, 1 REFUS, 2 bad usage.

## `simulate-write.sh`

Replays the installer's writes on a model S20, with sparse files.

```sh
bash tools/audit/simulate-write.sh                  # sizes from devices.conf
bash tools/audit/simulate-write.sh OriginOS7-S20.zip
```

It creates a 9 437 184 000 byte super partition as a sparse file (about 2 MiB
on disk), puts a 1 MiB canary file behind each partition, and applies the writes
in the order read from `assets/updater-script`. The model refuses a write that
passes the end of a partition, like the kernel does. Nine scenarios: nominal,
exact fit, three overflows, three failures in the middle, and the old
out-of-bounds write.

## `selftest.sh`

Builds a safe and an unsafe fake zip, then checks that the analyzer passes the
first and refuses the second. Run it after any change to the tools.

```sh
bash tools/audit/selftest.sh
```

Call the scripts with `bash`: the repository stores them without the execute
bit.

## Requirements

`bash`, `unzip`, `zip`, `od`, `stat`, `sha256sum`, `python3`. Nothing else.
