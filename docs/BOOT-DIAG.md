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
`vbmeta` ou `super`, ou une taille est nulle. `boot` doit faire 61 865 984
(59 Mio), `dtbo` 8 Mio, `super` 9 437 184 000 octets (9 000 Mio). Une taille plus petite que le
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

## 11. What can still stop the boot, once the boot image is right

Status: 14 December 2026. English section. It lists each condition of the
first stage, says whether this build meets it, gives the proof, and names the
consequence when the condition is false. Nothing below was seen on a phone: no
phone was flashed, and the images were not at hand when this was written. Every
value comes from a file of this repository or from a build report.

**Versions, to avoid a wrong reading.** The system is Android 17 (SDK 37,
`vivo/PD2609`). The vendor is Android 11 (SDK 30, `G981BXXSNHYB1`). The stock
firmware of the phone is Android 13: that is a third, different thing.
Measured in `docs/BOOT-PATCHES.md` section 4.8 and `docs/VENDOR-LEVEL.md`
section 1.

### 11.1 The five steps of a start

1. The bootloader starts the kernel of `boot.img` with the command line in its
   header.
2. The first-stage `init` mounts the five logical partitions of `super` with
   the `fstab` of the ramdisk.
3. It mounts `/metadata`, then loads the SELinux policy.
4. The second-stage `init` of `system` reads the 89 `.rc` files of `vendor` and
   starts the vendor services.
5. `zygote` and `system_server` start. The first stage is over.

A failure in steps 1 to 3 stops the phone before `logcat`: black screen or a
loop on the logo, and only `last_kmsg` or `pstore` helps
(`tools/boot-diag/`).

### 11.2 The conditions, one row each

State: `MET` the build meets it, `NOT MET` it does not, `NOT A GATE` no boot
component reads it, `NOT APPLICABLE` the condition does not exist on this
phone, `UNKNOWN` the files cannot decide it.

| # | Condition | Step | State | Proof | If it fails |
|---|---|---|---|---|---|
| 1 | Kernel starts with a command line the system accepts | 1 | MET | header command line `androidboot.hardware=exynos990 loop.max_part=7`; no `androidboot.selinux`, no `verity` flag, no `avb` (section 10.3, `docs/KERNEL.md`) | wrong `ro.boot.hardware`: `init` does not find the vendor partition |
| 2 | `dtbo.img` is the `x1s` one | 1 | MET | the pinned image, 8 388 608 bytes, DTBO magic checked by preflight `Z10` | no display, or no touch |
| 3 | The liblp table is valid and holds the five partitions | 2 | MET | metadata 10.0, table checksum ok, `system` 7 313 661 952 / `system_ext` 357 175 296 / `product` 587 452 416 / `vendor` 1 072 431 104 / `odm` 540 672 bytes (`reports/last-run.md`) | `Failed to mount /system`, loop before any Android log |
| 4 | The five images mount as the `fstab` says | 2 | MET | EROFS magic `0xE0F5E1E2`, 4096-byte blocks, `feature_incompat` 0x0 (`system`) and 0x1 (`vendor`, `odm`) inside the kernel mask 0x3; ext4, f2fs and EROFS built in (sections 10.1 to 10.3) | mount error, first stage stops |
| 5 | `/metadata` mounts | 3 | MET | `fstab` line `ext4 …,formattable,check`; `CONFIG_EXT4_FS=y` | `init`, `vold` and `apexd` have no state directory |
| 6 | `pristine` mounts | 3 | NOT APPLICABLE | the `x1s` has no partition of that name; the pinned `fstab` lists `prism` and `optics`, both `nofail` (`hw/ref/fstab.exynos990.x1s-artisan`) | nothing: the line does not exist |
| 7 | SELinux runs enforcing | 3 | MET (by default) | no `androidboot.selinux=permissive` in the command line of the pinned image | each denial is a refusal, not a warning (see row 9) |
| 8 | The policy loads: mapping 30.0 for this vendor | 3 | MET for the file, UNKNOWN for the compile | `vendor/etc/selinux/plat_sepolicy_vers.txt` = `30.0`; the vivo system's oldest mapping is 31.0; `system/etc/selinux/mapping/30.0.cil` present, 123 876 bytes, sha256 `006abf97…` (run of 13 December, section 22 of its report); `ci/build16.sh` stops the build when the file is absent | `init: Unable to open SELinux policy`, then a loop before `logcat` |
| 9 | The labels of the five images are written | 3 | MET | `mkfs.erofs --file-contexts=plat_file_contexts` (`ci/build9.sh:64`, report line "built with file contexts: yes"); 120 of 120 sampled files labelled in `system`, `system_ext` and `product`, 0 unlabelled, `app_process64` = `zygote_exec` (report section 18); `vendor` and `odm` keep their factory bytes | an unlabelled file is denied at first access |
| 10 | `system/bin/init`, `libfs_mgr` and the vendor agree | 4 | NOT MET | the build never replaces them: report line `boot 01 triplet: skipped, no base tree (BASE_TREE is not set)`. The vivo `init` (SDK 37) runs with the Android 11 `fstab` and `super` | second stage never starts |
| 11 | `init` 37 understands the 89 `.rc` of the vendor | 4 | MET | 23 distinct commands, all present in `init` of Android 17; a refused `setprop` does not stop an action (`builtins.cpp:707-719`) (`docs/VENDOR-INIT.md` sections 2 to 4) | an unknown command is one warning line, no stop |
| 12 | The `ro.*` properties the vendor sets | 4 | MET, 15 refused | 45 names over 147 lines; 15 refused, none of them on a service the screen needs (`docs/VENDOR-INIT.md` sections 3.2, 3.3) | the Wi-Fi interface name and the default network mode are missing |
| 13 | VNDK 30 is there for the 49 HIDL HALs | 4 | MET | `system/apex/com.android.vndk.v30.apex`, 114 761 728 bytes, sha256 `af0c5575…`; `apexd` mounts before `linkerconfig` (`docs/VNDK-APEX.md` section 12.4) | `CANNOT LINK EXECUTABLE` in every vendor HAL, no display |
| 14 | The set of pre-installed APEX is coherent | 4 | MET | the vivo system carries 36 APEX, `system_ext` carries VNDK 31, 33 and 34, v30 is added; no snapshot merge is used | `No preinstalled apex found`, `apexd` stops |
| 15 | System repack and snapshot state | 4 | NOT APPLICABLE | the system image is rebuilt from the tree and written once; the `fstab` has no `slotselect`, so the port is not A/B | none |
| 16 | The HALs the system asks for are served | 5 | PARTLY MET, 13 of 18 | section 11.3 | battery gauge and mobile data lost; `system_server` may loop |
| 17 | VINTF `target-level` 4 against a level 202604 system | 5 | NOT A GATE | `init` does not link `libvintf`, no `checkvintf` runs at boot, the `y2s` reference boots with level 4 (`docs/VENDOR-GAPS.md` section 6) | none at boot; a hand-run `checkvintf` fails |

### 11.3 The vendor gap: what the system asks for and this vendor does not serve

The vendor is the factory `x1s` of Android 11: its manifest holds 48 entries,
47 HIDL and one AIDL. The system is Android 17. Of the 18 HALs that decide a
start (`docs/VENDOR-GAPS.md` section 10):

| HAL | Vendor serves | System has a client | Consequence |
|---|---|---|---|
| `android.hardware.health` | HIDL 2.0 and 2.1 | **no** HIDL path, AIDL only | battery gauge lost; a `system_server` that waits for health does not finish |
| `android.hardware.radio` | HIDL 1.5 and 1.2 | **no** HIDL path, only `ISap` | no mobile data, no call |
| `android.hardware.vibrator` | AIDL, HIDL 2.2 | partial: `IVibratorManager` absent | simple vibration, no manager |
| `android.hardware.neuralnetworks` | HIDL 1.3 | not measured | not decided at boot |
| `android.hardware.media.c2` | HIDL 1.0 | not measured | not decided at boot |

The other 13 have a path the level-7 matrix accepts: `audio`, `bluetooth`,
`camera.provider`, `drm`, `fingerprint`, `gatekeeper`, `graphics.allocator`,
`graphics.composer`, `graphics.mapper`, `keymaster`, `power`, `sensors`,
`wifi`.

One more unknown sits under all of them: 49 of the vendor HALs are HIDL, so
they need `hwservicemanager`, `libhidlbase` and `libhwbinder` on the system.
Nobody has read `system/bin/hwservicemanager` in the vivo image yet. If it is
absent, no vendor HIDL HAL registers, and the screen stays black even with a
perfect first stage.

### 11.4 The numbers

Of the 17 conditions above:

- **11 are met with a proof** that cites a file or a run: rows 1, 2, 3, 4, 5, 7,
  9, 11, 12, 13, 14.
- **2 are not met**: the boot trio is never installed (row 10), and the HAL set
  is served at 13 of 18 (row 16).
- **1 is met for the file and unknown for the result**: the SELinux policy file
  is in the image and matches its hash, but `secilc` has never compiled it with
  the vivo platform policy (row 8).
- **2 do not exist** on this phone (rows 6 and 15), and **1 is not a gate**
  (row 17).

Blockers left, by class:

| Class | Count | Which |
|---|---|---|
| Certain: a file proves a stop | **0** | none |
| Probable: a file shows a missing half | **1** | row 16: `health` and `radio` have no client or no serving HAL; `health` is the one that can hold `system_server` |
| Unknown: the files cannot decide | **3** | row 8 (policy compile), row 10 (boot trio), and the presence of `hwservicemanager` on the system |

Chance to reach the home screen with this vendor, from the HAL count alone:
**40 to 50 %** (`docs/VENDOR-GAPS.md` section 10.3). That number is a reading
of files, not a measurement on a phone.

### 11.5 What to read first on a loop

1. `Unable to open SELinux policy`, `secilc` errors: row 8. The mapping file is
   there; the compile is what fails.
2. `Failed to mount`, `Invalid argument`: rows 3, 4 and 10.
3. `CANNOT LINK EXECUTABLE` on `/vendor/bin/hw/*`: row 13, then the
   `hwservicemanager` question of section 11.3.
4. `Waiting for service`, `is not declared in the VINTF manifest`: section 11.3.

### 11.6 What this table does not prove

- No phone was flashed, so no start was seen. A green row is a read file, not a
  working phone.
- The vivo system image was not opened for this section: the values come from
  the build reports and from the measurements already written in
  `docs/BOOT-PATCHES.md`, `docs/VENDOR-INIT.md`, `docs/VNDK-APEX.md` and
  `docs/VENDOR-GAPS.md`.
- `secilc` compiling the policy, and `libfs_mgr` mounting `super` under the vivo
  `init`, are the two steps a phone decides first.

## 12. The SELinux policy: what compiles, and what does not

Status: 14 December 2026. English section. No phone was flashed, and the pinned
`boot.img` was not touched.

`init` loads one policy before any Android process starts. If the policy does
not build, the phone stops on `Unable to open SELinux policy`
(`system/core/init/selinux.cpp:424`, cited by `hw/sepolicy/precompiled.sh`),
before `logcat` exists.

### 12.1 The sources, and which of them are in hand

| File | Partition | Size | Here | Real copy lives in |
|---|---|---|---|---|
| `plat_sepolicy.cil` | `system` | not measured | **no** | the vivo `system.img`, 7 313 661 952 bytes |
| `mapping/30.0.cil` | `system` | 123 876 bytes | **yes** (`hw/sepolicy/mapping/30.0.cil.b64`) | taken from the `y2s` reference image |
| `mapping/30.0.compat.cil` | `system` | 2 759 bytes | **yes** | same source |
| `system_ext_sepolicy.cil` | `system_ext` | not measured | **no** | `system_ext.img`, 357 175 296 bytes |
| `product_sepolicy.cil` | `product` | not measured | **no** | `product.img`, 587 452 416 bytes |
| `vendor_sepolicy.cil` | `vendor` | not measured | **no**: a 584-byte fixture only | the factory `vendor.img`, 1 072 431 104 bytes |
| `plat_pub_versioned.cil` | `vendor` | not measured | **no** | same image (594 560 bytes in the Lineage image) |
| `precompiled_sepolicy` | `vendor` | not measured | **no** | same image: the Android 11 binary policy |

Measured here on 14 December 2026: `30.0.cil` decompresses to 123 876 bytes,
sha256 `006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd`,
2 214 lines, 80 `(type …)` declarations, 1 084 `expandtypeattribute`
statements. `30.0.compat.cil` has 35 lines.

### 12.2 The compiler used, and its ceiling

Debian `secilc` **3.4-1** (`deb.debian.org/debian/pool/main/s/secilc/`). It is
the CIL compiler that AOSP builds from `external/selinux`. What matters is the
policy version it can write, and that was measured:

```
-c 33   accepted
-c 34   Policy version must be between 15 and 33
-c 37   Policy version must be between 15 and 33
```

So the range is **15 to 33**. Android 13 asks for 33: enough for that target.
The vivo platform is Android 17, and `init` runs the system's own
`/system/bin/secilc`, so a policy built here could not become the phone's
precompiled policy even with complete inputs.

### 12.3 The four runs, and their exact output

| Run | Command | Exit | First line of `stderr` |
|---|---|---|---|
| A | `secilc -c 33 -o a.bin 30.0.cil` | 254 | `Failed to resolve expandtypeattribute statement at 30.0.cil:83` |
| B | `secilc -c 33 -o b.bin 30.0.cil 30.0.compat.cil vendor_sepolicy.cil` | 254 | same line as A |
| C | `secilc -c 33 -o c.bin vendor_sepolicy.cil` (the fixture) | 254 | `Failed to resolve typeattributeset statement at vendor_sepolicy.cil:7` |
| D | `secilc -c 30 -o d.bin vendor_sepolicy.cil` | 254 | same line as C |

Each run also prints `Failed to resolve AST` and `Failed to compile cildb: -2`,
and writes no output file.

### 12.4 What the errors are, and are not

**Not a policy version mismatch.** Run D repeats run C with `-c 30` and gives
the same text. Runs A and B accept `-c 33` without a word about the version. No
line of any run names `policyvers`.

**Missing definitions, in two places.**

- `30.0.cil:83` is `(expandtypeattribute (DockObserver_service_30_0) true)`.
  That type is declared in `plat_pub_versioned.cil`, on the vendor side, which
  is absent.
- `vendor_sepolicy.cil:7` is `(typeattributeset domain (hal_audio_default))`.
  The `domain` attribute comes from the platform policy.

**The mapping is an overlay.** It declares 80 platform types and adjusts 1 084
attributes, then expects the platform policy and the versioned public CIL to
exist. Alone it is not a policy, and no command turns it into one.

### 12.5 The verdict

**The policy does not compile from the sources available here.** No
`precompiled_sepolicy` was produced, so its size, sha256, policy version and
rules per class **do not exist**. None is invented.

What is missing, in the order the compile needs it:

1. `plat_sepolicy.cil` (vivo platform policy), system partition.
2. `system_ext_sepolicy.cil`, system_ext partition.
3. `product_sepolicy.cil`, product partition.
4. `vendor_sepolicy.cil` and `plat_pub_versioned.cil` (factory `x1s` vendor),
   vendor partition.
5. A `secilc` that writes the policy version the vivo `init` asks for.

None of the five is downloadable: the system image is 7.3 GB and unpublished,
and the release that holds the vendor image has no asset on the active account.

### 12.6 The option kept: compile on the phone, not here

`init` already compiles when it finds no usable `precompiled_sepolicy`
(`selinux.cpp:250`, then `:263`). On the phone every input exists, because they
come from the partitions. The only missing file is
`system/etc/selinux/mapping/30.0.cil`, and this repository ships it and
`ci/build16.sh` refuses to build without it.

The factory vendor carries a policy built for its own Android 11 system; its
hash sidecars cannot match the vivo hashes, so `init` rejects it and compiles.
Make that path explicit:

```sh
sh hw/sepolicy/precompiled.sh --check  --tree work/vivo/root   # read only
sh hw/sepolicy/precompiled.sh --apply  --tree work/vivo/root   # move the rejected file aside
sh hw/sepolicy/precompiled.sh --revert --tree work/vivo/root   # put it back
```

`--apply` moves a hash-rejected file to `.sepolicy-precompiled-backup/`. It
disables nothing: the policy is still loaded, and still enforced.

Expected result, and its limit: this shape compiled once already. The `y2s`
reference, an Android 17 system with an Android 11 vendor, produced a policy of
1 534 334 bytes, and 1 553 746 bytes with `30.0.compat.cil`
(`hw/sepolicy/mapping/README.md`). `PD2609` is not `y2s`: a reason to expect
success, not a proof.

### 12.7 Why permissive is not the answer to this failure

- `androidboot.selinux=permissive` does not skip the compile. The mode applies
  after a policy is loaded; when the load fails, `init` stops at `:424`.
- It would need a new `boot.img`. The pin carries
  `androidboot.hardware=exynos990 loop.max_part=7` and no SELinux flag. This
  work does not touch the pinned image.
- `hw/sepolicy/02-vendor-permissive.sh` writes `(typepermissive …)` for vendor
  domains *inside* a loaded policy. That is for chasing refusals after a first
  boot, never for a policy that fails to load. While it is applied, a refusal
  leaves no blocking trace, so it is temporary and `--revert` comes before any
  claim that a function works.

### 12.8 What would close this for good

1. Extract `etc/selinux/plat_sepolicy.cil`, the `system_ext` and the `product`
   policy text from the vivo `system.img`.
2. Extract `vendor_sepolicy.cil` and `plat_pub_versioned.cil` from the factory
   `vendor.img`.
3. Run the four commands of 12.3 with a `secilc` that reaches the vivo policy
   version, then record size, sha256, version and rules per class.
4. Compare the recomputed hash with the platform's
   `plat_sepolicy_and_mapping.sha256`, the way `precompiled.sh` does.

### 12.9 What this section does not prove

- The compile on the phone never ran here: no policy of this ROM exists, in any
  size.
- 1 534 334 bytes is the `y2s` result, on another device.
- 33 is the ceiling of the compiler used here, not what the vivo system asks
  for.

## 13. The compile on the phone: the files, the hashes, the failure

Status: 14 December 2026. English section. Every size and hash below was read
in an image, not guessed. No phone was flashed.

Section 12 showed that the policy cannot be built here. This section tests the
other path: `init` builds it on the phone. Two questions decide it. Are the
input files in the five images? And will `init` really skip the factory
precompiled policy?

### 13.1 What `init` compares, and what it compiles

The vendor declares its policy version in `/vendor/etc/selinux/plat_policy_vers.txt`
(`GetVendorMappingVersion()`, `system/core/init/selinux.cpp`). For the factory
`x1s` this file holds `30.0`. The compile then passes these files to `secilc`:

```
/system/etc/selinux/plat_sepolicy.cil
/system/etc/selinux/mapping/30.0.cil
/system/etc/selinux/mapping/30.0.compat.cil        if it exists
/system_ext/etc/selinux/system_ext_sepolicy.cil
/system_ext/etc/selinux/mapping/30.0.cil          if init finds it
/product/etc/selinux/product_sepolicy.cil
/vendor/etc/selinux/plat_pub_versioned.cil
/vendor/etc/selinux/vendor_sepolicy.cil
/odm/etc/selinux/odm_sepolicy.cil                  if it exists
```

Before that, it looks for a precompiled policy, `/odm` first, then `/vendor`,
and keeps it only when the hashes match. A hash is
`sha256(<part>_sepolicy.cil + <part>/mapping/<vers>.cil)`, computed at build
time and stored in `<part>_sepolicy_and_mapping.sha256`.

### 13.2 The list, file by file, in our five images

Sizes and hashes come from the vivo OTA image `17.0.14.9.W10.V000L1`
(`system.img` 9 803 005 952 bytes) and from the factory `vendor.img`
(1 072 431 104 bytes, sha256 `1c08aef3…`) and `odm.img` (540 672 bytes,
sha256 `3036ebe2…`) of `base-v1.0.0`. Measured in `docs/STOCK-VENDOR-X1S.md`
sections 1 and 2, and `docs/SEPOLICY-PROBE.md` section 1.

| File `init` passes | Image | State | Size | SHA256 |
|---|---|---|---|---|
| `system/etc/selinux/plat_sepolicy.cil` | system | **present** | 3 306 141 | `6192f5c5d84fda70…4dcbd` |
| `system/etc/selinux/mapping/30.0.cil` | system | **absent from vivo**, put there by the build | 123 876 | `006abf977df3…58fd` |
| `system/etc/selinux/mapping/30.0.compat.cil` | system | **absent from vivo**, put there by the build | 2 759 | `b4801a3a99cf…0b77` |
| `system/etc/selinux/plat_sepolicy_genfs_30.0.cil` | system | **absent** (vivo has `202504`, `202604`, `202704`) | — | — |
| `system_ext/etc/selinux/system_ext_sepolicy.cil` | system_ext | **present** | 923 920 | not measured |
| `system_ext/etc/selinux/mapping/30.0.cil` | system_ext | **absent** (vivo has `202404`, `202504`, `202604`) | — | — |
| `product/etc/selinux/product_sepolicy.cil` | product | **present, empty** (1 byte) | 1 | — |
| `product/etc/selinux/mapping/30.0.cil` | product | **absent** (vivo has `202604`, 1 byte) | — | — |
| `vendor/etc/selinux/plat_pub_versioned.cil` | vendor | **present** | 954 205 | `949fc934…` |
| `vendor/etc/selinux/vendor_sepolicy.cil` | vendor | **present** | 1 470 342 | `2575ead5…` |
| `vendor/etc/selinux/plat_sepolicy_vers.txt` | vendor | **present**, holds `30.0` | 7 | `166983be…` |
| `odm/etc/selinux/odm_sepolicy.cil` | odm | **absent** | — | — |
| `system/bin/secilc` | system | **present** | 403 848 | not measured |

The vendor image holds 13 files in `etc/selinux`, 2 904 927 bytes, and **no**
`precompiled_sepolicy`, **no** `.sha256` file and **no** `mapping/` directory.
The `odm` holds one policy and three sidecars, and no `odm_sepolicy.cil`.

The four files the build adds are the mapping pair of `hw/sepolicy/mapping/`,
placed in `/system/etc/selinux/mapping/` by `hw/sepolicy/install-mapping.sh` and
refused by `ci/build16.sh` when absent.

A caveat on the sizes: they were read on the OTA image, and the build's
`system.img` is 7 313 661 952 bytes because apps are removed. `etc/selinux` is
not touched by that trim, but nobody re-read `plat_sepolicy.cil` inside the
packed image.

### 13.3 The rejection of the factory precompiled policy, proven

`odm/etc/selinux/precompiled_sepolicy` is 994 310 bytes, sha256 `d39d98c3…`.
Its three sidecars were written by the Android 11 build of this `odm`. `init`
compares them with the files the vivo platform carries:

| Part | Value next to the precompiled policy | Value of the vivo system | Same? |
|---|---|---|---|
| `plat` | `ce604792a5d11583…b0e74078` | `0756670a58b2a62b…5dddc29f` | **no** |
| `system_ext` | `91879628b93e72ae…7fd1fe779d` | `962eb95a6750c6b2…1b97d7980a` | **no** |
| `product` | `e3b0c44298fc1c14…51b7852b855` (sha256 of nothing) | the system has no product hash file | **no** |

Three differences, and the third one is not even a comparison: `init` returns
an error when a sidecar exists and its system counterpart does not. It then
prints the difference and compiles (`selinux.cpp:180`, then `:263`).

The `vendor` has no precompiled policy at all, so there is no second candidate
to match. **The compile is not a hope: nothing else can happen.**

The limits of this proof, stated plainly: the values are the ones measured in
the images, and the vivo hash `0756670a…` was written by the vivo build over
its own `plat_sepolicy.cil` plus its `mapping/202604.cil` — a mapping our
vendor does not ask for. Even if a comparison were possible, the version is
not the same, so the pair cannot match by construction.

### 13.4 The one gap this section found: `system_ext/mapping/30.0.cil`

The vivo `system_ext` carries `mapping/202404.cil`, `202504.cil` and
`202604.cil`, and no `30.0.cil`. The build ships `30.0.cil` for `/system`
only. So `init` will hand `secilc` a `system_ext` policy written against a
2026 platform, without the 30.0 mapping that would rename its types.

What happens then is **not measured**: either `secilc` accepts it (the
`system_ext` policy may only use types that never changed), or it stops on an
unknown type, and the boot stops at 13.6. The same file exists in the `y2s`
reference image, next to the `30.0.cil` already in this repository; extracting
it is the direct fix, and it is not done here.

A related, smaller item: the `product` policy of vivo is a single newline, so
its missing mapping cannot matter.

### 13.5 What `hw/sepolicy/precompiled.sh --apply` moves, exactly

The tool reads the tree, takes the candidates in the order of `init` (`odm`,
then `vendor`), and for each candidate compares the three sidecars. When a
comparison fails, it moves these files:

```
<tree>/odm/etc/selinux/precompiled_sepolicy
<tree>/odm/etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256
<tree>/odm/etc/selinux/precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256
<tree>/odm/etc/selinux/precompiled_sepolicy.product_sepolicy_and_mapping.sha256
```

to `<tree>/.sepolicy-precompiled-backup/odm/`, and prints one `INIT:` line. In
our tree that is four files; nothing comes from `vendor`, which has none.
`--check` writes nothing; `--apply` is idempotent; `--revert` moves the files
back from the backup directory and removes it when empty. The tool refuses to
touch a candidate whose hashes match, so it cannot drop a policy `init` would
have kept. It disables nothing: the compile still happens, and the policy is
still enforced.

Running it is optional here, because the hashes already reject the file. Its
value is that the `INIT:` line says which path the phone will take.

### 13.6 If the compile fails on the phone

Order of events, from `system/core/init/selinux.cpp`:

1. `init` finds the `/odm` policy, prints the hash difference.
2. It prints `Compiling SELinux policy` (`:263`).
3. A file is missing, or `secilc` refuses the CIL. `secilc` writes its own line,
   with the file and the line number.
4. `init` prints `Unable to open SELinux policy` and stops (`LOG(FATAL)`, `:424`).

On the screen: the boot logo stays, the animation never starts, and no Android
log exists. On some units the phone restarts after the bootloader watchdog.
Nothing on the screen tells the cause apart from a mount failure or a kernel
stop; `last_kmsg` or `pstore` holds the two lines above, and that is what
`tools/boot-diag/twrp-collect.sh` copies first.

A refusal that looks similar but is not: `avc: denied` lines mean the policy
**did** load. Those come later, after `logcat` exists.

### 13.7 `hwservicemanager`: present

Read in the vivo system: `system_ext/bin/hwservicemanager`, **136 760 bytes**,
entire file (`docs/VENDOR-GAPS.md`, section 0). So the HIDL service manager of
this system exists, and the 49 HIDL HALs of the vendor have a place to
register. This closes the third unknown of section 11.4 for the binary.

What stays open: the presence of `libhidlbase` and `libhwbinder` in
`/system/lib64`. Only the 1 256 names of that directory were listed, not the
files. If the two libraries are absent, a HAL fails at link time with
`CANNOT LINK EXECUTABLE`, and that is visible in `logcat`, not before it.

### 13.8 What this section does not prove

- The compile on the phone never ran: the `system_ext` mapping of 13.4 is
  absent, and its effect is unmeasured.
- The reference compile that succeeded (`docs/SEPOLICY-PROBE.md` section 2,
  1 139 690 bytes) used the LineageOS vendor and `mapping/202604.cil`. It
  proves that a vivo platform accepts an Android 11 vendor policy; it does not
  exercise our `30.0` path.
- No start was seen, so 13.6 describes what the source code will print, not
  what a phone printed.

## 14. The `system_ext` mapping, and the two HIDL libraries

Status: 14 December 2026. English section. No phone was flashed, `boot.img`
and the zip were not touched, and `super.img` was not rebuilt.

Section 13.4 left one gap: the vivo `system_ext` has no `mapping/30.0.cil`.
This section tried to close it, and it reports what the source actually holds.

### 14.1 The result in four lines

1. The `y2s` package **has no `system_ext` image**. It holds four images only:
   `boot`, `vendor`, `system`, plus apps. So `system_ext/mapping/30.0.cil`
   cannot be taken from it.
2. The build places no `system_ext` mapping today, and no script expects one:
   `install-mapping.sh` writes `system/etc/selinux/mapping/` only, and
   `ci/build16.sh` gates that one file only.
3. The statement in section 13.4 that this file exists in the `y2s` reference
   was wrong. It is corrected here.
4. Nothing was added to the build. A policy file is not invented.

### 14.2 The package, read without downloading it

The reference is
`OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip`, served at
`pixeldrain.com/api/file/Ue82KWZf`, 5 920 663 078 bytes, ZIP64, 98 entries.
The end-of-central-directory and the central directory were read by HTTP
`Range` requests; four requests, no full download.

The four image members, as the directory lists them (method `0`, stored):

| Member | Compressed | Uncompressed | Offset |
|---|---:|---:|---:|
| `images/boot.img` | 61 865 984 | 61 865 984 | 65 |
| `images/vendor.img.gz` | 909 534 871 | 909 534 871 | 61 866 122 |
| `images/system.img.gz` | 4 486 410 610 | 4 486 410 610 | 97 140 071 |
| `extras/apks/…`, `extras/libs/…`, `META-INF/…` | the other 94 entries | — | — |

There is no `images/system_ext.img.gz`, no `images/product.img.gz`, no
`super.img`, and no member whose name contains `system_ext`. The search covered
all 98 entries, by name.

### 14.3 Where such a file would have to go, and what it would rebuild

The path `init` builds comes from the vendor's declared version: with
`plat_sepolicy_vers.txt` = `30.0`, the system-side files it reads are

```
/system/etc/selinux/mapping/30.0.cil
/system_ext/etc/selinux/mapping/30.0.cil     if the build creates it
```

Inside the build tree, that is `$T/system_ext/etc/selinux/mapping/30.0.cil`
(the vivo tree is nested: `$T/system_ext/system_ext/...` when the inner folder
exists, which `ci/build16.sh` already handles for the flat tree).
`hw/sepolicy/install-mapping.sh` carries its destination in one variable,
`REL="system/etc/selinux/mapping"`, and copies the same two source files. A
second destination would need a second `REL`, or a small loop over the two
partitions. That is a two-line change, and it is **not** applied, because the
bytes do not exist here.

What a real file would force:

- `system_ext.img` rebuilt (it carries the file, and its file contexts).
- `super.img` rebuilt, because `system_ext` is one of its logical partitions.
- The `odm` precompiled policy stays rejected either way: its `system_ext` hash
  was computed by the Android 11 build and cannot match a vivo platform.

None of that was done, and none of it is needed while the file is absent.

### 14.4 Why the risk may be small, and why it is still unknown

The `system_ext` policy of the vivo system is built together with the platform
policy, at the same version (`202604`). A mapping file describes how types of
*older* interface versions map onto the current ones. A same-version
`system_ext` policy normally compiles against its own platform without one.

The mapping matters when the *vendor* asks for an older interface, and here the
vendor asks for 30.0. Whether `secilc` then needs `system_ext`'s 30.0 names to
resolve the combination is exactly what nobody has measured.

So the status of section 13.4 does not change: **unknown**, with a reason to
think it is harmless and no proof either way. What would settle it in one
command, on a machine that holds the images:

```sh
fsck.erofs --extract=se work/vivo/system_ext.img --path=/etc/selinux/mapping
ls -l se/etc/selinux/mapping
```

If `30.0.cil` appears there, it is already in the image and the build needs
nothing. If it does not, the file must come from an image that has a
`system_ext` partition built for an Android 11 vendor — not from this package.

### 14.5 `libhidlbase.so` and `libhwbinder.so`: not measured

I cannot answer this one with the files in hand, and I will not write sizes I
did not read.

What is known: the vivo `/system/lib64` holds 1 256 entries, and that listing
was read once (`docs/VENDOR-GAPS.md`, section 0: "listing seul, fichiers non
lus"). The listing itself is not stored in this repository, and the two
libraries are not named anywhere in it.

What would answer it, on a machine that holds the vivo `system.img`:

```sh
fsck.erofs --extract=l64 work/vivo/system.img --path=/system/lib64
ls -l l64/libhidlbase.so l64/libhwbinder.so
sha256sum l64/libhidlbase.so l64/libhwbinder.so
```

The same two commands on `system_ext.img` with `/system_ext/lib64` would cover
the second location. `libvintf.so` and `libselinux.so` were left alone on
purpose: `init` links `libselinux` (row 8 of section 11.2 depends on that
binary starting at all), and `libvintf` is not on the boot path
(`docs/VENDOR-GAPS.md`, section 6). Neither is a doubt worth opening here.

What the absence of the two libraries would break, if they are absent:

- `hwservicemanager` is present (`system_ext/bin/hwservicemanager`,
  136 760 bytes) and links `libhidlbase` and `libhwbinder`. Without them it does
  not start, and the phone reports `CANNOT LINK EXECUTABLE` at the first
  service start, after `logcat` exists.
- Every one of the 49 HIDL HALs of the vendor needs those two libraries, both in
  its own binary and through `hwservicemanager`. No service would register, and
  the screen would stay black even with a correct first stage.

That is the same failure this project expects from a missing VNDK 30, and the
same sentence appears in `logcat`. It is the reason this item stays on the list
of open points, not a reason to guess an answer.

### 14.6 The correction to section 13.4

Section 13.4 said that the file "exists in the `y2s` reference image, next to
the `30.0.cil` already in this repository". That sentence is false: the
package has no `system_ext` image. The `30.0.cil` in
the repository came from `/system/etc/selinux/mapping/` of the `system` image,
which is a different partition. Section 13.4 keeps its conclusion (the file is
absent in our images) and loses its suggested source.

### 14.7 What this section does not prove

- No `system_ext` mapping was added, so the boot compile is as unproven as it
  was after section 13.
- The absence of the two libraries is not proven either; only the absence of a
  measurement.
- The package listing proves what the package holds, not what a device built
  from it runs: a `system_ext` partition can exist on a phone even when the ROM
  zip does not ship one.

## 15. Reading the images from here: what blocked it, and the exact method

Status: 14 December 2026. English section. No phone was flashed, `boot.img` and
the zip were not touched, and nothing was downloaded in full.

The question of section 14 stays open: are `libhidlbase.so` and `libhwbinder.so`
in `/system/lib64` of the vivo system, and is any `.cil` under
`/system_ext/etc/selinux/mapping/`? This section records four ways to answer it
and why each one stopped on this machine.

### 15.1 What I tried

| Source | What it holds | Why it cannot answer |
|---|---|---|
| `y2s` reference zip (5 920 663 078 bytes) | `boot`, `vendor`, `system` only | no `system_ext` image at all, 98 entries read |
| vivo OTA `20260919214152e4ba49adf9db36886a6d44311a581940.zip` | 42 partitions | **incremental** payload: the data are diffs, not blocks |
| release `v3` zip (9 436 060 681 bytes, on gofile) | `super.img` with the five partitions | 9.4 GB against 9.2 GB of free disk, and gofile gives no stable range API |
| CI artefacts of run 49381186919 | `reports/` and `verify-run`, 41 751 bytes | the build failed before packing; no image is kept |

### 15.2 The vivo OTA, read by ranges, and why it stopped

Header read at offset 61 of the zip (`payload.bin` is stored, 12 971 539 606
bytes). update\_engine header, big-endian: `CrAU`, version 2, manifest
36 153 bytes, signature 267 bytes. The manifest starts at 85 and the data blob
at 36 238. It names 42 partitions, among them:

| Partition | Size (bytes) | Operations |
|---|---:|---:|
| `system` | 9 803 005 952 | 293 |
| `system_ext` | 357 175 296 | 11 |
| `product` | 398 643 200 | 12 |

Then the operation types settle it: `system` has **289 operations of type 14
(`BROTLI_BSDIFF`) and 4 of type 0 (`REPLACE`)**, `system_ext` has **11 of type
14**, `product` **12 of type 14**. Type 14 is a binary diff against the
previous build of the same partition. Without that previous build, the bytes of
`system_ext` and of `system` cannot be produced from this file, at any offset.

That is the trap: `system_ext` is 357 MB and looks downloadable, and it is not
reconstructible.

### 15.3 The method that does work, on a machine that has the images

Either file is enough: `super.img` (9 382 658 048 bytes) or the five images.

From `super.img`, the liblp table is at offset 4096, and the dynamic partitions
follow at their own offsets. The simplest tool is `lpunpack`:

```sh
unzip -p OriginOS7-S20.zip super.img > super.img      # 9.38 GB free disk
lpunpack --partition=system super.img out/            # writes out/system.img
lpunpack --partition=system_ext super.img out/

# 1. prove the read: EROFS magic 0xE0F5E1E2 at offset 1024
python3 -c "import sys;d=open('out/system.img','rb').read(4096);print(d[1024:1028].hex())"

e2fsck -n out/system.img 2>/dev/null || true
fsck.erofs -s out/system.img          # exit 0 and a summary means the tree is sound

# 2. the five libraries of /system/lib64
fsck.erofs --extract=l64 out/system.img --path=/system/lib64
ls -l l64/libhidlbase.so l64/libhwbinder.so l64/libbase.so l64/libcutils.so l64/libutils.so
sha256sum l64/libhidlbase.so l64/libhwbinder.so l64/libbase.so l64/libcutils.so l64/libutils.so

# 3. the system_ext mapping directory
fsck.erofs --extract=se out/system_ext.img --path=/etc/selinux/mapping
ls -l se/etc/selinux/mapping
```

Three controls, in this order, so that a wrong image cannot pass for an answer:

1. `fsck.erofs -s` returns 0: the image is a whole EROFS, not a truncated range.
2. The sha256 of each extracted file is then a fact about *this* image, and
   nothing else.
3. For the system image, the size must be 7 258 865 664 bytes if it comes from
the `super` table, or 7 313 661 952 if it is the file the build wrote. A
different number means the wrong partition or a wrong offset.

On a machine that holds `system.img` alone, without `lpunpack`:

```sh
fsck.erofs --extract=l64 system.img --path=/system/lib64
```

is enough, because that path is inside the image.

### 15.4 What stays open, and what would close it

- `libhidlbase.so`, `libhwbinder.so`, `libbase.so`, `libcutils.so` and
  `libutils.so`: **not measured**. The three commands of 15.3 give size and
  sha256 for each.
- `system_ext/etc/selinux/mapping/*.cil`: **not measured**. The listing of that
  directory is one command, and it answers section 13.4 with yes or no.
- A partial answer exists for one file of the set: `plat_sepolicy.cil` was read
  in that system image, 3 306 141 bytes, sha256 `6192f5c5…`, so the payload of
  the earlier method did carry real system bytes. Nothing about `lib64` follows
  from that.

### 15.5 What not to conclude

- Absence of a measurement is not absence of a file. Nothing here says the two
  libraries are missing; nothing says they are present.
- The `system_ext` mapping gap of section 13.4 is still a gap, not a defect
  proven: the directory has never been listed.


## 16. One script that answers the two questions, on a PC that has the images

Section 15 showed that neither open question can be closed on a machine that
holds no image. This section adds the tool that closes them on a machine that
does: `tools/device/read-images.sh`. It is written for the owner of the phone,
not for a developer: one command, one table, one verdict.

### 16.1 What it does

```sh
sh tools/device/read-images.sh OriginOS7-S20.zip     # or a super.img
```

| Step | What happens |
|---|---|
| 1 | checks `python3`, `sha256sum`, `fsck.erofs`, `unzip`, and names the package of each missing one |
| 2 | takes `super.img` out of the zip, or uses the file given; takes `vendor.img` and `odm.img` too when the zip holds them |
| 3 | reads the liblp geometry at byte 4096, then the metadata header, and prints the byte range of every partition |
| 4 | copies the `system` (7 258 865 664 bytes), `system_ext` (357 175 296 bytes) and `vendor` (1 072 431 104 bytes) ranges out of `super.img`, or takes the vendor from a standalone `vendor.img` |
| 5 | refuses the copy if `fsck.erofs` rejects it, so a wrong offset cannot pass |
| 6 | extracts each tree with `fsck.erofs --extract`, or mounts it read-only with `mount -o loop,ro,offset=` when `erofs-utils` is absent |
| 7 | prints path, size and sha256 for the five libraries in `/system/lib64`, the two in `/system_ext/lib64`, every `.cil` of `/system_ext/etc/selinux/mapping/`, the health jar of `/system/framework`, the vendor health service and its `.rc`, `rild` and `libsec-ril.so` |
| 8 | prints a verdict per question: how many of the five are present, whether `30.0.cil` is there, both sides of health, and the radio |

Exit codes: 0 answered, 1 the input could not be read, 2 a required tool is
missing. It never writes to a phone and never changes the input file.

Disk: about 8 GB free for the copy of `system`; the copy is deleted afterwards
unless `--keep` is given. When the input is a zip, `super.img` stays in the
work directory (9.38 GB), so a 20 GB machine is comfortable and a 12 GB one is
not. `--no-vendor` skips the vendor; 16.7 lists the rows it adds.

### 16.2 The parsing it reuses

The liblp parser is the one of `tools/preflight/preflight.py`, validated
against the real image (Z05, Z06, Z07): geometry magic `gDla` at 4096, struct
size 52, sha256 over the struct with bytes 8..40 zeroed, then
`metadata_max_size`, `metadata_slot_count` and `logical_block_size`. The
metadata header `0PLA` is searched from 4100 upward, its header checksum and
its table checksum are verified, and each extent is read as
`u64 num_sectors, u32 target_type, u64 target_data, u32 target_source` — 24
bytes packed, `target_data` at 12, in 512-byte sectors. A partition start is
`target_data * 512`, the same rule that broke in preflight when the field was
read at the wrong offset.

### 16.3 The version trap, and a correction to 15.3

`erofs-utils` 1.7.1, the version in Ubuntu 24.04, has **no `-s` and no
`--path`** option: `fsck.erofs -s` answers `invalid option -- 's'`, and
`--path=/...` answers `unrecognized option`. It checks and extracts a whole
tree with `fsck.erofs IMAGE` and `fsck.erofs --extract=DIR IMAGE`.

The commands of 15.3 use both options, so they need `erofs-utils` 1.8 or
later (Debian trixie, or a build from source). On 1.7.1, use the script, or
replace them with a full extraction:

```sh
fsck.erofs out/system.img                     # soundness, exit 0 when sound
fsck.erofs --extract=tree out/system.img      # whole tree, then ls tree/system/lib64
```

The script uses neither option, so it runs on 1.7.1 and on 1.8.

### 16.4 What was tested, and how

`tools/device/selftest-read-images.sh` builds its own ROMs and runs the script
on them. Each fixture is a synthetic `super.img` (geometry, metadata header,
two partitions at 8 MiB and 16 MiB, correct checksums) holding two real EROFS
images made by `mkfs.erofs`, inside a real zip with the entry name `super.img`.

| Case | Input | Result |
|---|---|---|
| full | zip with the five libraries, the two system_ext ones and `30.0.cil` | 8 checks pass: exit 0, sha256 printed, both partitions read, mapping listed, verdict positive |
| empty | `super.img` with no library and no `.cil` | 4 checks pass: exit 0, five `ABSENT` rows, `0 of 5 present`, mapping absent |
| junk | a text file | exit 1, `not a liblp image` |
| no tools | the same zip, `PATH=/nonexistent` | exit 2, the missing tool is named |

**17 checks, all pass** on 14 December 2026, with `erofs-utils` 1.7.1 and
python 3.12.3. The extension of 16.7 takes the same selftest to thirty checks,
all passing.

What the selftest does not cover:

- a real vivo or Samsung `super.img`: the fixture table is synthetic, so a
  difference between it and a liblp written by `lpmake` 10.x would only show on
  the first real run;
- the 7.26 GB copy and the time it takes on a normal disk;
- the loop-mount path: it needs `erofs-utils` absent and root present, which
  the selftest cannot arrange;
- a `system_ext` with no `/etc/selinux/mapping` directory at all: the empty
  fixture keeps the directory and no file, and the script answers `30.0.cil is
  ABSENT`, which is the useful answer, but the other branch is outside the
  selftest.

The first real run on the release `v3` zip is therefore the real test. If the
table prints `no liblp geometry magic at offset 4096 (found …)`, the file is not
`super.img`; if it prints `the copy is not a sound EROFS image`, the offset is
wrong, and the geometry values are worth reporting.

### 16.5 What to do with each verdict

| Verdict line | Meaning | Action |
|---|---|---|
| `the 5 HIDL libraries are all in /system/lib64.` | runtime complete | the black screen has another cause; continue with 12 |
| `N of 5 present, M absent: …` | the vendored HALs cannot link | add the missing files to `system/lib64` in the build, then re-run `ci/build16.sh` |
| `30.0.cil is present: nothing to add.` | 13.4 is closed | correct 13.4 and the install list |
| `30.0.cil is ABSENT` | the mapping is missing | run `hw/sepolicy/install-mapping.sh`, and make it install into `system_ext` |
| `system was not read: … UNKNOWN` | a tool, the disk or the offset blocked the read | read the line above, fix it, run again |

### 16.6 Files

| Path | Role |
|---|---|
| `tools/device/read-images.sh` | the reader, POSIX `sh`, no dependency beyond python3 and sha256sum |
| `tools/device/selftest-read-images.sh` | builds the fixtures and runs the checks above |
| `docs/READ-IMAGES.md` | the short page for the person who runs it |


### 16.7 Extension: the vendor, and the health and radio answers

The reader now answers the three questions of 17.6 from the files. It reads the
vendor too: the `vendor` partition of the `super` table, or a standalone
`vendor.img` in the zip, whichever is present. `--no-vendor` skips it, and
`--keep` keeps the copies.

New rows in its tables:

| Row | Where | What it decides |
|---|---|---|
| `/system/framework/*health*.jar` | `system` | the HIDL health client of 17.3 is in the framework |
| `/vendor/bin/hw/android.hardware.health@2.1-service*` | `vendor` | the service binary of the vendor |
| `/vendor/etc/init/android.hardware.health@2.1-service-samsung.rc` | `vendor` | the unit that starts it |
| `/vendor/bin/hw/rild`, `/vendor/bin/rild` | `vendor` | the radio binary |
| `/vendor/lib64/libsec-ril.so` | `vendor` | the Samsung RIL library `rild` loads |

New verdict lines, one per question:

- `health, system side`: `the HIDL client is there, so the 17.3 fallback exists`
  or `no *health*.jar, so only an AIDL IHealth would be found`.
- `health, vendor side`: `service and .rc are there`, `PARTIAL` when only one
  half is present, or `no 2.1 service and no .rc` with the consequence of 17.3.
- `radio`: `rild and libsec-ril.so are there`, `rild is there but libsec-ril.so
  is ABSENT`, or `no rild`.

The selftest grew to thirty checks over five cases: a zip with a `super` of
three partitions holding a real EROFS `vendor`, a bare `super.img`, a zip with
a standalone `vendor.img` and no `vendor` partition, a file that is not a
liblp image, and a run with no tools on `PATH`. All thirty pass with
`erofs-utils` 1.7.1.

What it still does not know: whether the vivo framework really ships
`android.hardware.health-V2.0-java` (a row of its table answers it), and whether
the factory vendor's unit starts on this kernel (only the phone answers).

## 17. `health` and `radio`: what the system asks for, what the vendor serves, and whether boot stops

State: 14 December 2026. This section settles the last probable blocker. It
cites the framework source by file and line, and it corrects row 16 of 11.2.

### 17.1 What the vivo system expects

The framework manifest of the vivo system declares **no** `health` and **no**
`radio` entry (`system/etc/vintf/manifest.xml`, 2 718 bytes, 13 `<hal>`, and
none of them these two). That is normal: a framework manifest lists what the
system **serves**. What it **requires** is in its compatibility matrix, and
`docs/REFERENCE-IMAGE.md` section 6 measured those files:

| File of the vivo system | `health` entries | `radio` entries |
|---|---:|---:|
| `system/etc/vintf/compatibility_matrix.202504.xml` | 1 | 9 |
| `system/etc/vintf/compatibility_matrix.202604.xml` | 1 | 10 |

The content of level 202604 is AOSP's, `hardware/interfaces/compatibility_matrices/compatibility_matrix.202604.xml`.
Read there, the entries are:

```xml
<hal format="aidl">
    <name>android.hardware.health</name>
    <version>3-4</version>
    <interface><name>IHealth</name><instance>default</instance></interface>
</hal>
<hal format="aidl">
    <name>android.hardware.health.storage</name>
    <version>1</version>
    <interface><name>IStorage</name><instance>default</instance></interface>
</hal>
```

and for the radio, ten entries, all `format="aidl"`: `radio.config`
`IRadioConfig/default` 3-4; `radio.data` `IRadioData`, `radio.messaging`
`IRadioMessaging`, `radio.modem` `IRadioModem`, `radio.network`
`IRadioNetwork`, `radio.sim` `IRadioSim`, `radio.voice` `IRadioVoice`, all 3-4
with `slot1`, `slot2`, `slot3`; `radio.sap` `ISap` 1 with the same three
instances; `radio.ims` `IRadioIms` 2-3 and `radio.ims.media` `IImsMedia` 2-3.

**Zero HIDL entry.** Level 202604 requires AIDL only, and that is the whole
difference with this vendor: `docs/VENDOR-LEVEL.md` section 4 counted 92 HAL in
that matrix, 0 HIDL. So the system asks for AIDL names that the vendor does not
have, and the vendor declares HIDL names that the matrix does not list.

That mismatch is a `checkvintf` matter, not a boot gate: row 17 of 11.2 stands
(`init` does not link `libvintf`, no `checkvintf` runs at boot). What decides
the boot is the **client code** in the framework, and that code accepts HIDL.

### 17.2 What the factory `x1s` vendor serves

| Item | Measurement | Source |
|---|---|---|
| `android.hardware.health` 2.0, HIDL, hwbinder | declared in `vendor/etc/vintf/manifest.xml` | `docs/VENDOR-LEVEL.md` section 2 |
| `android.hardware.health` fqname `@2.1::IHealth/default` | declared in `vendor/etc/vintf/manifest/android.hardware.health@2.1-samsung.xml`, with `vendor.samsung.hardware.health` 2.0 | `docs/VENDOR-LEVEL.md` section 3 |
| health service unit | `vendor/etc/init/android.hardware.health@2.1-service-samsung.rc` | `docs/VENDOR-INIT.md`, line 194 |
| `android.hardware.radio` 1.5, `IRadio/slot1` and `/slot2` | `vendor/etc/vintf/manifest/vendor.samsung.hardware.radio_manifest_2_30.xml` | `docs/VENDOR-LEVEL.md` section 3 |
| `android.hardware.radio` 1.2, `ISap/slot1`, `/slot2`; `radio.config` 1.1 | same fragment | same |
| radio binary | `vendor/bin/hw/rild` **present** in the LineageOS `x1s` vendor (253 452 288 bytes, sha256 `6c2103a1…`) | `docs/VENDOR-GAPS.md` section 5 |
| radio binary in **this build's** vendor | `vendor/bin/hw/rild` **present**, 16 192 B, sha256 `f8dfa08b12027e736afe00c3b4814933961662f586cda079c4517962e9772b9a`, `NEEDED` `libril_sem.so` | `vendor.img` of `OriginOS7-base-x1s.zip`, 1 072 431 104 B, sha256 `1c08aef3…`, extracted 2026-12-15 |

An earlier version of this table said that the factory vendor holds no `rild`,
quoting line C12 of `reports/preflight.txt`. **That was wrong.** The file is in
the image the zip carries, at `bin/hw/`, with the size and the hash above; the
preflight line is a stale reading of a tree that did not hold this image, and it
stays in `reports/` as what it is: a report, not a measurement. What the same
image shows around the radio:

| Piece | Present in the factory vendor |
|---|---|
| `bin/hw/rild` | 16 192 B, sha256 `f8dfa08b…772b9a`, `NEEDED` `libril_sem.so` |
| `lib64/libsec-ril.so` | 4 823 904 B, sha256 `0a5961a4…b9f802`; `vendor.sec.rild.libpath=/vendor/lib64/libsec-ril.so` |
| `bin/cbd` | 156 944 B |
| `bin/secril_config_svc` | 16 296 B |
| `etc/init/init.vendor.rilchip.rc` | `service ril-daemon /vendor/bin/hw/rild`, `class main`, `user radio`, `capabilities BLOCK_SUSPEND NET_ADMIN NET_RAW SYS_ADMIN CHOWN SYS_TIME`, socket `sap_uim_socket1`, three `onrestart` lines |
| `etc/selinux/vendor_file_contexts` | `/vendor/bin/hw/rild` → `rild_exec`; sockets `rild_socket`, `rild_debug_socket` |
| `etc/selinux/vendor_hwservice_contexts` | `vendor.samsung.hardware.radio::ISehRadio` and three neighbours → `hal_telephony_hwservice` |

So the daemon, its library, its two helper daemons, its init unit and its
SELinux labels are all in the image. That makes the radio **declared and
staged**; it does not make it work. No phone has started this ROM (17.6 says what
stays open), the framework side is the vivo one, and no file here shows a single
call or a single byte of mobile data.

### 17.3 Does a missing AIDL `health` keep `system_server` from starting?

No. The framework has a HIDL path, and it is used when the AIDL one fails. The
chain, read in `frameworks/base`, branch `main`:

| File | Line | What happens |
|---|---:|---|
| `services/core/java/com/android/server/BatteryService.java` | 485 | `onStart()` calls `registerHealthCallback()` |
| same | 516 | `registerHealthCallback()` begins |
| same | 520 | `mHealthServiceWrapper = HealthServiceWrapper.create(this::update)` |
| `.../health/HealthServiceWrapper.java` | 127 | tries `new HealthServiceWrapperAidl(...)` |
| `.../health/HealthServiceWrapperAidl.java` | 74-84 | `waitForDeclaredService` returns null, `NoSuchElementException` |
| `.../health/HealthServiceWrapper.java` | 128-132 | catches it, builds `HealthServiceWrapperHidl` instead |
| `.../health/HealthServiceWrapperHidl.java` | 49 | `INSTANCE_VENDOR = "default"` |
| same | 264-265 | `android.hardware.health.V2_0.IHealth.getService("default", true)` |
| same | 205-212 | throws `NoSuchElementException` only when no HIDL service answers |
| `services/java/com/android/server/SystemServiceManager.java` | 281-283 | wraps the exception in `RuntimeException("Failed to start service …")` |
| `services/java/com/android/server/SystemServer.java` | 1429 | `startService(BatteryService.class)`, inside `startCoreServices` |
| same | 975-987 | `startCoreServices` runs inside `try`; `catch (Throwable ex)` logs and **rethrows** |

Two outcomes, and only two:

1. A HIDL `android.hardware.health@2.1::IHealth/default` answers:
   `HealthServiceWrapper.create` succeeds on the second branch. `BatteryService`
   starts, `/sys/class/power_supply` is read through the HAL, the gauge shows.
   **No AIDL needed.**
2. No `IHealth` at all, AIDL or HIDL: `NoSuchElementException` leaves
   `onStart()`, `SystemServiceManager` wraps it, `SystemServer` rethrows it out
   of `run()`, the process dies, zygote starts it again. This is a boot loop,
   not a black-screen detail.

`BatteryService` also waits at most 1 000 ms for the first update
(`HEALTH_HAL_WAIT_MS`, line 133), so a slow service delays the boot by one
second, never more.

Row 16 of 11.2 said "no HIDL path, AIDL only". That is wrong for this
framework, and 17.3 replaces it: there **is** a HIDL path, at
`HealthServiceWrapper.java:131`.

The remaining unknown is not the code but the vivo build: the fallback needs
`android.hardware.health-V2.0-java` on the `system_server` classpath. The vivo
framework keeps the HIDL radio classes (`docs/TELEPHONIE.md` section 5 read
`V1_4`/`V1_5`/`V1_6` in its RIL), so a HIDL-carrying framework is likely, and
it is not measured. One command decides it on the device:
`ls /system/framework | grep health`.

### 17.4 The smallest correction, if the device says the service is absent

Measure first, then choose. On the phone, with the port booted enough for `adb`:

```sh
adb shell lshal | grep -E 'health|radio'      # is the service registered?
adb shell logcat -d | grep -iE 'health:|hwservicemanager' | head -40
```

| Result | Meaning | Correction |
|---|---|---|
| `@2.1::IHealth/default` listed | the HAL is there | nothing to write. Battery works; the cause of a black screen is elsewhere |
| nothing for health | the service did not start | read the `init` log for `android.hardware.health@2.1-service-samsung`, then fix that unit, not the framework |
| `E HealthService: cannot register callback` | neither AIDL nor HIDL answered | add the AIDL service below |

The AIDL service, when it is really needed, is AOSP's own
`hardware/interfaces/health/aidl/default` (`android.hardware.health-service.example`).
It is C++ source, it reads `/sys/class/power_supply/*` directly, and it needs
no binary that we do not have:

- binary: `system_ext/bin/hw/android.hardware.health-service.example`
- init: `system_ext/etc/init/android.hardware.health-service.example.rc`
  (`service vendor.health /system_ext/bin/hw/…`, `class hal`,
  `user system`, `group system`)
- VINTF: `system_ext/etc/vintf/manifest/android.hardware.health-service.example.xml`
  with `<hal format="aidl"><name>android.hardware.health</name>`
  `<version>1</version><interface><name>IHealth</name><instance>default</instance></interface>`
- SELinux: `hal_health` execute label on the binary, and
  `hal_health_service` as its service type
- images to rebuild: `system_ext` only, then `super`

The service would answer `IHealth/default` at version 1 where the matrix asks
3-4. The framework does not check the version on this path
(`waitForDeclaredService(IHealth.DESCRIPTOR + "/default")`), so the gauge works;
a hand-run `checkvintf` would still report the version. Cost: one binary of a
few hundred kilobytes in `system_ext`.

Do not start with this. With a vendor that declares `@2.1::IHealth/default` and
a framework that has the HIDL fallback, the cheapest correct answer is to make
the existing service start.

### 17.5 `radio`: calls and data, not the boot

Same reading, for the radio (`frameworks/opt/telephony`, branch `main`,
`src/java/com/android/internal/telephony/RIL.java`, 6 393 lines):

| Line | What happens |
|---|---|
| 728 | `android.hardware.radio.V1_6.IRadio.getService(name, true)` |
| 736 | on failure, `V1_5.IRadio.getService` |
| 745 | on failure, `V1_4.IRadio.getService` |
| 753-754 | all three failed: `riljLoge("IRadio <1.4 is no longer supported.")` and the proxy stays null |

Nothing is thrown. A null proxy disables the radio commands of that slot; the
phone object, the telephony stack and the boot continue. The AIDL per-function
services are only tried when the HAL version is at least 2.0 (lines 708-710),
so the HIDL 1.5 of this vendor is the path the framework takes.

Consequence with the current build: the vendor declares `IRadio/slot1` and
`/slot2`, and `bin/hw/rild` is in the image with its library, its `cbd` and
`secril_config_svc` helpers and its init unit (17.2). The HIDL 1.5 path of
`RIL.java:736` is therefore the one the framework would take, and the radio is
**not** short of the daemon it needs.

What stays unproved is everything after that: that `rild` starts under the vivo
policy and on this kernel, that `libsec-ril.so` finds its system libraries and
the modem firmware, that the service registers with the vivo
`hwservicemanager`, and that the vivo telephony stack drives a Samsung RIL at
all. Until a phone runs, "no call and no mobile data" is a possibility, not a
measurement, and no page may present it as one. Either way the radio needs no
proxy code and no system change: `docs/NETWORK.md` sections 3 and 4 give the
routes, and `RIL.java:736` already asks for 1.5.

### 17.6 What this section proves, and what it does not

Proved, by file and line: the framework accepts HIDL health, so an AIDL
`health` service is not required for the battery; only the total absence of
`IHealth` turns `BatteryService` into a fatal `system_server` error; a missing
radio HAL logs one line and costs calls and data, not the boot.

Not proved here: that the vivo framework carries
`android.hardware.health-V2.0-java`; that the factory vendor's health unit
starts on this kernel; and, for the radio, that the `rild` present in the image
(16 192 B, 17.2) starts, registers and reaches the modem. The first two are
settled by the three commands of 17.4; the radio is settled by the first row of
17.5 once a phone runs.


## 18. When the start fails: capture the cause, then put the boot back

Section 12 to 17 list what can stop the start. This section adds the two tools
that act when it does, and the orders they follow. Both are read-only except
one: `boot-restore.sh` writes `boot`, and `dtbo` only when asked.

### 18.1 `first-boot-capture.sh`: everything that explains a failed start

```sh
sh tools/device/first-boot-capture.sh            # phone in TWRP, adb up
sh tools/device/first-boot-capture.sh --out /tmp/loop2 --serial R58M
```

What it reads, and writes into one directory:

| Item | Source | Why it is read |
|---|---|---|
| `text/getprop.txt` | `adb shell getprop` | the properties of the boot that failed |
| `text/dmesg.txt` | `adb shell dmesg` | the kernel ring buffer, the last lines before a panic |
| `text/lshal.txt` | `adb shell lshal` | the HALs that did register, and the ones that did not |
| `text/logcat.txt` | `adb shell logcat -d -b all` | the last framework logs, when they survived |
| `text/lpdump.txt` | `adb shell lpdump` | the logical partitions of `super` and their sizes |
| `text/byname.txt` | `ls -l /dev/block/by-name` | the block nodes the recovery sees |
| `text/mounts.txt`, `cmdline.txt`, `version.txt` | `mount`, `/proc/cmdline`, `/proc/version` | what is mounted, and which kernel runs |
| `raw/pstore/` | `adb pull /sys/fs/pstore` | the kernel crash files, `console-ramoops*` |
| `raw/recovery.log`, `raw/recovery-last_log` | `/tmp/recovery.log`, `/cache/recovery/last_log` | what this recovery session did |
| `raw/last_kmsg`, `raw/recovery-last_kmsg` | optional | legacy names, absent on this system |
| `partitions.tsv` | `blockdev`, `sha256sum`, `lpdump` | partition, bytes, sha256 for `boot`, `dtbo`, `super` and the five images when they are on `/sdcard/OriginOS7-images` |

It writes `resume.txt` at the top of the directory and of the zip. That file
lists every item as `found`, `MISSING` or `OPTIONAL`, and ends with one line:
`VERDICT: complete. Every item was readable.` or `VERDICT: partial. N item(s)
are listed as MISSING above.` An optional item is a second place that may hold
the same evidence, so its absence does not make the capture partial.

Exit codes: **0** complete, **1** partial but the zip is written, **2** no adb
or no device, **3** the output directory or the zip could not be written.

The zip is what you send. `resume.txt` alone already tells most of the story.

### 18.2 `boot-restore.sh`: the saved boot, and nothing else

The backup is `/sdcard/OriginOS7-backup/boot.img`, and its sha256 must be
`c0f7db77f326ecfa246706f23c8af4dbba99dd82c8a1fc72f13877788a34a0f9`.

```sh
sh tools/device/boot-restore.sh --dry-run    # checks only, writes nothing
sh tools/device/boot-restore.sh              # boot
sh tools/device/boot-restore.sh --dtbo       # boot, then dtbo
```

Order of the operations, and every one of them is a guard:

1. `adb get-state`: no device, no run (exit 2).
2. pull the backup to a temporary directory, compute its sha256, and compare
   with the pinned hash. A different hash means **nothing is written** (exit 4).
3. with `--dry-run`, stop here (exit 0).
4. push the image to `/tmp/boot-restore-boot.img`, write it with
   `dd if=… of=/dev/block/by-name/boot bs=4096`, delete the temporary copy.
5. read the partition back with `sha256sum`, and compare with the image that
   was written. A difference is reported (exit 6), because the partition may be
   damaged.

`dtbo` follows the same steps, with `--dtbo` and the hash of the `dtbo.img` of
the backup. Nothing else is opened for writing: `system`, `system_ext`,
`product`, `vendor`, `odm` and `super` are never touched.

Exit codes: **0** written and read back identical, **2** no adb or no device,
**3** the backup is missing, **4** the hash is not the expected one and nothing
was written, **5** the write failed, **6** the read-back differs.

`BOOT_EXPECTED_SHA256` replaces the pinned hash for another build or for a
test. The script then prints `OVERRIDDEN by BOOT_EXPECTED_SHA256, NOT THE
PINNED HASH` before it does anything else, so a log never hides it.

### 18.3 The selftest, and what it does not prove

`tools/device/selftest-boot-tools.sh` puts a fake `adb` on `PATH`, backed by a
fake device tree, and runs the two scripts for real: the reads, the pulls, the
pushes, the `dd`, the hashes. **28 checks, all pass** on 14 December 2026.

| Case | What it proves |
|---|---|
| full device | 27 items found, zip written, `resume.txt` says complete, `partitions.tsv` holds the boot hash and the five images |
| bare device | exit 1, `resume.txt` says partial, sizes still come from `lpdump`, images marked `no-image-on-device` |
| wrong backup hash | exit 4, `REFUSED` in the output, the boot partition unchanged |
| good backup | exit 0, the partition holds the backup, the override is announced |
| `--dtbo` | exit 0, `dtbo` restored |
| `--dry-run` | exit 0, nothing written |
| no backup, no adb, no device | exit 3 and exit 2, as documented |

Not proved, and this is the limit: a real TWRP (its `lshal`, its `pstore`, its
`/dev/block/by-name`), `sha256sum` on a real block device (it reads the whole
partition, which takes time on `super`), `dd` on a real partition, and whether
the kernel leaves a `console-ramoops` after this particular panic. The first
run on the phone answers all four, and its `resume.txt` says which one failed.

### 18.4 The order to follow

1. Capture first: the reboot has already erased the console, but `pstore` and
   the recovery log usually survive.
2. Send the zip, or `resume.txt` alone.
3. Restore `boot` only if the phone does not reach TWRP or the recovery menu,
   or if the boot image itself is in doubt. `--dry-run` first, always.
4. `--dtbo` only when the display or the touch died with the boot, because
   `dtbo` holds their device tree.

## 19. Camera: what the system asks for, what the shipped vendor serves, and which app to ship

Measured on 2026-12-15, on three images: the vivo system `PD2609` (Android 17),
and `vendor.img` and `odm.img` of the base package `base-v1.0.0`
(`OriginOS7-base-x1s.zip`, 938 658 370 bytes). These are the two images that
`ci/build15.sh` copies into the ROM zip byte for byte. `vendor.img` is
1 072 431 104 bytes, sha256
`1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2`; `odm.img` is
540 672 bytes, sha256
`3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad`. Lines 31 to
34 of `ci/build15.sh` carry the same four numbers. Nothing was flashed and no
image was changed. No run-time value is written as a result.

An earlier version of this section measured a different vendor image, the
LineageOS 24.0 `x1s` one, which the zip does not ship. Its numbers are kept in
section 19.2.1, apart, and no sentence of this section mixes the two images.

### 19.1 What the system asks for

The vivo system carries the AOSP level-202604 compatibility matrix
(`system/etc/vintf/compatibility_matrix.202604.xml`, measured present in
`docs/REFERENCE-IMAGE.md` section 6; its content is AOSP's). Read in
`hardware/interfaces/compatibility_matrices/compatibility_matrix.202604.xml`,
the camera entry is AIDL, and only AIDL:

```xml
<hal format="aidl" updatable-via-apex="true">
    <name>android.hardware.camera.provider</name>
    <version>1-3</version>
    <interface>
        <name>ICameraProvider</name>
        <regex-instance>[^/]+/[0-9]+</regex-instance>
    </interface>
</hal>
```

Three facts follow. The provider must speak **AIDL**, any version from **1 to
3**. The interface is `ICameraProvider`. The instance must be
`<name>/<id>`, for example `internal/0`. There is **no HIDL camera entry** at
this level: a HIDL 2.4 to 2.7 provider does not satisfy the matrix.

What the vivo camera client still knows, read in `/system/bin/cameraserver`
(4 498 312 bytes, extracted by `fsck.erofs`):

| String in the binary | Count |
|---|---:|
| `android.hardware.camera.provider@2.4` | 4 |
| `android.hardware.camera.provider@2.5` | 2 |
| `android.hardware.camera.provider@2.6` | 4 |
| `android.hardware.camera.provider@2.7` | 3 |
| `android.hardware.camera.provider.ICameraProvider` (AIDL) | 1 |
| `android.hardware.camera.device.ICameraDevice` (AIDL) | 1 |

The binary links the HIDL device clients directly: `camera.device@3.3.so`
(119 064 B), `@3.4` (169 112 B), `@3.5` (268 680 B), `@3.6` (268 624 B),
`@3.7` (301 608 B), all in `/system/lib64`. It also ships the AIDL device
client `android.hardware.camera.device-V4-ndk.so` (185 488 B). So the client
code accepts both worlds, but the matrix asks for one: the AIDL one.

The name of the service, therefore, has two acceptable forms. For the standard
path: `android.hardware.camera.provider.ICameraProvider/<name>/<id>` (AIDL,
version 1 to 3). For the vivo path, which needs a vivo vendor:
`vendor.vivo.hardware.camera.provider@1.0::IVivoCameraProvider/default`, as
declared in `/system/etc/vintf/manifest.xml` (2 718 bytes) of the vivo system.
The vivo path is out of reach: its service lives in the vivo vendor partition,
which this port does not have.

### 19.2 What the shipped vendor serves

The vendor and the odm in the zip are Samsung's factory images, Android 11.
Read in the image, `build.prop` (5 696 B) gives
`ro.vendor.build.fingerprint=samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys`
and `ro.vendor.build.version.sdk=30`; `odm/etc/build.prop` carries the same
fingerprint and the build date `Thu Feb 27 09:56:40 KST 2025`. The vendor tree
holds 64 entries in `bin/hw`, 5 APEX packages, and 37 XML files under
`etc/vintf`, 35 of them fragments in `etc/vintf/manifest/`, among them a main
manifest of 17 795 bytes (sha256
`73e17976374463e007219e36d98c1e8466abdf8f746aecf39f977bff61a425bb`) that
declares 48 `<hal>` elements, and a device compatibility matrix of 3 423 bytes
(sha256 `7c32e35722958fb94e7962121b9572fbcad8ec35db1f296a5f2b099e67098d59`).

The camera files, measured on this image:

| Path | Bytes | sha256 |
|---|---:|---|
| `bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64` | 21 328 | `c040309023f81b1d86781644d846f2488f4e0549d6462ee791b7945c682d210b` |
| `etc/init/vendor.samsung.hardware.camera.provider@4.0-service_64.rc` | 1 679 | `90512b8da147496de1ecba1548fe2ae3265ca3b0751a06b3854b4771fd1a6462` |
| `etc/vintf/manifest/deviceManifest.xml` | 345 | `25e3002a0830b7506321f4771d5c0c95b6a999965a5a92591b35197ef31ca9c8` |
| `lib64/vendor.samsung.hardware.camera.provider@4.0.so` | 109 688 | `f96e991ab6ba5d316521f73285e7cc21050227120c011d085d71c77b6ee3b622` |
| `lib64/vendor.samsung.hardware.camera.provider@4.0-legacy.so` | 233 616 | not hashed |
| `lib64/hw/camera.exynos990.so` | 42 976 | `5d5d6808f72b15de9c23007e28d73f1d42ffc285c47419c6cf80f11df04cb5a1` |
| `lib64/libexynoscamera3.so` | 3 122 944 | `048f6c7c640223fe43e16afa78fa47ea5e74772f93794a80eaef2b0d3a175c53` |

What the image **declares** for the camera, quoted as it stands:

- `etc/vintf/manifest.xml`, lines 79 to 88: a HIDL HAL named
  `android.hardware.camera.provider`, transport `hwbinder`, version **2.6**,
  interface `ICameraProvider`, instance `legacy/0`, fqname
  `@2.6::ICameraProvider/legacy/0`.
- `etc/vintf/manifest/deviceManifest.xml`, the whole file: a HIDL HAL named
  `vendor.samsung.hardware.camera.provider`, version **4.0**, interface
  `ISehCameraProvider`, instance `legacy/0`.
- `etc/vintf/compatibility_matrix.xml`: **no camera entry**. The matrix asks the
  system for nothing on this topic; what it does require is `<vendor-ndk>`
  version 30 and `<system-sdk>` version 29, and it lists thirteen optional HALs,
  none of them a camera.

The init script tells what the one camera binary really registers:

```ini
service sec-camera-provider-4-0 /vendor/bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64
    interface vendor.samsung.hardware.camera.provider@4.0::ISehCameraProvider legacy/0
    interface android.hardware.camera.provider@2.6::ICameraProvider legacy/0
    interface android.hardware.camera.provider@2.5::ICameraProvider legacy/0
    interface android.hardware.camera.provider@2.4::ICameraProvider legacy/0
    class hal
    user cameraserver
    group audio camera input drmrpc system media_rw sdcard_rw media vendor_secdir
    ioprio rt 4
    capabilities SYS_NICE
    task_profiles HighPerformance CameraServiceCapacity
```

The same script creates `/data/vendor/postprocess/`, `eraw/` and `native/` (mode
0770, owner `camera`, group `vendor_secdir`) and writes six
`vendor.camera.ppp.*` properties. The `NEEDED` list of the binary, read in its
`.dynamic` section, is 25 libraries: `android.hardware.camera.common@1.0.so`,
`camera.device@1.0.so` and `@3.2`, `@3.3`, `@3.4`, `@3.5`, `@3.6`,
`vendor.samsung.hardware.camera.device@5.0.so`,
`android.hardware.camera.provider@2.4.so`,
`vendor.samsung.hardware.camera.provider@4.0.so` and `@4.0-legacy.so`,
`graphics.mapper@2.0`, `@3.0`, `@4.0`, `android.hidl.allocator@1.0.so`,
`android.hidl.memory@1.0.so`, `libbinder.so`, `libcamera_metadata.so`,
`libhardware.so`, `libhidlbase.so`, `liblog.so`, `libutils.so`, `libc++.so`,
`libc.so`, `libm.so`, `libdl.so`.

Two absences matter as much as the files:

1. **There is no AIDL camera provider in this vendor.** No camera library with a
   `-V1-ndk` suffix exists in `lib64`, the string `ICameraProvider/internal`
   appears in none of `bin/hw` and `lib64`, and the VINTF files declare no AIDL
   camera HAL. The only camera provider of the image is the HIDL one above.
2. **The camera HIDL interface libraries are in no partition of the zip.** The
   provider binary needs eight of them, and the image carries none. The count
   below comes from the `.dynamic` section of every ELF file of `bin`, `bin/hw`,
   `lib64`, `lib64/hw`, `lib` and `lib/hw`, set against the file names present in
   those six directories:

   | Library | Files that need it | Anywhere in the zip? |
   |---|---:|---|
   | `android.hardware.camera.provider@2.4.so` | 8 | no |
   | `android.hardware.camera.provider@2.5.so` | 3 | no |
   | `android.hardware.camera.provider@2.6.so` | 3 | no |
   | `android.hardware.camera.device@3.6.so` | 5 | no |
   | `android.hardware.camera.device@3.5.so` | 6 | no |
   | `android.hardware.camera.device@3.4.so` | 7 | no |
   | `android.hardware.camera.device@3.3.so` | 7 | no |
   | `android.hardware.camera.device@3.2.so` | 9 | no |
   | `android.hardware.camera.device@1.0.so` | 4 | no |
   | `android.hardware.camera.common@1.0.so` | 5 | no |

   Searched one by one, with no match: `lib64`, `lib64/hw`, `lib`, `lib/hw`,
   the two `vndk` directories (`lib64/vndk` and `lib/vndk`, both empty),
   the `odm` image (540 672 B), and the five APEX the vendor carries. Those five
   payloads are ext4 filesystems whose only entries are `apex_manifest.pb`
   (41 B) and `lost+found`: `com.samsung.android.camera.unihal` holds no
   library, no binary and no `etc` directory at all.

   This is not a camera hole. The same scan finds **175** `NEEDED` names absent
   from every library directory of the image, including
   `android.hardware.audio@6.0.so`, `android.hardware.gnss@2.1.so` and
   `android.hardware.gatekeeper@1.0.so`, so the vendor expects the system side to
   provide its HIDL interface libraries, and that is what its matrix asks with
   `<vendor-ndk>` 30.

   Where they are, then: `/system/lib64` of the vivo system holds
   `camera.device@3.2` to `3.7` and `camera.common@1.0` (sizes in
   `docs/CAMERA.md` section 2, measured 2026-12-14), and **no**
   `android.hardware.camera.provider@2.x.so`: the client of the provider is
   linked into `cameraserver` there, not into a library a vendor process can
   link. `camera.device@1.0.so` is not in that table either.

   The zip has no system partition to search: `OriginOS7-base-x1s.zip`
   (938 658 370 B) holds `boot.img`, `dtbo.img`, `odm.img`, `vendor.img`,
   `FLASH-INIT`, `images.sha256` and `update-binary`. The vivo `system` comes
   from the OTA (`docs/REFERENCE-IMAGE.md`), and the `/system/lib64` list above
   is the one `docs/CAMERA.md` section 2 recorded from it.

   Whether the provider could read those system files even if they were there is
   not readable from the zip: the vendor ships **no** `etc/ld.config` at all, so
   the namespace rules are the vivo system's own `ld.config.*.txt`, and those are
   not in this repository.

The sensor layer next to the provider is the same family as elsewhere: the HAL
module `lib64/hw/camera.exynos990.so` needs `libexynoscamera3.so`,
`libion_exynos.so`, `libhwjpeg.so` and the graphics allocator 2.0 client, and
`libexynoscamera3.so` sits at the same size as in the other Samsung vendor
measured in 19.2.1, with a different hash.

What the same image declares for the other two HALs that this port needs most:

| Topic | Declared, read in `etc/vintf/manifest.xml` | Service binary |
|---|---|---|
| fingerprint | `android.hardware.biometrics.fingerprint` HIDL **2.1**, `IBiometricsFingerprint/default`; `vendor.samsung.hardware.biometrics.fingerprint` HIDL **3.0**, `ISehBiometricsFingerprint/default` | `bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service`, 27 192 B, sha256 `da741abe250218c2e127a2d76f1d596a86f5fc5b9bc149b1169458c1e74cdb70` |
| radio | fragment `etc/vintf/manifest/vendor.samsung.hardware.radio_manifest_2_30.xml`, with `override="true"`: `radio` 1.5 `IRadio/slot1` and `/slot2`, 1.2 `ISap/slot1` and `/slot2`, `radio.config` 1.1 `IRadioConfig/default`, `radio.deprecated` | `bin/hw/rild`, 16 192 B, sha256 `f8dfa08b12027e736afe00c3b4814933961662f586cda079c4517962e9772b9a`, which needs `libril_sem.so` |
| audio | `android.hardware.audio` 6.0 `IDevicesFactory/default`, `audio.effect` 6.0 `IEffectsFactory/default`, `vendor.samsung.hardware.audio` 1.0 `ISehDevicesFactory/default` | `bin/hw/android.hardware.audio.service`, 10 840 B |

The fingerprint service is named `vendor.fps_hal` in its init script, runs
`class late_start` with `user system` and `group system input`, and the script
gives no `interface` line. Its `NEEDED` list holds both
`android.hardware.biometrics.fingerprint@2.1.so` and
`vendor.samsung.hardware.biometrics.fingerprint@3.0.so`, which is how the one
binary can answer the 2.1 declaration and the 3.0 one. `vendor_file_contexts`
(115 305 B) labels both it and the camera provider
`hal_fingerprint_default_exec` and `hal_camera_default_exec` respectively.

SELinux, read in `etc/selinux/vendor_sepolicy.cil` (1 470 342 B, policy version
30.0): `hal_camera_default` is a known domain, it appears 221 times in the file,
`cameraserver_30_0` is in `halclientdomain`, and `hal_camera_default` is in the
same attribute, so the base client and server relationship that AOSP derives
from `hal_client_domain(cameraserver, hal_camera)` is present in this policy.
What is not readable there is the vivo platform policy, which lives in
`system.img` and is not in this repository.

### 19.2.1 Note: the LineageOS image measured before this correction

This subsection is about one image and one image only: the LineageOS 24.0 `x1s`
vendor, build 20261211, 253 452 288 bytes, sha256
`6c2103a13647cba3166ba19744908745ea0db5bb876f116261b48d653195246a`. The zip
does not ship it. It is kept because several pages of this repository cite it.

| Path | Bytes | sha256 |
|---|---:|---|
| `bin/hw/android.hardware.camera.provider-service.samsung` | 170 168 | `80d08f03bc1d18996fc0ab0ff8d8105be0207175624c0f02efe95f977261634a` |
| `etc/init/android.hardware.camera.provider-service.samsung.rc` | 347 | not hashed: init script |
| `etc/vintf/manifest/android.hardware.camera.provider-service.samsung.xml` | 311 | `893494c6ce8266be07671eb7303e696ad736c87f52e33d8a2724dc5131d6ee3c` |
| `lib64/android.hardware.camera.provider-V1-ndk.so` | 65 136 | `d6794535216ad7f48797c4565206711ae3c4bb7fa3364470b896ad333407f787` |
| `lib64/camera.device-impl.samsung.so` | 227 232 | `784313e7ff89243439cf5703054cb1f3197fc787691177d291fd8da219fb9c29` |
| `lib64/libexynoscamera3.so` | 3 122 944 | `7108166d289a4695a3a7bdcc4139dba0754689a24dadc3e2985b1b1efed4d23e` |
| `lib64/hw/camera.exynos990.so` | 42 976 | `5d5d6808f72b15de9c23007e28d73f1d42ffc285c47419c6cf80f11df04cb5a1` |

On that image the whole camera declaration is a 311-byte fragment, with no
HIDL camera provider at all, and the init script starts
`vendor.camera.provider` with `interface aidl
android.hardware.camera.provider.ICameraProvider/internal/0`.
`etc/vintf/manifest.xml` (2 624 B) of that image holds no camera entry, and its
`etc/vintf/compatibility_matrix.xml` (2 343 B) asks nothing about the camera.
Its `etc/selinux/vendor_sepolicy.cil` is 423 637 bytes.

```xml
<manifest version="9.0" type="device">
    <hal format="aidl">
        <name>android.hardware.camera.provider</name>
        <fqname>ICameraProvider/internal/0</fqname>
    </hal>
</manifest>
```

To reproduce that measurement, from a checkout:

```sh
curl -L -o lineage.zip \
  https://mirrorbits.lineageos.org/full/x1s/20261211/lineage-24.0-20261211-nightly-x1s-signed.zip
sha256sum lineage.zip          # e2ad35f2…465480
unzip -o lineage.zip vendor.new.dat.br vendor.transfer.list
python3 -c 'import brotli,sys; open("vendor.new.dat","wb").write(brotli.decompress(open("vendor.new.dat.br","rb").read()))'
python3 third_party/sdat2img/sdat2img.py vendor.transfer.list vendor.new.dat vendor.img
sha256sum vendor.img           # 6c2103a1…95246a
fsck.erofs --extract=root vendor.img
ls -l root/bin/hw root/etc/init root/etc/vintf/manifest | grep -i camera
```

### 19.3 Can the camera work?

**Verdict: unknown, and the paper match that this section used to report is
gone.** Read against section 19.1, the shipped vendor of section 19.2 does not
satisfy the system's camera requirement: the matrix asks for an AIDL
`ICameraProvider` at version 1 to 3, and the image serves a HIDL
`@2.6::ICameraProvider/legacy/0`. A HIDL provider is not an AIDL provider, and
the level-202604 matrix has no HIDL camera entry to fall back on.

Two facts soften that reading, and both come from files:

1. The vivo `cameraserver` still carries the HIDL provider client code: the
   strings `android.hardware.camera.provider@2.4` to `@2.7` (19.1) and the HIDL
   device clients 3.3 to 3.7. Against the shipped vendor it would be looking for
   exactly the interface that vendor declares.
2. The vendor's own matrix asks the system for nothing on this topic (19.2), so
   the only direction in question is the system's.

**And a third fact hardens the verdict, measured on 2026-12-15: the provider
cannot load on this pair of images at all.** Its `NEEDED` list names
`android.hardware.camera.provider@2.4.so`, which is in no partition of the zip
and in none of the `/system/lib64` listings either, and the loader stops on the
first name it cannot resolve. The process would exit before it registers
anything, HIDL or AIDL. Of the eight interface libraries it needs, the system
holds six (`camera.device@3.2` to `3.6` and `camera.common@1.0`); the list has
no `camera.device@1.0.so`, and it does not hold the provider one, which is the
one nothing replaces.

What the framework does with a vendor manifest that misses a required matrix
entry is not measured on this port, and it is not the same question as whether
the client can bind the provider. The test of section 19.5 answers the second
one first.

| Case | Verdict | Cost |
|---|---|---|
| Yes, with the system camera app | no | the only system camera app is `VivoCamera` (540 MiB in the tree, about 370 MiB in the image against 336 MiB of headroom), and it needs the vivo HAL services, their vendor tags and vivo calibration files. Months of work, unknown result. |
| Yes, with a Camera2 app only | **possible, not proven** | 0 byte: a Camera2 app is already shipped. One flash, one command. |
| Yes, after a fix | possible, and the first step is a matter of files | the eight camera interface libraries of 19.2 into `/vendor/lib64`, then a namespace rule that lets the provider read them, then the vendor sepolicy rule for `cameraserver` to `hal_camera_default`; a build of the provider with AIDL is the other route. Hours, one flash per try. |
| No | possible | no camera at all on the port. This is the function the owner uses most; a ROM without it is a test ROM, not a daily one. |

What is proven, and what is not:

- **Proven, from files:** the matrix entry of the system (AIDL, 1 to 3,
  `ICameraProvider`, `<name>/<id>`); the HIDL 2.6 provider, its instance
  `legacy/0` and its Samsung 4.0 extension in the shipped vendor; the sensor
  layer next to it (`camera.exynos990.so`, `libexynoscamera3.so`); the absence
  of an AIDL camera provider from the shipped vendor; the absence of all the
  camera HIDL interface libraries of 19.2 from every partition of the zip, and of
  `android.hardware.camera.provider@2.4.so` from the measured `/system/lib64` as
  well, which stops the provider before it can register.
- **Not proven:** whether the vivo `cameraserver` enumerates and accepts a HIDL
  2.6 provider when its own vivo provider is missing, because that binary is
  patched; whether the vivo loader would resolve the eight libraries from
  `/system/lib64` if they were copied there, because the namespace rules are the
  system's `ld.config.*.txt` and those files are not in this repository; what the
  framework does with a vendor manifest that misses the camera entry of its
  matrix; and whether the kernel hands `/dev/video*` to the provider under the
  vivo policy.

No promise is made here. The next section says which app to test with, and
section 19.5 says which command answers the question.

### 19.4 Which photo app to use

**Open Camera, already in the build.** It is the best choice for this port, and
the reasons come from the measurements above, not from taste.

| Fact | Value |
|---|---|
| Package | `net.sourceforge.opencamera` |
| Version | 1.57, `versionCode` 97, target SDK 36 |
| Licence | GPLv3, source at <https://sourceforge.net/p/opencamera/code/> |
| APK | 5 187 066 B, sha256 `4a9c6d8c98d536e8858bb15c15aa405124e4190a23fe641e6e53cbeb35a930d9` |
| Signer | sha256 `438991c968e8d308ca34078d37511c90c502d596baf9f0d0c5fbd1c9bf67df6d` |
| Where it lands | `system/priv-app/OpenCamera/OpenCamera.apk` |
| Who puts it there | `hw/camera/opencamera/install.sh`, called by `ci/build9.sh` |

Why it fits this port:

1. It uses the public Camera2 API only. It needs no vendor tag section, no
   `vendor.samsung.*` extension, no Samsung package name, and no vivo service.
   The provider format of section 19.2 changes the vendor side, not the app
   side: any provider that registers with `cameraserver` is enough for it.
2. It is pinned: `opencamera.conf` holds the size, the sha256, the signer, the
   version, the permission list and the three intents. `apkcheck.py` refuses a
   different APK at build time, so a silent change is impossible.
3. It is free software under GPLv3, so it can stay in a ROM that redistributes
   it without a licence question.
4. It costs nothing extra: it is already in the tree, and its permissions are
   all runtime permissions, so no privapp allowlist entry is needed.

The other two options, and why they lose:

- **The vivo app:** needs `vendor.vivo.hardware.camera.provider`,
  `vivopostproc`, `vop`, `cameralog`, its vendor tag section and the vivo
  calibration files. None of it exists here, and it does not fit in the
  partition budget. It is also removed by the name filter of `ci/build6.sh`.
- **A second app for photo quality:** GCam `LMC8.4 R15` (`_ruler` variant,
  package `com.samsung.android.ruler`) is the only third-party photo app with
  published success on Exynos 990. It is closed source, it is not shipped by the
  build, and it brings its own HDR+ pipeline on top of the same Camera2 API. It
  is worth one manual install after the test, never a promise.

### 19.5 The test that decides

Six commands, on the phone, no root needed for the first five:

```sh
adb shell 'ls -l /vendor/bin/hw /vendor/etc/init | grep -i camera'
adb shell 'service list | grep -i camera'
adb shell getprop | grep -iE "vndk|camera"
adb shell dumpsys media.camera | head -40
adb shell 'logcat -d -b all | grep -iE "camera|hal_camera|avc" | tail -100'
bash hw/camera/probe/cam-probe.sh          # writes probe-report/ on the host
```

How to read the answers:

| What you see | What it means |
|---|---|
| `ls` shows `vendor.samsung.hardware.camera.provider@4.0-service_64` | the vendor side of section 19.2 is where it should be |
| `service list` shows `android.hardware.camera.provider@2.6::ICameraProvider/legacy/0` and `vendor.samsung.hardware.camera.provider@4.0::ISehCameraProvider/legacy/0` | the provider registered both interfaces of its init script |
| no such service, and `logcat` names a missing library | the HIDL interface libraries of 19.2 are not on the system side: read the file name in the error |
| `dumpsys media.camera` lists `Camera ID: 0` with sizes and focal lengths | `cameraserver` found the provider, AIDL or HIDL: the camera can work, continue with Open Camera |
| `dumpsys media.camera` says `No camera devices found` | `cameraserver` did not enumerate the HIDL 2.6 provider: the patched vivo side is the cause, and no app can fix it |
| `avc: denied` with `hal_camera_default` | SELinux: the fix is a vendor policy rule, not an app |

Then open Open Camera and take one photo of each back lens, one with the front
lens, and one 1080p30 clip. Write what worked in `hw/camera/sensors.tsv`, the
table that exists for that purpose. Until that test exists, this section stays
an `unknown`, and no page may say the camera works.

### 19.6 Limits of this section

- Nothing was observed at run time. Every value is read in a file.
- The vivo matrix files were measured present, and the level-202604 content is
  AOSP's; the camera `<hal>` was read in the AOSP source, not in the vivo copy.
- The vendor and the odm were downloaded inside `OriginOS7-base-x1s.zip` for
  this measurement; their sha256 and their sizes match lines 31 to 34 of
  `ci/build15.sh`, so the numbers above describe the exact images the zip
  carries.
- The provider declared is HIDL 2.6. Whether the vivo `cameraserver` binds it,
  and whether the framework accepts a vendor manifest without the AIDL entry of
  its matrix, are not measurable here.
- The camera HIDL interface libraries of 19.2 are absent from every partition
  of the zip, and the five APEX of the vendor carry no library at all. On the
  system side, `docs/CAMERA.md` section 2 measured the device clients and
  `camera.common@1.0.so` but no provider library. That `/system/lib64`
  measurement is dated 2026-12-14 and was not repeated here: the vivo `system`
  image is not in this repository and the zip has no system partition.
- Section 20 below was measured on the other image, the one of 19.2.1: its
  policy file is 423 637 bytes there, and its fragment and its AIDL version
  answer describe an AIDL provider. It is kept for the record and it does not
  describe the shipped vendor.


## 20. The two camera fixes, prepared and not applied

Section 19 left four unknowns. Two of them can be prepared from files, and this
section does exactly that: one CIL fragment for the SELinux path, one answer on
the AIDL version question. **Nothing here is active.** No script reads the
fragment, no image was rebuilt, nothing was flashed.

**Status after the correction of 2026-12-15.** Every file measured below belongs
to the LineageOS vendor of section 19.2.1, whose `vendor_sepolicy.cil` is
423 637 bytes and whose camera provider is AIDL. The vendor the zip ships has a
`vendor_sepolicy.cil` of 1 470 342 bytes and a HIDL 2.6 camera provider
(section 19.2). `hw/camera/sepolicy/camera-aidl.cil` therefore targets a
provider that is not in the shipped image, and section 20.3 answers a question
about AIDL device versions that the shipped vendor does not raise. Both are kept
for the record; neither is to be applied as it stands. Section 19.6 says the
same thing from the other side.

### 20.1 SELinux: what is measured, what is missing

Three sources were read, and they are not the same kind of evidence:

| Source | State | What it gives |
|---|---|---|
| `vendor/etc/selinux/vendor_sepolicy.cil` | read in full (423 637 B) | the rules the vendor policy already carries, per domain |
| `vendor/etc/selinux/vendor_file_contexts` | read | the label of the provider binary and of the devices |
| the vivo platform policy | **not read** | it lives in the vivo `system.img`, which this repository does not hold (docs/SEPOLICY.md section 8) |

So the fragment is built on the vendor inventory, on the labels, and on the AOSP
baseline that a vivo policy is derived from. It does **not** claim to know what
the vivo policy already grants. That is the first thing to learn on the phone.

What the vendor policy already grants to `hal_camera_default`, measured:

| Target | Permission |
|---|---|
| `gpu_device_202604` (gralloc device) | chr_file read, write, ioctl, map |
| `hal_graphics_allocator` | memfd read, write, map |
| `hal_graphics_mapper_hwservice_202604` | hwservice_manager find |
| `servicemanager_202604`, `vndservicemanager_202604` | binder call, transfer |
| `sysfs_camera`, `sysfs_camera_writable` | dir search, file read and write |
| `vendor_camera_prop` | file read, property set |

What is **absent** from the same file, and therefore in the fragment:

1. `service_manager add` on `hal_camera_service_202604`. Without it the provider
   cannot publish `internal/0`. The binary even says so in its own string:
   "Error while registering camera provider service".
2. every `cameraserver` to camera rule: no `binder call`, no `service_manager
   find`, no `process signal` from `cameraserver_202604` to the camera domain.
3. every `/dev/video*` rule: `video_device_202604` is granted to
   `hal_evs_default`, `mediacodec` and the composer, never to the camera domain.

### 20.2 The fragment, rule by rule

The file is `hw/camera/sepolicy/camera-aidl.cil`. Nothing reads it; it is a text
file with CIL rules, written in the form of `hw/sepolicy/mapping/30.0.compat.cil`.
The path `docs/selinux/port-minimal.cil` named in the request does not exist in
this repository.

| # | Rule | Why it is needed | Evidence |
|---|---|---|---|
| 1 | `(allow hal_camera_default hal_camera_service_202604 (service_manager (add find)))` | lets the provider publish `internal/0` with servicemanager | absent from vendor CIL; `add_service()` expands to this |
| 2 | `(allow cameraserver_202604 hal_camera_service_202604 (service_manager (find)))` | lets `cameraserver` find the provider by name | AOSP `hal_client_domain(cameraserver, hal_camera)` |
| 3 | `(allow cameraserver_202604 hal_camera_default (binder (call transfer)))` | the actual AIDL calls | same macro |
| 4 | `(allow cameraserver_202604 hal_camera_default (fd (use)))` | shared memory and fence handles between the two | same macro, `hal_camera_server` |
| 5 | `(allow cameraserver_202604 hal_camera_default (process (signal)))` | the framework can signal a stuck HAL | `hal_camera_server(cameraserver)` |
| 6 | `(allow hal_camera_default video_device_202604 (dir (search)))` | walk `/dev` for the sensor nodes | `/dev/video*` is `video_device` |
| 7 | `(allow hal_camera_default video_device_202604 (chr_file (ioctl read write getattr lock append map open watch watch_reads)))` | V4L2 ioctls on the sensor nodes | same |

Four more rules are written but **commented out**, because the vendor policy
already grants the neighbouring permissions and these four depend on what the
binary really opens: `ion_device_202604` (Samsung ION),
`dmabuf_system_heap_device_202604`, `hal_graphics_allocator_service_202604`
(AIDL allocator lookup), `camera_device_202604` (`/dev/caminfo`).

Three checks before trusting it:

```sh
# 1. the label of the sensor nodes on the vivo system
adb shell 'ls -Z /dev/video*'
# 2. the label of the provider binary, from the vendor image
fsck.erofs --extract=root vendor.img && \
  grep camera root/etc/selinux/vendor_file_contexts | grep -i exec
# 3. compile the whole policy with the fragment, never with the fragment alone
#    (secilc needs the platform policy as well as the vendor one)
secilc -o /dev/null plat_sepolicy.cil vendor_sepolicy.cil camera-aidl.cil
```

Check 3 cannot run here: the repository holds no vivo platform policy and no
`secilc`. The fragment is therefore **not compiled**, and a CIL syntax error
stops the boot. Run it on the build host before it goes into an image.

### 20.3 AIDL device V1 against a V4 client: clean fallback

**Answer: the framework falls back to V1, and it does so by design.** Read in
AOSP `frameworks/av` of the Android 17 train:

1. `CameraProviderManager::ProviderInfo::DeviceInfo3::DeviceInfo3` builds the
   version of an AIDL device as **major 1, minor = the AIDL interface version**
   (`CameraProviderManager.cpp`, around line 3071):

   ```cpp
   hardware::hidl_version{
       static_cast<uint16_t>(
           parentProvider->getIPCTransport() == IPCTransport::HIDL ? 3 : 1),
       minorVersion}
   ```

2. `AidlProviderInfo::getDeviceInfo` reads that number from the device itself,
   one call, no guessing (`AidlProviderInfo.cpp`, around line 421):

   ```cpp
   int32_t interfaceVersion = 0;
   status = cameraInterface->getInterfaceVersion(&interfaceVersion);
   ```

3. `CameraProviderManager::findDeviceInfoLocked` accepts any AIDL device whose
   version is between **1.1 and 1000.0** (`CameraProviderManager.cpp`, around
   line 1040):

   ```cpp
   hidl_version minVersion =
           (transport == IPCTransport::HIDL) ? hidl_version{3, 2} : hidl_version{1, 1};
   ```

   A V1 device becomes 1.1, which is exactly the minimum. **It is accepted, not
   refused.**

4. The rest of the framework compares that minor number before it uses a newer
   feature, so a V1 server takes the older path instead of failing. Example in
   the same file: `deviceVersion < CAMERA_DEVICE_API_VERSION_1_3` sends the
   legacy default request (`AidlProviderInfo.cpp`, around lines 874 and 903).

On the provider side, no minimum version check was found: `AidlProviderInfo`
never reads a provider interface version, and every method of `ICameraProvider`
that the framework calls on this path belongs to V1.

AIDL itself does not negotiate downward at call time: the client asks the server
for its version once, then avoids the methods the server does not have. A call to
a method added after V1 returns `UNKNOWN_TRANSACTION`, which is why the guards in
point 4 exist.

**What this does not settle.** The vivo `cameraserver` is not AOSP's binary: it
is vivo's build of the same tree, patched (section 19.1). If vivo raised the
minimum, or added an unguarded call, the result is an error at device creation,
not a silent downgrade. The line to look for in `logcat` is the AIDL version in
the provider dump: `dumpsys media.camera` prints it next to each device. Until
that line is read, the verdict is "AOSP falls back cleanly", not "this phone
falls back cleanly".

### 20.4 What to rebuild for each fix

| Fix | Partition | Route | Time per try |
|---|---|---|---|
| the CIL fragment | `vendor` only | add the lines to `vendor_sepolicy.cil` with `secilc` at hand, rebuild `vendor.img`, build `OriginOS7-vendor-x1s.zip`, flash that zip | about 15 minutes end to end |
| a higher AIDL device version | `vendor` only | build the Samsung AIDL provider with a newer `ICameraDevice` version, same image route | hours for the build, then 15 minutes per try |
| nothing on the system | none | the system side needs no change either way | - |

The 15 minutes break down like this: policy edit and `secilc` check, 1 to 5
minutes; `mkfs.erofs` of the vendor tree, under a minute; vendor zip and
`tools/audit/audit-zip.sh --deep`, about 1 minute; flash of the vendor partition
in TWRP, 1 to 3 minutes for 1 GiB; reboot and `dumpsys media.camera`, 2 to 3
minutes.

`super` is not involved: `hw/vendor/build-vendor-zip.sh` writes the vendor
partition only, and `hw/vendor/README.md` says so in its first paragraph. No
`system`, no `product`, no `boot`, no `vbmeta`.

### 20.5 The order to follow after the first boot

1. `dumpsys media.camera` first. If it lists a camera, no fix is needed and this
   section stays a document.
2. If the log shows `Error while registering camera provider service`, the
   registration rule (number 1) is the one to try: it is the only rule that can
   stop the service before any camera exists.
3. If the service registers but `avc: denied` names `video_device`, apply rules
   6 and 7.
4. If the denial comes from `cameraserver` against the camera domain, apply 2 to
   5.
5. Add one block at a time, and keep the previous image. A policy that does not
   compile stops the boot, so the check with `secilc` is not optional.

### 20.6 Limits of this section

- The vivo platform policy was not read, so no line here claims that vivo
  already grants or denies these permissions. The fragment is the full set the
  AIDL path needs, measured missing on the vendor side.
- The fragment was not compiled. `secilc` is not present and the platform policy
  is not in the repository.
- The AIDL answer is read in AOSP source, not in the vivo binary. The patched
  `cameraserver` can still differ.
- Nothing was flashed, and no image was rebuilt for this section.


## 21. A fast loop: one fragment, one vendor image, one small zip

Section 20 cost 15 minutes per try, by hand. This section makes that true with
a script: `hw/vendor/rebuild-vendor.sh`. It applies one CIL fragment, compiles
the policy, rebuilds `vendor.img` and packs a zip that writes `vendor` only. It
is not run by anything. No image was produced for this section.

### 21.1 How to run it

The base image is the one the base zip carries: `work/base/vendor.img`,
1 072 431 104 bytes, sha256
`1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2`, taken
from `hw/base/base-images.sha256`. The default fragment is
`hw/camera/sepolicy/camera-aidl.cil`.

```sh
# the normal call: fragment, compile check, image, zip
bash hw/vendor/rebuild-vendor.sh

# another fragment, another output folder
bash hw/vendor/rebuild-vendor.sh --cil hw/camera/sepolicy/my-next.cil --out out/try2

# replace an older zip on purpose
bash hw/vendor/rebuild-vendor.sh --force

# no secilc on this machine: build anyway, and read the warning
bash hw/vendor/rebuild-vendor.sh --no-compile-check
```

The script does seven things, in this order:

1. checks the base image against the manifest, sha256 and size;
2. extracts it: `debugfs` for ext4, `fsck.erofs` for EROFS, chosen by the
   magic bytes, not by the file name;
3. removes an earlier fragment block and appends the new one to
   `vendor/etc/selinux/vendor_sepolicy.cil`, then reads the result back;
4. runs `secilc` on the platform CIL and the patched vendor CIL, and stops on
   the first error;
5. rebuilds `vendor.img` with `mkfs.erofs -zlz4hc,12 --mount-point=/vendor
   --file-contexts=...`, the options of the build;
6. packs `OriginOS7-vendor-x1s.zip` from the same package pieces as
   `hw/vendor/build-vendor-zip.sh`: `update-binary`, `updater-script`,
   `check-vendor.sh` with the new size, `images.sha256`, `FLASH-INFO.txt`;
7. reads `vendor.img` back out of the zip and compares its sha256.

Output: `out/vendor-rebuild/vendor.img` and `out/OriginOS7-vendor-x1s.zip`.
Exit codes: 0 built; 2 bad usage; 3 a tool is missing; 10 base mismatch;
11 cannot extract; 12 no policy file; 13 bad fragment; 20 `secilc` missing;
21 the policy does not compile; 22 `mkfs.erofs` failed; 30 image too big;
40 zip already present; 41 packaging failed.

### 21.2 What it refuses

| Situation | Exit | What happens |
|---|---:|---|
| base sha256 or size does not match the manifest | 10 | nothing is extracted, both values are printed |
| image is neither ext4 nor EROFS | 11 | nothing is written |
| the image carries no `vendor_sepolicy.cil` or no `vendor_file_contexts` | 12 | nothing is written |
| the fragment is empty or a line is not `(allow ...)` / `;` | 13 | nothing is appended |
| `secilc` missing, or no platform CIL found | 20 | the original CIL is put back |
| `secilc` refuses the policy | 21 | the original CIL is put back, first errors printed |
| `mkfs.erofs` fails | 22 | no zip |
| new image bigger than the partition or than the base image | 30 | no zip |
| `OriginOS7-vendor-x1s.zip` already exists | 40 | no zip, `--force` needed |
| the image inside the zip is not the one just built | 41 | the zip stays, the message says so |

The zip itself keeps the two protections it had: `check-vendor.sh` compares the
image sha256 with `images.sha256` before the first write, and `update-binary`
reads the partition back after the `dd` and compares the sha256 again. The
installer writes `/dev/block/mapper/vendor` (or `by-name/vendor`), or nothing.

### 21.3 The selftest, without a phone

`bash hw/vendor/selftest-rebuild.sh` builds two small base images (one ext4 with
`mke2fs -d`, one EROFS with `mkfs.erofs`), a manifest, a fragment and a fake
`secilc`, then runs the real script nine times. **36 checks, 0 failure, run
here.** What it covers:

| Case | What it proves |
|---|---|
| nominal, ext4 base | exit 0, EROFS image rebuilt, zip with 6 files, `images.sha256` and `EXPECTED_VENDOR` match the new image, `secilc` called once |
| nominal, EROFS base | the magic-byte branch works too |
| installeur, lu dans le zip | 4 `dd` lines, all on `vendor` or `odm`, none on `super`/`boot`/`system`; read-back present; sha256 checked before the write; `sh -n` on both scripts |
| wrong sha256 in the manifest | exit 10, no zip, the reason printed |
| `secilc` refuses | exit 21, no zip, the original CIL back, first error printed |
| no `secilc` at all | exit 20, no zip |
| `--no-compile-check` | exit 0 without `secilc`, and the warning is printed |
| zip already present | exit 40 without `--force` |
| fragment that is not CIL | exit 13, no zip |
| second run with `--force` | one fragment block only, never two |

It needs `mke2fs`, `mkfs.erofs`, `fsck.erofs`, `zip` and `unzip`, and stops
with a clear line when one is missing. The write path of the installer is not
run: it needs a real partition. Its shell code is read and syntax-checked.

### 21.4 The compile check: what passed, what could not

**The fragment itself compiles.** `secilc` 3.4 (Debian package, libsepol 3.4)
accepts the fragment when it is compiled with a stub policy that declares the
same classes and types, and writes a 1 598-byte binary policy. So every
statement of `camera-aidl.cil` is valid CIL, every permission name exists, and
no rule is malformed.

**The whole police cannot be compiled here, for two exact reasons:**

1. The Android 17 vendor policy uses a permission kind that libsepol 3.4 does
   not know. `secilc vendor_sepolicy.cil plat_pub_versioned.cil` stops at
   `vendor_sepolicy.cil:2980` with:

   ```
   Unknown permissionx kind, nlmsg. Must be "ioctl"
   Bad allowx rule ... from system/sepolicy/vendor/ot_rcp.te:22
   ```

   A `secilc` built from the Android tree, or a libsepol recent enough to know
   `nlmsg`, is needed. Neither is present in this container.
2. A merge check also needs the platform policy (`plat_sepolicy.cil`), the
   `system_ext` and `product` CILs, and the `mapping/` files of the same build.
   The repository holds none of them: they live in the vivo `system.img`, which
   is not in the repository (`docs/SEPOLICY.md` section 8).

So the check is honest but partial: the fragment is valid CIL, and it is not
proven loadable with the vendor policy. On the build host, with the Android
`secilc` and the platform CIL, step 5 of the script does exactly that merge and
refuses the build on the first error.

### 21.5 The loop after the first boot

1. `dumpsys media.camera` and `logcat -d -b all | grep avc`. Write down the
   exact refusal: source domain, target type, class, permission.
2. Copy the fragment, add the one rule the refusal names:
   `cp hw/camera/sepolicy/camera-aidl.cil hw/camera/sepolicy/try2.cil`.
3. `bash hw/vendor/rebuild-vendor.sh --cil hw/camera/sepolicy/try2.cil`.
4. Flash `out/OriginOS7-vendor-x1s.zip` from TWRP. It writes `vendor` only, it
   checks the sha256 first and rereads the partition after.
5. Reboot, run step 1 again. A wrong rule cannot brick anything: roll back with
   `OriginOS7-base-x1s.zip`, or rebuild without the fragment.

Timing on a normal machine: 1 to 5 minutes for the policy step, under a minute
for `mkfs.erofs` on a 1 GiB tree, about a minute for the zip and its checks, 1
to 3 minutes to flash 1 GiB. Fifteen minutes per try, and no 9 GiB super image.

### 21.6 What this section does not prove

- No real base image was rebuilt: the 1 GiB `vendor.img` is not in the
  repository. The script was tested on small images of both filesystems.
- No phone was involved. The installer's write and read-back path is checked by
  reading its code, not by running it on a partition.
- The policy merge is not verified, for the two reasons of 21.4.
- Nothing is applied by default: the script runs only when someone calls it.

## Voir aussi

- Tester le premier démarrage, retour arrière : [docs/TESTING.md](TESTING.md)
- Installation : [docs/INSTALL.md](INSTALL.md)
- Limites du port : [docs/FEASIBILITY.md](FEASIBILITY.md)
- Budget des partitions : [docs/SOURCES.md](SOURCES.md)
