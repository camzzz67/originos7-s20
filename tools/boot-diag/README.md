# boot-diag

First-boot diagnostic tools. Full guide: [docs/BOOT-DIAG.md](../../docs/BOOT-DIAG.md).

| File | Role |
|---|---|
| `twrp-collect.sh` | collect from TWRP without a booted system |
| `system-collect.sh` | collect from Android after boot |
| `analyze-diag.sh` | French verdict, probable cause and action |

All three scripts use POSIX `sh`, not `bash`. Each command is checked before it
is called. Nothing is flashed, formatted or uploaded.

## One-line command in the TWRP terminal

```
cd /tmp && U=https://github.com/camzzz67/originos7-s20/raw/main/tools/boot-diag && D=$(command -v wget || command -v curl) && case $D in *curl) F=-fsSLo;; *) F=-qO;; esac && $D $F twrp-collect.sh $U/twrp-collect.sh && $D $F analyze-diag.sh $U/analyze-diag.sh && sh twrp-collect.sh
```

## Local use

```
sh tools/boot-diag/twrp-collect.sh /sdcard/OriginOS7-diag
sh tools/boot-diag/analyze-diag.sh /sdcard/OriginOS7-diag
```

A collection folder contains `meta.txt`, `kernel.txt`, `ramoops.txt`,
`recovery.txt`, `partitions.txt`, `vbmeta-*.txt`, `getprop.txt`, `etat.txt`,
and in system mode `logcat.txt`, `dmesg.txt`, `selinux.txt`, `lshal.txt`,
`vintf-manifest.txt` and `dumpsys-services.txt`.

The latest folder is written to `latest.txt`; the verdict is written to
`VERDICT-fr.txt`.
