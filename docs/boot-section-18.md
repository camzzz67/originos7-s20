## 18. When the start fails: capture the cause, then put the boot back

Section 12 to 17 list what can stop the start. This section adds the two tools
that act when it does, and the orders they follow. Both are read-only except
one: `boot-restore.sh` writes `boot`, and `dtbo` only when asked.

### 18.1 `first-boot-capture.sh`: everything that explains a failed start

```sh
sh tools/device/first-boot-capture.sh            # phone in TWRP, adb up
sh tools/device/first-boot-capture.sh --out /tmp/loop2 --serial R58M
```

What it reads, and writes into one directory:

| Item | Source | Why it is read |
|---|---|---|
| `text/getprop.txt` | `adb shell getprop` | the properties of the boot that failed |
| `text/dmesg.txt` | `adb shell dmesg` | the kernel ring buffer, the last lines before a panic |
| `text/lshal.txt` | `adb shell lshal` | the HALs that did register, and the ones that did not |
| `text/logcat.txt` | `adb shell logcat -d -b all` | the last framework logs, when they survived |
| `text/lpdump.txt` | `adb shell lpdump` | the logical partitions of `super` and their sizes |
| `text/byname.txt` | `ls -l /dev/block/by-name` | the block nodes the recovery sees |
| `text/mounts.txt`, `cmdline.txt`, `version.txt` | `mount`, `/proc/cmdline`, `/proc/version` | what is mounted, and which kernel runs |
| `raw/pstore/` | `adb pull /sys/fs/pstore` | the kernel crash files, `console-ramoops*` |
| `raw/recovery.log`, `raw/recovery-last_log` | `/tmp/recovery.log`, `/cache/recovery/last_log` | what this recovery session did |
| `raw/last_kmsg`, `raw/recovery-last_kmsg` | optional | legacy names, absent on this system |
| `partitions.tsv` | `blockdev`, `sha256sum`, `lpdump` | partition, bytes, sha256 for `boot`, `dtbo`, `super` and the five images when they are on `/sdcard/OriginOS7-images` |

It writes `resume.txt` at the top of the directory and of the zip. That file
lists every item as `found`, `MISSING` or `OPTIONAL`, and ends with one line:
`VERDICT: complete. Every item was readable.` or `VERDICT: partial. N item(s)
are listed as MISSING above.` An optional item is a second place that may hold
the same evidence, so its absence does not make the capture partial.

Exit codes: **0** complete, **1** partial but the zip is written, **2** no adb
or no device, **3** the output directory or the zip could not be written.

The zip is what you send. `resume.txt` alone already tells most of the story.

### 18.2 `boot-restore.sh`: the saved boot, and nothing else

The backup is `/sdcard/OriginOS7-backup/boot.img`, and its sha256 must be
`c0f7db77f326ecfa246706f23c8af4dbba99dd82c8a1fc72f13877788a34a0f9`.

```sh
sh tools/device/boot-restore.sh --dry-run    # checks only, writes nothing
sh tools/device/boot-restore.sh              # boot
sh tools/device/boot-restore.sh --dtbo       # boot, then dtbo
```

Order of the operations, and every one of them is a guard:

1. `adb get-state`: no device, no run (exit 2).
2. pull the backup to a temporary directory, compute its sha256, and compare
   with the pinned hash. A different hash means **nothing is written** (exit 4).
3. with `--dry-run`, stop here (exit 0).
4. push the image to `/tmp/boot-restore-boot.img`, write it with
   `dd if=… of=/dev/block/by-name/boot bs=4096`, delete the temporary copy.
5. read the partition back with `sha256sum`, and compare with the image that
   was written. A difference is reported (exit 6), because the partition may be
   damaged.

`dtbo` follows the same steps, with `--dtbo` and the hash of the `dtbo.img` of
the backup. Nothing else is opened for writing: `system`, `system_ext`,
`product`, `vendor`, `odm` and `super` are never touched.

Exit codes: **0** written and read back identical, **2** no adb or no device,
**3** the backup is missing, **4** the hash is not the expected one and nothing
was written, **5** the write failed, **6** the read-back differs.

`BOOT_EXPECTED_SHA256` replaces the pinned hash for another build or for a
test. The script then prints `OVERRIDDEN by BOOT_EXPECTED_SHA256, NOT THE
PINNED HASH` before it does anything else, so a log never hides it.

### 18.3 The selftest, and what it does not prove

`tools/device/selftest-boot-tools.sh` puts a fake `adb` on `PATH`, backed by a
fake device tree, and runs the two scripts for real: the reads, the pulls, the
pushes, the `dd`, the hashes. **28 checks, all pass** on 14 December 2026.

| Case | What it proves |
|---|---|
| full device | 27 items found, zip written, `resume.txt` says complete, `partitions.tsv` holds the boot hash and the five images |
| bare device | exit 1, `resume.txt` says partial, sizes still come from `lpdump`, images marked `no-image-on-device` |
| wrong backup hash | exit 4, `REFUSED` in the output, the boot partition unchanged |
| good backup | exit 0, the partition holds the backup, the override is announced |
| `--dtbo` | exit 0, `dtbo` restored |
| `--dry-run` | exit 0, nothing written |
| no backup, no adb, no device | exit 3 and exit 2, as documented |

Not proved, and this is the limit: a real TWRP (its `lshal`, its `pstore`, its
`/dev/block/by-name`), `sha256sum` on a real block device (it reads the whole
partition, which takes time on `super`), `dd` on a real partition, and whether
the kernel leaves a `console-ramoops` after this particular panic. The first
run on the phone answers all four, and its `resume.txt` says which one failed.

### 18.4 The order to follow

1. Capture first: the reboot has already erased the console, but `pstore` and
   the recovery log usually survive.
2. Send the zip, or `resume.txt` alone.
3. Restore `boot` only if the phone does not reach TWRP or the recovery menu,
   or if the boot image itself is in doubt. `--dry-run` first, always.
4. `--dtbo` only when the display or the touch died with the boot, because
   `dtbo` holds their device tree.

