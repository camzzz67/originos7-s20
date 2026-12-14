# L'image vivo : télécharger, puis reconstruire une partition

État au 2026-12-13. Tout vient de l'**OTA OriginOS 7 du 2026-09-19**
(`PD2609`, Android 17). Le payload n'est pas dans le dépôt : il fait 12,1 Gio.
Le build le télécharge avec ces deux outils.

## 1. Ce qui a été mesuré

| Objet | Valeur | Source |
|---|---|---|
| OTA | 13 180 678 179 octets, zip | SOURCES.md |
| entrée `payload.bin` | 12 971 539 606 octets, stockée sans compression, données à l'offset 61 | SEPOLICY-PROBE.md |
| sha256 de `payload.bin` | `f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1` | SEPOLICY-PROBE.md |
| en-tête payload | magie `CrAU`, version 2, manifeste 36 153 o, signature 267 o, données à +36 444 | VIVO-SERVICES.md |
| partitions | `system` 9 803 005 952 o (293 opérations), `system_ext` 357 175 296 o (11), `product` 398 643 200 o (12), `odm` 47 099 904 o (2) | VIVO-SERVICES.md |
| type des opérations | `REPLACE_ZSTD`, blocs de 32 Mio | VIVO-SERVICES.md |
| outil de référence | `payload-dumper-go` | tools/README.md |

Le contrôle qui compte : le SHA-256 de **chaque** opération est comparé au
`data_sha256_hash` du manifeste. C'est la seule preuve que les octets sont ceux
de vivo ; l'OTA est servi par un lien temporaire.

## 2. `fetch-vivo.sh` : le payload par plages HTTP

```sh
# le payload seul
bash hw/vivo/fetch-vivo.sh --ota-url '<lien OTA>' --out work/ota

# le payload, puis l'image system
bash hw/vivo/fetch-vivo.sh --ota-url '<lien OTA>' --out work/ota --part system

# reprendre un téléchargement interrompu
bash hw/vivo/fetch-vivo.sh --ota-url '<lien OTA>' --out work/ota --continue
```

Le zip n'est jamais téléchargé en entier. Le script :

1. lit `Content-Length` (`HEAD`) ;
2. lit les 128 derniers Kio et y trouve l'enregistrement EOCD, ou le
   localisateur zip64 quand le zip dépasse 4 Gio ;
3. lit le répertoire central et y cherche l'entrée (`payload.bin` par défaut) ;
4. lit son en-tête local, donc l'offset exact des données ;
5. télécharge exactement ces octets, par plages de 64 Mio, en ajoutant à
   `payload.bin.part` ;
6. vérifie l'en-tête `CrAU`, la taille, puis le SHA-256 ;
7. renomme en `payload.bin` seulement si tout est bon.

Une entrée **compressée** est refusée : une plage ne tombe pas sur un bloc de
deflate. `payload.bin` est stocké dans l'OTA vivo, donc le cas ne se pose pas.

Un serveur qui ignore `Range` est refusé aussi : la réponse fait le fichier
entier, pas la plage demandée, et le script le dit.

## 3. `extract-ota.py` : une partition, en Python 3 seul

```sh
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin --list
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin \
        --partition system --out work/x/system.img
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin \
        --partition product --out work/x/product.img --keep-ops
```

Il lit l'en-tête, décode le manifeste protobuf avec un décodeur écrit ici
(varint, 64 bits, longueur, 32 bits), puis rejoue les opérations :

| Type | Nom | Traitement |
|---|---|---|
| 0 | `REPLACE` | octets tels quels |
| 1 | `REPLACE_BZ` | `bz2` de la bibliothèque standard |
| 6 | `ZERO` | des zéros sur les extents |
| 8 | `REPLACE_ZSTD` | commande `zstd -d -c` |

Tout autre type s'arrête avec son numéro : `MOVE`, `BSDIFF`, `SOURCE_COPY` et
`SOURCE_BSDIFF` demandent des données qu'un payload complet ne porte pas.

L'image est créée à la taille déclarée (`new_partition_info.size`), donc les
offsets sont exacts et les trous restent à zéro.

Les numéros de champ viennent de
`system/update_engine/update_metadata.proto` (AOSP) : `partitions` = 13,
`new_partition_info` = 7 (et non 10, qui est `hash_tree_data_extent`),
`operations` = 8, `data_sha256_hash` = 8 (et non 4, qui est `src_extents`),
`block_size` = 3. Un numéro faux ne donne pas d'erreur : il lit un extent à la
place d'une empreinte, ou un nombre de blocs à la place d'une taille. Le
script d'essai construit son payload avec ces numéros-là, pas avec ceux du
script, sinon le test se confirmerait lui-même.

Éprouvé sur un payload d'essai de 12 Kio : `REPLACE`, `ZERO`, `REPLACE_ZSTD`,
image identique à l'originale (`cmp`), sortie 1 sur une empreinte fausse et sur
l'opération `BSDIFF` (type 3), avec le numéro de l'opération fautive.

## 4. Ce que chaque contrôle prouve

| Contrôle | Prouve | Ne prouve pas |
|---|---|---|
| `Content-Length` et plages exactes | le serveur répond bien par plages | que le fichier est complet |
| SHA-256 du `payload.bin` | les octets sont ceux de l'OTA mesurée | que l'OTA vient de vivo : l'empreinte vient du même téléchargement |
| `data_sha256_hash` par opération | chaque bloc est intact | que le manifeste est authentique : la signature des métadonnées n'est **pas** vérifiée |
| taille de l'image | les extents couvrent la partition | que l'image est un système valide |
| `--expect-sha256` | l'image est celle qu'on attendait | la même chose, sans cette option |

La vérification d'empreinte par opération porte sur le blob **tel qu'il est
stocké** dans le payload (compressé pour `REPLACE_ZSTD`). C'est ce que
`update_engine` signe et ce que `payload-dumper-go` contrôle. Si l'empreinte ne
tombe pas sur le blob stocké, le script essaie le contenu décompressé et écrit
laquelle des deux a tenu : il ne dit jamais « vérifié » sans l'avoir fait.

## 5. Codes de sortie

| Outil | Code | Sens |
|---|---|---|
| `fetch-vivo.sh` | 0 | payload écrit, empreinte vérifiée |
| | 1 | un contrôle a échoué (empreinte, taille, en-tête) ; le `.part` est gardé |
| | 2 | mauvaise utilisation, ou le serveur ne répond pas aux plages |
| | 3 | un outil manque (`curl`, `python3`, `sha256sum`, `stat`) |
| `extract-ota.py` | 0 | image écrite, empreintes vérifiées |
| | 1 | vérification ratée (empreinte d'une opération, taille, type non géré) |
| | 2 | mauvaise utilisation, ou payload illisible |

## 6. Outils

| Outil | Paquet | Pour |
|---|---|---|
| `curl` | curl | plages HTTP |
| `python3` | python3 | les deux scripts |
| `zstd` | zstd | `REPLACE_ZSTD` |
| `sha256sum`, `stat` | coreutils | empreintes et tailles |

`payload-dumper-go` reste l'outil de référence du build ; `extract-ota.py` ne
le remplace pas. Il sert quand on veut une partition seule, sans Go, et il
donne le détail opération par opération.

## 7. Ce qui reste incertain

| Point | Pourquoi | Comment le lever |
|---|---|---|
| zip64 | L'OTA fait 13 Go, donc zip64 ; le chemin zip64 est écrit mais n'a été éprouvé que sur un zip de quelques Kio, sans zip64 | lancer le vrai téléchargement et lire la ligne `répertoire central` |
| signature des métadonnées | le script ne vérifie pas la signature `CrAU` ; il ne connaît pas la clé vivo | hors sujet ici : le hash par opération et le sha256 du payload suffisent à détecter une troncature |
| autre type d'opération | une OTA de mise à jour (delta) emploierait `BSDIFF` ou `SOURCE_COPY` | le script s'arrête avec le numéro du type ; il ne devine pas |
| `system` de 9,8 Go | le disque et la RAM du runner | extraire une partition à la fois ; `--keep-ops` double la place, ne pas le garder |
| lien vivo | il est temporaire | le mettre à jour dans `docs/DOWNLOAD.md` et le workflow, jamais dans un fichier |
| le vrai payload | 12,1 Gio, plus que la place de la machine de rédaction | lancer `fetch-vivo.sh --part system` une fois, et lire la ligne `sha256` |
| `dump.erofs` sur `system.img` | `erofs-utils` absent de la machine de rédaction | `bash hw/framework-patch/01-extract-jars.sh --image system.img` sur le runner |

Les images reconstruites par ces outils n'ont pas de relevé sur téléphone.
