# `mapping/30.0.cil` — les deux fichiers de mappage de la version 30.0

`init` d'Android 17 construit ce chemin avant d'appeler `secilc`
(`system/core/init/selinux.cpp:279`) :

```
/system/etc/selinux/mapping/<vers>.cil
```

où `<vers>` est la version que le `vendor` déclare : `30.0` pour un `vendor`
Android 11 (`vendor/etc/selinux/plat_sepolicy_vers.txt`). Le système vivo
`PD2609` n'a pas ce fichier : son plus ancien mappage est `31.0`. `init`
n'ouvre pas `secilc` et s'arrête sur `Unable to open SELinux policy` (`:424`).

Ces deux fichiers sont le vrai mappage 30.0, lu dans le `system.img` de la
référence `y2s`, et non une copie d'un autre mappage.

## Les octets versionnés

`30.0.cil` fait 123 876 o, trop long pour être recopié sans erreur. Il est donc
stocké compressé :

| Fichier | Octets | Nature | SHA256 |
|---|---|---|---|
| `30.0.cil.b64` | 15 736 | gzip, deux premiers octets `1f 8b` | `2d0bf60494151ae3dda5ada76d9577c9d70a7c43e34df6355f0e21e2b874fe4d` |
| `30.0.cil` (reconstruit) | 123 876 | texte CIL | `006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd` |
| `30.0.compat.cil` | 2 759 | texte CIL | `b4801a3a99cfa52c22f557eb4ee5814d49eb1a1e0a568933ca9e6910f0960b77` |

Le suffixe `.b64` **ne dit pas ce que le fichier contient** : c'est du gzip
binaire, pas du base64. `unpack.sh` lit les deux premiers octets et ne se fie
pas au nom du fichier : `1f8b` donne `gzip -dc`, tout le reste passe par
`base64 -d` puis `gzip -dc`. Il refuse ensuite un résultat dont le sha256
n'est pas `006abf97…`.

## La commande exacte

```
sh hw/sepolicy/mapping/unpack.sh
ok: hw/sepolicy/mapping/30.0.cil 123876 bytes, sha256 006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd
```

Puis l'installation, qui l'appelle elle-même si `30.0.cil` est absent :

```
sh hw/sepolicy/install-mapping.sh --check  --tree work/vivo/root
sh hw/sepolicy/install-mapping.sh --apply  --tree work/vivo/root
sh hw/sepolicy/install-mapping.sh --revert --tree work/vivo/root
```

`install-mapping.sh` décompresse dans un dossier temporaire, vérifie le
sha256, et n'écrit dans la cible qu'ensuite. `--check` ne touche pas la cible ;
`--apply` est idempotent ; `--revert` ne retire qu'un fichier identique au
nôtre ; un `30.0.cil` différent déjà en place fait refuser (`exit=2`) sans rien
écrire.

## Origine exacte

| Élément | Valeur |
|---|---|
| Paquet | fichier de référence `y2s`, servi par pixeldrain (`/api/file/Ue82KWZf`) |
| Entrée du zip | `images/system.img.gz`, méthode stockée, `csize` 4 486 410 610 o, données à l'offset 971 401 169 |
| Image | `system.img`, ext4, 7 585 669 120 o, blocs de 4096 o |
| Chemin dans l'image | `/system/etc/selinux/mapping/30.0.cil` et `30.0.compat.cil` |

Extraits par `debugfs` (outil e2fsprogs), en lecture seule. L'extraction de
`30.0.cil` a été comparée au `cmp` avec le fichier que `unpack.sh` reconstruit
depuis `30.0.cil.b64` : identique, 123 876 o.

Le mappage de la référence voisine, `29.0.cil`, n'est pas ici : il ne compile
pas contre la plateforme vivo (`expandtypeattribute … 29.0.cil:94`) et aucun
`vendor` ne le demande.

## Licence d'origine

Ces fichiers sont produits par AOSP, `system/sepolicy`, et distribués sous
**Apache License 2.0**. Ils ne portent pas d'en-tête de licence : le générateur
du mappage écrit le contenu CIL sans commentaire de tête. Le `30.0.compat.cil`
garde les siens :

```
;; complement CIL file for compatibility between ToT policy and 30.0 vendors.
;; will be compiled along with other normal policy files, on 30.0 vendors.
```

Ils sont reproduits ici sans modification, avec leur empreinte, pour que leur
provenance reste vérifiable.

## Pourquoi ils sont dans ce dépôt

- Le système vivo ne les a pas, et `init` s'arrête sans eux.
- Ils pèsent 126 635 o en tout, et 18 495 o compressés : les garder ici évite
  de retélécharger le paquet de référence (4,4 Go compressés) pour deux
  fichiers texte.
- Ils compilent contre la politique **vivo** : `secilc` rend une politique de
  1 534 334 o (1 553 746 o avec le `.compat`), contre 1 430 971 o pour la copie
  de `202604.cil` renommée. Le vrai mappage est donc meilleur que le
  contournement qu'il remplace.

## Ne pas modifier

Les deux fichiers doivent garder leur sha256. Un octet de différence et le
mappage ne décrit plus la politique pour laquelle il a été généré. Si un jour
un mappage 30.0 plus récent arrive (autre build de plateforme), il faut le
mesurer puis remplacer les octets et les empreintes ensemble, pas retoucher
ceux-ci.

Mesuré sur `unpack.sh` : un fichier vide et un fichier dont un octet du flux
est changé sont refusés (`exit=2`), et une troncature qui perd des données
aussi. Une troncature d'un seul octet passe, parce que les 123 876 o étaient
déjà sortis de `gzip` et que le sha256 du résultat est bon ; l'octet manquant
n'appartenait qu'à la fin du flux, pas au contenu.
