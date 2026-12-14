# Diagnostiquer un démarrage qui échoue

Cet outil sert quand le premier démarrage de la ROM ne va pas au bout : écran
noir, logo qui boucle, ou système qui redémarre. Il collecte les preuves depuis
TWRP, sans système démarré, puis donne un verdict en français avec la cause
probable et la prochaine action.

Tout se fait sur le téléphone. Il ne faut pas d'ordinateur.

Il ne flashe rien, ne formate rien, ne redémarre rien et n'envoie rien sur
Internet. Il lit et il copie dans `/sdcard/OriginOS7-diag/`.

## 1. Les trois scripts

| Fichier | Où il tourne | Ce qu'il fait |
|---|---|---|
| `tools/boot-diag/twrp-collect.sh` | Terminal TWRP | Lit `last_kmsg`, `pstore` (ramoops), `recovery.log`, la table des partitions avec leurs tailles, `vbmeta`, la ligne de commande du noyau |
| `tools/boot-diag/system-collect.sh` | Système démarré (Termux ou `adb shell`) | Lit `logcat`, `dmesg`, `lshal`, `getprop`, `dumpsys` des services du boot, l'état SELinux et les refus, les manifestes VINTF |
| `tools/boot-diag/analyze-diag.sh` | Les deux | Lit le dossier et écrit `VERDICT-fr.txt` : cause probable, preuves, action |

Les deux collecteurs écrivent dans le même dossier daté, et lancent l'analyseur
à la fin. Le verdict s'affiche donc directement dans le terminal TWRP.

Un dossier de collecte pèse quelques mégaoctets : les journaux sont tronqués
(4 Mio pour le noyau, 2 Mio pour le recovery, 4 Mio pour `logcat`).

## 2. Avant de commencer

1. Batterie au-dessus de 50 %.
2. Éteindre, puis `Volume Haut` + `Power` pour entrer dans TWRP.
3. Dans TWRP, activer le Wi-Fi (icône en haut à droite) : la ligne unique
   télécharge les scripts. Sans Wi-Fi, voir la section 8.
4. `Advanced` > `Terminal`.

## 3. La ligne unique

Copier cette ligne entière dans le terminal TWRP, puis valider. Elle télécharge
le collecteur et l'analyseur, puis lance la collecte.

```
cd /tmp && U=https://github.com/camzzz67/originos7-s20/raw/main/tools/boot-diag && D=$(command -v wget || command -v curl) && case $D in *curl) F=-fsSLo;; *) F=-qO;; esac && $D $F twrp-collect.sh $U/twrp-collect.sh && $D $F analyze-diag.sh $U/analyze-diag.sh && sh twrp-collect.sh
```

La collecte prend quelques secondes. À la fin, le terminal affiche le chemin du
dossier, puis le verdict :

```
ORIGINOS7 - VERDICT DE DEMARRAGE
Cause la plus probable : Verification AVB activee ou vbmeta illisible
Prochaine action      : Reflashe le vbmeta fourni par ArtisanROM ...
```

Le même texte est écrit dans
`/sdcard/OriginOS7-diag/VERDICT-fr.txt`, et chaque collecte crée un sous-dossier
`/sdcard/OriginOS7-diag/run-<date>/`. Le fichier `latest.txt` dit quel est le
dernier.

Si le téléphone redémarre encore après une tentative, refaire la ligne : chaque
passage garde un dossier séparé.

## 4. Lire le verdict

Le verdict est classé du plus grave au moins grave :

| Niveau | Sens |
|---|---|
| `BLOQUANT` | Suffit à empêcher le démarrage. À corriger en premier |
| `PROBABLE` | Explique le symptôme dans la plupart des cas. À vérifier |
| `A VERIFIER` | Les fichiers manquent ou ne permettent pas de conclure |
| `INFO` | État lu, sans problème |

Le bloc `DETAIL` donne pour chaque constat : la cause probable, les lignes du
journal qui la montrent (avec le nom du fichier), et l'action.

## 5. Ce que chaque verdict signifie

### Vérification AVB activée ou vbmeta illisible

**Ce que ça veut dire.** Le bootloader vérifie `boot`, `dtbo` et `super` avant
de lancer le noyau. Si `vbmeta` ne porte pas le drapeau « vérification
désactivée », ou si le dump ne commence pas par `AVB0`, le téléphone s'arrête
avant d'écrire le moindre journal. C'est le cas typique de l'écran noir total.

**Prochaine action.** Reflasher le `vbmeta` du pack ArtisanROM
(`odin/vbmeta.img`, 9 936 octets), puis redémarrer. Dans TWRP :
`Install` > `Install Image` > `vbmeta.img` > cible `Vbmeta`. Si TWRP ne propose
pas cette cible :

```
dd if=/sdcard/vbmeta.img of=/dev/block/by-name/vbmeta
```

Ne pas reverrouiller le bootloader.

### Vérification AVB refusée au démarrage

**Ce que ça veut dire.** Les journaux contiennent `avb_slot_verify`,
`Error verifying`, `OK_NOT_SIGNED` ou `verification failed`. Le bootloader a
refusé une image : `boot`, `dtbo` ou `vbmeta` ne correspond pas.

**Prochaine action.** Reflasher `vbmeta` (vérification désactivée). Si le refus
revient, reflasher `boot` et `dtbo` du pack `x1s`. Le port utilise un noyau
permissif : un noyau stock échoue ici.

### Verity refuse une partition

**Ce que ça veut dire.** Les journaux montrent `dm-verity`, `EIO` ou
`Buffer I/O error`. Un bloc d'une partition dynamique ne correspond plus à son
arbre de hachage : écriture interrompue, montage en lecture-écriture, ou noyau
avec verity actif.

**Prochaine action.** Formater les partitions dynamiques et reflasher le zip.
Si le message revient, vérifier que le noyau est bien celui d'ArtisanROM `x1s`.

### Refus SELinux répétés

**Ce que ça veut dire.** Cinq refus `avc: denied` ou plus. Un service du
framework vivo demande un fichier, un service ou une propriété que la policy
Samsung n'autorise pas pour ce domaine. Un seul refus peut bloquer un service ;
plusieurs bloquent le démarrage.

**Prochaine action.** Pour ce port, le noyau doit démarrer avec
`androidboot.selinux=permissive` (voir [docs/FEASIBILITY.md](FEASIBILITY.md)).
S'il reste en `enforcing`, ajouter les règles listées dans le verdict à
`hw/core/sepolicy/core_vendor.te`, puis recompiler la policy.

### Boucle sur le service X

**Ce que ça veut dire.** `init` relance le même service trois fois ou plus et
il meurt à chaque fois. Le système n'atteint jamais `sys.boot_completed=1`.
Souvent : binaire absent de `/vendor/bin/hw`, bibliothèque `.so` manquante, ou
refus SELinux.

**Prochaine action.** Ouvrir `logcat.txt` aux lignes du service nommé. Chercher
`CANNOT LINK EXECUTABLE` ou `avc: denied` juste avant. Corriger la dépendance
(la `.so`, le fichier de configuration ou la règle), pas le service.

### Un service ne démarre pas

**Ce que ça veut dire.** Le journal montre `Fatal signal`, `exited with status`,
`CANNOT LINK EXECUTABLE` ou `cannot locate symbol`. Le processus existe mais
meurt au lancement.

**Prochaine action.** Un binaire qui ne trouve pas sa bibliothèque se répare en
copiant la `.so` depuis le `vendor` Samsung vers `/vendor/lib64` (ou
`/vendor/lib`). Un service qui sort en `status 1` a un refus SELinux ou un
fichier de configuration absent.

### HAL absent du manifeste VINTF

**Ce que ça veut dire.** Le framework demande un HAL que le vendor ne déclare
pas (`is not declared in the VINTF manifest`), ou attend un service qui ne
s'enregistre jamais (`Waiting for service`). Sur un port cross-vendor, un
manifeste incomplet suffit à bloquer le boot.

**Prochaine action.** Vérifier le nom exact dans `lshal.txt`, puis le déclarer
dans un fragment de `/vendor/etc/vintf/manifest.xml`. Le fichier
`hw/ims/vintf/device_manifest_radio.xml` sert de modèle. Si le HAL est déclaré
mais absent, c'est son binaire dans `/vendor/bin/hw` qui ne démarre pas.

### Une partition ne se monte pas

**Ce que ça veut dire.** Le journal montre `Failed to mount /metadata` ou
`Invalid argument` sur `/data`. Le plus souvent, `/data` garde le chiffrement
d'une autre ROM.

**Prochaine action.** `Wipe` > `Format Data` > taper `yes`, puis redémarrer.
Si le message parle de `metadata`, reflasher le zip.

### Partition manquante, vide ou de mauvaise taille

**Ce que ça veut dire.** La table de partitions ne contient pas `boot`, `dtbo`,
`vbmeta` ou `super`, ou une taille est nulle. `boot` doit faire 64 Mio, `dtbo`
8 Mio, `super` 9 437 184 000 octets (9 000 Mio). Une taille plus petite que le
budget du port empêche d'écrire toutes les partitions.

**Prochaine action.** Reflasher le zip TWRP complet. S'il manque encore une
partition, revenir au firmware stock avec Odin avant de réessayer.

### Le noyau plante

**Ce que ça veut dire.** `Kernel panic`, `Unable to handle kernel` ou
`VFS: Cannot open root`. Le noyau démarre puis s'arrête.

**Prochaine action.** Remettre le `boot.img` et le `dtbo.img` d'ArtisanROM
`x1s`, puis redémarrer. Un noyau ou un `dtbo` d'un autre modèle donne
exactement ces lignes.

### Aucune trace du noyau

**Ce que ça veut dire.** Ni `last_kmsg`, ni ramoops. Le téléphone s'arrête avant
d'écrire, ou le pstore est vide. On ne peut pas distinguer un refus AVB d'un
noyau qui ne démarre pas.

**Prochaine action.** Redémarrer normalement, attendre 60 secondes, forcer TWRP
et relancer la collecte. Si le dossier reste vide, reflasher `boot` et `dtbo`.

### Aucun cas classique détecté

Les journaux ne contiennent aucun motif connu. Envoyer le dossier quand même :
le problème est peut-être un cas non couvert. Ne pas conclure que la ROM
démarre.

## 6. Mode système, une fois Android démarré

Quand la ROM démarre, le même outil collecte le côté Android. Dans Termux :

```
sh /sdcard/OriginOS7-diag/system-collect.sh
```

Depuis un ordinateur, avec `adb` :

```
adb push tools/boot-diag/system-collect.sh tools/boot-diag/analyze-diag.sh /data/local/tmp/
adb shell sh /data/local/tmp/system-collect.sh /sdcard/OriginOS7-diag
adb pull /sdcard/OriginOS7-diag
```

Ce mode lit `logcat`, `dmesg`, `lshal`, `getprop`, `dumpsys` des services du
boot, les refus SELinux et les manifestes VINTF. Il ne demande pas root : une
commande refusée est écrite comme refusée, la collecte continue. Sans root,
`dmesg` peut être vide ; le script tente `logcat -b kernel` à la place.

## 7. Ce que tu m'envoies

1. Le dossier complet `/sdcard/OriginOS7-diag/run-<date>/`, avec
   `VERDICT-fr.txt`. En priorité : `kernel.txt`, `ramoops.txt`,
   `recovery.txt`, `partitions.txt`, `vbmeta-*.txt`, puis `logcat.txt`,
   `selinux.txt`, `lshal.txt`.
2. Le modèle exact du téléphone.
3. Ce que tu as flashé, dans l'ordre, et si tu as fait `Format Data`.
4. Ce que l'écran montre : noir, logo Samsung, logo vivo, animation, ou
   redémarrage.
5. Combien de temps tu as attendu avant de forcer TWRP.

Ne pas envoyer une capture d'écran à la place d'un journal : elle ne contient
pas le code d'erreur.

Pour sortir les fichiers sans ordinateur : carte SD (`Mount` > `Micro SD card`,
puis `cp -r /sdcard/OriginOS7-diag /external_sd/`), puis lire la carte depuis un
autre appareil. Le chemin de la carte varie (`/sdcard1`, `/external_sd`,
`/usb-otg`) : `ls /` pour le trouver.

## 8. Si l'outil lui-même échoue

| Symptôme | Cause | Solution |
|---|---|---|
| `wget: not found` | Ni `wget` ni `curl` dans ce TWRP | Copier les trois `.sh` sur la carte SD depuis un autre appareil, puis `sh /external_sd/twrp-collect.sh` |
| Erreur TLS ou `not an http URL` | `wget` sans support HTTPS | Même solution : copier les fichiers par carte SD |
| Erreur 404 | Le dépôt ou le chemin a changé | Vérifier l'URL, ou copier les scripts par carte SD |
| `impossible d'ecrire dans /sdcard/...` | Stockage non monté | `Mount` > cocher `Internal Storage`, puis relancer |
| `Aucun dossier de collecte trouve` | L'analyseur est lancé au mauvais endroit | Passer le dossier en argument : `sh analyze-diag.sh /sdcard/OriginOS7-diag/run-<date>` |
| Verdict vide | Journaux tronqués ou absents | Relancer la collecte après un démarrage complet de 60 secondes |

Le zip de la ROM n'est pas reconstruit par cet outil, et `ci/` n'est pas
concerné.

## 9. Limites

- Le verdict est une aide, pas une preuve. Un motif peut apparaître pour une
  raison sans rapport avec le blocage. Croiser avec le symptôme de l'écran.
- Un écran noir total sans aucune trace laisse deux causes possibles : AVB ou
  noyau. Le script le dit au lieu de trancher.
- En mode TWRP, les tailles viennent de `/sys/class/block/*/size`. Si ce chemin
  manque, la taille est marquée « non lue » et n'est pas interprétée.
- Le mode système ne voit pas les refus SELinux écrits avant le démarrage de
  `logcat`. Pour ceux-là, la collecte TWRP reste la référence.

## 10. EROFS on-disk format: what to check on a boot loop

English section, added 14 December 2026. The measurements behind it are in
[docs/IMAGES.md](IMAGES.md) section 11.

### 10.1 The three questions, in order

A mount of `system` that fails on EROFS stops the boot before any Android
process starts. Three fields decide it, and all three are in the first 128 bytes
of the image, at offset 1024.

| Field | Offset | Our build writes | The pinned kernel needs |
|---|---|---|---|
| `magic` | 0 | `0xE0F5E1E2` | the same four bytes |
| `blkszbits` | 12 | `12`, so 4096-byte blocks | 12; any other value is refused |
| `feature_incompat` | 80 | `0x0` with `-E legacy-compress`, `0x1` without | nothing outside `0x3` |

The kernel mask is `EROFS_ALL_FEATURE_INCOMPAT` in `fs/erofs/erofs_fs.h`:
`LZ4_0PADDING 0x1`, `COMPR_CFGS 0x2`, `BIG_PCLUSTER 0x2`. A single other bit stops
the mount with "unidentified incompatible feature … please upgrade kernel
version". Such a bit comes with a recent `mkfs.erofs` option: `-C` (big pcluster),
`-Efragments`, `-Ededupe`, `-Eztailpacking`, 48-bit block addresses.

### 10.2 Read the fields on any machine

```bash
python3 - system.img <<'PY'
import struct, sys
sb = open(sys.argv[1], 'rb').read()[1024:1152]
print('magic        %#x' % struct.unpack_from('<I', sb, 0)[0])
print('feature_compat   %#x' % struct.unpack_from('<I', sb, 8)[0])
print('blkszbits    %d' % sb[12])
print('feature_incompat %#x' % struct.unpack_from('<I', sb, 80)[0])
PY
```

`ci/layout-check.sh <image> <tree>` reads the data layout of the largest files
of the tree with `dump.erofs --path`, and exits 3 when one of them is layout 3.
`ci/test-layout-check.sh` proves it fires on layout 3 and stays quiet on layout 1.

`dump.erofs -s system.img` prints the same fields as a feature list, and
`dump.erofs --path=/system/build.prop system.img` prints the data layout of one
inode. Layout 1 is the legacy compression layout, layout 3 the compact one; the
pinned kernel reads both.

### 10.3 The mount table of the ramdisk, and the kernel

`fstab.exynos990` of the pinned `boot.img` lists the four dynamic partitions with
EROFS first, then ext4, then f2fs, all `ro,wait,logical,first_stage_mount`:

| Partition | First entry | Fallback entries | Kernel |
|---|---|---|---|
| `system` | `erofs` | `ext4`, `f2fs` | all three built in (`=y`) |
| `product` | `erofs` | `ext4`, `f2fs` | all three built in |
| `vendor` | `erofs` | `ext4`, `f2fs` | all three built in |
| `odm` | `erofs` | `ext4`, `f2fs` | all three built in |

- `logical`: the partitions are read through `dm-linear` from `super`, which the
  kernel has in `dm-mod` (`CONFIG_BLK_DEV_DM=y`).
- dm-verity: the kernel has it (`CONFIG_DM_VERITY=y`, `CONFIG_DM_VERITY_FEC=y`),
  but **no line carries the `verify` flag, and none carries `avb`**. Nothing
  verifies the four partitions at mount time. The `verity` target is available
  and unused.
- `/data`: f2fs with `quota,reservedsize=128M,checkpoint=fs,length=-20480`. The
  kernel has `CONFIG_F2FS_FS=y`, `CONFIG_F2FS_FS_XATTR=y`,
  `CONFIG_F2FS_FS_POSIX_ACL=y`, `CONFIG_F2FS_FS_SECURITY=y`, `CONFIG_QUOTA=y`,
  `CONFIG_QFMT_V2=y`. Coherent.
- `/metadata`, `prism`, `optics`, `cache`, `efs`, `cpefs`, `keydata`,
  `keyrefuge`: ext4, `CONFIG_EXT4_FS=y`. Coherent.
- No incoherence between the table and the kernel was found. Every filesystem and
  target the table names is compiled into the pinned image, and no module is
  needed.

### 10.4 What is not proven

- The bytes of the zip of the ROM were not read: the zip was not on the machine
  that wrote this section. The format of `ci/build9.sh`, `ci/build7.sh` and
  `ci/make-super.sh` was measured with the same `erofs-utils` version instead.
- `vendor.img` and `odm.img` are EROFS: the factory files, read back with
  `ci/images-check.sh` on 13 December 2026 (magic ok, block size 4096,
  `feature_incompat 0x1`, `fsck.erofs` exit 0). See docs/IMAGES.md 11.7.
- Nothing here says that the phone boots. Nothing was flashed.

## Voir aussi

- Tester le premier démarrage, retour arrière : [docs/TESTING.md](TESTING.md)
- Installation : [docs/INSTALL.md](INSTALL.md)
- Limites du port : [docs/FEASIBILITY.md](FEASIBILITY.md)
- Budget des partitions : [docs/SOURCES.md](SOURCES.md)
