# `hw/vendor/gaps/` — comparer les VINTF et corriger les entrées bloquantes

Trois outils, sans dépendance : Python 3.8 et rien d'autre. Aucun n'appelle
`readelf`, `objdump` ou `zipalign` : l'analyse ELF est faite en Python.

Le résultat mesuré, les tableaux et les limites sont dans
[docs/VENDOR-GAPS.md](../../../docs/VENDOR-GAPS.md). Rien ici n'a été flashé.

## `vintf_matrix.py` — la comparaison, dans quatre sens

```sh
python3 hw/vendor/gaps/vintf_matrix.py \
    --device-matrix      vendor/etc/vintf/compatibility_matrix.xml \
    --device-manifest    vendor/etc/vintf/manifest.xml \
    --framework-manifest system/etc/vintf/manifest.xml \
    --framework-matrix   system/etc/vintf/compatibility_matrix.7.xml \
    --vendor-root        vendor/ --device-level 7 \
    --json rapport.json --check
```

Un chemin de manifeste charge aussi `<dossier>/manifest/*.xml`, donc les
fragments sont pris en compte sans option.

| Sens | Sens de lecture | Poids |
|---|---|---|
| 1 | la matrice d'appareil exige, le manifeste système doit servir | bloquant si le contrôle est lancé |
| 2 | la matrice framework exige, le manifeste `vendor` doit déclarer | bloquant si le contrôle est lancé |
| 3 | le système sert, le `vendor` ne demande pas | avertissement |
| 4 | le `vendor` déclare, aucun fichier ne sert la HAL | avertissement |

`--check` sort 1 dès qu'une entrée des sens 1 ou 2 manque.

Le filtre de niveau suit `VintfObject::filterHalsByDeviceManifestLevel` : une
entrée de manifeste dont `max-level` est sous le niveau de l'appareil, ou dont
`min-level` est au-dessus, n'est pas servie à cet appareil. Sans cela,
`android.hidl.memory` ou `android.system.wifi.keystore` seraient comptées à
tort comme absentes.

Règles de correspondance (AOSP, `match-rules`) : même nom, même version majeure,
version mineure supérieure ou égale, même interface, même instance. Les
`<regex-instance>` et les plages de version (`1.0-2`, `3.0,4.0`) sont gérées.
Pour AIDL, `<version>` porte la version et un `fqname` sans version vaut 1.

## `fix-vendor-matrix.py` — le correctif

```sh
# 1. lire, ne rien écrire. Sort 3 s'il reste une entrée bloquante.
python3 hw/vendor/gaps/fix-vendor-matrix.py \
    --matrix vendor/etc/vintf/compatibility_matrix.xml \
    --framework-manifest system/etc/vintf/manifest.xml \
    --device-manifest vendor/etc/vintf/manifest.xml --check

# 2. appliquer : optional="true" sur chaque entrée bloquante
python3 hw/vendor/gaps/fix-vendor-matrix.py ... --apply --mode optional

# 3. supprimer les blocs au lieu de les rendre optionnels
python3 hw/vendor/gaps/fix-vendor-matrix.py ... --apply --mode remove

# 4. revenir en arrière
python3 hw/vendor/gaps/fix-vendor-matrix.py --matrix vendor/etc/vintf/compatibility_matrix.xml --revert
```

- `--check` par défaut, ne modifie jamais le fichier ;
- `--apply` écrit `<fichier>.orig` et `<fichier>.gapfix.json` (empreintes avant
  et après, mode, liste exacte des entrées changées) ;
- relecture après écriture : XML valide, nombre d'entrées attendu, ensemble
  changé égal à l'ensemble prévu, aucune autre entrée touchée ;
- `--expect "a, b, c"` refuse l'écriture si la liste changée n'est pas
  exactement celle-là ;
- `--revert` remet l'original et vérifie son sha256 ;
- `--manifest` accepte seulement `--mode remove` : une entrée de manifeste ne
  peut pas être `optional`.

Codes de sortie : 0 rien à faire ou fait, 1 erreur d'usage ou de fichier,
2 vérification ratée, 3 entrées bloquantes restantes (`--check`).

## `serve-required.py` — servir d'abord, retirer ensuite

```sh
ARGS="--matrix vendor/etc/vintf/compatibility_matrix.xml \
      --device-manifest  vendor/etc/vintf/manifest.xml \
      --framework-manifest system/etc/vintf/manifest.xml \
      --framework-root   <système extrait> \
      --vendor-root      <vendor extrait>"

python3 hw/vendor/gaps/serve-required.py $ARGS --list     # décisions + preuves
python3 hw/vendor/gaps/serve-required.py $ARGS --check    # défaut, sort 3 s'il faut changer
python3 hw/vendor/gaps/serve-required.py $ARGS --apply
python3 hw/vendor/gaps/serve-required.py --matrix … --revert
```

Pour chaque entrée `required` de la matrice, dans cet ordre : **servir** (le
système l'offre), **remplacer** (même nom, même interface, même instance à une
autre version : `<version>` est réécrite sur celle qui est offerte), **retirer**
(refus explicite dans un binaire, instance absente de tout manifeste, ou aucune
implémentation).

Le risque de chaque retrait vient des `DT_NEEDED` réels de l'arbre `vendor` :
l'outil nomme les fichiers qui lient l'interface et écrit soit « retiree, sans
consequence pour X », soit « retiree, casse probablement X (fichiers) ».

Garde-fous : `--apply` exige `--framework-root` (ou `--system-img`) ; avant
d'écrire il relit le résultat (XML, nombre d'entrées, version remplacée
réellement offerte, aucune autre entrée touchée, aucune entrée encore exigée
sans service) ; il garde `<fichier>.orig` et écrit
`<fichier>.serve-required.json` ; `--revert` vérifie le sha256.

### Lire les images, sans extraire 8 Go

`--system-img` et `--vendor-img` prennent les images EROFS telles quelles.
L'outil écrit seulement les petits XML VINTF dans un dossier temporaire ; les
binaires et les bibliothèques sont lus dedans, jamais copiés.

```sh
# les trois images d'un téléphone, sans rien extraire
python3 hw/vendor/gaps/serve-required.py \
    --system-img work/system.img --system-img work/system_ext.img \
    --vendor-img work/vendor/vendor.img --check

# --matrix, --device-manifest et --framework-manifest deviennent inutiles :
# ils sont lus dans les images. Les donner reste possible et l'emporte.
```

| Option | Sens |
|---|---|
| `--system-img IMG` | image du système ; répétable (`system.img`, `system_ext.img`) |
| `--vendor-img IMG` | image du `vendor`, qui donne aussi la matrice et le manifeste d'appareil |

Le lecteur est en Python seul. Les blocs zstd demandent la commande `zstd` ;
les blocs LZ4 n'ont besoin de rien. ext4 n'est pas lu, et l'outil le dit.
Mesuré le 2026-12-13 : 51 s sur 9,8 Go + 0,36 Go + 0,25 Go d'images, même
verdict que sur les arbres extraits.

## `boot-services.tsv` et `apply-gaps.sh` — la configuration du démarrage

La liste, puis le script qui l'écrit. La liste n'applique rien et le script ne
décide rien : une ligne `serve`, `replace` ou `remove`, l'entrée, la version et
la raison avec le fichier d'où elle vient.

```sh
bash hw/vendor/gaps/apply-gaps.sh --check  --tree <vendor extrait>   # sort 3 si un changement est nécessaire
bash hw/vendor/gaps/apply-gaps.sh --apply  --tree <vendor extrait>   # garde <matrice>.orig, écrit l'état JSON
bash hw/vendor/gaps/apply-gaps.sh --revert --tree <vendor extrait>   # remet l'original, vérifie son sha256

# l'image n'est pas modifiable en place : --check lit dedans, --apply écrit ailleurs
bash hw/vendor/gaps/apply-gaps.sh --check --vendor-img vendor.img \
    --system-img system.img --system-img system_ext.img
bash hw/vendor/gaps/apply-gaps.sh --apply --vendor-img vendor.img --out out/vendor
```

Idempotent : un second `--apply` écrit `RIEN A CHANGER`. Une ligne `remove`
dont l'entrée a déjà disparu est normale ; une ligne `serve` ou `replace` qui ne
trouve pas son entrée arrête tout, sans rien écrire. Le détail est dans
[docs/VENDOR-BOOT-SERVICES.md](../../../docs/VENDOR-BOOT-SERVICES.md).

## Les tests

```sh
python3 hw/vendor/gaps/test-serve-required.py      # 9 tests, aucun fichier requis
```

Ils tiennent les deux faux positifs corrigés le 2026-12-13 : un binaire qui
nomme un paquet n'est pas un serveur (`aee_aed`, `surfaceflinger`), et le refus
d'un binaire passe avant l'offre du manifeste (`hidl.token`).

## Ce que le correctif ne fait pas

Il ne crée aucune HAL, il ne change pas `target-level`, il ne touche ni aux
versions, ni aux interfaces, ni aux commentaires. Il ne remplace pas non plus
la politique SELinux ni la table `super`.
