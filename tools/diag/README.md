# diag

Diagnostic d'un démarrage depuis un PC, avec `adb`. Guide complet :
[docs/DIAG.md](../../docs/DIAG.md).

| Fichier | Rôle |
|---|---|
| `diag.sh` | attend le téléphone, dit s'il est démarré, bloqué sur le logo ou en recovery, collecte tout en une passe, écrit un seul fichier avec la conclusion en tête |
| `partition-read.sh` | cas recovery : lit `boot`, `dtbo`, `vbmeta`, `super` et le journal persistant sans rien écrire |
| `selftest.sh` | test sans téléphone : faux `adb`, sept cas réels, vérification du masquage et de l'absence d'écriture |

POSIX `sh`, sans `bash`. Rien n'est flashé, formaté, monté, effacé ni
redémarré. Le fichier produit ne contient aucun numéro de série, IMEI, MEID,
ICCID, MAC, IP, e-mail, téléphone ni Android ID : ils sont remplacés par
`[MASQUE]`.

## Commande

```sh
cd originos7-s20
sh tools/diag/diag.sh --wait 900
```

Windows : Git Bash ou WSL, avec `adb` dans le `PATH`.

Le rapport va dans `runs/diag-<date>.txt` (ignoré par Git).

## Vérifier sans téléphone

```sh
cd tools/diag
sh selftest.sh
```

## Voir les commandes sans contacter le téléphone

```sh
sh tools/diag/diag.sh --dry-run
```
