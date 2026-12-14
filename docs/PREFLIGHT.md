# Préflight : la liste unique avant un flash

Un seul outil, `tools/preflight/preflight.sh`, répond à une question : **ce zip
a-t-il une chance de démarrer sur le S20 ?** Il lit le zip, l'image `super`,
la table liblp, le `vendor` et le `system` de l'image, et un arbre extrait
quand on lui en donne un. Chaque contrôle affiche `PASS`, `FAIL` ou `WARN`,
une raison en une phrase, et la correction exacte. La dernière ligne est la
seule qui compte :

```
NE PAS FLASHER - 1 contrôle(s) bloquant(s) : C13
```

ou

```
PRÊT À FLASHER - les 24 contrôles sont verts
```

Code de sortie : `0` prêt à flasher, `1` au moins un `FAIL`, `2` mauvaise
utilisation. Un `FAIL` sur un contrôle bloquant arrête le flash. Rien n'est
écrit sur un téléphone, et le zip n'est jamais modifié.

Ce document ne remplace pas les autres : chaque exigence vient d'un fichier du
dépôt, cité dans le tableau du §3. Le préflight vérifie que ces fichiers ont
été appliqués ; il ne redit pas pourquoi.

---

## 1. Lancer

```sh
# 1. un zip local
bash tools/preflight/preflight.sh OriginOS7-S20.zip

# 2. le zip publié, en quatre parties, sans le télécharger (lecture HTTP par plages)
bash tools/preflight/preflight.sh \
  --part https://…/OriginOS7-S20.zip.part00 \
  --part https://…/OriginOS7-S20.zip.part01 \
  --part https://…/OriginOS7-S20.zip.part02 \
  --part https://…/OriginOS7-S20.zip.part03

# 3. un arbre extrait, pour les contrôles qui lisent des fichiers
bash tools/preflight/preflight.sh OriginOS7-S20.zip --tree out
```

Options :

| Option | Effet |
|---|---|
| `--tree DIR` | lit `DIR/system`, `DIR/vendor`, `DIR/product` : niveau du `vendor`, trio de boot, services vivo, jarres patchés, fichiers des fonctions |
| `--part URL` | une partie du zip publié ; répéter l'option dans l'ordre. Les octets sont lus par plages HTTP, rien n'est écrit sur le disque |
| `--device NOM` | une ligne de `tools/audit/devices.conf` (défaut : `S20`) |
| `--conf FICHIER` | un autre fichier de tailles de partitions (`tools/preflight/selftest-devices.conf` pour les tests) |
| `--min-vendor-sdk N` | SDK minimal du `vendor` (défaut : `33`, `docs/VENDOR-LEVEL.md` §4) |
| `--min-fcm N` | sans effet : plus aucun contrôle ne lit le `target-level` |
| `--no-scan` | pas de lecture du contenu de `super.img` : les contrôles de contenu passent en `WARN` |
| `--list` | affiche le tableau des contrôles avec sa source, sans lire de zip |

Il faut `bash`, `python3` (3.8 ou plus) et un accès réseau seulement en mode
`--part`. Aucun autre outil n'est requis. `readelf` (paquet `binutils`) sert
au seul contrôle `C05` ; sans lui ce contrôle passe en `WARN`.

Le dépôt livre les scripts sans le bit exécutable : appeler avec `bash`.

---

## 2. Lire la sortie

| Marque | Sens | Bloque le flash |
|---|---|---|
| `PASS` | le contrôle a été fait, la condition est vraie | non |
| `FAIL` | la condition est fausse, **ou** elle n'a pas pu être prouvée sur une exigence bloquante | oui, code de sortie 1 |
| `WARN` | la condition est fausse mais la fonction n'empêche pas le démarrage, **ou** le contrôle n'a pas pu être fait avec les données fournies | non |

Un `WARN` n'est pas une preuve. La ligne finale liste les identifiants
concernés, par exemple :

```
PRÊT À FLASHER - 3 contenu(s) non prouvé(s) : C04, C07, C08
```

Trois lectures de ce cas : l'image a le bon niveau `vendor`, la table est
bonne, mais le préflight n'a pas pu ouvrir les jarres ni comparer le trio.
Pour fermer ces trois lignes, relancer avec `--tree out`.

---

## 3. Le tableau des contrôles

La source de chaque exigence est dans la dernière colonne. Le même tableau est
dans `tools/preflight/checks.tsv`, et `--list` l'affiche : le code refuse de
lancer un contrôle qui n'y est pas.

### 3.1 Le zip et l'image (contrôles `Z`)

| ID | Bloque | Ce qui est décidé | Source de l'exigence |
|---|---|---|---|
| Z01 | oui | le zip s'ouvre, chaque entrée apparaît une seule fois | `tools/audit/README.md`, `docs/AUDIT.md` §1 |
| Z02 | oui | les cinq images de partition, `boot.img`, `dtbo.img`, l'installeur que le script nomme, `images.sha256` et `FLASH-INFO.txt` sont présents et non vides (ou `super.img` et `check-super.sh` pour l'ancien installeur) | `tools/release/verify-zip.sh`, `assets/updater-script` |
| Z03 | oui | `super.img` tient dans la partition `super` (9 437 184 000 octets) avec la marge du build (52 Mio) | `docs/AUDIT.md` §1, `ci/build12.sh` (`BUDGET`), `tools/audit/devices.conf` |
| Z04 | oui | `super.img` est une image brute, pas une image sparse | `tools/audit/audit-zip.sh` §3 |
| Z05 | oui | la géométrie liblp à l'offset 4096 est valide : magie, taille, somme de contrôle | `docs/BOOT-PATCHES.md` §4.1, `docs/AUDIT.md` §2 |
| Z06 | oui | l'en-tête de métadonnées liblp et la somme de la table sont valides | `docs/AUDIT.md` §2, format liblp d'AOSP |
| Z07 | oui | la table déclare `system`, `system_ext`, `product`, `vendor` et `odm`, et chaque partition tient dans l'image | `docs/VENDOR-LEVEL.md` §0 |
| Z08 | oui | les octets des partitions donnent le SHA-256 inscrit dans `images.sha256` | `docs/BOOT-PATCHES.md` §4.1, `tools/release/verify-zip.sh` |
| Z09 | oui | `boot.img` a la magie Android, et tient dans la partition `boot` (61 865 984 octets) | `docs/AUDIT.md` §2, `tools/audit/devices.conf` |
| Z10 | oui | `dtbo.img` a la magie DTBO, et tient dans la partition `dtbo` (8 Mio) | `docs/AUDIT.md` §2, `docs/BOOT-DIAG.md` |
| Z11 | oui | l'installeur n'écrit que `super`, `boot`, `dtbo`, contrôle chaque écriture, vérifie le modèle et la taille avant la première écriture | `docs/AUDIT.md` §2, `assets/updater-script` |
| Z12 | oui | `FLASH-INFO.txt` et `images.sha256` disent la même taille que les fichiers du zip | `tools/release/verify-zip.sh` |

### 3.2 Le contenu qui décide du démarrage (contrôles `C`)

| ID | Bloque | Ce qui est décidé | Source de l'exigence |
|---|---|---|---|
| C04 | oui | `init`, `libfs_mgr.so`, `libfs_mgr_binder.so` sont dans le `system` | `docs/BOOT-PATCHES.md` §3 |
| C05 | non | le trio se tient : ELF 64 bits, `SONAME`, bibliothèques réclamées, symboles que `init` demande à `libfs_mgr` | `docs/BOOT-PATCHES.md` §4.3 |
| C06 | oui | `Vivo3rdAlgoService` n'est plus dans l'image | `docs/BOOT-PATCHES.md` §1 patch 4, `hw/boot/targets/vivo-services.tsv` |
| C07 | oui | `services.jar` a `LogicalDisplayMapper.updateLogicalDisplaysLocked()V` patché | `docs/BOOT-PATCHES.md` §1 patch 5 et §4.5 |
| C08 | non | `framework.jar` a `PrebakedSegment.getEffectId()I` patché | `docs/BOOT-PATCHES.md` §1 patch 6 et §4.5 |
| C09 | non | les fichiers de l'empreinte sont dans `product` | `hw/fingerprint/coloros-fod/install-product.sh` |
| C10 | non | les fichiers du service d'affichage sont dans `product` | `hw/display/force/install.sh` |
| C11 | non | les fichiers de la caméra sont dans `product` | `hw/camera/gcam/gcam.conf`, `hw/camera/gcam/install.sh` |
| C12 | non | les APN sont dans `product` | `hw/network/README.md` |
| C13 | oui | le `vendor` et l'`odm` du zip sont les images d'usine du `x1s`, sha256 pour sha256 | `tools/preflight/stock-images.conf`, `docs/STOCK-VENDOR-X1S.md` §2 |
| C14 | oui | `system/etc/selinux/mapping/30.0.cil` et `30.0.compat.cil` sont dans l'image `system` emballée, sha256 pour sha256 | `hw/sepolicy/mapping/README.md` |

Pourquoi ces marques :

- `C07` bloque : sans ce patch, `system_server` redémarre après l'animation de
  démarrage (`docs/BOOT-PATCHES.md` §1). C'est une boucle, pas un défaut.
- `C08` ne bloque pas : sans ce patch la vibration dure trop longtemps ou ne
  s'arrête pas ; le téléphone démarre.
- `C09` à `C12` ne bloquent pas : la fonction est absente, le reste démarre.
- `C05` ne bloque pas : un trio incohérent se voit à `C04` ou au démarrage ;
  `C05` dit seulement *pourquoi*.

---

## 4. Ce que chaque contrôle lit exactement

**Le zip.** Les tailles et les noms viennent du répertoire central du zip. Rien
n'est extrait sur le disque.

**`super.img`.** Le préflight lit les 4 Kio de la géométrie, puis la première
zone de métadonnées (deux emplacements de 64 Kio). Il en tire la taille et
l'offset de chaque partition, sur le secteur de 512 octets. Les contrôles
`Z05` à `Z07` portent sur ces octets.

**Le contenu des partitions.** Une seule passe sur `super.img`, en flux, sans
copie : elle calcule le SHA-256 de chaque partition inscrite dans
`images.sha256`, et cherche des chaînes dans la zone de chaque partition —
`Vivo3rdAlgoService`, `libfs_mgr_binder.so`, les noms des fichiers de fonction,
les APN. C'est ce qui permet à `C06` et `C09` à `C12` de répondre sans arbre
extrait. La passe s'arrête à la fin de la dernière partition : 8,46
Gio pour le zip publié, environ 30 s mesurées sur la machine de test.

**L'arbre (`--tree`).** `C04` et `C05` lisent les trois fichiers du trio
(`readelf` pour les symboles). `C06` regarde les deux chemins de
`Vivo3rdAlgoService`. `C07` et `C08` passent par l'outil du dépôt :
`hw/boot/verify-boot-kit.sh --tree DIR`, qui relit `.boot-kit/applied.tsv` et
le DEX. `C09` à `C12` vérifient la présence des fichiers installés.

**Ce que le scan de texte ne sait pas faire.** Certains `build.prop` d'image
Samsung ne sont pas lisibles comme du texte continu : une partie des lignes
est dans une zone que le scan ne reconnaît pas. Le préflight le dit alors
`WARN`, jamais `PASS`.

**Trois contrôles retirés.** `C01`, `C02` et `C03` demandaient un `vendor` de
niveau 7 au moins. Ils ne sont plus dans `checks.tsv`. Le niveau VINTF n'est
pas un contrôle de démarrage : la référence `y2s` démarre avec un `vendor` de
niveau 4 et un système sans matrice de niveau 4 (`docs/STOCK-VENDOR-X1S.md`
§5). Le refus de `checkvintf` venait d'une matrice de niveau 4 sans attribut
`level` ; il est traité à la source, dans `hw/vintf/compatibility_matrix.4.xml`,
et `ci/portprops.sh` refuse désormais un fichier sans `level="4"`.

---

## 5. Les essais réels

### 5.1 Le zip publié, `v0.1.0-pre` (code du 12 décembre 2026)

**Le zip publié n'était plus téléchargeable au moment de l'essai.** Le
2026-12-12 à 23:18, la release `v0.1.0-pre` existait : quatre parties,
7 607 841 539 octets au total. À 23:25, une reconstruction automatique
(`Build Origin OS 7 for S20`) l'a supprimée ; à 23:50 elle n'était toujours
pas republiée et la copie gofile refuse l'API sans compte premium. Les octets
publiés n'ont donc pas pu être relus.

Essai de remplacement, avec les octets publiés que l'on a encore
(`base-v1.0.0`). Un zip de ROM a été reconstruit pour être identique à celui de
la release sur tout ce qui décide du démarrage :

| Partie | Origine |
|---|---|
| `vendor.img`, `odm.img` | octets publiés de `OriginOS7-base-x1s.zip` (`vendor` sha256 `1c08aef3…`) |
| `boot.img`, `dtbo.img` | octets publiés du même paquet |
| table liblp de `super.img` | offsets et tailles mesurés dans `docs/VENDOR-LEVEL.md` §0 |
| `check-super.sh`, `updater-script` | fichiers du dépôt (`assets/`) |
| `system`, `system_ext`, `product` | remplis de zéros, plus les noms des fichiers de fonction, pour que `C04` et `C09` à `C12` puissent répondre |

```sh
bash tools/preflight/preflight.sh /tmp/ROM-S20-vendor-reel.zip
```

Résultat réel :

```
PASS  Z03  super.img is 8.74 Gio, 48.0 Mio free in the super partition
PASS  Z06  liblp metadata valid at offset 12288 (version 10.0), table checksum matches
PASS  Z07  5 partitions: system 6.76 Gio, system_ext 340.6 Mio, product 373.0 Mio, vendor 1022.8 Mio, odm 540672 octets
PASS  Z08  4 hash(es) match images.sha256
WARN  C01  no ro.vendor.build.version.sdk in the vendor bytes
FAIL  C02  the VINTF manifest declares target-level 4, the system keeps no matrix below 7
WARN  C03  non prouvé: no ro.vendor.api_level in the vendor bytes

17 PASS, 1 FAIL, 5 WARN
NE PAS FLASHER - 1 contrôle(s) bloquant(s) : C02
```

Cette sortie est celle du code du 12 décembre : `C01` à `C03` existaient
encore. Depuis, les trois contrôles sont retirés et la matrice de niveau 4 est
livrée avec `level="4"`. Le même zip ne produit donc plus de ligne `C02` ; il
reste les `WARN` de contenu, que `--tree` ferme.

Le refus avait une cause précise : `hw/vintf/compatibility_matrix.4.xml`
n'avait pas d'attribut `level`. `checkDeprecation()` ne garde que les matrices
dont le niveau est égal à celui du `vendor`
(`system/libvintf/VintfObject.cpp:1009-1016`) ; le remplissage d'une matrice
sans niveau se fait plus tard, dans `combine()`
(`CompatibilityMatrix.cpp:348-352`). L'attribut est maintenant présent, et
`ci/portprops.sh` refuse un fichier qui le perd.

Cet essai a trouvé deux défauts dans le code, corrigés depuis : la somme de
contrôle des partitions comptait 4 Kio deux fois, et la magie DTBO était lue
dans le mauvais ordre d'octets. Un zip de test fabriqué n'aurait montré ni l'un
ni l'autre.

### 5.1b Le mode `--part` (zip publié en quatre parties)

Le même zip a été coupé en quatre parties, servi par un serveur local qui
répond aux requêtes `Range`, puis lu par URL :

```sh
bash tools/preflight/preflight.sh --part http://127.0.0.1:8765/p00 \
  --part http://127.0.0.1:8765/p01 --part http://127.0.0.1:8765/p02 \
  --part http://127.0.0.1:8765/p03
# source: 4 part(s) read by HTTP ranges, 937.7 Mio; nothing is written to disk
# 17 PASS, 1 FAIL, 5 WARN — NE PAS FLASHER - C02, identique au fichier local
# (même code du 12 décembre ; C02 n'existe plus)
```

30 secondes, aucun octet écrit sur le disque.

### 5.2 Un zip sans `vendor`

Fabriqué avec `tools/preflight/make-fixtures.py`, sans la partition `vendor`,
jugé avec les tailles réelles du S20 (`--device S20`) :

```
16 PASS, 1 FAIL, 6 WARN
NE PAS FLASHER - 1 contrôle(s) bloquant(s) : Z07
```

La ligne qui refuse :

```
FAIL  Z07  the super table has no vendor partition
            -> the port needs system, system_ext, product, vendor and odm;
               a zip without vendor cannot boot
```

### 5.3 Les fixtures du test automatique

```sh
bash tools/preflight/selftest.sh
# chaque ligne dit ok ou FAIL, la dernière les compte
```

Onze zips fabriqués, tous jugés avec `--device TEST` : bon, sans `vendor`,
`vendor` d'une autre source, service vivo encore présent, `super` trop gros,
`boot` absent, `dtbo` sans magie, géométrie liblp cassée, `super` sparse,
installeur qui écrit sur `modem`, zip tronqué. Le zip « bon » et l'arbre portent
un `vendor` qui déclare `target-level="4"`, le niveau d'usine du `x1s` : ils
doivent passer, et c'est le test de non-retour de `C02`. Puis un `vendor` dont
l'empreinte n'est pas celle des images d'usine (`C13` échoue) et un fichier de
mappage corrompu (`C14` échoue).

---

## 6. Ce que le feu vert ne prouve pas

1. **Le préflight lit des octets.** Il ne montre pas qu'un noyau prend la main
   sur le téléphone.
2. **Un `WARN` n'est pas prouvé.** Les identifiants sont listés en fin de
   sortie.
3. **Le contenu est lu par motifs, pas par système de fichiers.** Une valeur
   lisible est une preuve ; une valeur absente peut seulement vouloir dire que
   le fichier n'est pas lisible par le scan. Le contrôle le dit.
4. **SELinux n'est pas vérifié** : un arbre extrait perd les attributs
   étendus. Voir `docs/BOOT-PATCHES.md` §8.
5. **Le préflight ne remplace pas `tools/audit/audit-zip.sh`** : celui-ci juge
   l'installeur ligne par ligne et simule les écritures. Le préflight juge le
   contenu de l'image. Les deux sont complémentaires, et le préflight reprend
   les contrôles d'installeur qui décident du démarrage.

---

## 7. Fichiers

| Fichier | Rôle |
|---|---|
| `preflight.sh` | point d'entrée, vérifie `python3`, lance le moteur |
| `preflight.py` | les contrôles : zip, liblp, scan, arbre, rapport |
| `checks.tsv` | le tableau des contrôles et la source de chaque exigence |
| `make-fixtures.py` | fabrique les zips de test, avec une vraie table liblp |
| `selftest.sh` | joue les onze zips et les deux arbres, vérifie codes et motifs |
| `selftest-devices.conf` | la taille des partitions du petit appareil `TEST` |
