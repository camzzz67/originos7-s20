# Procédure de flash, retour arrière, et ce qui n'est pas prouvé

Complément de [`FLASH-MODE.md`](FLASH-MODE.md) : pourquoi on écrit partition par
partition, et ce que l'outil refuse.

## 1. Préparer les fichiers

Sur l'ordinateur, à la racine du dépôt :

```sh
adb push hw/flash /sdcard/hw-flash
adb push /tmp/rom /sdcard/rom     # boot.img system.img vendor.img ...
```

Sans ordinateur, `Advanced` > `Terminal` de TWRP prend aussi les deux
scripts : les enregistrer depuis le dossier `hw/flash/` du depot, dans
`/sdcard/hw-flash`. Les images viennent toujours du build.

## 2. Entrer dans TWRP

1. Éteindre. `Volume Haut` + `Power` jusqu'au logo, puis relâcher.
2. Mot de passe de déchiffrement : `Cancel` suffit pour flasher, mais
   `/sdcard` peut rester illisible.
3. `Mount` > cocher `Internal Storage`. Si `/sdcard` reste vide : `Wipe` >
   `Format Data` (section 5), puis revenir ici.
4. `Advanced` > `Terminal`.

## 3. Lire le plan, sans rien écrire

```sh
sh /sdcard/hw-flash/write-partitions.sh --check --images /sdcard/rom
```

La sortie doit dire `plan: 6 partition(s), every image fits its device`, puis
une ligne par partition avec `free after` positif, et finir par
`check only: nothing was written`. Une ligne `skip` veut dire que l'image
manque : cette partition ne sera pas écrite.

## 4. Écrire

```sh
sh /sdcard/hw-flash/write-partitions.sh --apply --images /sdcard/rom
```

Chaque écriture imprime capacité, taille de l'image, espace libre après, puis
`written: before N o, after M o  sha256 ...  read back ok`.
`boot` et `vendor` sont sauvegardés dans
`/sdcard/OriginOS7-backup/flash-<date>/` (`sha256.txt`), et la sortie donne la
commande de retour.

## 5. Formater et démarrer

`Wipe` > `Format Data` > taper `yes`, puis `Reboot` > `System`. Cela efface
`/data` et laisse la carte interne : l'ancien `/data` garde le chiffrement de
l'autre ROM.

## 6. Retour arrière

```sh
sh /sdcard/hw-flash/restore.sh --check --backup /sdcard/OriginOS7-backup/flash-20261213-101500
sh /sdcard/hw-flash/restore.sh --apply --backup /sdcard/OriginOS7-backup/flash-20261213-101500
```

`restore.sh` écrit `boot` et `vendor` seulement, et vérifie le SHA256 **avant**
d'écrire. Si cela ne suffit pas : firmware stock avec Odin, ou `hw/base/`.
`--apply` n'a aucun état : relancé, il réécrit les mêmes octets, donc un flash
interrompu se répare en relançant la même commande.

## 7. Selftest, et la limite honnête

`sh hw/flash/selftest.sh` construit un faux `/dev/block` en fichiers ordinaires
et prouve, par `cmp` : `--check` ne change aucun octet ; `--apply` met
exactement l'image sur chaque partition et laisse intact ce qui suit ; `super`
et `vbmeta` restent identiques ; une seconde passe donne les mêmes octets ;
image trop grande, image vide, périphérique absent sont refusés sans rien
écrire ; `super.img` et `vbmeta.img` sont refusés ; `super` et `vbmeta` en
`chmod 000` ne gênent pas `--apply` (l'outil ne les ouvre pas) ; `restore.sh`
refuse une sauvegarde absente, sans manifeste ou abîmée, puis restaure les bons
octets. Mesuré le 2026-12-13 : **58 réussites, 0 échec**.

Ce qui n'est pas prouvé :

- **Ces scripts n'ont tourné que sur des fichiers.** Sur un périphérique de
  bloc, `conv=fsync,notrunc` et le repli `/sys/class/block/<nom>/size` restent
  à confirmer ; `sha256sum`, `mktemp` et `head -c` viennent de toybox (TWRP 3.7,
  rien de garanti ailleurs).
- **Le temps d'écriture n'est pas mesuré** : un `system` de 6,7 Gio prend
  plusieurs minutes, sans reprise après une coupure d'alimentation.
- **La table `super` doit exister** : l'outil écrit dans les partitions
  logiques, il ne les crée pas. Téléphone neuf ou table cassée : `E1011`, il
  faut alors écrire une fois la table.
- **`boot` n'est pas lié à `vbmeta` ici** : cela ne démarre que si la
  vérification AVB est déjà désactivée (`vbmeta` patché d'ArtisanROM).
- **Le contenu des images n'est pas jugé** : l'outil prouve que les octets
  écrits sont ceux du fichier, pas que le fichier démarre.