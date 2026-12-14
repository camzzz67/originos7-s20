# Flasher partition par partition, sans réécrire `super`

Ce document décrit `hw/flash/`, un outil à part. Le zip de ROM
`OriginOS7-S20.zip` ne l'utilise pas : son installateur écrit `super.img`
entier, table comprise, puis `boot`, puis `dtbo` (`assets/update-binary:98-101`,
`assets/install-logical.sh:92-116`). `hw/flash/` est la voie manuelle, pour
choisir soi-même chaque image.

`hw/flash/` écrit chaque partition sur son propre périphérique. La procédure
TWRP, le retour arrière et le selftest sont sur
[`FLASH-MODE-PROCEDURE.md`](FLASH-MODE-PROCEDURE.md).

**Rien de tout cela n'a tourné sur un vrai S20** : les scripts n'ont été joués
que contre des fichiers ordinaires, sur la machine de build.

## 1. Pourquoi ne pas réécrire `super`

`super` est un conteneur, pas une partition de données : sa tête porte les
métadonnées liblp (deux copies de la table, la liste des partitions logiques et
leurs extents). Un `super.img` entier réécrit la table **puis** les données ;
coupé au milieu, il laisse la table à moitié écrite et les données mélangées.

C'est ce qui a donné ici **`E1001: system failed`** : plus de `system`
utilisable dans la table, téléphone bloqué, et aucun zip ne peut plus rien
écrire tant que la table n'est pas remise.

Écrire par partition ne touche jamais la table, donc ce chemin ne peut pas la
casser. Une partition logique à moitié écrite se répare en relançant l'outil :
`/dev/block/mapper/system` pointe encore sur le même extent. C'est la méthode
du port S20+, qui ne réécrit jamais `super`
(voir [`REFERENCE-PORT-S20PLUS.md`](REFERENCE-PORT-S20PLUS.md)).

## 2. Ce qui est écrit, ce qui ne l'est jamais

Écrit, et seulement si l'image est dans le dossier : `boot`
(`by-name/boot`), puis `system`, `vendor`, `odm`, `system_ext`, `product` via
`mapper/<nom>` (repli `by-name/<nom>`).

Jamais écrit ni ouvert : `super`, `vbmeta`, `dtbo`, table GPT, bootloader,
`recovery`, modem, EFS, `metadata`, `persist`, `keydata`, `prism`, `optics`.
Un `*.img` hors liste (`dtbo.img`) est ignoré, et l'outil le dit.

## 3. Ce que l'installeur refuse, et pourquoi

Un seul refus et **rien** n'est écrit.

| Code | Refus | Pourquoi |
|---|---|---|
| `E1000` / 2 | ligne de commande incomplète | pas de flash sur une faute de frappe |
| `E1010` / 10 | dossier absent, ou sans image connue | rien à écrire |
| `E1016` / 16 | `super.img` ou `vbmeta.img` dans le dossier | l'outil ne les écrit pas, et ne veut pas le laisser croire |
| `E1011` / 11 | périphérique absent | la partition logique n'existe pas (table vide) |
| `E1012` / 12 | taille du périphérique illisible | impossible de prouver que l'image tient |
| `E1013` / 13 | image vide | 0 octet écraserait le début |
| `E1014` / 14 | image plus grande que la partition | le `dd` s'arrêterait au bout : partition tronquée |
| `E1015` / 15 | `sha256sum` absent | sans relecture, on n'écrit pas |
| `E1017` / 17 | sauvegarde impossible | sans copie de `boot` et `vendor`, pas de retour |
| `E1018` / 18 | le `dd` a échoué | arrêt, « do not reboot » |
| `E1019` / 19 | relecture différente de l'image | les octets écrits ne sont pas ceux du fichier |
| `E1020` / 20 | `--root` qui n'est pas un dossier | option de test mal employée |

Après chaque écriture, l'outil relit la partition et compare son SHA256 à celui
de l'image ; une différence arrête tout de suite, mieux vaut un téléphone
arrêté avec un message qu'une image à moitié écrite.

`restore.sh` refuse de la même façon, avant d'écrire : sauvegarde absente
(20), pas de `sha256.txt` (21), fichier hors manifeste (22), taille différente
(23), SHA256 différent (24), périphérique absent (25), partition trop petite
(26), `dd` en échec (27), relecture différente (28), sauvegarde vide (29).
