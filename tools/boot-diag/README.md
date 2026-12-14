# boot-diag

Outils de diagnostic du premier démarrage. Guide complet :
[docs/BOOT-DIAG.md](../../docs/BOOT-DIAG.md).

| Fichier | Rôle |
|---|---|
| `twrp-collect.sh` | collecte depuis TWRP, sans système démarré |
| `system-collect.sh` | collecte depuis Android, une fois démarré |
| `analyze-diag.sh` | verdict en français, cause probable et action |

Les trois scripts sont en POSIX `sh`, sans `bash`. Chaque commande est testée
avant d'être appelée. Rien n'est flashé, formaté ni envoyé.

## Ligne unique, dans le terminal TWRP

```
cd /tmp && U=https://github.com/florojidfj/originos7-s20/raw/main/tools/boot-diag && D=$(command -v wget || command -v curl) && case $D in *curl) F=-fsSLo;; *) F=-qO;; esac && $D $F twrp-collect.sh $U/twrp-collect.sh && $D $F analyze-diag.sh $U/analyze-diag.sh && sh twrp-collect.sh
```

## Usage local

```
sh tools/boot-diag/twrp-collect.sh /sdcard/OriginOS7-diag
sh tools/boot-diag/analyze-diag.sh /sdcard/OriginOS7-diag
```

Le dossier d'une collecte contient `meta.txt`, `kernel.txt`, `ramoops.txt`,
`recovery.txt`, `partitions.txt`, `vbmeta-*.txt`, `getprop.txt`, `etat.txt`,
et en mode système `logcat.txt`, `dmesg.txt`, `selinux.txt`, `lshal.txt`,
`vintf-manifest.txt`, `dumpsys-services.txt`.

Le dernier dossier est écrit dans `latest.txt` ; le verdict dans
`VERDICT-fr.txt`.
