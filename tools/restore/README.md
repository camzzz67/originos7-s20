# tools/restore

Builds the restore zip for the Galaxy S20 (x1s): one partition, `super`, with the
phone's table put back — five partitions at their stock sizes and no data in
them. After it, a ROM zip can install again.

Guide: [docs/RESTORE-PARTITIONS.md](../../docs/RESTORE-PARTITIONS.md).

| Fichier | Rôle |
|---|---|
| `make-stock-super.py` | écrit l'image `super` liblp : cinq partitions aux tailles stock, une extent `zero` chacune |
| `make-empty-super.py` | écrit une table liblp sans aucune partition ; le zip ne s'en sert plus |
| `build-restore-zip.sh` | construit le zip, relit la table avec `tools/super/lp-read.py`, puis écrit `check-super.sh`, `images.sha256`, `FLASH-INFO.txt` |
| `update-binary` | installateur shell : modèle, empreinte, taille, sauvegarde, écriture, relecture |
| `updater-script` | fichier d'attente, non exécuté (comme `hw/magisk/zip`) |
| `selftest.sh` | test sans téléphone : refus et installation réussie |
| `RELEASE` | nom du tag publié par `.github/workflows/restore-zip.yml` |

Les cinq tailles de la table (`system` 7 258 865 664, `system_ext` 357 175 296,
`product` 391 098 368, `vendor` 1 072 431 104, `odm` 540 672) sont celles de
`rom-v1`, dans `hw/partitions/device-layout.tsv`. Ce n'est pas une table d'usine
prouvée : la seule table certaine est celle du téléphone, lue par
`lpdump --slot 0 /dev/block/by-name/super`.

## Construire

```
bash tools/restore/build-restore-zip.sh
```

Le zip va dans `out/OriginOS7-restore-super-x1s.zip`. Les horodatages sont fixés
avant le `zip -X -9`, donc deux constructions des mêmes fichiers donnent le même
fichier.

## Vérifier

```
bash tools/audit/audit-zip.sh --deep out/OriginOS7-restore-super-x1s.zip
bash tools/preflight/preflight.py out/OriginOS7-restore-super-x1s.zip
sh tools/restore/selftest.sh
```

L'audit lit aussi les zips à `update-binary` shell, comme celui-ci : mêmes
règles que pour un zip edify (cibles autorisées, contrôle du résultat, contrôle
de taille avant écriture, contrôle du modèle, relecture après écriture).
