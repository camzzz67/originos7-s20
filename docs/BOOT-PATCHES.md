# Patches de démarrage : la liste exacte

État au 2026-12-12. Les scripts ont été essayés sur un arbre de test et sur un
petit DEX construit pour l'occasion. Ce document dit ce qu'il faut changer,
pourquoi, et ce qui casse sans le changement. Les fichiers de la release `v0.1.0-pre` ont été mesurés : voir
§4. Les outils sont dans [`hw/boot/`](../hw/boot/README.md).

Marquage :

- **certain** : lu dans AOSP, dans une source publiée ou dans un fichier du
  dépôt.
- **probable** : découle d'un fait certain, non vu sur cet appareil.
- **à tester** : demande le téléphone.

Les chemins `system/...` sont ceux de l'arbre extrait. Sur le téléphone, le
même fichier est sous `/system/...`.

---

## 1. La liste, une ligne par patch

| # | Fichier exact | Ce que fait l'original | Ce qu'il faut changer | Symptôme si on ne le fait pas | Source |
|---|---|---|---|---|---|
| 1 | `system/bin/init` | Premier et second étage du démarrage : monte `/system`, `/vendor`, lit la politique SELinux, lance les services. La version vivo attend la table de partitions et le `fstab` vivo. | Mettre l'`init` adapté au mapped-boot Samsung `x1s` (même base que le `vendor`). Même version Android si possible. **Probable**, provenance non prouvée. | Blocage au deuxième écran, ou redémarrage en boucle après le logo. Le premier étage échoue avant `logcat`, donc aucun journal Android. | [1], [3] |
| 2 | `system/lib64/libfs_mgr.so` | Monte les partitions, vérifie `dm-verity`, gère `fstab` et `overlayfs`. C'est une bibliothèque privée, sans interface stable. | Mettre la copie `x1s` qui va avec l'`init` ci-dessus. Ne pas mélanger deux versions. **Probable**. | `Failed to mount /system`, `Invalid argument` sur `/data`, ou redémarrage avant le second étage. | [1], [2] |
| 3 | `system/lib64/libfs_mgr_binder.so` | Variante de `libfs_mgr` pour le second étage. Elle passe les appels `libfiemap` et `overlayfs` à `gsid` par binder. | Mettre la copie `x1s` de la même base. **Probable**. | `CANNOT LINK EXECUTABLE`, symbole absent dans `system_server` ou `installd`, ou `adb remount` et les mises à jour dynamiques qui échouent. | [1], [2] |
| 4 | `system/system/app/Vivo3rdAlgoService` (tout le dossier) | Service d'algorithmes ISP vivo, appelé par la caméra et la galerie. Il attend des bibliothèques et un ISP vivo. | Retirer le dossier. **Certain** pour la méthode, vu dans un port publié. | La galerie s'ouvre et se fige. Le service boucle et remplit `logcat`. | [1] |
| 5 | `system/framework/services.jar`, classe `com.android.server.display.LogicalDisplayMapper`, méthode `updateLogicalDisplaysLocked()V` | Recalcule les écrans logiques quand un écran change d'état ou de rotation. Sur un matériel inconnu, la logique de rotation peut lever une exception dans `system_server`. | Mettre `return-void` au début de la méthode. Le recalcul ne se fait plus. **Mesuré** : `updateLogicalDisplaysLocked()V` est bien dans le jar de `v0.1.0-pre` (§4.5). | Redémarrage logiciel après l'animation de démarrage, ou à chaque changement de rotation. | [1] |
| 6 | `system/framework/framework.jar`, classe `android.os.vibrator.PrebakedSegment`, méthode `getEffectId()I` | Renvoie l'identifiant d'un effet de préparation : `0` = clic, `1` = double clic, `2` = tic. `VibratorController.on(JJLandroid/os/vibrator/PrebakedSegment;)J` appelle cette méthode, convertit le résultat en `long` et l'envoie au HAL (`VibratorController.smali`, `classes3.dex`, ligne 900). | Faire renvoyer `0` : le HAL reçoit l'effet générique au lieu de l'identifiant vivo. **Mesuré** : `getEffectId` n'existe pas dans `VibratorController` ; la cible est `PrebakedSegment.getEffectId()I` (§4.5). Repli : `VibratorController.on(JJLandroid/os/VibrationEffect$VendorEffect;)J` dans `services.jar`. | Une vibration qui dure ou qui « bzz » sans fin. Après le patch, l'effet vivo est perdu : la vibration devient l'effet générique. | [1] |
| 7 | `system/etc/vintf/compatibility_matrix.xml` | La matrice Android 17 (FCM 202604) exige la radio AIDL en version 3 à 5. Le `vendor` Samsung `x1s` expose HIDL 1.4/1.5. | Retirer l'exigence AIDL et ajouter les entrées HIDL `radio` 1.4, `radio.config` 1.1, `sap` 1.2. L'outil existe déjà : `hw/ims/vintf/patch_fcm_radio.py`. **Certain**. | `checkvintf` signale une incompatibilité. `system_server` peut refuser la HAL : pas de réseau, pas de SIM, pas d'appel. | [4], [7] |
| 8 | `system/priv-app/imsservice/imsservice.apk`, `system/etc/permissions/privapp-permissions-*.xml`, ressource `config_ims_mmtel_package` | Le framework vivo lie son propre service IMS. Le service IMS Samsung est un APK système Samsung, signé Samsung, avec `android.uid.system`. | Deux voies : (a) APK Samsung patché pour AOSP, 163 fichiers smali ; (b) garder le service IMS vivo et le faire parler au RIL Samsung. Le kit copie (a) si on le fournit. La liaison par `config_ims_mmtel_package` reste manuelle. **Difficile**. | Pas de VoLTE. L'appel retombe en CS, ou échoue quand il n'y a plus de CS. `dumpsys telephony.registry` montre `NOT_REGISTERED`. | [4], [5], [6] |

---

## 2. Ce que fait chaque outil

| Script | Patchs | Preuve donnée par le script |
|---|---|---|
| `hw/boot/01-boot-triplet.sh` | 1, 2, 3 | Les trois fichiers viennent d'un arbre source explicite. Chacun est inspecté : ELF 64 bits AArch64, type, `SONAME`, bibliothèques réclamées, marqueur Android, SDK des deux `build.prop`. Verdict par fichier avant toute écriture. |
| `hw/boot/02-vivo-services.sh` | 4 | Le dossier existe avant, il est déplacé vers `.boot-kit/backup/`, puis absent. |
| `hw/boot/03-framework-smali.sh` | 5, 6 | Le DEX est décompilé, la méthode est modifiée, le DEX est recompilé, relu, et l'instruction est retrouvée. Le jarre passe `unzip -t` et garde son nombre d'entrées. |
| `hw/boot/04-radio-ims.sh` | 7, 8 | La matrice contient l'entrée HIDL après le patch. L'APK IMS déclare `android.telephony.ims.ImsService`. |
| `hw/boot/verify-boot-kit.sh` | tous | Relit l'état, compare les SHA-256, vérifie les patchs smali avec `baksmali` quand il est là. N'écrit rien. |

Un script échoue si la cible n'existe pas. Exemple : `01` s'arrête si
`system/bin/init` manque. Il ne crée pas le fichier. Idem pour `02` : une
cible absente sans ligne d'état est une erreur, pas un succès.

`01` et `03` acceptent `--only` ou `--list-candidates` pour travailler sur un
seul fichier ou lire sans écrire. Ce sont les deux modes à utiliser d'abord.

---

## 3. Le trio de boot : quels fichiers, d'où

**Ce qui est remplacé** (liste exacte) :

| Fichier dans l'arbre | Rôle | Obligatoire |
|---|---|---|
| `system/bin/init` | premier et second étage | oui |
| `system/lib64/libfs_mgr.so` | montage, verity, `fstab` | oui |
| `system/lib64/libfs_mgr_binder.so` | montage du second étage par binder vers `gsid` | oui |
| `system/lib/libfs_mgr.so` | variante 32 bits | seulement si le système et la source l'ont |
| `system/lib/libfs_mgr_binder.so` | variante 32 bits | seulement si le système et la source l'ont |

**Provenance proposée** : l'image `system` d'ArtisanROM Aether 4.0.2 pour
`x1s`, celle qui démarre déjà sur ce téléphone. C'est la seule base dont on
sait qu'elle monte le `super` et le `vendor` de ce modèle. Les trois fichiers
sont dans cette image aux chemins ci-dessus.

**Niveau de confiance : probable, non prouvé.**

- On sait que cette base démarre sur `x1s`. C'est certain : le pack est
  publié pour ce modèle.
- On ne sait pas si son `init` et ses `libfs_mgr` sont bâtis pour Android 17.
  `docs/SOURCES.md` ne donne pas la version Android d'ArtisanROM. Une
  bibliothèque privée d'une autre version est le risque principal.
- AOSP dit que `libfs_mgr` n'a **pas d'interface stable** et ne doit pas être
  une bibliothèque `vendor` ([2]). Un mélange `init` Android 16 et système
  Android 17 peut donc casser au second étage.

**Inspection avant remplacement.** `01-boot-triplet.sh` ne remplace rien sans
avoir lu le candidat :

| Contrôle | Outil | Verdict si faux |
|---|---|---|
| ELF, 64 bits, AArch64 | `readelf -h` | incompatible |
| classe et machine identiques à celles du fichier remplacé | `readelf -h` | incompatible |
| aucune dépendance glibc (`libc.so.6`, `ld-linux*`) | `readelf -d` | incompatible |
| chaque bibliothèque réclamée existe dans un `lib64` de l'arbre | `readelf -d` | incompatible |
| `init` : exécutable, sans interpréteur, statique | `readelf -h -l -d` | douteux |
| `libfs_mgr*` : type `DYN`, `SONAME` égal au nom du fichier | `readelf -d` | douteux ou incompatible |
| marqueur Android dans `init` (`ro.vendor.api_level`) | `grep -a` | douteux |
| SDK de la source face au SDK de l'arbre | `build.prop` | douteux |

Trois verdicts : `COMPATIBLE`, `DOUTEUX`, `INCOMPATIBLE`. Un `DOUTEUX` n'est
installé qu'avec `--accept-risky`. Un `INCOMPATIBLE` ne l'est jamais. Si aucun
fichier n'est `COMPATIBLE`, le script s'arrête sans rien écrire.

La version Android ne se lit pas dans un binaire strippé. Le script la prend
dans le `build.prop` de la source et dans celui de l'arbre. Sans les deux, il
répond `DOUTEUX` et dit pourquoi.

**Un fichier à la fois.** `init` charge `libfs_mgr` à son démarrage : les deux
forment un couple. Remplacer un seul fichier montre donc quel composant parle
en premier, pas qui est coupable. C'est quand même la seule façon de voir un
changement de symptôme.

```sh
# le trio, un fichier par essai
bash hw/boot/01-boot-triplet.sh --tree out --source /src --only libfs_mgr --apply
bash hw/boot/01-boot-triplet.sh --tree out --only libfs_mgr --revert

bash hw/boot/01-boot-triplet.sh --tree out --source /src --only init --apply
bash hw/boot/01-boot-triplet.sh --tree out --only init --revert
```

Après chaque essai : `adb shell getprop sys.boot_completed`. Retour attendu `1`.
Si le téléphone reste au logo, revenir en arrière avant l'essai suivant.

**Méthode de test, sans casser le téléphone :**

1. Lancer d'abord une simulation : `bash hw/boot/01-boot-triplet.sh --tree out
   --source /src`. Lire les verdicts.
2. Premier boot : garder `ro.hw_timeout_multiplier=10` (déjà dans
   `hw/core/props/10-core-port.prop`).
3. Ne changer qu'un fichier par essai, dans l'ordre `libfs_mgr`, `init`,
   `libfs_mgr_binder`. Noter chaque essai.
4. Un journal utile arrive seulement si le second étage démarre :
   `adb shell dmesg | grep -i -E 'fs_mgr|init'`,
   `adb shell getprop sys.boot_completed`.

**Si la provenance est fausse** : chercher la même triplet dans une base
Android 17 confirmée pour `x1s`, ou dans un port vivo/Flyme déjà démarré sur
un Samsung voisin (S10, A24). Ne pas prendre le trio d'un autre modèle : la
table de partitions et le `dtbo` changent.

---

## 4. Mesures sur les fichiers réels

Les fichiers de la release `v0.1.0-pre` ont été lus. Ils viennent du zip
`OriginOS7-S20.zip.part00` à `part03`, lu par plages HTTP (`curl -r`) : le zip
n'a jamais été téléchargé en entier. Ce qui suit est mesuré sur ces octets, pas
déduit.

### 4.1 Extraction et contrôle

| Objet | Mesure |
|---|---|
| entrée `super.img` du zip | deflate, 7 585 898 606 octets compressés, 9 382 658 048 décompressés |
| contrôle du flux | CRC32 `0xf48a13bb`, égal au CRC de l'entrée du zip ; longueur exacte |
| en-tête d'image LP | géométrie `0x616c4467` à 4096 (`metadata_max_size` 65536, 2 slots) ; en-têtes `LP_METADATA_HEADER` à 12288, 77824, 143360, 208896 |
| `system` | offset 1 048 576, 7 258 865 664 octets, EROFS, `blkszbits` 12, 1 772 184 blocs |
| `system_ext` | offset 7 260 340 224, 357 175 296 octets |
| `product` | offset 7 617 904 640, 391 098 368 octets |
| `vendor` | offset 8 009 023 488, 1 072 431 104 octets |
| `odm` | offset 9 081 716 736, 540 672 octets |
| contrôle de `system` | sha256 `376f39c8ae9c68589907dff17f326549814a63dbd44ac3684e44911f9c7b8c59`, égal à la ligne `system.img` de `images.sha256` du zip |

Les offsets sont ceux du début de l'image EROFS de chaque partition dans
`super.img` (superbloc EROFS à +1024). `fsck.erofs` 1.9.4 a lu l'image sans
erreur ; les fichiers ci-dessous ont été copiés avec `dump.erofs --cat`.

### 4.2 Version Android réelle de l'arbre

| Fichier | Clé | Valeur mesurée |
|---|---|---|
| `system/build.prop` | `ro.build.version.sdk` | `37` |
| | `ro.build.version.sdk_full` | `37.0` |
| | `ro.build.version.release` | `17` |
| | `ro.system.build.fingerprint` | `vivo/PD2609/PD2609:17/CP2A.260605.016/260919185055:user/release-keys` |
| | `ro.build.date` | `Sat Sep 19 18:50:55 CST 2026` |
| | `ro.product.model` / `ro.product.device` | `S20` / `x1s` |
| `vendor/build.prop` | `ro.vendor.build.version.sdk` | `30` |
| | `ro.vendor.build.version.release` | `11` |
| | `ro.vendor.build.fingerprint` | `samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys` |
| | `ro.board.platform` | `universal990` |
| | `ro.product.first_api_level` | `29` |
| `odm/etc/build.prop` | `ro.odm.build.version.sdk` | `30` (même base Samsung, `G981BXXSNHYB1`) |

Conséquences, en clair :

- Le système est **Android 17, SDK 37**, bâti pour un vivo `PD2609`.
- Le `vendor` et l'`odm` sont la base **Samsung Android 11, SDK 30**, pour
  `SM-G981B` / `x1s`. Ce n'est pas une base vivo.
- `ro.vendor.api_level` est absent des trois `build.prop`. L'`init` lit cette
  propriété (voir 4.3), mais sa valeur vient d'ailleurs : non mesurée ici.
- `product/build.prop` et `system_ext/build.prop` n'ont pas pu être lus :
  l'inode de ces fichiers est au-delà des 32 Mio de chaque partition qui ont
  été capturés. Cela ne change pas la version de l'arbre : elle est donnée par
  `system`, `vendor` et `odm`, qui sont complets.

### 4.3 Verdict du trio

Commande, sur l'arbre extrait et sur ses propres fichiers (`--source` = les
fichiers de l'arbre : c'est un contrôle de cohérence de l'image, pas un essai
d'un trio étranger) :

```sh
bash hw/boot/01-boot-triplet.sh --tree out --source out
```

| Fichier | Verdict | Mesures et raison |
|---|---|---|
| `system/bin/init` | **DOUTEUX** | ELF64 AArch64, `DYN` (PIE), a un interpréteur, 19 `NEEDED` dont `libfs_mgr.so` ; marqueur `ro.vendor.api_level`. Raison du verdict : « has a program interpreter (not a standalone init); links 19 shared library(ies); AOSP init is static ». SDK 37 des deux côtés. 3 876 048 octets, sha256 `4de76423…3b110e`. |
| `system/lib64/libfs_mgr.so` | **COMPATIBLE** | `DYN`, `SONAME libfs_mgr.so`, 13 `NEEDED`, tous présents dans `system/lib64` de l'arbre, SDK 37 des deux côtés. 752 048 octets, sha256 `b5de9160…09d3ecfb`. |
| `system/lib64/libfs_mgr_binder.so` | **COMPATIBLE** | `DYN`, `SONAME libfs_mgr_binder.so`, 15 `NEEDED`, tous présents, SDK 37 des deux côtés. 851 464 octets, sha256 `84444bce…67e2de9a`. |

Le `DOUTEUX` de `init` n'est pas un défaut de l'image : c'est la règle AOSP du
script (« init est statique ») qui ne vaut pas pour cet `init` vivo, qui est
dynamique. Le fait important est ailleurs :

- `init` importe **82 symboles définis par `libfs_mgr.so`** (sur 644 symboles
  non définis au total). Le trio est un ensemble lié : un `libfs_mgr.so`
  étranger doit exporter ces 82 symboles, sinon l'édition de liens échoue au
  démarrage, avant tout journal Android.
- Le `vendor` porte `etc/fstab.exynos990`, qui déclare `system`, `product`,
  `vendor` et `odm` en EROFS logique avec `first_stage_mount` et `avb`. C'est
  la forme que cet `init` attend. Cela retire l'objection « l'init vivo attend
  un fstab vivo » ; cela ne prouve pas que le montage réussit.

Aucun fichier n'est `INCOMPATIBLE`. Le trio de l'image n'a donc pas à être
remplacé. Si un trio étranger est essayé un jour, la vérification qui décide
est celle des symboles, avant tout flash :

```sh
# les symboles que cet init attend de libfs_mgr
readelf --dyn-syms -W system/bin/init | awk '$7=="UND"{print $8}' \
    | sed 's/@.*//' | LC_ALL=C sort -u > /tmp/init-und
# ceux que le candidat exporte
readelf --dyn-syms -W /cand/libfs_mgr.so | awk '$7!="UND"{print $8}' \
    | sed 's/@.*//' | LC_ALL=C sort -u > /tmp/cand-def
comm -23 /tmp/init-und /tmp/cand-def | grep -E 'fs_mgr|FstabEntry|Fbe'
```

Une seule ligne en sortie suffit à refuser le candidat. Ensuite seulement :
`bash hw/boot/01-boot-triplet.sh --tree out --source /cand --only libfs_mgr`,
qui contrôle en plus les `NEEDED`, le `SONAME` et le SDK.

### 4.4 Contrat empreinte

```sh
python3 hw/fingerprint/verify/read-contract.py \
    --framework-res system/framework/framework-res.apk \
    --services system/framework/services.jar
```

| Fait | Valeur |
|---|---|
| dex dans `services.jar` | `classes.dex` à `classes4.dex` |
| id de `array/config_biometric_sensors` | `0x01070035` |
| entrées actuelles | `0:2:15`, `1:8:4095` |
| entrées d'empreinte (modalité 2) | `0:2:15` |
| ressource surchargeable | `unknown` (l'outil ne lit pas la section overlayable de cet APK) |
| client HIDL d'empreinte dans `services.jar` | **oui** |
| noms de HAL vivo | aucun |

**Plan : B.** Le framework déclare déjà un capteur d'empreinte. Ne pas
construire l'overlay. L'étape suivante est `hw/fingerprint/vintf/` et
`hw/fingerprint/sepolicy/`, puis `probe.sh`. Le `unknown` sur « surchargeable »
ne gêne pas : le plan B ne pose pas d'overlay.

### 4.5 Méthodes candidates dans le vrai `services.jar`

```sh
bash hw/boot/03-framework-smali.sh --tree out --target display --list-candidates
bash hw/boot/03-framework-smali.sh --tree out --target vibration --list-candidates
```

`LogicalDisplayMapper` (filtre sur le nom seul) :

| # | Nom et signature |
|---|---|
| 1 | `createNewLogicalDisplayLocked(Lcom/android/server/display/DisplayDevice;I)Lcom/android/server/display/LogicalDisplay;` |
| 2 | `updateLogicalDisplaysLocked(I)V` |
| 3 | `updateLogicalDisplaysLocked(IZ)V` |
| 4 | `updateLogicalDisplays()V` |
| 5 | `updateLogicalDisplaysLocked()V` |

La méthode visée par le patch 5 existe : `updateLogicalDisplaysLocked()V`
(entrée 5). Le patch 5 est donc applicable avec `--method
updateLogicalDisplaysLocked --signature '()V'`.

`VibratorController` (filtre sur le nom seul) :

| # | Nom et signature |
|---|---|
| 1 | `isVibrating(Lcom/android/server/vibrator/HalVibrator$State;)Z` |
| 2 | `isVibrating()Z` |
| 3 | `isVibratorInfoLoadSuccessful()Z` |
| 4 | `registerVibratorStateListener(Landroid/os/IVibratorStateListener;)Z` |
| 5 | `unregisterVibratorStateListener(Landroid/os/IVibratorStateListener;)Z` |

**`getEffectId` n'existe pas dans `VibratorController`.** La chaîne est absente
aussi de trois des quatre dex (0 occurrence dans `classes.dex`, `classes2.dex`,
`classes4.dex`). L'unique `getEffectId` de `classes3.dex` appartient à
`Landroid/os/vibrator/PrebakedSegment;` (et à `ExtPrebakedSegment`), et
`VibratorController.smali` l'appelle ligne 900, dans
`on(JJLandroid/os/vibrator/PrebakedSegment;)J`.

**Cible retenue du patch 6 : `PrebakedSegment.getEffectId()I`, dans
`framework.jar`.** Trois raisons :

1. C'est la valeur qui devient le `long` envoyé au HAL, à l'endroit exact que
   la source décrit (`getEffectId` puis `int-to-long`, [1]).
2. Deux appelants lisent cette valeur : `VibratorController.on(…PrebakedSegment)J`
   et `PerformPrebakedVibratorStep`. Patcher la méthode couvre les deux.
   Patcher un seul appelant ne couvre que cet appelant.
3. `on(…VendorEffect)J` ne voit que les effets `VendorEffect`. Un effet
   préparé passe par un autre chemin, donc ce repli ne couvre pas le cas
   décrit par la source.

Candidats de `PrebakedSegment` (filtre `effect`, nom seul) :

| # | Nom et signature |
|---|---|
| 1 | `isValidEffectStrength(I)Z` |
| 2 | `applyEffectStrength(I)Landroid/os/vibrator/PrebakedSegment;` |
| 3 | `applyEffectStrength(I)Landroid/os/vibrator/VibrationEffectSegment;` |
| 4 | `getEffectId()I` |
| 5 | `getEffectStrength()I` |

La cible `vibration` de `03` vise maintenant `framework.jar`, avec le filtre
`^geteffectid$` : un seul candidat, donc pas de `--method` à passer.

Mesuré sur le vrai `framework.jar` (55 040 417 octets) :

- la méthode existe : `.method public blacklist getEffectId()I` ;
- `--apply` écrit le patch, le DEX relu contient `const/16 v1, 0x0` et
  `return v1` ;
- `--revert` rend un `framework.jar` identique : sha256
  `ed41413d7ec4b8e43bfc9424a451dfc6d8922e4b5a4e35745129224ae600c29a` avant et
  après.

**Solution de repli, non implémentée** : `services.jar`, classe
`com.android.server.vibrator.VibratorController`, méthode
`on(JJLandroid/os/VibrationEffect$VendorEffect;)J`, en `return 0` (long). À
ajouter comme troisième cible de `03` si le test téléphone montre que l'effet
vivo passe par `VendorEffect` et non par `PrebakedSegment`.

**Correction d'outil.** Avant cette mesure, `--list-candidates` filtrait la
ligne entière. Or les types des paramètres de `LogicalDisplayMapper`
contiennent eux-mêmes `LogicalDisplay`, donc les 33 méthodes de la classe
sortaient. Le filtre porte maintenant sur le nom seul : 5 candidats pour
`display`, 5 pour `vibration`.

### 4.6 Ce qui reste incertain, et pourquoi

| Point | Pourquoi ce n'est pas tranché |
|---|---|
| Le trio d'ArtisanROM Aether 4.0.2 remplace-t-il celui-ci ? | Ces fichiers ne sont pas dans la release. Le verdict 4.3 porte sur les fichiers de l'image, pas sur un candidat étranger. |
| Le patch 6 suffit-il ? | La cible est fixée (`PrebakedSegment.getEffectId()I`) et le patch s'installe, mais rien ne montre encore que c'est cette valeur qui fait durer la vibration. Le repli `on(…VendorEffect)J` reste possible. |
| `ro.vendor.api_level` | Absent des trois `build.prop`. Sa valeur finale vient de `init` ou d'un autre fichier, non mesuré. |
| Le démarrage | Toutes les mesures ci-dessus sont hors téléphone : elles portent sur les fichiers, pas sur un démarrage. |

### 4.7 Empreintes des fichiers mesurés

| Fichier | Octets | sha256 |
|---|---|---|
| `system/bin/init` | 3 876 048 | `4de76423bd3ecc3b8ba700b29b2be531619b4ff5410d955572530ce1ae3b110e` |
| `system/lib64/libfs_mgr.so` | 752 048 | `b5de91600d71fa6e6cb0dad50f18ad54ca8c3140e8b409dd128ed4a309d3ecfb` |
| `system/lib64/libfs_mgr_binder.so` | 851 464 | `84444bce347c99e301b1e9179b96cd2934ca2e9e302edcec37fab48867e2de9a` |
| `system/framework/framework-res.apk` | 52 435 373 | `0292f1c51e89c8cf633f90f365053165ada08703ba4475fd8e3fa76e63b1b6a2` |
| `system/framework/services.jar` | 38 433 461 | `92b124462bc0a177dda7e87ebcb400d2d87f64688b4a0efeb1ca1f48f05cf57a` |
| `system/build.prop` | 19 687 | `57d0238bb6fc84e86626a0b3bd9d03e3c49c2eb4e19996b5e950c567e7754c3c` |
| `vendor/build.prop` | 5 696 | `5a8e3e32b6760c62f3f39bfbaeeab39c323e15a423845ff93a2905ce933a65dd` |

### 4.8 Vendor Android 11 sous system Android 17

Question : le zip met-il vraiment un `vendor` Android 11 sous un système
Android 17 ? **Oui.** Les deux partitions se contredisent.

| Fait mesuré | Valeur |
|---|---|
| `system/build.prop` | SDK 37, Android 17, `vivo/PD2609` |
| `vendor/build.prop` | SDK 30, Android 11, `samsung/x1sxxx/x1s:11/…/G981BXXSNHYB1` |
| `odm/etc/build.prop` | SDK 30, même base Samsung |
| `vendor/etc/vintf/manifest.xml` | `<manifest version="2.0" type="device" target-level="4">`, 48 entrées `<hal>` |
| matrices framework de `system/etc/vintf` | `compatibility_matrix.7.xml`, `.8.xml`, `.202404.xml`, `.202504.xml`, `.202604.xml` |
| VNDK dans `system` | aucun APEX `com.android.vndk.*` dans `/system/apex` ; aucun dossier `/system/lib64/vndk-*` ; seul `libvndksupport.so` |
| `ro.product.first_api_level` | 29 ; `ro.vendor.api_level` absent, donc `AVendorSupport_getVendorApiLevelOf(29)` renvoie `29` (identité sous Android 17, SDK 37) |

Ce que cela casse, dans l'ordre :

1. **Le contrôle VINTF d'abord.** Le manifeste du `vendor` se déclare au niveau
   4 ; les matrices du système commencent au niveau 7. Aucune matrice ne
   s'applique, donc `checkvintf` déclare le `vendor` incompatible. Ce contrôle
   a lieu au second étage, avant toute interface.
2. **Le chargement des HAL ensuite.** Les 48 HAL du `vendor` sont bâtis contre
   les bibliothèques VNDK d'Android 11 (`libbase`, `libcutils`, `libutils`,
   `libhidlbase`…). Ce système n'a plus de VNDK : les 32 APEX de `/system/apex`
   n'en contiennent aucun, et `/system/lib64` n'a plus de dossier `vndk-30`.
   Chaque processus HAL échoue alors au lien (`CANNOT LINK EXECUTABLE`) et ne
   s'enregistre pas.
3. **Ce qui reste compatible.** Les bibliothèques LLNDK (`libc`, `libm`,
   `liblog`, `libbinder_ndk`) gardent une ABI stable. Vivo a aussi gardé le
   client HIDL dans `services.jar` (§4.4). Un `vendor` ancien n'est donc pas
   condamné partout, mais ses HAL ne démarrent pas sans VNDK.

**Le niveau VINTF n'est pas un contrôle de démarrage.** `checkvintf` échoue
avec `Cannot find framework matrix at FCM version 4` parce que
`checkDeprecation()` ne retient que les matrices du niveau exact du `vendor`
(`system/libvintf/VintfObject.cpp:1009-1016`). La matrice de niveau 4 livrée par
le port (`hw/vintf/compatibility_matrix.4.xml`, `level="4"`, aucune HAL exigée)
suffit à lever ce message. Aucun composant du démarrage ne lit ce niveau : la
référence `y2s` démarre avec le même `vendor` de niveau 4 et un système sans
matrice de niveau 4 (`STOCK-VENDOR-X1S.md` §5, `REFERENCE-VENDOR-VINTF.md` §6).

Conséquence pour la suite : le trio `init` / `libfs_mgr` n'est pas le premier
obstacle. Même parfait, il monterait les partitions, puis le premier obstacle
mesuré est le lien des HAL du `vendor` Android 11, que l'APEX VNDK 30 traite
(préflight `C15`), puis les interfaces que le framework 17 demande et que ce
`vendor` ne sert pas. La ligne exacte de l'échec est à lire sur l'appareil.

---

## 5. Les patchs smali : la chaîne complète

`03-framework-smali.sh` ne modifie pas un texte à l'aveugle. Il fait :

1. lire le jarre et trouver le `classes*.dex` qui contient la classe, avec le
   descripteur (`Lcom/android/server/display/LogicalDisplayMapper;` ou
   `Landroid/os/vibrator/PrebakedSegment;`) ;
2. décompiler ce DEX avec `baksmali` ;
3. modifier la méthode dans le fichier `.smali` ;
4. recompiler avec `smali` ;
5. vérifier le DEX : magie `dex\n03x` ou `04x`, taille, relecture complète par
   `baksmali`, présence de l'instruction ;
6. reconstruire le jarre, vérifier `unzip -t` et le nombre d'entrées, puis
   relire le DEX depuis le jarre ;
7. seulement ensuite, remplacer le fichier et enregistrer l'empreinte.

Pour `LogicalDisplayMapper`, la modification est `return-void` en première
instruction de la méthode. Le script ne choisit pas la méthode à l'aveugle.
Sans `--method`, il cherche les noms qui contiennent `updatelogical`,
`updatedisplay` ou `logicaldisplay` :

- un seul résultat : il l'utilise et affiche la signature ;
- zéro ou plusieurs résultats : il s'arrête et affiche la liste complète avec
  les signatures. Rien n'est écrit.

`--list-candidates` montre cette liste sans rien modifier. Le port publié
parle d'une « coupure de la logique de rotation » sans donner la signature
([1]). AOSP 17 a aussi `(I)V` et `(I,Z)V`, qui prennent un masque de
différence. Sur le vrai jarre, choisir explicitement :

```sh
bash hw/boot/03-framework-smali.sh --tree out --target display --list-candidates
bash hw/boot/03-framework-smali.sh --tree out --target display \
    --method updateLogicalDisplaysLocked --signature '()V' --apply
```

Pour le patch 6, la cible mesurée (§4.5) est `PrebakedSegment.getEffectId()I`,
dans `framework.jar`. La source conseille d'insérer `const/4 v3, 0x0` entre
`getEffectId` et `int-to-long` ([1]). Le kit fait la même chose une étape plus
tôt : la méthode renvoie `0`. Il n'y a donc aucun numéro de registre à deviner,
qui change à chaque build.

```sh
bash hw/boot/03-framework-smali.sh --tree out --target vibration --list-candidates
bash hw/boot/03-framework-smali.sh --tree out --target vibration --apply
```

`--target vibration` lit `system/framework/framework.jar`. Le filtre
`^geteffectid$` donne un seul candidat. Si la méthode manque, le script
s'arrête avant d'écrire.

Deux défauts d'outillage trouvés sur le vrai jarre, et corrigés :

- `smali` 3.0.10 sans `--api` s'arrête sur la première annotation `hiddenapi`,
  écrit ses erreurs dans le journal, et sort avec le code 0 **sans écrire de
  DEX**. `03` passe maintenant `--api` (défaut 30, donc DEX version 040) et
  vérifie que le fichier existe. `--api 35` (comme `--api 37`) produit un DEX
  041 que `baksmali` 3.0.10 ne relit pas, d'où le choix de 30.
- `--list-candidates` filtre maintenant le nom seul, pas la ligne entière.

**Ce que la chaîne ne prouve pas** : que le framework vivo charge le nouveau
jarre (signature, `verity`, `dexopt`), que la méthode choisie est celle qui
redémarre, et que `0` suffit pour la vibration. Seul le téléphone le montre.

Outils : `java`, `baksmali`, `smali`, depuis
<https://github.com/baksmali/smali/releases>. Passer les jarres avec
`--baksmali` et `--smali`, ou par les variables `BAKSMALI` et `SMALI`.

---

## 6. Ordre de test recommandé

On commence par ce qui ne peut pas empêcher le démarrage, on finit par ce qui
le peut. Exception : si le port actuel n'atteint pas l'interface, l'étape 6
passe en premier. Sans elle, aucune autre ne se voit.

Avant l'étape 1, prendre la référence :

```sh
adb shell getprop | sort > before-props.txt
adb shell dmesg > before-dmesg.txt
adb logcat -b all -d > before-logcat.txt
```

| Étape | Patch | Risque | Ce qu'on doit voir si ça marche | Symptôme si ça casse |
|---|---|---|---|---|
| 1 | Retirer `Vivo3rdAlgoService` | faible | La galerie s'ouvre et reste ouverte. Plus de boucle sur ce paquet dans `logcat -b crash`. | La galerie se fige encore : le service n'était pas la cause. Remettre le dossier. |
| 2 | `PrebakedSegment.getEffectId` (`framework.jar`) | faible | Une vibration courte et unique. `dumpsys vibrator_manager` montre une demande d'effet `0`. | Aucune vibration, ou une vibration qui ne s'arrête pas. Revenir au jarre d'origine. |
| 3 | `LogicalDisplayMapper` | moyen | Pas de redémarrage après l'animation. Aucune `FATAL EXCEPTION` dans `logcat -b crash`. La rotation ne redémarre plus. | Redémarrage logiciel à la rotation ou au déverrouillage ; `system_server` meurt. |
| 4 | Matrice VINTF radio | moyen | `checkvintf` sans erreur. `lshal` liste la radio Samsung. `getprop gsm.sim.state` n'est plus vide. | `system_server` tombe dans la téléphonie, pas de SIM. Revenir à la matrice d'origine. |
| 5 | `libfs_mgr_binder.so` | élevé | Plus de `CANNOT LINK EXECUTABLE` dans `dmesg`. `gsid` démarre. | Écran noir après le logo, ou redémarrage en boucle. Revenir au fichier d'origine. |
| 6 | `libfs_mgr.so`, puis `init` | très élevé | `dmesg` montre `init first stage started` et les montages `[libfs_mgr]` de `/system` et `/data`, sans `Failed to mount`. `sys.boot_completed=1`. | Blocage au logo, `Failed to mount /system`, ou aucun journal Android. Revenir au fichier de l'essai. |
| 7 | APK IMS Samsung patché | très élevé | `dumpsys isms` montre le service lié. Un appel reste en LTE (`dumpsys telephony.registry`). | Pas de VoLTE, ou la téléphonie tombe. Retirer l'APK et sa permission. |

L'étape 2 touche `framework.jar`, l'étape 3 `services.jar`. Appliquer 2,
tester, puis 3. Chaque `--revert` ne remet que son propre jarre.

Pour chaque étape, garder la trace :

```sh
adb shell dmesg > after-step5-dmesg.txt
adb logcat -b all -d > after-step5-logcat.txt
```

Une étape qui ne change rien au journal n'a rien prouvé. Ne pas la garder
« parce qu'elle ne casse pas ».

---

## 7. RIL et IMS Samsung : ce qui est sûr, ce qui ne l'est pas

**RIL.** Android 17 garde le client HIDL `IRadio` 1.4/1.5/1.6 dans
`RIL.java`. Le `vendor` Samsung n'a donc pas besoin d'un pont AIDL pour être
essayé. Le premier blocage est la matrice VINTF (patch 7), pas le code. La
première commande sur le téléphone reste `lshal | grep -i radio`
([docs/NETWORK.md](NETWORK.md)).

**IMS.** Le service IMS Samsung n'est pas dans le `vendor` : c'est
`system/priv-app/imsservice/imsservice.apk`, signé Samsung, avec
`android.uid.system`. Copié tel quel sur un système vivo, il ne démarre pas :
il demande la signature plateforme Samsung et des API
`com.samsung.android.telephony.*` absentes ([4]).

Trois conséquences :

1. Le patch 8 n'est pas un simple copier. L'APK doit être patché (projet
   `myesxc/Samsung-s20-ims-compat-layer`, dérivé de
   `jameskdev/android_samsung_imsservice`, 163 fichiers smali) ([5], [6]).
2. Le framework doit lier ce service. La valeur est
   `config_ims_mmtel_package`, une ressource de `Telephony.apk`. Sur une image
   vivo précompilée, il faut une surcharge (RRO) ou un patch de ressource. Le
   nom du paquet vivo se lit sur le téléphone :
   `adb shell pm list packages | grep -i ims`.
3. Sans cette liaison, l'APK peut être présent et ne rien faire. Le symptôme
   est le même que sans APK : pas de VoLTE.

`04-radio-ims.sh` fait seulement les parties vérifiables : contrôle des
fichiers `vendor`, patch de la matrice, copie de l'APK si on le fournit, avec
le contrôle `android.telephony.ims.ImsService`. Il refuse l'APK Samsung
d'origine.

---

## 8. Ce qui ne peut pas être vérifié ici

| Point | Pourquoi | Comment le vérifier plus tard |
|---|---|---|
| Le trio convient à Android 17 | pas de build `x1s` Android 17 sous la main | boot réel, `dmesg`, un fichier à la fois |
| La méthode `LogicalDisplayMapper` est la bonne | la méthode est mesurée (§4.5), mais la mesure ne dit pas son effet au redémarrage | un redémarrage réel, `logcat -b crash` |
| `PrebakedSegment.getEffectId` est l'appel fautif | la méthode existe et le patch s'installe, mais rien ne prouve que c'est elle qui fait durer la vibration | test au doigt, puis repli `on(…VendorEffect)J` |
| La vibration générique marche | dépend du HAL Samsung et de `VibratorInfo` | test au doigt, puis `dumpsys vibrator_manager` |
| L'IMS se lie au framework | ressource dans `Telephony.apk` | `dumpsys isms`, `dumpsys telephony.registry` |
| Les labels SELinux sont bons | un arbre extrait perd les xattrs | monter l'image et `getfattr` |
| Le zip final démarre | aucun flash | `hw/core/probe/core-probe.sh` après boot |

Un `verify-boot-kit.sh` qui passe veut dire « le kit est appliqué et les
fichiers n'ont pas bougé ». Il ne veut pas dire « la ROM démarre ».

---

## 9. Ordre d'application et retour arrière

```sh
T=out                       # arbre extrait
SRC=/chemin/base-x1s        # image system qui contient le trio

bash hw/boot/01-boot-triplet.sh --tree $T --source $SRC --apply
bash hw/boot/02-vivo-services.sh --tree $T --apply
bash hw/boot/03-framework-smali.sh --tree $T --target display --apply
bash hw/boot/03-framework-smali.sh --tree $T --target vibration --apply
bash hw/boot/04-radio-ims.sh --tree $T --apply
bash hw/boot/verify-boot-kit.sh --tree $T
```

Retour arrière, dans l'ordre inverse :

```sh
bash hw/boot/04-radio-ims.sh --tree $T --revert
bash hw/boot/03-framework-smali.sh --tree $T --target vibration --revert
bash hw/boot/03-framework-smali.sh --tree $T --target display --revert
bash hw/boot/02-vivo-services.sh --tree $T --revert
bash hw/boot/01-boot-triplet.sh --tree $T --revert
```

Le patch 5 modifie `services.jar`, le patch 6 `framework.jar` : chaque
`--revert` ne remet que son propre jarre. C'est le seul état cohérent : un
jarre à moitié patché n'est pas reproductible.

Les scripts sont livrés en mode 644. La commande `bash` ci-dessus fonctionne
dans les deux cas.

---

## 10. Sources

1. AndGeek, « 深度解析：OriginOS 6 移植中的常见缺陷修复与底层优化指南 »,
   2026-07-16 : trio `init` / `libfs_mgr`, suppression de
   `Vivo3rdAlgoService`, `LogicalDisplayMapper` en `return-void`,
   `VibratorController.getEffectId` et `const/4 v3, 0x0`.
   <https://andgeek.jizhiku.net/archives/338>
2. AOSP, `system/core/fs_mgr/Android.bp` : deux variantes de `libfs_mgr`,
   `libfs_mgr_binder` pour `gsid`, pas d'interface stable.
   <https://android.googlesource.com/platform/system/core/+/refs/heads/main/fs_mgr/Android.bp>
3. AOSP, `system/core/init/README.md` : premier étage, montage des partitions,
   `system-as-root`.
   <https://android.googlesource.com/platform/system/core/+/master/init/README.md>
4. Dépôt, [docs/NETWORK.md](NETWORK.md) et [hw/ims/](../hw/ims/README.md) :
   radio HIDL contre AIDL, service IMS Samsung absent du `vendor`, matrice
   VINTF.
5. `myesxc/Samsung-s20-ims-compat-layer` : APK IMS Samsung patché pour AOSP,
   patches smali.
   <https://github.com/myesxc/Samsung-s20-ims-compat-layer>
6. `jameskdev/android_samsung_imsservice` : première version du pont IMS
   Samsung.
   <https://github.com/jameskdev/android_samsung_imsservice>
7. AOSP, `Implement IMS` : `config_ims_mmtel_package` et
   `config_ims_mmtel_package_override_string`.
   <https://source.android.com/docs/core/connect/ims>
8. Port HyperOS vers S20 Exynos, même famille de matériel :
   <https://github.com/Android-Artisan/HyperOS-S20x>
9. `minhmc2007`, portage One UI sur Exynos : ce qui se garde du téléphone
   cible (`vendor`, `boot`, `dtbo`, modem) et ce qui vient de la ROM portée.
   <https://gist.github.com/minhmc2007/5a2853b39e635c1545af49f3510f5bd3>
