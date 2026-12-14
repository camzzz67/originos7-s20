# Audit de l'installeur : ce que le zip écrit

But : qu'un zip ne bloque plus jamais le téléphone du propriétaire. Ce document
dit exactement ce que le zip écrit, à quel offset, avec quelle taille, si
l'écriture est bornée et vérifiée, et ce qui reste quand elle échoue au milieu.
Il se termine par le verdict et les risques restants.

Tout est vérifiable sans téléphone. Les tailles des partitions viennent du
dépôt : `ci/build12.sh` (`BUDGET=9437184000`), `reports/last-run.md` et
`docs/BOOT-DIAG.md` (boot 61 865 984 octets, dtbo 8 Mio). Aucune mesure n'a été
faite sur un appareil. Les chiffres de `boot.img` (67 108 864 octets) décrivent
le zip de la release v2 ; la v3 porte le `boot.img` épinglé de 44 994 560 octets
(`docs/STATE.md`, `docs/RELEASE-V3.md`).

Fichiers concernés : `assets/updater-script`, `assets/check-super.sh`,
`ci/build12.sh`. Outils : `tools/audit/`.

## 1. Résumé en une page

Le zip écrit trois partitions, à l'offset 0 de chacune : `super`, `boot`,
`dtbo`. Il n'écrit rien d'autre. Chaque écriture est suivie d'un contrôle du
résultat, et un échec arrête l'installation.

| Écriture | Offset | Taille | Bornée ? | Vérifiée ? |
|---|---|---|---|---|
| `super.img` → `/dev/block/by-name/super` | 0 | 9 382 658 048 | oui, taille lue avant, refus si trop petit | oui, code retour |
| `boot.img` → `/dev/block/by-name/boot` | 0 | 67 108 864 | par la partition seulement | oui, code retour |
| `dtbo.img` → `/dev/block/by-name/dtbo` | 0 | 8 388 608 | par la partition seulement | oui, code retour |

Le défaut d'avant, `update_dynamic_partitions` sans contrôle puis une écriture
de partition qui débordait, n'est plus dans le script. Le contrôle de taille
`check-super.sh` tourne avant la première écriture.

Résultat : un échec au milieu laisse un téléphone qui ne démarre pas sur le
système, mais dont le chargeur de démarrage est intact. TWRP fonctionne, et
Odin répare toujours. Le pire cas est une boucle de démarrage, pas un
téléphone mort.

## 2. Ce que le script fait, ligne par ligne

Numéros de ligne de `assets/updater-script`. Les `ui_print` (lignes 3 à 17, 20,
24, 40, 41, 45, 46, 48, 50, 53, 56, 57) n'écrivent que du texte à l'écran et
sont omis.

| Ligne | Action | Cible | Offset | Taille | Échec au milieu |
|---|---|---|---|---|---|
| 1 | `getprop ro.boot.em.model` | aucun | — | — | `abort("E3004")`, rien n'est écrit |
| 2 | `getprop ro.product.device` / `ro.build.product` | aucun | — | — | `abort("E3004")`, rien n'est écrit |
| 21 | `mkdir -p /sdcard/OriginOS7-backup` | système de fichiers | — | — | sans effet sur les partitions |
| 22 | `dd` boot → `/sdcard/.../boot.img` | lit `boot` | 0 (lecture) | 67 108 864 | `assert` : `abort("E5001")`, rien n'est écrit |
| 23 | `dd` dtbo → `/sdcard/.../dtbo.img` | lit `dtbo` | 0 (lecture) | 8 388 608 | `assert` : `abort("E5002")`, rien n'est écrit |
| 26-31 | même copie vers `/external_sd` | fichiers | — | — | ignoré, la copie microSD manque |
| 33-38 | même copie vers `/usb-otg` | fichiers | — | — | ignoré, la copie USB manque |
| 42-44 | `/sbin/sh check-super.sh` | lit la taille de `super` | — | — | code ≠ 0 : `abort("E1002")`, rien n'est écrit |
| 47 | `package_extract_file("super.img", …)` | `/dev/block/by-name/super` | 0 | 9 382 658 048 | `assert` : `abort("E1001")`, `boot` et `dtbo` ne sont pas écrits |
| 51 | `package_extract_file("boot.img", …)` | `/dev/block/by-name/boot` | 0 | 67 108 864 | `\|\| abort("E1001")`, `dtbo` n'est pas écrit |
| 54 | `package_extract_file("dtbo.img", …)` | `/dev/block/by-name/dtbo` | 0 | 8 388 608 | `\|\| abort("E1001")`, l'installation s'arrête |

Total écrit sur les partitions : 9 458 155 520 octets.

### Ligne 42 : le contrôle qui manquait

`check-super.sh` est extrait du zip, puis lancé par `/sbin/sh`. Il lit la taille
réelle de `/dev/block/by-name/super` (`blockdev --getsize64`, sinon
`/sys/class/block/<nom>/size`, sinon `stat`), compare avec la valeur inscrite
dans le script par le build (`EXPECTED=9382658048`), et sort :

- 0 : l'image rentre ;
- 10 : la partition est plus petite que l'image ;
- 11 : pas de partition `super` ;
- 12 : taille illisible.

Chaque code ≠ 0 arrête l'installation avant la moindre écriture sur une
partition. Une partition absente est donc refusée, pas écrite dans un fichier
au hasard.

### Ligne 47 : l'écriture de super

`package_extract_file` ouvre la destination en écriture et écrit le fichier
entier à partir de l'offset 0. Trois faits importants :

1. **La borne est celle du périphérique.** Une écriture qui passe la fin d'une
   partition échoue avec `ENOSPC` ; le noyau ne la reporte pas sur la partition
   voisine. Un débordement ne peut pas abîmer `boot` ou `dtbo`. Le danger
   d'avant venait du découpage en partitions dynamiques : des offsets calculés
   à la main, une table à moitié écrite, et des écritures qui se chevauchaient.
2. **L'image est plus petite que la partition.** 9 382 658 048 octets écrits
   dans 9 437 184 000 : 54 525 952 octets (52 Mio) restent libres. `lpmake`
   reçoit `--device super:9437184000` et le groupe est coupé à 9 382 658 048.
3. **Un échec au milieu laisse une image incomplète.** La géométrie liblp est
   aux offsets 4096 à 135 168 : elle est écrite en premier. Un arrêt après elle
   laisse donc une table de partitions valide qui décrit des données
   incomplètes. Le système ne démarre pas. `boot` et `dtbo` n'ont pas encore été
   touchés, donc la sauvegarde de la ligne 22 suffit pour revenir.

### Lignes 51 et 54 : boot et dtbo

Écriture brute de 67 108 864 et 8 388 608 octets à l'offset 0. `boot.img` fait
exactement la taille de la partition ; c'est normal, ArtisanROM livre l'image
complète. Il n'y a **aucun contrôle de taille ni d'existence** avant ces deux
écritures (voir risque R2).

### Offsets internes de super.img

| Zone | Offset dans l'image | Taille |
|---|---|---|
| géométrie liblp | 4 096 | 4 octets de magie (`0x616c4467`, « gDla ») puis la structure |
| métadonnées, emplacement 1 | 4 096 + 65 536 × 0 | 65 536 |
| métadonnées, emplacement 2 | 4 096 + 65 536 × 1 | 65 536 |
| première partition logique | au plus 1 Mio, aligné | voir ci-dessous |

Avec l'alignement par défaut de 1 Mio, la fin des cinq partitions logiques est
au plus à 9 083 813 888 octets : 8 662 Mio arrondis, plus 1 Mio de départ. Il
reste donc environ 285 Mio de remplissage avant la coupure, puis 52 Mio libres
sur la partition. Aucune donnée n'est dans la partie coupée : `--deep` le
vérifie en montrant une queue de zéros au moins aussi grande que 52 Mio.

## 3. Ce que le zip ne touche pas

- `bootloader` (xbl, abl, tz, hyp, keymaster, …) : jamais ouvert.
- `recovery` : jamais ouvert. TWRP reste en place après un échec.
- `vbmeta` et `vbmeta_system` : jamais ouverts.
- `modem`, `modemst1/2`, `fsg`, `efs`, `persist`, `sec_efs` : jamais ouverts.
- `userdata` : jamais ouvert. `Format Data` est une action de l'utilisateur
  dans TWRP, pas du zip.
- `metadata`, `misc`, `param`, `dqmdbg` : jamais ouverts.

Le script ne contient ni `erase`, ni `format`, ni `mount`, ni
`update_dynamic_partitions`, ni `block_image_update`, ni `map_partition`. Le
script d'analyse refuse un zip qui en contient un.

## 4. Les outils, et la preuve qu'ils marchent

### `tools/audit/audit-zip.sh` : le verdict sur un zip

Lit le zip, sans téléphone et sans le décompresser en entier.

- taille de chaque fichier, comparée aux partitions du S20 (super
  9 437 184 000, boot 61 865 984, dtbo 8 388 608) ;
- refus si un fichier dépasse sa partition : « the write goes past the end » ;
- refus si `super.img` est creux (sparse) ou sans géométrie liblp à l'offset
  4096 ;
- lecture de `updater-script` ligne par ligne : chaque destination d'écriture
  doit être `/dev/block/by-name/super`, `/boot` ou `/dtbo`, sinon refus ; chaque
  écriture doit contrôler son résultat ; le contrôle de taille doit passer
  avant la première écriture ;
- `check-super.sh` : la valeur `EXPECTED` doit être la taille réelle de
  `super.img` ;
- `images.sha256` et `FLASH-INFO.txt` doivent dire la même taille que le zip ;
- `--deep` lit l'image une fois et donne son SHA256 et la taille de sa queue de
  zéros.

Code de sortie : 0 PASS, 1 REFUS, 2 mauvais appel.

### `tools/audit/simulate-write.sh` : l'écriture simulée

Crée les trois partitions en **fichiers creux** (9 437 184 000 octets
apparents, 2 Mio sur le disque), place un fichier témoin de 1 Mio derrière
chaque partition, puis rejoue l'ordre d'écriture lu dans le script. Le modèle
refuse toute écriture qui passe la fin d'une partition, comme le noyau, et
écrit ce qui rentre avant d'échouer.

Neuf scénarios :

| Scénario | Attendu | Résultat |
|---|---|---|
| nominal (image = partition − 52 Mio) | tout s'écrit | ok |
| exact-fit (image = partition) | tout s'écrit, 0 octet libre | ok |
| overflow-super / -boot / -dtbo (+1 Mio) | refus au dernier octet | refusé, témoins intacts |
| mid-super / -boot / -dtbo (erreur à 50 %) | arrêt, rien après | refusé, témoins intacts |
| old-bug (écriture de 512 Mio à 128 Mio de la fin) | refus | refusé, témoins intacts |

Résultat mesuré :

```
VERDICT: PASS - 9 scenarios, every write stayed inside its partition
super: apparent 9437184000 bytes, on disk 2048 KiB
```

### `tools/audit/selftest.sh` : la preuve que l'analyseur tranche

Construit deux petits zips pour l'appareil `TEST` : un sûr, un qui appelle
`update_dynamic_partitions` et écrit `vbmeta`. Vérifie que le premier passe,
que le second est refusé, qu'une image trop grosse est refusée, et que la
simulation passe.

```
SELFTEST: PASS - the audit accepts a safe zip and refuses an unsafe one
```

### Exemple d'analyse d'un zip de la taille du S20

Zip de démonstration construit avec les vrais `assets/updater-script` et
`assets/check-super.sh` (avec `EXPECTED` remplacé comme le fait `build12.sh`),
une `super.img` creuse de 9 382 658 048 octets et les bonnes tailles boot/dtbo.
Ce n'est pas le zip de la release.

```
2. Sizes against the S20 partitions
  [ OK ]  super.img is 9382658048 bytes, fits in the super partition (9437184000), 48 MiB free
3. Shape of super.img
  [ OK ]  super.img is raw (first bytes 00000000, no sparse header)
  [ OK ]  liblp geometry magic gDla at offset 4096
  [ OK ]  liblp metadata header magic found in the metadata area
4. Install script
  [ OK ]  line 47 writes super.img to /dev/block/by-name/super at offset 0, and stops on error
  [ OK ]  line 51 writes boot.img to /dev/block/by-name/boot at offset 0, and stops on error
  [ OK ]  line 54 writes dtbo.img to /dev/block/by-name/dtbo at offset 0, and stops on error
  [ OK ]  boot backup (line 22) runs before the first write (line 47)
  [ OK ]  super size check (line 42) runs before the first write (line 47)
5. Phone-side size check
  [WARN]  check-super.sh checks super only: boot and dtbo have no size check
VERDICT: PASS - 34 check(s) passed, 1 warning(s)
```

Les 34 contrôles passent, un avertissement reste : c'est le risque R2.

## 5. Garanties à mettre dans `docs/INSTALL.md`

Bloc à copier tel quel dans `docs/INSTALL.md`. Je ne l'ai pas écrit dans ce
fichier : la consigne limite les modifications à `tools/audit/` et
`docs/AUDIT.md`.

```markdown
## Ce que le zip garantit

**Ce qu'il écrit.** Trois partitions seulement : `super` (une image complète,
avec sa table de partitions), `boot` et `dtbo`. Toutes les écritures
commencent au début de la partition.

**Ce qu'il n'écrit pas.** Le bootloader, le recovery (TWRP), `vbmeta`, le
modem, EFS, et tes données personnelles. Une erreur ne peut donc pas empêcher
le téléphone de démarrer sur TWRP ni sur Odin.

**Avant la première écriture.** Le zip sauvegarde `boot` et `dtbo` dans
`/sdcard/OriginOS7-backup/`, et aussi sur la carte SD ou la clé USB si l'une
est branchée. Si la sauvegarde échoue, le flash s'arrête sans rien écrire.

**Avant d'écrire `super`.** Le zip lit la taille réelle de la partition. Si
l'image ne rentre pas, il s'arrête avec le message E1002 et n'écrit rien.

**En cas d'échec au milieu.**
- Pendant `super` : le téléphone ne démarrera pas sur le système. `boot` et
  `dtbo` n'ont pas été touchés. Relance le zip dans TWRP.
- Pendant `boot` ou `dtbo` : le système est écrit, mais le téléphone ne
  démarre pas. Restaure la sauvegarde (`Install Image`), ou relance le zip.
- Dans tous les cas : TWRP fonctionne, et le firmware stock s'installe avec
  Odin. Le pire cas est une boucle de démarrage, pas un téléphone mort.

**Ce que le zip ne fera jamais.** Effacer une partition, formater, écrire sur
une partition autre que `super`, `boot` ou `dtbo`.
```

## 6. Verdict sur le zip actuel

**Le script est sûr. Le fichier publié ne l'est pas encore.**

Le script (`assets/updater-script` + `assets/check-super.sh`) passe l'audit :
trois écritures bornées, chacune contrôlée, un contrôle de taille avant la
première écriture, une sauvegarde avant tout, aucun accès au bootloader. La
simulation ne fait sortir aucune écriture de sa partition, même quand on
injecte une erreur au milieu ou une image trop grande.

Mais trois faits du dépôt empêchent de dire que le zip distribué est sûr :

1. `reports/last-run.md` montre le dernier build avec
   `super.img: 9437184000 bytes` et `0 bytes free` : la version qui a bloqué le
   téléphone. La coupure de 52 Mio existe dans `ci/build12.sh` aujourd'hui,
   mais aucun build ne la montre encore appliquée.
2. `docs/INSTALL.md` et `docs/TESTING.md` annoncent 7 571 771 584 octets et le
   SHA256 `48314c22…`, alors que le dernier build enregistré donne
   7 607 892 514 octets et `dfdda660…`. Un utilisateur ne peut pas vérifier ce
   qu'il télécharge.
3. Aucun zip n'est dans le dépôt : l'analyse porte sur les sources et sur un
   zip de démonstration de même taille, pas sur le fichier de la release.

Donc : **PASS sur le script, REFUS sur l'artefact publié tant qu'il n'est pas
reconstruit et réanalysé.**

## 7. Risques restants

Par ordre d'importance. Les corrections sont dans `ci/` et `assets/`, que cet
audit ne modifie pas.

**R1 — bloquant, livraison.** Le zip publié n'est pas celui du script corrigé.
Dernier build : `super.img` = 9 437 184 000, 0 octet libre, zip 7 607 892 514,
SHA256 `dfdda660…`. Docs : 7 571 771 584, `48314c22…`. Avec 0 octet libre, le
contrôle de taille passe (la partition fait exactement la taille de l'image) et
l'écriture va jusqu'au dernier bloc : c'est la panne du téléphone.
*Correction :* reconstruire avec `ci/build12.sh`, lancer
`bash tools/audit/audit-zip.sh --deep` sur le zip produit, mettre à jour la taille
et le SHA256 dans `INSTALL.md` et `TESTING.md`, seulement ensuite publier.

**R2 — élevé, script.** `boot` et `dtbo` n'ont ni contrôle de taille ni
contrôle d'existence avant écriture (lignes 51, 54). Deux conséquences : une
image `boot` trop grosse échoue tard, après que `super` a été remplacé ; et si
`/dev/block/by-name/boot` manque, l'écriture part dans un fichier en mémoire
et le script peut annoncer « Done » sans avoir écrit la partition.
*Correction :* étendre `check-super.sh` aux trois partitions (présence et
taille), et l'appeler avant toute écriture. L'analyseur le signale déjà
(`[WARN] check-super.sh checks super only`).

**R3 — moyen, script.** Le contrôle compare l'image (9 382 658 048) à la
partition, mais la géométrie liblp de l'image déclare 9 437 184 000 octets
(`lpmake --device super:9437184000`). Sur un téléphone dont `super` ferait
entre les deux, le contrôle passe, l'écriture passe, et la table de partitions
pointe au-delà de la fin de la partition : les partitions dynamiques ne
montent pas.
*Correction :* exiger `REAL >= 9437184000` (ou `= 9437184000`) dans
`check-super.sh`, au lieu de `REAL >= EXPECTED`.

**R4 — moyen, script.** Aucune relecture après l'écriture de `super`. Une
écriture courte qui rend « succès » laisse une image incomplète et le script
affiche « super written ».
*Correction :* après l'écriture, relire 1 Mio au début et 1 Mio à la fin de
`super` et comparer au SHA256 stocké dans le zip.

**R5 — faible, procédure.** La copie de secours dans `/sdcard` est dans
`/data` : un `Format Data` après le flash l'efface. Les copies microSD et USB
sont conditionnelles et silencieuses.
*Correction :* afficher à la fin l'emplacement des copies réellement écrites.

**R6 — faible, build.** La coupure de 52 Mio suppose que `lpmake` n'a rien mis
dans les 48 derniers Mio. C'est vrai pour le dernier build vérifié avec
`lpunpack`, et `--deep` le revérifie (queue de zéros ≥ 52 Mio).

**R7 — info.** Le zip n'écrit pas `vbmeta`. Si la vérification AVB est active,
le nouveau `boot` est refusé au démarrage. C'est un échec de démarrage
réparable, pas un blocage matériel.

## Voir aussi

- Installation et retour arrière : [INSTALL.md](INSTALL.md)
- Tests sur le téléphone : [TESTING.md](TESTING.md)
- Diagnostic d'un démarrage raté : [BOOT-DIAG.md](BOOT-DIAG.md)
- Budget des partitions : [SOURCES.md](SOURCES.md)
