# Test sur un vrai téléphone

Un seul chemin : TWRP, sans PC. Cet ordre vient des scripts du dépôt, pas d'une
habitude. Aucun de ces zips n'a encore démarré sur un téléphone : ce document dit
quoi faire et quoi lire, il ne promet pas que ça démarre.

## 1. L'ordre

| Ordre | Action | Ce qui est écrit | Redémarrage |
|---|---|---|---|
| 0 | `Wipe` > `Format Data` | rien : efface `/data` et `/sdcard` | non |
| 1 | `Install` > `OriginOS7-restore-super-x1s.zip` | `super`, 67 108 864 o : table stock, aucune donnée | non |
| 2 | `Install` > `OriginOS7-S20.zip` | `super` 9 382 658 048 o, puis `boot` 67 108 864 o, puis `dtbo` 8 388 608 o | non |
| 3 | `Reboot` > `System` | rien | oui |

Deux tailles différentes, à ne pas confondre :

| Ce que c'est | Octets | Ce que ça veut dire |
|---|---|---|
| taille de la partition `super` | 9 437 184 000 (9 000 Mio) | ce que le téléphone a ; ça dépend de la révision |
| taille de l'image `super.img` | 9 382 658 048 (8 948 Mio) | ce que le zip écrit ; sha256 `35b917fd…` |
| reste libre sur la partition | 54 525 952 (52 Mio) | jamais écrit par le zip |

Garde les deux zips sur une microSD ou une clé USB OTG : le point 0 efface
`/sdcard`.

Le point 0 passe avant les zips parce que `Format Data` efface `/sdcard`, où les
installateurs écrivent leurs journaux et leurs sauvegardes. Après le format, ces
fichiers restent jusqu'au bout.

Pourquoi deux zips : le zip ROM écrit `super` en entier, table comprise
(`assets/install-logical.sh:109`). Il n'a donc pas besoin de la table d'avant.
L'ordre des écritures est `super`, puis `boot`, puis `dtbo`. Le zip de
restauration sert quand la table est cassée : partition absente, taille fausse,
ou installation interrompue. Il remet les cinq tailles, puis le zip ROM réécrit
tout par-dessus.

Le pack Odin n'est pas dans cet ordre : il demande un PC et écrit les mêmes trois
images (`super.img`, `boot.img`, `dtbo.img`). C'est l'autre route.

## 2. D'où vient cet ordre

| Ce que fait l'installateur | Fichier | Ligne |
|---|---|---|
| contrôle la taille de `super` avant toute écriture | `assets/update-binary` | 77–80 |
| sauvegarde `boot` et `dtbo` avant toute écriture | `assets/update-binary` | 69–73 |
| écrit `super` en une passe, puis le relit | `assets/install-logical.sh` | 92–120 |
| écrit `boot`, puis `dtbo` | `assets/update-binary` | 98–101 |
| relit `boot` et `dtbo`, compare à `images.sha256` | `assets/update-binary` | 103–114 |
| écrit `super` seul, avec la table stock | `tools/restore/update-binary` | 67–71 |

`assets/update-binary` appelle `install-logical.sh` avant `boot` et `dtbo` : la
route `super` est donc toujours en premier. `assets/install-logical.sh` ne
s'arrête pas après `super` ; il sort en 0, et l'installateur continue.

## 3. Contrôle entre les deux zips

Resté dans TWRP, sans redémarrer. Le terminal affiche déjà la preuve ; pour la
garder :

```
cat /tmp/install-logical.log | tail -5
cat /tmp/update-binary.log  | tail -8
```

Attendu après le point 2 :

```
super size check: partition 9437184000 bytes, image 9382658048 bytes
read back ok: super, 9382658048 bytes
read back ok: boot, 67108864 bytes, sha256 …
read back ok: dtbo, 8388608 bytes, sha256 …
done: super, boot and dtbo are written and read back
```

Le dernier code doit être `0`. Un code non nul veut dire que l'étape suivante n'a
pas eu lieu : voir la table du point 6.

La relecture de `super` se rejoue sans téléphone :
`sh tools/install-test/super-readback.sh` (10 contrôles, dont une cible
tronquée).

Contrôle de la table, dans le terminal TWRP :

```
lpdump /dev/block/by-name/super | grep -E 'Name|Size'
```

Attendu : `system`, `system_ext`, `product`, `vendor`, `odm`, avec les tailles de
`docs/IMAGES.md`. Si TWRP n'a pas `lpdump` :

```
ls -l /dev/block/mapper/
blockdev --getsize64 /dev/block/mapper/system
```

## 4. Si ça ne démarre pas

Depuis TWRP, `Advanced` > `Terminal`, une ligne à la fois :

```
mkdir -p /sdcard/OriginOS7-diag/manuel
dmesg > /sdcard/OriginOS7-diag/manuel/dmesg-twrp.txt
cat /proc/last_kmsg > /sdcard/OriginOS7-diag/manuel/last_kmsg.txt 2>/dev/null || echo absent > /sdcard/OriginOS7-diag/manuel/last_kmsg.txt
ls -l /sys/fs/pstore > /sdcard/OriginOS7-diag/manuel/pstore-liste.txt 2>&1
for f in /sys/fs/pstore/*; do [ -f "$f" ] && cat "$f" > "/sdcard/OriginOS7-diag/manuel/pstore-$(basename "$f").txt"; done
cp /tmp/recovery.log /tmp/update-binary.log /tmp/install-logical.log /sdcard/OriginOS7-diag/manuel/ 2>/dev/null
cp /sdcard/recovery.log /sdcard/OriginOS7-diag/manuel/recovery-sdcard.log 2>/dev/null
dmesg | grep -iE 'avc: *denied|avb|dm-verity|EXT4-fs error' > /sdcard/OriginOS7-diag/manuel/erreurs.txt
lpdump /dev/block/by-name/super > /sdcard/OriginOS7-diag/manuel/lpdump.txt 2>&1 || ls -l /dev/block/mapper > /sdcard/OriginOS7-diag/manuel/lpdump.txt 2>&1
getprop > /sdcard/OriginOS7-diag/manuel/getprop.txt
```

Tout arrive dans `/sdcard/OriginOS7-diag/manuel/`. Le dépôt a déjà un collecteur
qui fait plus, et qui écrit un verdict : `sh tools/boot-diag/twrp-collect.sh`
(voir `docs/BOOT-DIAG.md`).

Ce qu'il faut m'envoyer, dans cet ordre :

| Fichier | Pourquoi |
|---|---|
| `pstore-*.txt` | le journal du noyau du démarrage qui a échoué |
| `last_kmsg.txt` | la même chose quand `pstore` est vide |
| `install-logical.log` et `update-binary.log` | ce que le flash a réellement écrit |
| `dmesg-twrp.txt` | l'état du matériel vu par TWRP |
| `erreurs.txt` | refus SELinux, AVB, verity, erreurs de système de fichiers |
| `lpdump.txt` | la table de ton téléphone, avec ses tailles |

Ce que ces fichiers ne donnent pas : `dmesg` dans TWRP est le journal du noyau de
TWRP, pas celui du démarrage raté. Un écran noir total ne laisse aucun journal :
le bootloader s'arrête avant le noyau. Dans ce cas, la preuve est le journal du
flash et l'état de `vbmeta`.

Pour copier sur ton PC : `Mount` > `Internal Storage`, puis le câble USB et le
dossier `OriginOS7-diag`. Ou depuis le PC : `adb pull /sdcard/OriginOS7-diag`. Ou
vers la microSD : `cp -r /sdcard/OriginOS7-diag /external_sd/`.

## 5. La table du zip de restauration, sans exagération

La table du zip de restauration est celle de rom-v1, écrite dans
`hw/partitions/device-layout.tsv` et relue dans l'image par
`tools/super/lp-read.py`. **Ce n'est pas la table d'usine.**

J'ai cherché une table livrée par le constructeur le 14 décembre 2026. Les
sources disponibles n'en contiennent pas :

| Source | Ce que j'ai ouvert | Table d'usine ? |
|---|---|---|
| OTA vivo, 13 180 678 179 o, md5 `25eb5c90e39adee3f5e0100431f37e67` | les 19 entrées du zip ; `payload.bin` (12 971 539 606 o) et son manifeste (36 153 o, 42 partitions) ; `payload_properties.txt` ; les quatre paquets `oem_zip` (1 505 646 o, 202 805 282 o, 1 481 998 o, 1 481 989 o), ouverts un par un | non : aucun `dynamic_partitions_info.txt`, aucun `super_empty.img`, et le manifeste du payload ne donne aucune taille de partition (`system` porte `f19` et `f20`, pas de `new_partition_info`). L'OTA vivo écrit sur la table déjà présente sur le téléphone ; il ne la livre pas |
| Pack ArtisanROM (`odin/`, 69 021 696 o) | `tar -tvf` : `recovery.img`, `vbmeta.img` | non : pas de `super` |
| Pack Odin du dépôt (`odin-pack.tar`) | `tar -tf` : `super.img`, `boot.img`, `dtbo.img` | non : ce `super.img` est construit par `ci/make-super.sh`, avec la table de rom-v1 |
| Archive du port S20+ (pixeldrain `Ue82KWZf`) | décrite dans `docs/REFERENCE-PORT-S20PLUS.md` | non : c'est la table d'un autre port |
| Firmware Samsung du `x1s` | absent du dépôt, et le dépôt ne donne aucune URL de téléchargement | non : rien à ouvrir |

La seule table certaine est donc celle de ton téléphone, avant le flash :

```
lpdump --slot 0 /dev/block/by-name/super > /sdcard/lpdump-avant-flash.txt
```

Compare les cinq tailles avec `docs/IMAGES.md`. Si une taille diffère, envoie-moi
le fichier : le zip se reconstruit avec ces tailles, par
`python3 tools/restore/make-stock-super.py`.

## 6. Lire un échec

| Code ou symptôme | Cause probable | Action |
|---|---|---|
| `3` | autre modèle que SM-G980F / SM-G981B / x1s, ou zip illisible | rien n'a été écrit ; vérifie le modèle |
| `30` | une partition manque dans la table | flashe le zip de restauration, puis le zip ROM |
| `35` | une image est plus grande que sa partition | même chose : la table est trop petite |
| `36` | l'écriture de `boot` ou `dtbo` a échoué | relance le zip |
| `37` | `boot` ou `dtbo` relu avec une autre empreinte | relance ; si ça revient, l'écriture est instable |
| `39` | la sauvegarde de `boot` ou `dtbo` a échoué | vérifie que `/sdcard` est monté, puis relance |
| `41` | `images.sha256` n'a pas d'empreinte pour une image | le zip est incomplet : retélécharge-le |
| `42` | pas de `super`, ou ce n'est pas un disque | `ls -l /dev/block/by-name/super` |
| `43` | la taille de `super` est illisible | `blockdev --getsize64 /dev/block/by-name/super` |
| `44` | `super.img` est plus grand que la partition | la table est trop petite : zip de restauration d'abord |
| `45` | l'écriture de `super` a échoué | relance le zip |
| `46` | `super` relu avec une autre empreinte. Sur un `super` correctement écrit, c'était un faux positif, corrigé : la relecture lisait `dd … count=` en blocs de 1 Mio, une lecture courte compte comme un bloc plein, et le hash portait sur une plage plus courte que l'image. L'installation enchaîne maintenant sur `boot` et `dtbo` | si le code revient, compare `read back` et `want` dans `/tmp/install-logical.log`, puis relance |
| écran noir total, aucune lumière | AVB refuse `boot`, `dtbo` ou `vbmeta` | flashe `vbmeta.img` du pack ArtisanROM, voir `docs/BOOT-DIAG.md` |
| logo Samsung qui boucle | SELinux ou propriétés | collecte et envoie `pstore-*.txt` |
| logo vivo puis noir | `vendor` ne correspond pas au `system` | reflashe `OriginOS7-S20.zip` |
| le téléphone redémarre seul en boucle | panique du noyau | `pstore-*.txt` |
| logo, puis TWRP à la place du système | `boot` non écrit, ou `vbmeta` ancien | relance le zip, puis vérifie `read back ok: boot` |
| ne démarre pas après le seul zip de restauration | normal : la table n'a aucun système | flashe `OriginOS7-S20.zip` |

Ne signale une fonction comme bonne qu'après l'avoir utilisée sur le téléphone.
