# OriginOS 7 — camzzz

**OriginOS 7 pour Galaxy S20 (x1s)**

Port non officiel d'OriginOS 7 (Android 17, base vivo X500 `PD2609`) sur le
Samsung Galaxy S20, Exynos 990, nom de code `x1s`. Auteur : Matt, branding
camzzz. Porté par TikTok : flobrg59.

## Ce que le build contrôle

Le build décrit ce qu'il fait, et refuse le zip quand un contrôle échoue :

| Contrôle | Ce qui est vérifié |
|---|---|
| Images | `system`, `system_ext`, `product` se montent avec `fsck.erofs`, et leurs labels SELinux se lisent (`docs/STATUS.md`). |
| Noyau et EROFS | chaque image système est lue par le noyau qui part dans le même zip ; un couple incompatible arrête le build (`tools/erofs-compat/`). |
| Table `super` | les cinq partitions sont écrites dans une table neuve, chaque taille prise sur l'image et arrondie à 1 Mio ; `super.img` fait au plus 9 382 658 048 octets pour une partition de 9 437 184 000, et c'est ce fichier que le zip installe (`ci/make-super.sh`). |
| Empreintes | `images.sha256` donne la taille et le SHA256 de chaque image, et le zip est relu : les octets comptés sont les octets écrits (`ci/build12.sh`). |
| Fichiers lus au démarrage | `etc/selinux/mapping/30.0.cil` et `etc/vintf/compatibility_matrix.4.xml` sont cherchés dans `system.img` ; absents, pas de zip. |

Les couches matérielles et les patchs sont décrits couche par couche dans
[`docs/ETAT-DES-FONCTIONS.md`](docs/ETAT-DES-FONCTIONS.md) et
[`docs/STATUS.md`](docs/STATUS.md). Le détail de l'affichage HIDL est dans
[`docs/AFFICHAGE-HIDL.md`](docs/AFFICHAGE-HIDL.md), la caméra dans
[`docs/CAMERA.md`](docs/CAMERA.md), l'empreinte dans
[`docs/FINGERPRINT.md`](docs/FINGERPRINT.md), la radio dans
[`docs/NETWORK.md`](docs/NETWORK.md) et les GApps dans
[`docs/GAPPS-MAGISK.md`](docs/GAPPS-MAGISK.md).

## Ce que contient l'image

| Couche | Source |
|---|---|
| `system`, `product`, `system_ext` | OriginOS 7 vivo, Android 17, téléphone X500, build `17.0.14.9.W10.V000L1` |
| `vendor`, `odm` | vendor et odm d'usine du S20, Android 11, `G981BXXSNHYB1`, fournis par le pack ArtisanROM Aether 4.0.2 |
| Noyau | le kernel compilé par ce dépôt (`kernel/`), Linux 4.19 non-GKI, empreinte épinglée dans `kernel/boot-pinned.txt` |
| Recovery | TWRP pour `x1s`, installé séparément, jamais remplacé par le zip |

Sources et tailles : [`docs/SOURCES.md`](docs/SOURCES.md). Noyau et
compilation : [`docs/KERNEL.md`](docs/KERNEL.md). Vendor :
[`docs/VENDOR.md`](docs/VENDOR.md). Source, taille et marqueurs de chaque
image, plus la table de partitions du téléphone :
[`docs/IMAGES.md`](docs/IMAGES.md). Mesures sur le système de référence
S20+ (empreinte, tailles réelles, paquets, services, caméra) :
[`docs/REFERENCE-IMAGE.md`](docs/REFERENCE-IMAGE.md).

## Prérequis

| Élément | Exigence |
|---|---|
| Téléphone | SM-G980F (S20 4G) ou SM-G981B (S20 5G), device `x1s`. Aucun autre modèle : l'installateur s'arrête avant la première écriture. |
| Bootloader | Déverrouillé, `vbmeta` du pack ArtisanROM (vérification désactivée). |
| Recovery | TWRP pour `x1s` déjà installé. |
| Firmware | La version d'usine Android 13 du modèle exact, gardée sur un PC pour Odin. |
| Support | Une carte microSD ou une clé USB : la remise à zéro des données efface le stockage interne. |
| Batterie | Plus de 50 %. |
| Root | Au choix : Magisk (image `boot` patchée), APatch (image `boot` + KernelPatch), KernelSU-Next ou ReSukiSU (pilote dans le noyau, `ROOT_DRIVER`). Les quatre sont décrits dans `docs/ROOT.md`, avec le fichier à flasher et le retour arrière. Un seul à la fois. |

## Installation

Compte 10 à 20 minutes pour le flash et 10 minutes pour le premier démarrage :
ce sont les estimations du dépôt, pas des mesures.

Trois guides d'installation, mêmes étapes, mêmes noms de fichiers :
[`docs/INSTALL.md`](docs/INSTALL.md) en anglais,
[`docs/INSTALL-FR.md`](docs/INSTALL-FR.md) en français,
[`docs/INSTALL-ES.md`](docs/INSTALL-ES.md) en espagnol.

1. **Vérifie le fichier.** Dans le terminal de TWRP (`Advanced` > `Terminal`)
   ou sur un PC, lance `sha256sum /external_sd/OriginOS7-S20.zip`. L'empreinte
   doit être celle publiée dans [`docs/DOWNLOAD.md`](docs/DOWNLOAD.md). Si elle
   diffère, arrête-toi : le zip est incomplet.

2. **Copie le zip sur la carte microSD ou la clé USB.** Le formatage de
   l'étape suivante efface le stockage interne. À l'écran : le fichier apparaît
   sur la carte, avec sa taille complète.

3. **Sauvegarde `boot` et `dtbo`.** `Backup` > coche `Boot` et `Dtbo`, rien
   d'autre > `Storage` > `Micro SD card` > glisse pour confirmer. À l'écran :
   `Backup completed`, puis les fichiers dans `TWRP/BACKUPS/`. L'installateur
   fait aussi sa propre sauvegarde, mais celle-ci reste la tienne.

4. **Formate les données.** `Wipe` > `Format Data` > tape `yes` > valide. À
   l'écran : des lignes de formatage, puis `Done.` Reste dans TWRP.

5. **Installe le zip.** `Install` > choisis `OriginOS7-S20.zip` > glisse pour
   confirmer. À l'écran, dans cet ordre :

   - le contrôle du modèle, puis `backup of boot and dtbo to
     /sdcard/OriginOS7-backup` et `backup done` ;
   - `running check-super.sh`, puis `super size check: partition ... bytes,
     image ... bytes` ;
   - `super: image ... bytes, partition ... bytes, sha256 ...` ;
   - `writing super.img to /dev/block/by-name/super`, puis
     `read back ok: super, ... bytes` ;
   - `super written and read back` ;
   - `writing boot.img (... bytes)`, `writing dtbo.img (... bytes)`, puis
     `read back ok: boot, ... sha256 ...` et `read back ok: dtbo, ...` ;
   - `done: super, boot and dtbo are written and read back`.

   Le zip écrit `super` en une seule passe : ce fichier porte la table et les
   cinq partitions (`system`, `system_ext`, `product`, `vendor`, `odm`), avec
   leurs tailles calculées sur les images. Il écrit ensuite `boot` et `dtbo`.
   Il ne réécrit **pas** `vbmeta`, ni `metadata`, ni `recovery`, ni le
   bootloader.

6. **Redémarre.** `Reboot` > `System`. Le premier démarrage prend plusieurs
   minutes : le système prépare ses données. Si l'écran reste noir plus de
   15 minutes, ou si le téléphone redémarre en boucle, va à la page
   [`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md).

### Codes d'erreur

Les cinq codes `E` de ce premier tableau sont écrits par `assets/updater-script`.
Les codes internes du second tableau sont écrits par `assets/install-logical.sh`.

| Message | Sens | Geste |
|---|---|---|
| `E3004` | Modèle ou device différent de `SM-G980F` / `SM-G981B` / `x1s`. | Rien n'a été écrit. Vérifie le modèle. |
| `E5001`, `E5002` | La sauvegarde de `boot` ou de `dtbo` a échoué. | Rien n'a été écrit. Vérifie `/sdcard`, puis recommence. |
| `E1002` | La partition `super` est plus petite que l'image, ou sa taille est illisible. | Rien n'a été écrit. Le contrôle tourne avant la première écriture. |
| `E1100` | L'installateur a refusé ou n'a pas fini. | Lis `/tmp/install-logical.log`. Le code interne dit où il s'est arrêté. |
| `E1001` | L'écriture de `boot` ou de `dtbo` a échoué. | `super` est déjà écrit. Reflashe `boot` et `dtbo`. |

Le code interne écrit par `assets/install-logical.sh` va de 30 à 46, et les
outils de diagnostic l'affichent de `E1030` à `E1041`
(`tools/boot-diag/premier-demarrage.sh`).

| Code | Cause |
|---|---|
| 30 | Une partition logique manque dans la table `super`. |
| 31 | Le nom du périphérique `dm` n'est pas celui attendu. |
| 32 | Le chemin résolu n'est pas un périphérique bloc. |
| 33 | La taille de la partition est illisible. |
| 34 | Une image manque dans le zip, ou elle est vide. |
| 35 | L'image est plus grande que sa partition. |
| 36 | `dd` a échoué. |
| 37 | L'empreinte relue diffère de celle du build. |
| 38 | La remise à zéro de la queue de `vendor` ou `odm` a échoué. |
| 39 | La sauvegarde de `boot` et `dtbo` a échoué. |
| 40 | `$ZIPFILE` n'est pas défini ou illisible. |
| 41 | `images.sha256` n'a pas de ligne pour cette image. |
| 42 | Pas de partition `super`, ou ce n'est pas un périphérique bloc. |
| 43 | La taille de la partition `super` est illisible. |
| 44 | `super.img` est plus grand que la partition `super`. |
| 45 | L'écriture de `super.img` a échoué. |
| 46 | L'empreinte de `super`, relue, diffère de celle du build. |

La marche à suivre, cas par cas, est dans
[`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md),
chapitre 11.
La notice pour le téléphone seul, sans PC, est dans
[`docs/INSTALL-FR.md`](docs/INSTALL-FR.md).

## Retour arrière

L'installateur sauvegarde `boot` et `dtbo` avant la première écriture, dans
`/sdcard/OriginOS7-backup/` et, si le support est monté, dans
`/external_sd/OriginOS7-backup/` ou `/usb-otg/OriginOS7-backup/`.

Pour revenir au démarrage précédent : TWRP > `Install` > `Install Image` >
`boot.img` > cible `Boot`, puis la même chose avec `dtbo.img` > cible `Dtbo`,
puis `Wipe` > `Format Data`, puis `Reboot` > `System`. Les partitions système
gardent les fichiers de la ROM.

Pour remettre la table `super` aux tailles d'origine, flashe
`OriginOS7-restore-super-x1s.zip` (https://gofile.io/d/kGb6kGYi) : il écrit un
fichier de 67 108 864 octets, la table avec les cinq partitions stock et aucune
donnée dedans. Le téléphone n'a alors plus de système et ne démarre que sur
TWRP : il faut réinstaller une ROM par-dessus. Il ne répare pas un `boot`, un
`dtbo` ou un `vendor` déjà écrasé. Voir
[`docs/RESTORE-PARTITIONS.md`](docs/RESTORE-PARTITIONS.md).

Pour un retour complet au firmware Samsung, il faut un PC Windows et Odin, avec
les fichiers `AP` + `BL` + `CP` + `CSC` du modèle exact. Ne coche jamais
`Nand Erase` ni `Re-Partition`. Les étapes sont dans
[`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md),
chapitre 8.

## Téléchargements

<!-- SECTION TÉLÉCHARGEMENTS : gérée par le travail de publication de la release.
     Ne pas écrire de taille, d'empreinte ni de lien ici : les chiffres réels de
     rom-v1 sont produits par ce travail et repris dans docs/DOWNLOAD.md. -->

La publication `rom-v1` est en préparation. Les liens, les tailles et les
empreintes seront écrits ici et dans [`docs/DOWNLOAD.md`](docs/DOWNLOAD.md) au
moment de la publication. Tant que cette ligne est là, aucun fichier de ROM
n'est annoncé comme disponible.

## Documentation

Toutes les pages de `docs/` sont classées par thème dans
[`docs/INDEX.md`](docs/INDEX.md), avec les doublons et les pages périmées
signalés.

## Crédits

Base système vivo OriginOS 7, vendor et odm d'usine Samsung pour `x1s`, noyau
ArtisanKRNL, port de référence `y2s` de redminote11tech, outils erofs-utils,
lz4 et mkbootimg. La liste complète, avec les sources, est dans
[`CREDITS.md`](CREDITS.md).

## Licence

Les scripts et la documentation écrits pour ce projet sont sous GPL-3.0 ou
version ultérieure. Les fichiers propriétaires vivo, Samsung ou Google ne sont
pas redistribués et ne sont pas couverts par cette licence. Voir
[`LICENSE`](LICENSE). Chaque composant tiers, avec sa licence, sa provenance et
son empreinte, est dans [`THIRD-PARTY.md`](THIRD-PARTY.md).

## Avertissement

Projet non officiel, sans lien avec vivo, Samsung ou ArtisanROM. Flasher annule
la garantie et déclenche Knox. Un mauvais flash peut rendre le téléphone
inutilisable. Tu flashes à tes risques. Aucun fichier propriétaire vivo,
Samsung ou Google n'est stocké dans ce dépôt. Voir
[`DISCLAIMER.md`](DISCLAIMER.md).
