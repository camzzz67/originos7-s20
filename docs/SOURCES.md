# Sources et mesures

Chaque entrée du port, avec son origine, sa taille, son empreinte et l'outil qui
l'a lue. Les valeurs viennent de `reports/last-run.md` (CI du 2026-12-12), de
`hw/vivo/fetch-vivo.sh` et des fichiers nommés, jamais d'une fiche de firmware.

## 1. Le firmware vivo

| Élément | Valeur |
|---|---|
| Téléphone | vivo X500 |
| Nom de modèle | `PD2609` |
| Système | OriginOS 7, Android 17 (SDK 37) |
| Build | `17.0.14.9.W10.V000L1` |
| Date du build | 2026-09-19 (`ro.system.build.fingerprint`, `…/260919185055`) |
| Fichier OTA | zip A/B, **13 180 678 179 octets** (12 570 MiB) |
| Page de téléchargement | aucune page publique vivo ; le lien direct du serveur de mise à jour est recopié dans `.github/workflows/build.yml:86` et `.github/workflows/build-content.yml:32` |
| Lien OTA | `https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip` |
| SHA256 du zip OTA | **inconnu** : non mesuré, aucun fichier de référence ne le donne |
| SHA256 de `payload.bin` | `f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1` |
| `payload.bin` | 12 971 539 606 octets, entrée **stockée** (méthode 0), données à l'offset 61 |
| En-tête du payload | `CrAU`, version 2, manifeste 36 153 o, signature 267 o, données à 36 444 |

Le zip contient `system`, `system_ext`, `product` et `odm`. Mesures sur le
payload :

| Partition | Taille | Opérations |
|---|---|---|
| `system` | 9 803 005 952 o | 293 |
| `system_ext` | 357 175 296 o | 11 |
| `product` | 398 643 200 o | 12 |
| `odm` | 47 099 904 o | 2 |

Le lien vivo est temporaire. Le copier au début d'un build. Le fichier n'est pas
stocké dans ce dépôt.

**Comment ces valeurs ont été lues.** `hw/vivo/fetch-vivo.sh` lit la fin du zip,
son répertoire central, puis l'entrée `payload.bin` par plages HTTP de 64 Mio.
Il vérifie l'en-tête, la taille et le SHA-256 ci-dessus ; un autre octet arrête
le script et garde le fichier sous `.part`. `hw/vivo/extract-ota.py` reconstruit
une partition et compare le SHA-256 de **chaque** opération au
`data_sha256_hash` du manifeste. Détail : [`VIVO-IMAGE.md`](VIVO-IMAGE.md).

```sh
bash hw/vivo/fetch-vivo.sh --ota-url '<lien OTA>' --out work/ota
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin --partition system \
        --out work/x/system.img
```

## 2. Le TWRP requis pour `x1s`

| Élément | Valeur |
|---|---|
| Recovery requis | TWRP ArtisanROM **3.7.1_12** pour `x1s` |
| Version relevée | `3.7.1_12`, lue sur l'appareil (`ro.twrp.version`) |
| Fichier d'origine | `recovery.img`, entrée du pack Odin, slot **AP** |
| Taille de `recovery.img` | 69 009 408 octets |
| SHA256 de `recovery.img` | **inconnu** : non mesuré |
| `vbmeta.img` du pack | 9 936 octets, sha256 **inconnu** : non mesuré |
| Pack Odin | `ArtisanROM_SM-G980F_SM-G981B_20260202.tar`, 69 021 696 octets, SHA256 `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d` |
| Où le prendre | <https://pixeldrain.com/u/J9kMZ5zY>, page de release <https://github.com/ArtisanROM/ArtisanROM/releases/tag/v4.0.2> |
| ROM ArtisanROM source | `ArtisanROM_OFFICIAL_4.0.2_20261017_x1s-sign.zip`, 6 686 271 094 octets, SHA256 `2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4` |

**Ce qui a été vérifié.** La taille et le SHA-256 du pack Odin, et son contenu
lu par `tar -tvf` : `recovery.img` et `vbmeta.img` seulement. La version
`3.7.1_12` vient de l'appareil, pas d'un fichier du dépôt : le pack ne contient
aucun fichier de version.

**Ce qui est inconnu.** Le SHA-256 de `recovery.img` et celui de `vbmeta.img`.
Ils ne peuvent pas être recalculés ici : les deux images ne sont pas dans le
dépôt. Après téléchargement, les obtenir avec :

```sh
sha256sum ArtisanROM_SM-G980F_SM-G981B_20260202.tar
tar -xOf ArtisanROM_SM-G980F_SM-G981B_20260202.tar recovery.img | sha256sum
tar -xOf ArtisanROM_SM-G980F_SM-G981B_20260202.tar vbmeta.img | sha256sum
```

Étapes Odin : [`odin/README.md`](../odin/README.md).

## 3. Les prérequis exacts

Relevés sur l'appareil le 14 décembre 2026, et dans les fichiers nommés.

| Prérequis | Valeur | Preuve |
|---|---|---|
| Modèle | SM-G981B, appareil `x1s` | `ro.product.model`, `ro.product.device` |
| Bootloader | `G981BXXSNHYB1`, Android 13 | `ro.bootloader` ; `vendor/build.prop` porte le même nom (ligne 14) |
| Compteur de version | `RP SWREV: B:23` | écran de download ; retour en arrière impossible |
| CSC | `BOG` | `ro.csc.sales_code` |
| Bootloader déverrouillé | OEM unlock activé, `KG state` différent de `Prenormal` | écran de download |
| `vbmeta` | vérification désactivée par le `vbmeta.img` du pack Odin | `odin/README.md` |
| Recovery | TWRP 3.7.1_12 pour `x1s`, `ro.twrp.boot=1` | §2 |
| Partition `super` | **9 437 184 000 octets**, mesurée sur l'appareil | `blockdev --getsize64` ; `BOARD_SUPER_PARTITION_SIZE` (LineageOS) ; [PARTITIONS.md](PARTITIONS.md) |
| Partition `boot` | **61 865 984 octets**, mesurée sur l'appareil | `/proc/partitions` dans TWRP |
| Image `boot` du build | 67 108 864 octets | `docs/BASE.md` §1, `boot.img` du zip |
| `data` | formaté depuis TWRP avant le premier démarrage | `docs/INSTALL-FR.md` |
| Batterie | au-dessus de 50 % | `odin/README.md` |
| Sauvegarde | `boot` et `dtbo` sur la carte microSD | `docs/BASE.md` §2 |

**L'écart sur `boot` est tranché : la partition est la bonne, l'image est trop
grosse.** L'image de 67 108 864 octets vient du `boot.img` du pack ArtisanROM,
recopié tel quel ; c'est une image de 64 Mio. La partition fait 61 865 984
(59 Mio). Une image plus grande que sa partition ne s'écrit pas : TWRP
s'arrête à `No space left on device` et `boot` garde l'image précédente. Ce
n'est donc pas un firmware différent (le CSC et la révision ne changent pas les
tailles : voir [PARTITIONS.md](PARTITIONS.md)), c'est la recette : produire un
`boot` de 61 865 984 octets au plus. `kernel/build-kernel.sh` et
`ci/build12.sh` refusent désormais au-delà, et `tools/audit/devices.conf` porte
61 865 984.

Ordre d'installation : base ArtisanROM, table `super` si elle est abîmée, puis
le zip de ROM. Détail et cas de reprise : [`BASE.md`](BASE.md).

## 4. La couche matérielle : ArtisanROM Aether 4.0.2 (`x1s`)

ArtisanROM fournit tout ce qui parle au matériel Exynos 990 : `vendor`, `odm`,
noyau, overlays du device tree et la base TWRP.

| Élément | Valeur |
|---|---|
| Version | ArtisanROM Aether 4.0.2, build `x1s` du 2026-10-17 |
| Zip de ROM | `ArtisanROM_OFFICIAL_4.0.2_20261017_x1s-sign.zip` |
| Taille | 6 686 271 094 octets (6,23 Gio) |
| SHA256 | `2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4` |
| Lien | <https://pixeldrain.com/u/rdFK8ZWq> |
| Page de release | <https://github.com/ArtisanROM/ArtisanROM/releases/tag/v4.0.2> |

Parties utilisées par le port :

| Partie | Taille | Usage |
|---|---|---|
| `vendor.img` | 1 019 MiB dans le pack | HAL et firmware Samsung |
| `odm.img` | moins de 1 MiB | ODM Samsung |
| `boot.img` | 64 MiB | noyau |
| `dtbo.img` | 8 MiB | overlays du device tree pour `x1s` |
| `META-INF/com/google/android/update-binary` | — | installeur TWRP du zip du port |

`vendor` et `odm` sont des données sparse (`vendor.new.dat.br` +
`vendor.transfer.list`). `boot.img` et `dtbo.img` sont des images brutes.
L'installeur écrit `vendor` et `odm` avec `block_image_update`.

Mesures après conversion, dans le build :

| Partition | Taille dans le build |
|---|---|
| `system` | 7 313 661 952 octets (6 974 MiB) |
| `product` | 587 452 416 octets (560 MiB) |
| `system_ext` | 357 175 296 octets (341 MiB) |
| `vendor` | 1 072 431 104 octets (1 022 MiB) |
| `odm` | 540 672 octets (moins de 1 MiB) |

`vendor` fait 1 019 MiB dans le pack et 1 022 MiB après conversion du sparse en
brut. Les pages plus anciennes arrondissent à 1 023 MiB.

### Le pack Odin

| Élément | Valeur |
|---|---|
| Fichier | `ArtisanROM_SM-G980F_SM-G981B_20260202.tar` |
| Taille | 69 021 696 octets (65,8 MiB) |
| SHA256 | `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d` |
| Lien | <https://pixeldrain.com/u/J9kMZ5zY> |
| Source | page de release ArtisanROM 4.0.2 |
| Slot | AP dans Odin |

Contenu, lu par `tar -tvf` :

| Fichier | Taille | Rôle |
|---|---|---|
| `recovery.img` | 69 009 408 octets | TWRP pour `x1s` |
| `vbmeta.img` | 9 936 octets | `vbmeta` sans vérification |

Le pack ne contient ni `vendor`, ni `boot`, ni `dtbo`, ni le système : ils
viennent du zip de ROM ArtisanROM ci-dessus et du zip du port.

## 5. Outils

| Outil | Paquet ou source | Usage |
|---|---|---|
| `payload-dumper-go` | `github.com/ssut/payload-dumper-go` | extraire `system`, `product`, `system_ext` de l'OTA vivo |
| `fsck.erofs` | `erofs-utils` | lire et vérifier les images erofs |
| `mkfs.erofs` | `erofs-utils` | reconstruire les images erofs avec `-zlz4hc`, `--mount-point`, `--file-contexts` |
| `lpmake` | `Rprop/aosp15_partition_tools` | construire `super.img` et les métadonnées vides de `super` |
| `lpunpack` | `Rprop/aosp15_partition_tools` | découper un `super.img` |
| `brotli` | paquet `brotli` | déballer les `*.new.dat.br` |
| `sdat2img` | `xpirt/sdat2img` | convertir `vendor` et `odm` du sparse en image brute |
| `getfattr` | paquet `attr` | lire les valeurs `security.selinux` |
| `mount -t erofs -o loop,ro` | noyau | monter une image pour vérifier les labels (l'extraction perd les xattrs) |
| `zip`, `unzip` | paquet `zip` | assembler et vérifier le zip TWRP |
| `curl` | paquet `curl` | télécharger les entrées, publier le zip |
| GitHub Actions | `.github/workflows/build.yml` | runner du build, rapport, release |

`lpmake` et `lpunpack` sont des binaires statiques de
`https://raw.githubusercontent.com/Rprop/aosp15_partition_tools/main/linux_glibc_x86_64/lpmake`.
`payload-dumper-go` demande Go 1.22 ou plus récent.

Le runner utilise Ubuntu, et les paquets `erofs-utils`, `brotli`, `attr`,
`android-sdk-libsparse-utils` et `policycoreutils`.

## 6. Budget des partitions du S20

| Élément | Valeur |
|---|---|
| Taille de `super` (`BOARD_SUPER_PARTITION_SIZE`) | 9 437 184 000 octets = 9 000 MiB |
| Somme des cinq partitions (build du 2026-12-12) | 8 660 MiB |
| Marge | environ 340 MiB |

Le total est la ligne `partitions sum` du rapport de build. Les tailles sont
arrondies à 4 Kio avant `lpmake`, et le rapport arrondit à la MiB : la somme du
tableau peut différer du total de quelques MiB. Le build du 2026-12-13 annonce
9 331 261 440 octets, 8 898 MiB, et laisse 49 MiB libres après la marge de
48 MiB (`reports/last-run.md`, sections 17, 18 et 23).

`super.img` est écrit à la taille pleine de 9 000 MiB, puis coupé à 8 948 MiB.
La taille et le SHA-256 du zip appartiennent au build :
`tools/release/update-docs.sh` les réécrit dans [`DOWNLOAD.md`](DOWNLOAD.md).

## 7. Réduction de taille

Le `system` vivo d'origine fait 9 348 MiB. Le budget des cinq partitions est de
9 000 MiB : au moins 2,2 Gio doivent partir. Le build retire les applications
vivo en deux passes (`ci/build6.sh`, `ci/build9.sh`) et compresse avec
`mkfs.erofs -zlz4hc`.

Applications retirées : toute application dont le nom contient `vivo`, `jovi`,
`bbk` ou `iqoo`, plus LiveWallpaperBoxRes, GameCube, NightPearlUI, HiBoard,
VoiceWakeup, VivoThemeRes et BBKAppStore. La liste complète est dans
`ci/debloat.txt`.

Résultat : `system` passe de 9 348 MiB à 6 974 MiB dans le build du 2026-12-13
(7 313 661 952 octets), après les deux passes et la coupe finale.

## 8. Ce qui n'est pas dans ce dépôt

- L'OTA vivo et ses partitions.
- Le zip de ROM ArtisanROM et les binaires du pack Odin.
- Tout `boot.img`, `dtbo.img`, `vendor.img` ou `super.img`.

Le dépôt garde les scripts, la documentation et les mesures. Les liens
ci-dessus pointent vers les hébergeurs officiels. Aucun fichier propriétaire
vivo ou Samsung n'est redistribué ici.
