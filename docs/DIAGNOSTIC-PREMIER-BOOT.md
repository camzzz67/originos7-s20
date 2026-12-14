# Diagnostic du premier démarrage — nouvelle base PD2609 + vendor d'usine x1s

Ce document remplace le diagnostic d'hier. La base a changé : le système est
toujours OriginOS 7 `PD2609` (Android 17), mais le `vendor` et l'`odm` sont
maintenant ceux d'usine du `x1s` (Android 11, `target-level` 4,
`ro.vndk.version=30`). Le noyau est Artisan `4.19.325-cip119-st3-ArtisanKRNL-v4.0.1`,
le `system` est en EROFS LZ4, et l'installeur écrit les partitions logiques une
par une.

Le but ne change pas : quand le téléphone ne démarre pas, avoir la cause écrite
sur la carte SD, sans PC et sans deviner.

Trois scripts, un fichier lisible pour le flash et un pour le boot :

| Script | Où | Quand | Fichier écrit |
|---|---|---|---|
| `diag-avant-flash.sh` | TWRP | avant le flash | `/external_sd/ORIGINOS7-DIAG.txt` (section AVANT) |
| `diag-apres-flash.sh` | TWRP | après le flash, sans redémarrer | le même fichier (section APRES) |
| `premier-demarrage.sh` | Android ou TWRP | quand le boot échoue | `/external_sd/ORIGINOS7-JOURNAL-<date>.txt` |

Le fichier de flash contient les deux sections. On l'envoie une seule fois.

## 0bis. Lire où ça s'arrête, dans cet ordre

Quatre commandes, dans cet ordre. Chacune répond à une question différente.
`tools/diag/diag.sh` écrit déjà les deux dernières en sections `hals` et
`logcat-boot`.

```sh
# 1. quels services vivent
lshal | grep -vE '^\s*$'

# 2. ce que le framework a demandé et n'a pas obtenu
logcat -d -b all | grep -iE 'Waiting for service|waitForService|is not declared in the vintf'

# 3. les quatre processus qui décident entre logo et écran d'accueil
for t in init vold keystore2 system_server; do echo "== $t"; logcat -d -b all | grep -i "$t" | tail -n 200; done

# 4. le détail d'un refus
logcat -d -b all | grep -iE 'failed to mount /data|vold.*metadata|keystore2.*(KeyMint|keymaster)|gatekeeper|avc: denied' | tail -n 300
```

### Les trois points à regarder en premier

| Point | Ce que tu lis | Ce que ça veut dire |
|---|---|---|
| Montage de `/data` | `failed to mount /data`, `vold` en boucle, `keystore2` muet | `vold` n'obtient pas la clé FBE : `keystore2` ou `keymaster` ne répond pas. Rien ne démarre sans `/data`. |
| `gatekeeper` | `Waiting for service android.hardware.gatekeeper` | Pas de verrouillage d'écran, et `LockSettingsService` peut bloquer le démarrage. HAL présent côté vendor (`VENDOR-GAPS.md` §10). |
| `composer` | `lshal` sans `android.hardware.graphics.composer`, ou `Cannot get composer` | SurfaceFlinger n'a pas d'écran à piloter : logo puis noir, alors que `system_server` tourne. |

Sur la carte SD, le journal écrit par `tools/diag/diag.sh` contient `lshal`, les
services nommés, les interfaces demandées, et les lignes de `init`, `vold`,
`keystore2` et `system_server`. Aucune de ces sections ne demande d'ordinateur :
`Advanced` > `Terminal` dans TWRP, puis `sh /external_sd/diag.sh --wait 900`.

## 0. Ce qui change pour le diagnostic

| Élément | Ancienne base | Nouvelle base | Conséquence |
|---|---|---|---|
| `system` | EROFS | EROFS **LZ4** | Vérifié sur le `boot.img` : EROFS, LZ4 et `incompat 0x1` sont supportés (section 4). |
| `vendor`, `odm` | ArtisanROM récent | **usine x1s, Android 11**, `target-level` 4 | Les HAL sont en VNDK 30. Un système Android 17 attend une compatibilité VINTF précise. |
| VNDK | — | `ro.vndk.version=30`, `mapping/30.0.cil`, `com.android.vndk.v30.apex` | Un apex ou un mapping absent bloque le linker et les services. |
| Noyau | Artisan v5 | Artisan **v4.0.1**, `4.19.325-cip119-st3` | `pstore` et `last_kmsg` sont présents (section 4). |
| Installeur | table `super` reconstruite | partitions logiques **une par une**, table `super` non touchée | Un flash raté peut laisser `system` neuf et `vendor` ancien. Il faut vérifier chaque partition, pas seulement la table. |
| TWRP | Artisan | Artisan | `lpdump`, `lpdumpd`, `sha256sum` sont dans le ramdisk (vérifié). |

La conséquence pratique : le verdict ne peut plus se contenter de « la table
super est bonne ». Il doit nommer la partition dont les octets ne sont pas ceux
du zip. C'est le travail de `diag-apres-flash.sh`.

## 1. Avant le flash

Le script lit l'état de référence : modèle, table `super`, mappers, tailles,
empreintes attendues, dernier journal de flash connu. Il n'écrit rien sur les
partitions.

Depuis un PC Windows, dans le dossier qui contient le script :

```
adb devices
adb push diag-avant-flash.sh /tmp/
adb shell sh /tmp/diag-avant-flash.sh
```

Sans PC, copier le script sur la carte SD, puis dans TWRP :
`Advanced` > `Terminal` :

```
sh /external_sd/diag-avant-flash.sh
```

Pour lire les empreintes attendues directement dans le zip :

```
sh /external_sd/diag-avant-flash.sh --zip /external_sd/OriginOS7-S20.zip
```

Le script extrait `images.sha256` et `FLASH-INFO.txt` du zip. Il ne hache pas
les 7 Gio du zip.

### Ce que le fichier contient

- `modele` : `ro.boot.em.model`, puis `/proc/cmdline`, puis `/proc/bootconfig`.
  Sur ce téléphone, la valeur attendue est `SM-G980F` ou `SM-G981B`.
- `lpdump` complet et `lpdump -s`. `lpdump` est un client : il parle au service
  `lpdumpd`. Si le service n'est pas lancé dans TWRP, le script lance
  `/system/bin/lpdumpd`, attend deux secondes et réessaie. Les deux codes de
  sortie sont écrits.
- `ls -l /dev/block/mapper`, le nom et la taille de chaque `dm-N`.
- Les tailles physiques de `boot`, `dtbo`, `vbmeta`, `super`, `userdata`,
  `metadata`, `persist`, lues dans `/sys/class/block/*/size`.
- La somme des partitions logiques comparée au budget `super` de
  `9 437 184 000` octets (9 000 Mio). `boot` doit faire 61 865 984 octets
  (59 Mio), `dtbo` 8 Mio.
- `images.sha256` : trois colonnes, `sha256  octets  nom`.
- Les dernières lignes du flash précédent, si `/tmp/recovery.log` existe.

Exemple de fin de fichier :

```
== RESULTAT ==
flash: pas encore execute dans cette session
etat: reference enregistree
sortie: /external_sd/ORIGINOS7-DIAG.txt
```

## 2. Après le flash

Ne pas redémarrer. Dans le même TWRP, avec le même câble :

```
adb push diag-apres-flash.sh /tmp/
adb shell sh /tmp/diag-apres-flash.sh --zip /external_sd/OriginOS7-S20.zip
```

Le script ajoute la section APRES au même fichier. Il lit de nouveau `lpdump`,
`lpdump -s`, les mappers et les tailles, puis calcule le SHA256 des sept images
écrites : `system`, `system_ext`, `product`, `vendor`, `odm`, `boot`, `dtbo`.

Le calcul lit environ 8,6 Gio. Compter 1 à 4 minutes. Le script écrit
`calcul sha256: system (<taille> Mio)...` avant chaque image.

Pour chaque partition, la ligne est :

```
system|7258865664|<sha256>|<sha256 du zip>|identique
vendor|1072431104|<sha256>|aucune|sans_reference
product|0|ABSENT||absent
```

Le verdict final est l'une de ces quatre phrases :

| Verdict | Sens | Action |
|---|---|---|
| `FLASH: COMPLET - 7 images, 7 empreintes identiques` | Les sept partitions sont présentes et leurs octets sont ceux du zip. | Le problème de boot n'est pas l'écriture. Passer au journal de premier démarrage. |
| `FLASH: DIFFERENT - N empreinte(s) differente(s)` | Une ou plusieurs partitions ne contiennent pas les octets du zip. | Reflasher le zip. Si la même partition diffère encore, elle est mal écrite ou le zip est abîmé. |
| `FLASH: INCOMPLET - N image(s) absente(s)` | Un mapper manque. La table `super` n'a pas la partition, ou le mapping a échoué. | Lire `lpdump` : la partition est-elle dans la table ? Si non, reflasher. Si oui, le mapper n'a pas été créé. |
| `FLASH: ECHEC - E1001 ...` | Le journal du flash contient un code d'erreur. | Le code nomme l'étape. `E1001 system failed`, `E3004` mauvais modèle, `E5001` sauvegarde `boot` impossible. |
| `FLASH: ECHEC - voir JOURNAL DU FLASH` | Le journal contient `failed`, `Failed` ou `Error` sans code reconnu. | Lire les 100 dernières lignes de la section `JOURNAL DU FLASH`. |

Si `images.sha256` est absent, le script hache quand même les partitions, mais
il ne peut pas comparer : le verdict est `PARTIEL`. Passer `--manifest` ou
`--zip` pour avoir la comparaison.

Le script accepte `--no-hash` pour sauter les 8,6 Gio. Dans ce cas, le verdict
ne dit rien sur les octets écrits.

## 3. Le premier démarrage : trois cas

Le script `premier-demarrage.sh` choisit son mode tout seul :
`getprop ro.twrp.version` non vide = TWRP, sinon Android. On peut forcer avec
`--twrp` ou `--android`.

Il écrit un seul fichier texte. Les journaux sont tronqués : 8 Mio pour
`logcat`, 4 Mio pour `dmesg`, 2 Mio pour `last_kmsg`, 200 Kio par entrée de
`dropbox`, `tombstone` ou `ANR`. Les rares fichiers `*.enc.z` de `pstore` sont
copiés bruts à côté du journal, pour être décompressés sur le PC.

### Cas (a) — `adbd` d'Android répond en USB

Le PC voit le téléphone :

```
adb devices
```

La ligne doit finir par `device`, pas `unauthorized` ni `offline`. Si elle dit
`unauthorized`, regarder l'écran et accepter la clé USB. Si l'écran est noir,
c'est le cas (b).

```
adb push premier-demarrage.sh /sdcard/
adb shell sh /sdcard/premier-demarrage.sh
adb pull /sdcard/ORIGINOS7-JOURNAL-20261213-153000.txt .
```

Remplacer la date par celle affichée à la fin du script. Le script collecte :

- `getprop` complet, `ro.boot.em.model`, `ro.vndk.version`,
  `sys.boot_completed`, `ro.boot.bootreason`, `ro.boot.verifiedbootstate`.
- `/proc/version`, `/proc/cmdline`, `/proc/bootconfig`.
- `dmesg`, puis `logcat -b kernel` si `dmesg` est vide. Sans root, `dmesg`
  peut être refusé ; le script essaie `su -c` (KernelSU) avec un délai de 20 s,
  pour ne pas bloquer si l'écran est noir et que la demande root ne peut pas
  être acceptée.
- `logcat -b all` et `logcat -b events`, fin seulement.
- `service list`, `ps -A`, `lshal`, `dumpsys activity services`,
  `dumpsys window` (focus, écran verrouillé).
- `dropbox`, `tombstones`, `ANR`, `pstore`, `last_kmsg`.
- L'état VNDK 30 : `/system/apex`, `/vendor/etc/selinux/mapping`,
  les 40 premières lignes de `30.0.cil`.

Commandes utiles à la main, si le script ne peut pas tourner :

```
adb shell getprop
adb shell dumpsys activity services
adb shell service list
adb shell logcat -d -b all -v threadtime
adb shell su -c dmesg
```

`logcat` montre les services Java qui meurent, les refus SELinux et les erreurs
de lien. `dmesg` montre le noyau, les montages EROFS et les pilotes. `getprop`
montre les propriétés du boot. `service list` montre quels services Binder sont
enregistrés.

### Alerte EROFS dans le journal

`premier-demarrage.sh` cherche les erreurs de montage EROFS dans tout le
journal. S'il en trouve, il place un bloc
`>>> ALERTE PRIORITAIRE : MONTAGE EROFS / SYSTEM` en tête du fichier, avant
le reste. Les textes exacts à reconnaître sont dans la section 4.5. Si le bloc
est absent, aucun motif n'a été trouvé.

### Cas (b) — `adbd` d'Android ne répond pas, mais TWRP démarre

C'est le cas important. Le système n'est pas assez vivant pour `adbd`, mais le
recovery l'est.

1. Éteindre, puis `Volume Haut` + `Power` jusqu'au logo TWRP.
2. Brancher le câble. `adb devices` doit afficher une ligne qui finit par
   `recovery`.
3. Pousser et lancer le script :

```
adb push premier-demarrage.sh /tmp/
adb shell sh /tmp/premier-demarrage.sh
```

Sans PC : copier le script sur la carte SD, puis `Advanced` > `Terminal` :

```
sh /external_sd/premier-demarrage.sh
```

Le script monte ce qui manque et ne formate rien :

```
mount /data
mount /persist
mount /metadata
```

`/data` est indispensable pour `dropbox`, `tombstones` et `ANR`. `/persist`
garde les données de calibration et quelques journaux. `/metadata` sert au
chiffrement et à la mise à jour ; on le lit, on ne le modifie pas.

Fichiers lus :

| Chemin | Ce qu'on y trouve |
|---|---|
| `/data/system/dropbox/` | Les rapports de crash et les journaux système, souvent en gzip. Le script les décompresse. |
| `/data/tombstones/` | Les tombstones des processus natifs : l'adresse du crash, la pile, la bibliothèque fautive. |
| `/data/anr/` | Les traces « Application Not Responding » : le service qui bloque le démarrage. |
| `/persist/` | Calibration, configuration opérateur, petits journaux. Le script extrait le texte. |
| `/cache/recovery/last_log`, `/tmp/recovery.log` | Le journal du flash et du recovery. |
| `/sys/fs/pstore/` | Le journal du noyau précédent, si un panic l'a écrit. |
| `/proc/last_kmsg` | Le journal du noyau précédent, en clair, 2 Mio. C'est la source principale. |

Ce qu'on peut lire dans `/proc/last_kmsg` ou `pstore` : le noyau du boot raté,
ses messages de montage, ses erreurs de pilote, et la panique s'il y en a une.
TWRP a son propre noyau : son `dmesg` décrit TWRP, pas le boot raté. Ne pas
confondre. Le journal du boot raté est `last_kmsg` ou `pstore`, pas `dmesg` de
TWRP.

Deux pièges :

- Si `/data` est chiffré et que TWRP ne le déchiffre pas, `dropbox`,
  `tombstones` et `ANR` sont illisibles. TWRP demande le mot de passe ou le
  schéma au démarrage. Ne pas formater pour autant : on perdrait les preuves.
- TWRP peut réutiliser la région `log_kernel`. Regarder les premières lignes
  de `last_kmsg` (version du noyau, date) : si elles parlent de TWRP et pas du
  système, le journal est déjà écrasé.

Pour lire les propriétés de la ROM sans système, monter `System` et `Vendor`
dans TWRP, puis :

```
cat /system/build.prop | grep -E 'ro.build.version.release|ro.vndk.version'
cat /vendor/build.prop | grep -E 'ro.vndk.version|ro.build.version.release'
ls -l /system/apex | grep vndk
ls -l /vendor/etc/selinux/mapping
head -40 /vendor/etc/selinux/mapping/30.0.cil
```

C'est le contrôle direct de la nouvelle base : Android 17 d'un côté, vendor
Android 11 et VNDK 30 de l'autre.

### Cas (c) — rien ne démarre

Ni `adbd` d'Android, ni TWRP. Aucun noyau ne tourne, donc aucun journal n'est
lisible. `last_kmsg` et `pstore` sont dans la RAM : ils survivent à un reset
forcé, mais il faut un noyau (TWRP) pour les lire. Sans TWRP, il n'y a rien à
envoyer.

Ce qu'on peut encore faire :

1. Reset forcé : `Volume Bas` + `Power` pendant 10 secondes. Ne pas retirer la
   batterie : cela effacerait la RAM et les traces.
2. Réessayer TWRP : `Volume Haut` + `Power`. S'il démarre, on repasse au cas (b).
3. Mode download : `Volume Bas` + `Power`, puis `Volume Haut` pour confirmer.
   Si Odin voit le téléphone, le bootloader vit ; le noyau ou le système est en
   cause. C'est le seul signal disponible.
4. Si le mode download ne répond pas non plus : téléphone bloqué au niveau
   bootloader. Il faut le firmware stock avec Odin, ou le service center. Il
   n'y a pas de journal à récupérer.

Ne pas effacer `EFS`, `persist` ou `metadata` pour « voir ». Ces partitions ne
se reconstruisent pas toujours.

## 4. Noyau du `boot.img` : EROFS, LZ4 et pstore

### 4.1 Le fichier est bien celui du dépôt

J'ai téléchargé seulement `boot.img` dans `OriginOS7-base-x1s.zip`
(release `base-v1.0.0`), par requêtes HTTP `Range` : l'entrée du zip est
compressée en deflate (20 580 947 octets), et le fichier obtenu fait
67 108 864 octets.

| Contrôle | Valeur lue | Référence du dépôt | Résultat |
|---|---|---|---|
| Taille du `boot.img` | 67 108 864 octets | `reports/last-run.md` ligne 302, `images.sha256` de la release | identique |
| SHA256 du `boot.img` | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` | même ligne, et `images.sha256` | identique |
| Nom d'en-tête | `SRPSI19A018KU` | `kernel/build-kernel.sh`, `docs/KERNEL.md` | identique |
| Taille du noyau | 43 888 656 octets | aucune valeur séparée dans le dépôt | calculée |
| SHA256 du noyau | `3ca643d8e76e0d680875565acf5985f231eed635e64c4b5d39b201506e9bd9e9` | aucune valeur séparée dans le dépôt | calculée |
| Version du noyau | `4.19.325-cip119-st3-ArtisanKRNL-v4.0.1` | `docs/KERNEL.md`, base `x1s` | identique |

Le dépôt ne stocke pas de hash séparé du noyau. Il stocke le hash du
`boot.img` (ci-dessus) et `kernel/verify-boot.py` vérifie que la section noyau
est bien l'`Image` compilé. Le nom `SRPSI19A018KU`, la version et le hash du
`boot.img` concordent : c'est le noyau de la base `x1s`.

L'en-tête est en version 2, pages de 2 048 octets, cmdline
`androidboot.hardware=exynos990 loop.max_part=7`. Le noyau est à l'offset
2 048. La chaîne de compilation est
`Android (8490178, based on r450784d) clang version 14.0.6`, du
17 octobre 2026.

Pour vérifier le boot réellement installé sur le téléphone, dans TWRP :

```
dd if=/dev/block/by-name/boot bs=1M count=64 | sha256sum
```

Le hash doit être `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243`.
S'il diffère, le boot installé n'est pas celui de la base `x1s`.

### 4.2 Configuration EROFS et LZ4

Lignes exactes lues dans la configuration embarquée (`IKCONFIG`) du noyau :

```
CONFIG_EROFS_FS=y
CONFIG_EROFS_FS_XATTR=y
CONFIG_EROFS_FS_POSIX_ACL=y
CONFIG_EROFS_FS_SECURITY=y
CONFIG_EROFS_FS_ZIP=y
CONFIG_EROFS_FS_PCPU_KTHREAD=y
CONFIG_EROFS_FS_PCPU_KTHREAD_HIPRI=y
CONFIG_LZ4_COMPRESS=y
CONFIG_LZ4_DECOMPRESS=y
```

`CONFIG_EROFS_FS_ZIP` sélectionne `LZ4_DECOMPRESS` dans le `Kconfig` EROFS,
et les deux options sont aussi posées directement. `LZ4_COMPRESS` sert à
compresser, pas à monter ; c'est `LZ4_DECOMPRESS` qui compte ici.

Il n'y a pas de `CONFIG_EROFS_FS_ZIP_LZMA` : le noyau 4.19 de cette branche ne
connaît que LZ4 pour EROFS. Ce n'est pas un problème, notre image est en LZ4.

### 4.3 Le bit `incompat 0x1`

Dans la source du noyau (`fs/erofs/erofs_fs.h`) :

```
#define EROFS_FEATURE_INCOMPAT_LZ4_0PADDING   0x00000001
#define EROFS_ALL_FEATURE_INCOMPAT            \
    (EROFS_FEATURE_INCOMPAT_LZ4_0PADDING | \
     EROFS_FEATURE_INCOMPAT_COMPR_CFGS | \
     EROFS_FEATURE_INCOMPAT_BIG_PCLUSTER)
```

`fs/erofs/super.c` refuse seulement les bits inconnus :

```
if (feature & (~EROFS_ALL_FEATURE_INCOMPAT)) {
    erofs_err(sb, "unidentified incompatible feature %x, please upgrade kernel version", ...);
    return false;
}
```

Le bit `0x1` est donc connu. `fs/erofs/decompressor.c` a le chemin
`support_0padding` et appelle `LZ4_arm64_decompress_safe` ou
`LZ4_arm64_decompress_safe_partial`. Ces symboles et les messages d'erreur
sont présents dans le binaire du noyau.

Les blocs de 4 Kio passent aussi : le superblock EROFS utilise
`blkszbits = 12`, et `super.c` refuse seulement `blkszbits` plus grand que
`PAGE_SHIFT`. Le noyau a `CONFIG_ARM64_4K_PAGES=y` : `PAGE_SHIFT` vaut 12,
donc `blkszbits = 12` est accepté.

`CONFIG_EROFS_FS_XATTR`, `CONFIG_EROFS_FS_SECURITY` et
`CONFIG_EROFS_FS_POSIX_ACL` sont là : les labels SELinux écrits par
`mkfs.erofs --file-contexts` peuvent être lus.

### 4.4 Conclusion sur le montage

**Oui.** Ce noyau sait monter une image EROFS LZ4 valide, en blocs de 4 Kio,
avec `incompat 0x1`. Il ne manque rien côté noyau : EROFS est activé, la
compression ZIP est activée, LZ4 décompresse, le bit 0padding est accepté, et
les xattrs de sécurité sont lus.

Ce qui peut encore empêcher le montage n'est pas le noyau :

- l'image elle-même : magic EROFS, checksum, `blkszbits` autre que 12, ou un
  autre bit `incompat` inconnu ;
- la partition logique : mapper absent, taille trop petite, ou table `super`
  sans l'entrée `system` ;
- le fichier écrit : une image tronquée ou un hash différent (le script
  d'après flash le dit).

### 4.5 Lignes exactes à chercher si le montage échoue

Le noyau écrit ces lignes dans `dmesg` et dans `last_kmsg`. Le préfixe réel
est `erofs: (device dm-N):` (le numéro dépend du mapper).

| Texte exact | Sens |
|---|---|
| `erofs: (device dm-N): unidentified incompatible feature 1, please upgrade kernel version` | Le noyau ne connaît pas le bit `0x1`. Ne doit pas arriver avec ce noyau. |
| `erofs: (device dm-N): cannot read erofs superblock` | Lecture du superblock impossible : mapper ou taille. |
| `erofs: (device dm-N): cannot find valid erofs superblock` | Magic ou superblock invalide. |
| `erofs: (device dm-N): try to load compressed fs when compression is disabled` | Noyau sans `CONFIG_EROFS_FS_ZIP`. |
| `erofs: (device dm-N): try to load compressed fs with unsupported algorithms 1` | Algorithme LZ4 absent. |
| `erofs: (device dm-N): failed to decompress ...` | Bloc LZ4 abîmé ou image tronquée. |
| `erofs: (device dm-N): blkszbits 12 isn't supported on this platform` | Taille de bloc incompatible avec la page. |
| `init: Failed to mount /system: Invalid argument` | Ligne de `first_stage_mount.cpp` (`PLOG(ERROR) << "Failed to mount /system"`). |
| `Failed to mount /system` | Même message dans `logcat`, souvent avec le tag `init` ou `fs_mgr`. |

La ligne `Failed to mount /system` est celle de `system/core/init/first_stage_mount.cpp`
(Android 17) : `PLOG(ERROR) << "Failed to mount /system";`. Le montage de
`/system` se fait avant `logcat` : chercher d'abord dans `dmesg` et
`last_kmsg`. `logcat` la reprend si le système va assez loin pour démarrer
`logd`.

`premier-demarrage.sh` cherche tous ces motifs dans le journal, et place les
lignes trouvées dans un bloc `>>> ALERTE PRIORITAIRE : MONTAGE EROFS / SYSTEM`
en tête du fichier. Si le bloc est absent, aucun motif n'a été trouvé.

### 4.6 `pstore` et `last_kmsg` dans ce noyau

C'est bien le noyau Android, celui qui tourne quand le système démarre :

```
CONFIG_PSTORE=y
CONFIG_PSTORE_RAM=y
CONFIG_PSTORE_CONSOLE=y
CONFIG_PSTORE_PMSG=y
CONFIG_PSTORE_COMPRESS=y
CONFIG_PSTORE_COMPRESS_DEFAULT="deflate"
CONFIG_DEBUG_SNAPSHOT=y
CONFIG_SEC_DEBUG_LAST_KMSG=y
CONFIG_IKCONFIG=y
CONFIG_IKCONFIG_PROC=y
```

Le branchement est le même que celui décrit pour TWRP :
`lib/debug-snapshot-pstore.c` enregistre `ramoops` sur la région
`log_pstore`, avec `record_size = mem_size / 2` et
`pmsg_size = mem_size / 2`. Il n'y a pas de `console_size`.

Conséquences :

| Fichier attendu | Contenu |
|---|---|
| `/proc/last_kmsg` | Journal du boot précédent, en clair, depuis `log_kernel`. À lire en premier. |
| `/sys/fs/pstore/dmesg-ramoops-0` | Journal noyau écrit sur panic/oops. Peut être `.enc.z`. |
| `/sys/fs/pstore/pmsg-ramoops-0` | Messages `pmsg`. Peut être `.enc.z`. |
| `/sys/fs/pstore/console-ramoops-0` | Absent : pas de zone console dans ce pilote. |

Un `pstore` vide ne veut pas dire « pas de journal » : le bootloader peut
avoir désactivé `log_pstore`, ou le boot raté n'a pas paniqué. Une boucle de
service ne panique pas. Dans les deux cas, `/proc/last_kmsg` reste la source.

### 4.7 Refaire le contrôle

Pour relire la configuration du `boot.img` sur le PC (Python 3) :

```
python -c "import sys,zlib; d=open(sys.argv[1],'rb').read(); s=d.find(b'IKCFG_ST'); e=d.find(b'IKCFG_ED',s); t=zlib.decompressobj(31).decompress(d[s+8:e]).decode(); print('\n'.join(l for l in t.splitlines() if l.startswith(('CONFIG_EROFS','CONFIG_LZ4','CONFIG_PSTORE','CONFIG_DEBUG_SNAPSHOT','CONFIG_IKCONFIG','CONFIG_SEC_DEBUG_LAST_KMSG'))))" boot.img
```

Cette commande a produit les lignes de la section 4.2 sur le `boot.img` de la
release. Si `python` n'est pas reconnu, essayer `python3` ou `py`.

## 5. Procédure courte en sept étapes

1. **Ne rien formater, ne rien effacer.** Noter ce que l'écran montre (noir,
   logo Samsung, logo vivo, animation, redémarrage) et combien de temps tu as
   attendu avant de forcer TWRP.
2. **Brancher le câble et tester `adb`.** Sur le PC :
   `adb devices`. Si la ligne finit par `device`, c'est le cas (a) :
   `adb push premier-demarrage.sh /sdcard/`, puis
   `adb shell sh /sdcard/premier-demarrage.sh`, puis `adb pull`.
3. **Si `adb` ne voit pas Android**, éteindre et forcer TWRP :
   `Volume Haut` + `Power`. Rebrancher. `adb devices` doit afficher `recovery`.
4. **Dans TWRP**, pousser le script et le lancer :
   `adb push premier-demarrage.sh /tmp/` puis
   `adb shell sh /tmp/premier-demarrage.sh`. Sans PC, copier le script sur la
   carte SD et taper `sh /external_sd/premier-demarrage.sh`.
5. **Récupérer le fichier.** Il est dans `/external_sd/ORIGINOS7-JOURNAL-...txt`.
   Sinon dans `/tmp`. Sur le PC :
   `adb pull /external_sd/ORIGINOS7-JOURNAL-20261213-153000.txt .`
6. **Si TWRP ne démarre pas**, passer en mode download
   (`Volume Bas` + `Power`, puis `Volume Haut`). Si Odin voit le téléphone, le
   bootloader vit mais il n'y a pas de journal : c'est le cas (c). Ne pas
   effacer `EFS`, `persist` ou `metadata`.
7. **Envoyer le fichier** et répondre à quatre questions : ce que l'écran
   montre, le temps d'attente, l'ordre exact du flash, et si `Format Data` a été
   fait. Ne pas envoyer une capture d'écran à la place du journal.

## 6. Ce que je n'ai pas pu vérifier

- **Aucune exécution sur un vrai S20.** Les trois scripts passent `dash -n` et
  tournent sur une fausse racine TWRP (sept images factices, empreintes
  identiques puis volontairement fausses, alerte EROFS). Le cas réel, avec
  `lpdumpd`, KernelSU et un `/data` chiffré, n'a pas été essayé.
- **L'image `system.img` elle-même.** Elle n'est pas téléchargée (environ
  7,5 Gio). Les champs `-zlz4hc`, blocs de 4 Kio et `incompat 0x1` viennent de
  ta description. La partie noyau est prouvée ; le superblock de l'image ne
  l'est pas. Si l'image porte un autre bit `incompat`, le montage peut encore
  échouer.
- **Le montage réel** de cette image sur le téléphone. Le noyau est vérifié,
  mais je n'ai pas lancé le montage.
- **`lpdump -s` dans ce TWRP.** Le binaire est un client du service
  `lpdumpd`. Le script démarre le service s'il manque, mais je n'ai pas vu la
  sortie réelle. Le dump complet et les tailles des mappers restent écrits.
- **Le déchiffrement de `/data`** par TWRP avec le code du propriétaire.
- **Les marqueurs exacts du nouvel installeur.** Le script cherche les codes
  `E1001`, `E3004`, `E500x` et les mots `Flashing`, `Done`, `failed`, puis copie
  les 100 dernières lignes. Si le nouvel installeur écrit autre chose, le
  journal brut est quand même dans le fichier.
- **L'activation de `log_pstore`** par le bootloader. La configuration est
  présente dans le noyau, mais la région peut être désactivée au démarrage.
  `/proc/last_kmsg` reste alors la source.
- **Un hash de noyau stocké dans le dépôt.** Il n'y en a pas : le dépôt épingle
  le hash du `boot.img`, et `kernel/verify-boot.py` compare la section noyau à
  l'`Image` compilé. Le hash du noyau calculé ici est
  `3ca643d8e76e0d680875565acf5985f231eed635e64c4b5d39b201506e9bd9e9`.

Ce qui est vérifié : le `boot.img` de la release `base-v1.0.0` (taille, SHA256,
nom `SRPSI19A018KU`, noyau de 43 888 656 octets, version 4.19.325) ; sa
configuration EROFS/LZ4/pstore ; le support du bit `incompat 0x1` dans la
source et dans le binaire ; la présence de `lpdump`, `lpdumpd`, `lptools`,
`sha256sum`, `getprop`, `gzip` et `unzip` dans le ramdisk TWRP ; la syntaxe et
le comportement des scripts sur une fausse racine, y compris l'alerte EROFS.

## 7. Scripts complets

Les trois scripts sont aussi dans `tools/boot-diag/`. Les voici en entier.

### 7.1 `diag-avant-flash.sh`

```sh
#!/system/bin/sh
# diag-avant-flash.sh - etat du telephone AVANT le flash, depuis TWRP.
#
# Usage, dans le terminal TWRP :
#   sh diag-avant-flash.sh [/external_sd | /tmp | <dossier>]
#   sh diag-avant-flash.sh --zip /external_sd/OriginOS7-S20.zip
#   sh diag-avant-flash.sh --manifest /external_sd/images.sha256
#
# Ecrit UN SEUL fichier texte : <dossier>/ORIGINOS7-DIAG.txt
# Le script d'apres flash ajoute sa section au meme fichier.
#
# Lecture seule : aucun flash, aucun formatage, aucun reboot, aucun envoi.
# POSIX sh (toybox). Chaque outil est teste avant usage.

set -u

VERSION="2.0"
MODE="avant"
DEV="${DIAG_DEV:-/dev}"
SYS="${DIAG_SYS:-/sys}"
SUPER_BUDGET=9437184000
OUT=""
OUTDIR=""
ZIP="${DIAG_ZIP:-}"
MAN="${DIAG_MANIFEST:-}"

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

case "${1:-}" in
  -h|--help)
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

while [ $# -gt 0 ]; do
  case "$1" in
    --zip)
      [ $# -ge 2 ] || { say "ERREUR : --zip sans valeur"; exit 2; }
      ZIP=$2; shift 2 ;;
    --manifest)
      [ $# -ge 2 ] || { say "ERREUR : --manifest sans valeur"; exit 2; }
      MAN=$2; shift 2 ;;
    -h|--help)
      sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)
      OUTDIR=$1; shift ;;
  esac
done

# --- choose the output folder ---------------------------------------------

pick_out() {
  for d in "$1" /external_sd /sdcard1 /usb-otg /tmp; do
    [ -n "$d" ] || continue
    [ -d "$d" ] || continue
    if ( : >> "$d/.originos7-write-test" ) 2>/dev/null; then
      rm -f "$d/.originos7-write-test" 2>/dev/null || true
      OUT="$d/ORIGINOS7-DIAG.txt"
      return 0
    fi
  done
  return 1
}

if ! pick_out "$OUTDIR"; then
  say "ERREUR : aucun dossier accessible en ecriture."
  say "Monte la carte SD (TWRP > Mount > Micro SD card) ou utilise /tmp."
  say "Exemple : sh diag-avant-flash.sh /tmp"
  exit 1
fi

put() { printf '%s\n' "$*" >> "$OUT"; printf '%s\n' "$*"; }
sec() { put ""; put "----------------------------------------------------------------"; put "== $* =="; put "----------------------------------------------------------------"; }

# --- helpers ---------------------------------------------------------------

# dev_size <path> -> bytes, 0 when unknown
dev_size() {
  p=$1
  [ -e "$p" ] || { printf '0'; return; }
  t=$(readlink "$p" 2>/dev/null || true)
  b=$(basename "${t:-$p}")
  for s in "$SYS/class/block/$b/size" "$SYS/block/$b/size"; do
    if [ -r "$s" ]; then
      v=$(cat "$s" 2>/dev/null | tr -d ' \n')
      case "${v:-}" in
        ''|*[!0-9]*) : ;;
        *) printf '%s' "$((v * 512))"; return ;;
      esac
    fi
  done
  printf '0'
}

# by_name <name> -> path or empty
by_name() {
  [ -n "$BY" ] || return 0
  [ -e "$BY/$1" ] && printf '%s' "$BY/$1"
}

# lpdump_try <args...> : run lpdump, start lpdumpd once if the service is down
LPD_STARTED=0
lpdump_try() {
  $LPD "$@" 2>&1
  rc=$?
  if [ $rc -ne 0 ] && [ "$LPD_STARTED" -eq 0 ]; then
    LPD_STARTED=1
    if [ -x /system/bin/lpdumpd ]; then
      if have pgrep; then
        pgrep lpdumpd >/dev/null 2>&1 || /system/bin/lpdumpd >/dev/null 2>&1 &
      else
        ps 2>/dev/null | grep -q '[l]pdumpd' || /system/bin/lpdumpd >/dev/null 2>&1 &
      fi
      sleep 2
      say "  (lpdumpd lance, nouvel essai)"
      $LPD "$@" 2>&1
      rc=$?
    fi
  fi
  return $rc
}

# --- identify the phone ----------------------------------------------------

MODEL=$(getprop ro.boot.em.model 2>/dev/null || true)
if [ -z "${MODEL:-}" ] && [ -r /proc/cmdline ]; then
  MODEL=$(tr ' ' '\n' < /proc/cmdline 2>/dev/null | sed -n 's/^androidboot\.em\.model=//p' | head -n 1)
fi
if [ -z "${MODEL:-}" ] && [ -r /proc/bootconfig ]; then
  MODEL=$(grep -m1 'em\.model' /proc/bootconfig 2>/dev/null | sed 's/.*= *//;s/"//g')
fi

put "ORIGINOS7 - DIAGNOSTIC DE FLASH"
put "outil: diag-avant-flash.sh v$VERSION"
put "mode: avant flash"
put "date: $(date 2>/dev/null || echo inconnue)"
put "dossier: $OUT"

sec "IDENTITE"
put "modele: ${MODEL:-inconnu}"
put "device: $(getprop ro.product.device 2>/dev/null || echo inconnu)"
put "fingerprint: $(getprop ro.build.fingerprint 2>/dev/null || echo inconnu)"
put "twrp: $(getprop ro.twrp.version 2>/dev/null || echo inconnu)"
put "verifiedbootstate: $(getprop ro.boot.verifiedbootstate 2>/dev/null || echo inconnu)"
put "selinux: $(cat /sys/fs/selinux/enforce 2>/dev/null || echo inconnu)"
put "uptime: $(cat /proc/uptime 2>/dev/null || echo inconnu)"
put "noyau_twrp: $(cat /proc/version 2>/dev/null || echo inconnu)"

# --- super table -----------------------------------------------------------

BY=""
for d in "$DEV/block/by-name" "$DEV/block/bootdevice/by-name" \
         "$DEV"/block/platform/*/by-name "$DEV"/block/platform/*/*/by-name; do
  if [ -d "$d" ]; then BY=$d; break; fi
done

LPD=""
if have lpdump; then LPD=lpdump
elif [ -x /system/bin/lpdump ]; then LPD=/system/bin/lpdump
fi

sec "TABLE SUPER - lpdump"
if [ -n "$LPD" ]; then
  put "[lpdump]"
  lpdump_try >> "$OUT"
  put "code_lpdump=$?"
  put ""
  put "[lpdump -s]"
  lpdump_try -s >> "$OUT"
  put "code_lpdump_s=$?"
else
  put "lpdump: absent de ce TWRP"
fi

sec "TABLE SUPER - mappers"
put "[ls -l $DEV/block/mapper]"
if [ -d "$DEV/block/mapper" ]; then
  ls -l "$DEV/block/mapper" >> "$OUT" 2>&1
else
  put "dossier $DEV/block/mapper absent"
fi
put ""
put "[nom|octets|mio]"
SUM=0
MN=0
for m in "$DEV"/block/mapper/*; do
  [ -e "$m" ] || continue
  n=$(basename "$m")
  b=$(dev_size "$m")
  case "${b:-}" in ''|*[!0-9]*) b=0 ;; esac
  put "$n|$b|$((b / 1048576))"
  SUM=$((SUM + b))
  MN=$((MN + 1))
done
put "mappers|$MN"
put "somme_logique|$SUM|$((SUM / 1048576))"
put "budget_super|$SUPER_BUDGET|$((SUPER_BUDGET / 1048576))"
if [ "$SUM" -gt "$SUPER_BUDGET" ]; then
  put "ETAT_SUPER: DEPASSEMENT"
elif [ "$SUM" -gt 0 ]; then
  put "ETAT_SUPER: dans le budget"
else
  put "ETAT_SUPER: aucun mapper (normal avant le premier flash)"
fi

# --- partition sizes -------------------------------------------------------

sec "TAILLES PHYSIQUES"
put "by_name: ${BY:-aucun}"
put "nom|octets|mio|chemin"
for p in boot dtbo vbmeta super userdata metadata persist misc; do
  path=$(by_name "$p")
  if [ -n "$path" ]; then
    b=$(dev_size "$path")
    case "${b:-}" in ''|*[!0-9]*) b=0 ;; esac
    put "$p|$b|$((b / 1048576))|$path"
  else
    put "$p|absent|0|-"
  fi
done
put ""
put "[/proc/partitions]"
cat /proc/partitions >> "$OUT" 2>/dev/null || put "absent"
put ""
put "[montages]"
cat /proc/mounts >> "$OUT" 2>/dev/null || put "absent"

# --- expected hashes -------------------------------------------------------

sec "EMPREINTES ATTENDUES"
put "zip: ${ZIP:-non fourni}"
if [ -n "$ZIP" ]; then
  if [ -r "$ZIP" ]; then
    put "zip_octets: $(wc -c < "$ZIP" 2>/dev/null | tr -d ' ')"
    if have unzip; then
      if unzip -p "$ZIP" FLASH-INFO.txt > /tmp/originos7-flash-info.txt 2>/dev/null; then
        put ""
        put "[FLASH-INFO.txt du zip]"
        cat /tmp/originos7-flash-info.txt >> "$OUT" 2>/dev/null
      fi
      if unzip -p "$ZIP" images.sha256 > /tmp/originos7-images.sha256 2>/dev/null; then
        MAN=/tmp/originos7-images.sha256
      fi
    else
      put "unzip absent : FLASH-INFO.txt non lu"
    fi
  else
    put "zip illisible : $ZIP"
  fi
fi

if [ -n "$MAN" ] && [ -r "$MAN" ]; then
  put ""
  put "manifeste: $MAN"
  put "[sha256  octets  nom]"
  cat "$MAN" >> "$OUT" 2>/dev/null
else
  put ""
  put "manifeste: absent"
  put "Sans images.sha256, le script d'apres flash hache les partitions"
  put "mais ne peut pas comparer aux empreintes du zip."
fi

# --- previous flash, if any ------------------------------------------------

sec "DERNIER FLASH CONNU"
if [ -r /tmp/recovery.log ]; then
  put "recovery.log: present"
  grep -E 'OriginOS7|Flashing|Installing|E1001|E3004|E500|Done\.' /tmp/recovery.log 2>/dev/null \
    | tail -n 60 >> "$OUT"
else
  put "recovery.log: absent"
fi

sec "RESULTAT"
put "flash: pas encore execute dans cette session"
put "etat: reference enregistree"
put "sortie: $OUT"

say ""
say "Fichier pret : $OUT"
say "Apres le flash, lance : sh diag-apres-flash.sh $OUTDIR"
say "Il ajoute la section APRES au meme fichier. Envoie ce seul fichier."
```

### 7.2 `diag-apres-flash.sh`

```sh
#!/system/bin/sh
# diag-apres-flash.sh - etat du telephone APRES le flash, depuis TWRP.
#
# Usage, dans le terminal TWRP, sans quitter le recovery :
#   sh diag-apres-flash.sh [/external_sd | /tmp | <dossier>]
#   sh diag-apres-flash.sh --zip /external_sd/OriginOS7-S20.zip
#   sh diag-apres-flash.sh --manifest /external_sd/images.sha256
#
# Ajoute une section au MEME fichier que le script d'avant flash :
#   <dossier>/ORIGINOS7-DIAG.txt
#
# Il lit la table super, les tailles, le journal du flash, puis calcule le
# SHA256 des sept images ecrites et le compare a images.sha256 du zip.
#
# Lecture seule sur les partitions. Le calcul des empreintes lit environ
# 8,6 Gio : compte 1 a 4 minutes. Aucun formatage, aucun reboot.

set -u

VERSION="2.0"
MODE="apres"
DEV="${DIAG_DEV:-/dev}"
SYS="${DIAG_SYS:-/sys}"
SUPER_BUDGET=9437184000
OUT=""
OUTDIR=""
ZIP="${DIAG_ZIP:-}"
MAN="${DIAG_MANIFEST:-}"

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

case "${1:-}" in
  -h|--help)
    sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

while [ $# -gt 0 ]; do
  case "$1" in
    --zip)
      [ $# -ge 2 ] || { say "ERREUR : --zip sans valeur"; exit 2; }
      ZIP=$2; shift 2 ;;
    --manifest)
      [ $# -ge 2 ] || { say "ERREUR : --manifest sans valeur"; exit 2; }
      MAN=$2; shift 2 ;;
    --no-hash)
      NOHASH=1; shift ;;
    -h|--help)
      sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)
      OUTDIR=$1; shift ;;
  esac
done
NOHASH="${NOHASH:-0}"

pick_out() {
  for d in "$1" /external_sd /sdcard1 /usb-otg /tmp; do
    [ -n "$d" ] || continue
    [ -d "$d" ] || continue
    if ( : >> "$d/.originos7-write-test" ) 2>/dev/null; then
      rm -f "$d/.originos7-write-test" 2>/dev/null || true
      OUT="$d/ORIGINOS7-DIAG.txt"
      return 0
    fi
  done
  return 1
}

if ! pick_out "$OUTDIR"; then
  say "ERREUR : aucun dossier accessible en ecriture."
  say "Monte la carte SD (TWRP > Mount > Micro SD card) ou utilise /tmp."
  exit 1
fi

put() { printf '%s\n' "$*" >> "$OUT"; printf '%s\n' "$*"; }
sec() { put ""; put "----------------------------------------------------------------"; put "== $* =="; put "----------------------------------------------------------------"; }

# --- helpers ---------------------------------------------------------------

dev_size() {
  p=$1
  [ -e "$p" ] || { printf '0'; return; }
  t=$(readlink "$p" 2>/dev/null || true)
  b=$(basename "${t:-$p}")
  for s in "$SYS/class/block/$b/size" "$SYS/block/$b/size"; do
    if [ -r "$s" ]; then
      v=$(cat "$s" 2>/dev/null | tr -d ' \n')
      case "${v:-}" in
        ''|*[!0-9]*) : ;;
        *) printf '%s' "$((v * 512))"; return ;;
      esac
    fi
  done
  printf '0'
}

by_name() {
  [ -n "$BY" ] || return 0
  [ -e "$BY/$1" ] && printf '%s' "$BY/$1"
}

# ref_for <partition> -> "hash size" from the manifest, empty when absent
ref_for() {
  [ -n "$MAN" ] && [ -r "$MAN" ] || return 0
  want=$1
  while read -r h s n; do
    [ -n "${h:-}" ] || continue
    b=${n##*/}
    b=${b%.img}
    if [ "$b" = "$want" ]; then
      printf '%s %s\n' "$h" "$s"
      return 0
    fi
  done < "$MAN"
}

# sha_dev <device> <bytes> : SHA256 of exactly <bytes>, or of the whole device
sha_dev() {
  dev=$1
  size=${2:-0}
  case "${size:-}" in ''|*[!0-9]*) size=0 ;; esac
  if [ "$size" -gt 0 ] && [ $((size % 4096)) -eq 0 ]; then
    full=$((size / 1048576))
    rem4=$(((size % 1048576) / 4096))
    {
      dd if="$dev" bs=1048576 count="$full" 2>/dev/null
      if [ "$rem4" -gt 0 ]; then
        dd if="$dev" bs=4096 skip=$((full * 256)) count="$rem4" 2>/dev/null
      fi
    } | sha256sum 2>/dev/null | cut -d' ' -f1
  else
    dd if="$dev" bs=1048576 2>/dev/null | sha256sum 2>/dev/null | cut -d' ' -f1
  fi
}

LPD_STARTED=0
lpdump_try() {
  $LPD "$@" 2>&1
  rc=$?
  if [ $rc -ne 0 ] && [ "$LPD_STARTED" -eq 0 ]; then
    LPD_STARTED=1
    if [ -x /system/bin/lpdumpd ]; then
      if have pgrep; then
        pgrep lpdumpd >/dev/null 2>&1 || /system/bin/lpdumpd >/dev/null 2>&1 &
      else
        ps 2>/dev/null | grep -q '[l]pdumpd' || /system/bin/lpdumpd >/dev/null 2>&1 &
      fi
      sleep 2
      say "  (lpdumpd lance, nouvel essai)"
      $LPD "$@" 2>&1
      rc=$?
    fi
  fi
  return $rc
}

# --- identity and state ----------------------------------------------------

MODEL=$(getprop ro.boot.em.model 2>/dev/null || true)
if [ -z "${MODEL:-}" ] && [ -r /proc/cmdline ]; then
  MODEL=$(tr ' ' '\n' < /proc/cmdline 2>/dev/null | sed -n 's/^androidboot\.em\.model=//p' | head -n 1)
fi

put "ORIGINOS7 - DIAGNOSTIC DE FLASH"
put "outil: diag-apres-flash.sh v$VERSION"
put "mode: apres flash"
put "date: $(date 2>/dev/null || echo inconnue)"
put "dossier: $OUT"

sec "IDENTITE"
put "modele: ${MODEL:-inconnu}"
put "device: $(getprop ro.product.device 2>/dev/null || echo inconnu)"
put "fingerprint: $(getprop ro.build.fingerprint 2>/dev/null || echo inconnu)"
put "twrp: $(getprop ro.twrp.version 2>/dev/null || echo inconnu)"
put "verifiedbootstate: $(getprop ro.boot.verifiedbootstate 2>/dev/null || echo inconnu)"
put "uptime: $(cat /proc/uptime 2>/dev/null || echo inconnu)"

BY=""
for d in "$DEV/block/by-name" "$DEV/block/bootdevice/by-name" \
         "$DEV"/block/platform/*/by-name "$DEV"/block/platform/*/*/by-name; do
  if [ -d "$d" ]; then BY=$d; break; fi
done

LPD=""
if have lpdump; then LPD=lpdump
elif [ -x /system/bin/lpdump ]; then LPD=/system/bin/lpdump
fi

sec "TABLE SUPER APRES FLASH - lpdump"
if [ -n "$LPD" ]; then
  put "[lpdump]"
  lpdump_try >> "$OUT"
  put "code_lpdump=$?"
  put ""
  put "[lpdump -s]"
  lpdump_try -s >> "$OUT"
  put "code_lpdump_s=$?"
else
  put "lpdump: absent de ce TWRP"
fi

sec "MAPPERS APRES FLASH"
put "[ls -l $DEV/block/mapper]"
if [ -d "$DEV/block/mapper" ]; then
  ls -l "$DEV/block/mapper" >> "$OUT" 2>&1
else
  put "dossier $DEV/block/mapper absent"
fi
put ""
put "[nom|octets|mio]"
SUM=0
MN=0
for m in "$DEV"/block/mapper/*; do
  [ -e "$m" ] || continue
  n=$(basename "$m")
  b=$(dev_size "$m")
  case "${b:-}" in ''|*[!0-9]*) b=0 ;; esac
  put "$n|$b|$((b / 1048576))"
  SUM=$((SUM + b))
  MN=$((MN + 1))
done
put "mappers|$MN"
put "somme_logique|$SUM|$((SUM / 1048576))"
put "budget_super|$SUPER_BUDGET|$((SUPER_BUDGET / 1048576))"
if [ "$SUM" -gt "$SUPER_BUDGET" ]; then
  put "ETAT_SUPER: DEPASSEMENT"
elif [ "$SUM" -gt 0 ]; then
  put "ETAT_SUPER: dans le budget"
else
  put "ETAT_SUPER: aucun mapper apres le flash"
fi

sec "TAILLES PHYSIQUES APRES FLASH"
put "by_name: ${BY:-aucun}"
put "nom|octets|mio|chemin"
for p in boot dtbo vbmeta super userdata metadata persist misc; do
  path=$(by_name "$p")
  if [ -n "$path" ]; then
    b=$(dev_size "$path")
    case "${b:-}" in ''|*[!0-9]*) b=0 ;; esac
    put "$p|$b|$((b / 1048576))|$path"
  else
    put "$p|absent|0|-"
  fi
done

# --- manifest --------------------------------------------------------------

if [ -n "$ZIP" ] && [ -r "$ZIP" ] && have unzip; then
  unzip -p "$ZIP" images.sha256 > /tmp/originos7-images.sha256 2>/dev/null && \
    MAN=/tmp/originos7-images.sha256
fi
if [ -z "$MAN" ] || [ ! -r "$MAN" ]; then
  for c in /tmp/originos7-images.sha256 /external_sd/images.sha256 \
           /sdcard/images.sha256 /usb-otg/images.sha256; do
    [ -r "$c" ] && { MAN=$c; break; }
  done
fi

sec "EMPREINTES DES IMAGES ECRITES"
HASHED=0; REFN=0; BAD=0; MISS=0
if [ "$NOHASH" = "1" ]; then
  put "calcul: saute (--no-hash)"
elif ! have sha256sum; then
  put "sha256sum absent : empreintes non calculees"
elif [ ! -d "$DEV/block/mapper" ] && [ -z "$BY" ]; then
  put "aucun acces aux partitions"
else
  put "manifeste: ${MAN:-absent}"
  put "image|octets|sha256|reference|etat"
  for p in system system_ext product vendor odm boot dtbo; do
    dev=""
    [ -e "$DEV/block/mapper/$p" ] && dev="$DEV/block/mapper/$p"
    if [ -z "$dev" ] && [ -n "$BY" ] && [ -e "$BY/$p" ]; then
      dev="$BY/$p"
    fi
    if [ -z "$dev" ]; then
      put "$p|0|ABSENT||absent"
      MISS=$((MISS + 1))
      continue
    fi
    REF=$(ref_for "$p")
    rh=""; rs=""
    if [ -n "${REF:-}" ]; then
      rh=${REF%% *}
      rs=${REF#* }
    fi
    dsz=$(dev_size "$dev")
    size=${rs:-0}
    case "${size:-}" in ''|*[!0-9]*) size=0 ;; esac
    if [ "$size" -le 0 ]; then
      size=$dsz
    elif [ "$dsz" -gt 0 ] && [ "$size" -gt "$dsz" ]; then
      put "ATTENTION: $p, image $size > appareil $dsz octets"
      size=$dsz
    fi
    printf 'calcul sha256: %s (%s Mio)...\n' "$p" "$((size / 1048576))"
    H=$(sha_dev "$dev" "$size")
    case "${H:-}" in
      ''|*[!0-9a-f]*) put "$p|$size|ERREUR||erreur"; continue ;;
    esac
    HASHED=$((HASHED + 1))
    etat="sans_reference"
    if [ -n "$rh" ]; then
      REFN=$((REFN + 1))
      if [ "$H" = "$rh" ]; then
        etat="identique"
      else
        etat="DIFFERENT"
        BAD=$((BAD + 1))
      fi
    fi
    put "$p|$size|$H|${rh:-aucune}|$etat"
  done
  put "resume: hashees=$HASHED references=$REFN differentes=$BAD absentes=$MISS"
fi

# --- flash result ----------------------------------------------------------

sec "JOURNAL DU FLASH"
if [ -r /tmp/recovery.log ]; then
  put "recovery.log: present"
  grep -E 'OriginOS7|Flashing|Installing|Done\.|E1001|E3004|E500[0-9]|failed|Failed|Error' \
    /tmp/recovery.log 2>/dev/null | tail -n 100 >> "$OUT"
else
  put "recovery.log: absent (TWRP a peut-etre redemarre)"
fi
if [ -r /cache/recovery/last_install ]; then
  put ""
  put "last_install: $(cat /cache/recovery/last_install 2>/dev/null | tr -d '\n')"
fi

CODE=""
FAILED=""
if [ -r /tmp/recovery.log ]; then
  CODE=$(grep -E 'E1001|E3004|E500[0-9]' /tmp/recovery.log 2>/dev/null | tail -n 1)
  grep -qE 'E1001|E3004|E500[0-9]|failed|Failed|Error' /tmp/recovery.log 2>/dev/null && FAILED=1
fi

sec "RESULTAT DU FLASH"
if [ -n "${CODE:-}" ]; then
  put "FLASH: ECHEC - $CODE"
elif [ -n "${FAILED:-}" ]; then
  put "FLASH: ECHEC - voir JOURNAL DU FLASH"
elif [ "${MISS:-0}" -gt 0 ]; then
  put "FLASH: INCOMPLET - ${MISS:-0} image(s) absente(s)"
elif [ "${BAD:-0}" -gt 0 ]; then
  put "FLASH: DIFFERENT - ${BAD:-0} empreinte(s) differente(s)"
elif [ "${REFN:-0}" -gt 0 ] && [ "${HASHED:-0}" -ge 7 ]; then
  put "FLASH: COMPLET - ${HASHED:-0} images, ${REFN:-0} empreintes identiques"
else
  put "FLASH: PARTIEL - ${HASHED:-0} images hachees, ${REFN:-0} references"
fi
put "sortie: $OUT"
if [ "${NOHASH:-0}" = "1" ]; then
  put "note: empreintes sautees, le resultat ne dit rien sur les octets ecrits"
fi

say ""
say "Fichier pret : $OUT"
say "Envoie ce seul fichier (section AVANT + section APRES)."
```

### 7.3 `premier-demarrage.sh`

```sh
#!/system/bin/sh
# premier-demarrage.sh - un seul journal pour un premier demarrage rate.
#
# Le script choisit son mode tout seul :
#   - Android partiellement demarre (adbd repond) : logcat, dmesg, services,
#     dropbox, tombstones, ANR, pstore, last_kmsg.
#   - TWRP (adbd d'Android ne repond pas) : monte /data, /persist et
#     /metadata en lecture, puis lit les memes journaux et recovery.log.
#
# Usage :
#   sh premier-demarrage.sh [dossier_de_sortie]
#   sh premier-demarrage.sh --android
#   sh premier-demarrage.sh --twrp
#
# Ecrit UN fichier texte :
#   Android : /sdcard/ORIGINOS7-JOURNAL-<date>.txt
#   TWRP    : /external_sd/ORIGINOS7-JOURNAL-<date>.txt  (ou /tmp)
#
# Ne formate rien, ne flashe rien, ne redemarre rien, n'envoie rien.
# POSIX sh (toybox). Chaque outil est teste avant usage.

set -u

VERSION="2.0"
FORCE=""
OUTDIR=""

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

case "${1:-}" in
  -h|--help)
    sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

while [ $# -gt 0 ]; do
  case "$1" in
    --android) FORCE="android"; shift ;;
    --twrp)    FORCE="twrp"; shift ;;
    -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)         OUTDIR=$1; shift ;;
  esac
done

# --- mode ------------------------------------------------------------------

TW=""
if [ "$FORCE" = "twrp" ]; then
  TW=1
elif [ "$FORCE" = "android" ]; then
  TW=0
elif [ -n "$(getprop ro.twrp.version 2>/dev/null)" ]; then
  TW=1
else
  TW=0
fi

if [ "$TW" = "1" ]; then
  MODE="twrp"
else
  MODE="android"
fi

STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)
NAME="ORIGINOS7-JOURNAL-$STAMP.txt"

pick_out() {
  for d in "$1" /external_sd /sdcard1 /usb-otg /sdcard /data/local/tmp /tmp; do
    [ -n "$d" ] || continue
    [ -d "$d" ] || continue
    if ( : >> "$d/.originos7-write-test" ) 2>/dev/null; then
      rm -f "$d/.originos7-write-test" 2>/dev/null || true
      OUTDIR=$d
      OUT="$d/$NAME"
      return 0
    fi
  done
  return 1
}

OUT=""
if ! pick_out "$OUTDIR"; then
  say "ERREUR : aucun dossier accessible en ecriture."
  say "Android : utilise /sdcard. TWRP : monte la carte SD ou utilise /tmp."
  exit 1
fi

put() { printf '%s\n' "$*" >> "$OUT"; printf '%s\n' "$*"; }
sec() { put ""; put "----------------------------------------------------------------"; put "== $* =="; put "----------------------------------------------------------------"; }

# --- root ------------------------------------------------------------------

ROOT=""
if [ "$(id -u 2>/dev/null || echo 0)" = "0" ]; then
  ROOT="1"
elif have su; then
  ROOT="su"
fi

su_run() {
  if have timeout; then
    timeout 20 su -c "$1" 2>/dev/null
  else
    su -c "$1" 2>/dev/null
  fi
}

run_to() {
  n=$1; shift
  if have timeout; then
    timeout "$n" "$@"
  else
    "$@"
  fi
}

# --- helpers ---------------------------------------------------------------

is_mounted() {
  grep -q " $1 " /proc/mounts 2>/dev/null
}

dir_exists() {
  [ -d "$1" ] && return 0
  [ "$ROOT" = "su" ] && su_run "[ -d '$1' ]"
}

list_dir() {
  d=$1; n=$2
  if [ -r "$d" ]; then
    ls -t "$d" 2>/dev/null | head -n "$n"
  elif [ "$ROOT" = "su" ]; then
    su_run "ls -t '$d'" | head -n "$n"
  fi
}

dir_long() {
  d=$1; n=$2
  if [ -r "$d" ]; then
    ls -lt "$d" 2>/dev/null | head -n "$n"
  elif [ "$ROOT" = "su" ]; then
    su_run "ls -lt '$d'" | head -n "$n"
  fi
}

mount_one() {
  d=$1
  if is_mounted "$d"; then
    put "$d: deja monte"
    return 0
  fi
  if mount "$d" 2>/dev/null; then
    put "$d: monte par le script (le script ne fait que lire)"
    return 0
  fi
  put "$d: montage impossible (chiffre ou absent)"
  return 1
}

file_exists() {
  [ -e "$1" ] && return 0
  [ "$ROOT" = "su" ] && su_run "[ -e '$1' ]"
}

# entry <path> <label> <max> : text or gzip, direct or through su
entry() {
  p=$1; label=$2; max=$3
  put ""
  put "[$label] $p"
  if ! file_exists "$p"; then
    put "  absent"
    return
  fi
  if [ -r "$p" ]; then
    put "  octets: $(wc -c < "$p" 2>/dev/null | tr -d ' ')"
    if head -c 2 "$p" 2>/dev/null | od -An -tx1 2>/dev/null | tr -d ' \n' | grep -q '^1f8b' && have gzip; then
      put "  format: gzip, decompresse"
      gzip -dc "$p" 2>/dev/null | tail -c "$max" >> "$OUT"
    else
      tail -c "$max" "$p" >> "$OUT" 2>/dev/null
    fi
  elif [ "$ROOT" = "su" ]; then
    put "  octets: $(su_run "wc -c < '$p'" | tr -d ' ')"
    if su_run "head -c 2 '$p'" | od -An -tx1 2>/dev/null | tr -d ' \n' | grep -q '^1f8b' && have gzip; then
      put "  format: gzip, decompresse"
      su_run "gzip -dc '$p'" | tail -c "$max" >> "$OUT"
    else
      su_run "tail -c $max '$p'" >> "$OUT"
    fi
  else
    put "  illisible sans root"
  fi
}

# copy_raw <path> : keep a compressed pstore record next to the journal
copy_raw() {
  src=$1
  dst="$OUTDIR/$(basename "$src")"
  if [ -r "$src" ]; then
    cp "$src" "$dst" 2>/dev/null && put "  brut copie: $dst"
  elif [ "$ROOT" = "su" ]; then
    su_run "cp '$src' '$dst'" && put "  brut copie: $dst"
  fi
}

# text_small <path> <max> : strings only, for /persist binary files
text_small() {
  p=$1; max=$2
  if [ -r "$p" ] && have strings; then
    strings -n 6 "$p" 2>/dev/null | head -c "$max" >> "$OUT"
  elif [ "$ROOT" = "su" ] && have strings; then
    su_run "strings -n 6 '$p'" | head -c "$max" >> "$OUT"
  fi
}

# --- pstore and last_kmsg --------------------------------------------------

collect_kernel_logs() {
  sec "PSTORE"
  put "[ls -l /sys/fs/pstore]"
  if [ -d /sys/fs/pstore ]; then
    ls -l /sys/fs/pstore >> "$OUT" 2>&1
  else
    put "dossier /sys/fs/pstore absent"
  fi
  for f in /sys/fs/pstore/*; do
    [ -e "$f" ] || continue
    case "$f" in
      *.enc.z)
        put ""
        put "[pstore compresse] $f"
        put "  deflate brut : decompresser sur le PC (voir DIAGNOSTIC-PREMIER-BOOT.md)"
        copy_raw "$f"
        ;;
      *)
        entry "$f" "pstore:$(basename "$f")" 1000000
        ;;
    esac
  done

  sec "LAST_KMSG"
  entry /proc/last_kmsg "last_kmsg (journal du boot precedent)" 2097152
}

# --- data partitions -------------------------------------------------------

collect_dropbox() {
  sec "DATA - DROPBOX"
  if ! dir_exists /data/system/dropbox; then
    put "/data/system/dropbox: absent ou /data non dechiffre"
    return
  fi
  put "[ls -lt]"
  dir_long /data/system/dropbox 25 >> "$OUT"
  i=0
  for f in $(list_dir /data/system/dropbox 12); do
    i=$((i + 1))
    entry "/data/system/dropbox/$f" "dropbox:$f" 200000
  done
  put ""
  put "dropbox_lus: $i"
}

collect_tombstones() {
  sec "DATA - TOMBSTONES"
  if ! dir_exists /data/tombstones; then
    put "/data/tombstones: absent"
    return
  fi
  put "[ls -lt]"
  dir_long /data/tombstones 15 >> "$OUT"
  i=0
  for f in $(list_dir /data/tombstones 5); do
    i=$((i + 1))
    entry "/data/tombstones/$f" "tombstone:$f" 200000
  done
  put ""
  put "tombstones_lus: $i"
}

collect_anr() {
  sec "DATA - ANR"
  if ! dir_exists /data/anr; then
    put "/data/anr: absent"
    return
  fi
  put "[ls -lt]"
  dir_long /data/anr 15 >> "$OUT"
  i=0
  for f in $(list_dir /data/anr 5); do
    i=$((i + 1))
    entry "/data/anr/$f" "anr:$f" 200000
  done
  put ""
  put "anr_lus: $i"
}

collect_persist() {
  sec "PERSIST"
  if ! dir_exists /persist; then
    put "/persist: absent"
    return
  fi
  put "[ls -l /persist]"
  ls -l /persist 2>/dev/null | head -n 40 >> "$OUT"
  put ""
  put "[petits fichiers, texte extrait]"
  FILES=$(find /persist -maxdepth 2 -type f -size -65536c 2>/dev/null | head -n 30)
  if [ -z "$FILES" ] && [ "$ROOT" = "su" ]; then
    FILES=$(su_run "find /persist -maxdepth 2 -type f -size -65536c" | head -n 30)
  fi
  for f in $FILES; do
    put ""
    put "[persist] $f"
    put "  octets: $(wc -c < "$f" 2>/dev/null | tr -d ' ')"
    text_small "$f" 16384
  done
}

# --- Android mode ----------------------------------------------------------

collect_android() {
  sec "IDENTITE"
  getprop >> "$OUT" 2>/dev/null || put "getprop absent"
  put ""
  put "ro.boot.em.model: $(getprop ro.boot.em.model 2>/dev/null || echo inconnu)"
  put "ro.vndk.version: $(getprop ro.vndk.version 2>/dev/null || echo inconnu)"
  put "sys.boot_completed: $(getprop sys.boot_completed 2>/dev/null || echo vide)"
  put "ro.boot.bootreason: $(getprop ro.boot.bootreason 2>/dev/null || echo inconnu)"
  put "ro.boot.verifiedbootstate: $(getprop ro.boot.verifiedbootstate 2>/dev/null || echo inconnu)"

  sec "NOYAU"
  entry /proc/version "proc/version" 20000
  entry /proc/cmdline "proc/cmdline" 20000
  entry /proc/bootconfig "proc/bootconfig" 200000

  sec "DMESG"
  TMPF="$OUTDIR/.originos7-dmesg.$$"
  dmesg > "$TMPF" 2>/dev/null || true
  if [ ! -s "$TMPF" ] && [ "$ROOT" = "su" ]; then
    if have timeout; then
      timeout 20 su -c dmesg > "$TMPF" 2>/dev/null || true
    else
      su -c dmesg > "$TMPF" 2>/dev/null || true
    fi
  fi
  if [ -s "$TMPF" ]; then
    put "octets: $(wc -c < "$TMPF" | tr -d ' ')"
    tail -c 4000000 "$TMPF" >> "$OUT"
  else
    put "dmesg vide (root absent ou noyau qui bloque)"
    if have logcat; then
      put "[logcat -b kernel]"
      run_to 30 logcat -d -b kernel -v threadtime 2>/dev/null | tail -c 2000000 >> "$OUT"
    fi
  fi
  rm -f "$TMPF" 2>/dev/null || true

  sec "LOGCAT"
  if have logcat; then
    put "[logcat -b all -v threadtime, fin seulement]"
    run_to 60 logcat -d -b all -v threadtime 2>/dev/null | tail -c 8000000 >> "$OUT"
    put ""
    put "[logcat -b events]"
    run_to 30 logcat -d -b events -v threadtime 2>/dev/null | tail -c 1000000 >> "$OUT"
  else
    put "logcat absent"
  fi

  sec "SERVICES"
  if have service; then
    put "[service list]"
    run_to 30 service list 2>/dev/null | head -c 200000 >> "$OUT"
  else
    put "service absent"
  fi
  put ""
  put "[ps -A]"
  if ps -A >/dev/null 2>&1; then
    ps -A 2>/dev/null | head -c 200000 >> "$OUT"
  else
    ps 2>/dev/null | head -c 200000 >> "$OUT"
  fi
  put ""
  put "[lshal]"
  if have lshal; then
    run_to 30 lshal 2>/dev/null | head -c 1000000 >> "$OUT"
  else
    put "lshal absent"
  fi
  put ""
  put "[dumpsys activity services]"
  if have dumpsys; then
    run_to 30 dumpsys activity services 2>/dev/null | head -c 500000 >> "$OUT"
    put ""
    put "[dumpsys window, focus]"
    run_to 30 dumpsys window windows 2>/dev/null \
      | grep -E 'mCurrentFocus|mFocusedApp|mDreamingLockscreen|mShowingLockscreen' \
      | head -c 50000 >> "$OUT"
  else
    put "dumpsys absent"
  fi

  collect_kernel_logs
  collect_dropbox
  collect_tombstones
  collect_anr

  sec "BASE VNDK 30"
  put "ro.vndk.version: $(getprop ro.vndk.version 2>/dev/null || echo inconnu)"
  put "[apex vndk]"
  ls -l /system/apex 2>/dev/null | grep -i 'vndk' >> "$OUT"
  put ""
  put "[mapping selinux]"
  ls -l /vendor/etc/selinux/mapping 2>/dev/null >> "$OUT"
  put ""
  put "[30.0.cil, 40 premieres lignes]"
  head -n 40 /vendor/etc/selinux/mapping/30.0.cil 2>/dev/null >> "$OUT"
}

# --- TWRP mode -------------------------------------------------------------

collect_twrp() {
  sec "TWRP"
  put "modele: $(getprop ro.boot.em.model 2>/dev/null || echo inconnu)"
  put "twrp: $(getprop ro.twrp.version 2>/dev/null || echo inconnu)"
  put "uptime: $(cat /proc/uptime 2>/dev/null || echo inconnu)"

  sec "NOYAU DU TWRP"
  entry /proc/version "noyau du TWRP (pas celui du boot rate)" 20000

  sec "RECOVERY"
  entry /tmp/recovery.log "recovery.log" 2000000
  entry /cache/recovery/last_log "last_log" 1000000
  entry /cache/recovery/last_install "last_install" 20000

  collect_kernel_logs

  sec "MONTAGE"
  mount_one /data
  mount_one /persist
  mount_one /metadata

  collect_dropbox
  collect_tombstones
  collect_anr
  collect_persist
}

# --- EROFS mount alert -----------------------------------------------------

erofs_scan() {
  PAT='erofs:.*(unidentified incompatible feature|cannot read erofs superblock|cannot find valid erofs superblock|try to load compressed fs|failed to decompress|blkszbits|failed to set erofs blksize|invalid checksum|isn.t supported)|(Failed to mount|failed to mount|Could not mount) /system'
  HITS=$(grep -i -E -- "$PAT" "$OUT" 2>/dev/null | head -n 40)
  sec "MONTAGE EROFS - MOTIFS"
  put "motifs: unidentified incompatible feature | cannot read/find superblock | try to load compressed fs | failed to decompress | blkszbits | Failed to mount /system"
  if [ -n "$HITS" ]; then
    put "resultat: MOTIF TROUVE"
    printf '%s\n' "$HITS" >> "$OUT"
    ALERT="$OUTDIR/.originos7-alert.$$"
    {
      printf '################################################################\n'
      printf '>>> ALERTE PRIORITAIRE : MONTAGE EROFS / SYSTEM\n'
      printf '>>> Ces lignes expliquent un ecran noir ou une boucle avant logcat.\n'
      printf '################################################################\n'
      printf '%s\n' "$HITS"
      printf '################################################################\n\n'
      cat "$OUT"
    } > "$ALERT" 2>/dev/null && mv "$ALERT" "$OUT"
    put "ALERTE: motifs EROFS places en tete du journal."
  else
    put "resultat: aucun motif trouve"
  fi
}

# --- run -------------------------------------------------------------------

put "ORIGINOS7 - JOURNAL DE PREMIER DEMARRAGE"
put "outil: premier-demarrage.sh v$VERSION"
put "mode: $MODE"
put "date: $(date 2>/dev/null || echo inconnue)"
put "modele: $(getprop ro.boot.em.model 2>/dev/null || echo inconnu)"
put "root: ${ROOT:-non}"
put "sortie: $OUT"

if [ "$TW" = "1" ]; then
  collect_twrp
else
  collect_android
fi

erofs_scan

sec "FIN"
put "fichier: $OUT"
put "octets: $(wc -c < "$OUT" 2>/dev/null | tr -d ' ')"
put "Envoie ce fichier, pas une capture d'ecran."

say ""
say "Journal pret : $OUT"
say "Envoie ce fichier (et les .enc.z s'ils sont listes)."
```
