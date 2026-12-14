# Noyau pour le Galaxy S20 (Exynos 990) : build, overclock, retour arrière

Ce document décrit le noyau du port OriginOS 7 pour `x1s` (SM-G980F, SM-G981B) :
comment le compiler, où sont les tables de fréquence et de tension, ce qui est
réellement atteignable, et comment revenir en arrière.

Le noyau vient d'ArtisanROM / ArtisanKRNL :
<https://github.com/Android-Artisan/android_kernel_samsung_exynos990>, branche
`bpf111` (branche par défaut). C'est Linux **4.19.325**, non-GKI, avec le
`LOCALVERSION` `-ArtisanKRNL-v5.0.0` dans le défconfig.

## 0. Ce qui est certain, probable, à tester

| Point | Niveau | Preuve |
|---|---|---|
| Toolchain `clang-r450784d`, `LLVM=1 LLVM_IAS=1`, pas de GCC | **Certain** | `build.sh` du dépôt noyau, lignes 50-100 |
| Défconfig `exynos9830_defconfig` + `x1s.config` | **Certain** | `build.sh` (`make ... exynos9830_defconfig $MODEL.config`) |
| `boot.img` en en-tête v2, pages 2048, base `0x10000000` | **Certain** | `build.sh`, et `android_device_samsung_universal9830-common/BoardConfigCommon.mk` |
| Le plafond `max-freq` du DTS masque des paliers, il n'en crée pas | **Certain** | `exynos-acme.c`, `init_table()` |
| Les couples fréquence/tension viennent de l'ECT (blob du bootloader, `0x90000000`) | **Certain** | nœud `ect` du DTS, `ect_parser.c`, `vclk.c` |
| L'ACPM (firmware) applique et peut refuser un palier, souvent **sans erreur** | **Probable** | `acpm_dvfs.c` (IPC `FREQ_REQ`), rapports XDA mesurés |
| 2834 MHz tient sur la plupart des exemplaires | **Probable** | mesures XDA sur S20/S20 Ultra |
| 3016 MHz tient sur certains exemplaires, pas tous | **À tester** | une mesure stable au voltage d'origine, une autre non |
| Au-delà de 3016 MHz (3068, 3341) | **Non atteignable** | 3068 reboote ; le « 3341 » mesuré tournait en réalité à 2834 |
| L'undervolt se fait par marge en pourcent, pas par palier | **Certain** | `fvmap.c`, `/sys/kernel/percent_margin/*` |
| Le noyau stock et la variante 2834 compilent en CI | **Certain** | deux runs verts le 12/12/2026, voir §6 |
| Le noyau compilé ici démarre sur ton S20 | **À tester** | la preuve se lit sur l'appareil (voir §6) |

## 1. La méthode de build

### 1.1 Toolchain exact

Identique à `build.sh` du dépôt noyau :

- **clang-r450784d**, archive AOSP
  `android-13.0.0_r13/clang-r450784d.tar.gz`, décompressée dans
  `toolchain/clang_14` (notre script : `kernel/.toolchain/clang-14`).
- `LLVM=1 LLVM_IAS=1` : assemblage et éditeur de liens LLVM. Aucun
  `aarch64-linux-android-gcc` n'est nécessaire.
- `ARCH=arm64`, `O=out`, `PLATFORM_VERSION=11`, `ANDROID_MAJOR_VERSION=r`.

Un GCC 4.9 ou un clang différent produit aussi un noyau, mais ce n'est plus le
même binaire que celui d'ArtisanROM. On ne mélange pas.

### 1.2 Défconfig

```bash
make O=out ARCH=arm64 LLVM=1 LLVM_IAS=1 exynos9830_defconfig x1s.config
```

- `arch/arm64/configs/exynos9830_defconfig` : base SoC, 6 765 lignes.
- `arch/arm64/configs/x1s.config` : une ligne, `CONFIG_MODEL_X1S=y`.
- `kernel/config/oc.config` : nos options minimales (ACPM, PSTORE,
  `SEC_DEBUG_LAST_KMSG`, `PSTATE_HAFM`), appliquées par `scripts/config`.

Attention : `android_device_samsung_x1s/BoardConfig.mk` demande
`exynos9830-x1sxxx_defconfig`. Ce fichier **n'existe pas** dans ces branches :
c'est un reste du dépôt OSRC de Samsung. Le build qui marche est celui
ci-dessus, celui de `build.sh`.

### 1.3 Compilation et assemblage du `boot.img`

```bash
bash kernel/build-kernel.sh            # OC=none UV=0 par défaut
MODEL=x1s OC=2834 UV=0 bash kernel/build-kernel.sh
```

Le script fait, dans l'ordre :

1. clone superficiel du noyau (branche `KERNEL_REF`) **avec son sous-module
   `KernelSU-Next`** : `drivers/kernelsu` est un lien vers
   `../KernelSU-Next/kernel`, et `drivers/Kconfig` le lit ;
2. applique les patches après `git apply --check` ;
3. télécharge clang ;
4. défconfig + `oc.config` + `LOCALVERSION` (`-ArtisanKRNL-v5.0.0-stock-oc2834`) ;
5. `make` (Image, dtbs, modules) ;
6. assemble `boot.img` et `dtbo.img` ;
7. vérifie et écrit le zip.

Chaque étape écrit un log complet dans `kernel/out/<tag>/` (`configure.log`,
`olddefconfig.log`, `build.log`) et, en cas d'échec, affiche ses 80 dernières
lignes. Le zip contient `files/boot.img` et le `update-binary` d'Artisan, mais
**son propre** `updater-script` (`kernel/zip/updater-script`), qui n'écrit que
`boot` : celui du dépôt noyau écrit aussi `dtbo`, et le zip ne contient pas ce
fichier.

`boot.img` est reconstruit **autour du noyau compilé et du ramdisk existant** :

```bash
# conteneur DTB du boot.img : une seule entrée, exynos9830.dtb
toolchain/mkdtimg cfg_create dtb.img build/dtconfigs/exynos9830.cfg \
    -d out/arch/arm64/boot/dts/exynos

# dtbo : les 5 overlays de révision matérielle de x1s
toolchain/mkdtimg cfg_create dtbo.img build/dtconfigs/x1s.cfg \
    -d out/arch/arm64/boot/dts/samsung

# ramdisk : celui du dépôt noyau, tel quel (init, fstab.exynos990, dev, proc, sys, mnt)
cd build/ramdisk && find . ! -name . | LC_ALL=C sort | \
    cpio -o -H newc -R root:root | gzip > ramdisk.cpio.gz

toolchain/mkbootimg \
    --base 0x10000000 --board SRPSI19A018KU \
    --cmdline "androidboot.hardware=exynos990 loop.max_part=7" \
    --dtb dtb.img --dtb_offset 0x00000000 \
    --hashtype sha1 --header_version 2 \
    --kernel Image --kernel_offset 0x00008000 \
    --os_patch_level 2026-05 --os_version 16.0.0 --pagesize 2048 \
    --ramdisk ramdisk.cpio.gz --ramdisk_offset 0x01000000 \
    --second_offset 0xF0000000 --tags_offset 0x00000100 \
    -o boot.img
```

Chaque valeur vient de `build.sh`. Deux points importants :

- Le bootloader du S20 **ignore la cmdline de l'en-tête** (commentaire dans
  `BoardConfigCommon.mk` et dans `build.sh`). La vraie cmdline est le nœud
  `chosen/bootargs` du DTS. Changer `--cmdline` ne change rien.
- `dtbo.img` n'est pas modifié par nos patches (le plafond est dans le DTB de
  base, donc dans `boot.img`). Le zip de test n'écrit **que** `boot`.

### 1.4 Vérifier le résultat

Hors téléphone, `kernel/verify-boot.py` (appelé par le script) contrôle :

- en-tête v2, pages de 2048 octets ;
- section noyau identique au `Image` compilé (comparaison octet par octet) ;
- ramdisk non vide et gzip ;
- `dtb.img` = 1 entrée, `dtbo.img` = plusieurs entrées ;
- `max-freq` attendu présent dans le DTB de base, via `dtc -I dtb -O dts`.

Sur le téléphone, après flash :

```bash
adb shell uname -r          # 4.19.325-ArtisanKRNL-v5.0.0-stock-oc2834
adb shell dmesg | grep "CPUFREQ of domain2"
# CPUFREQ of domain2 max freq : 2834000 kHz, min freq : 546000 kHz
# CPUFREQ of domain2 : L 0  2834000 kHz
adb shell cat /sys/devices/system/cpu/cpufreq/policy6/scaling_available_frequencies
```

Si `max freq` affiche 2834000 mais que `scaling_cur_freq` plafonne plus bas
sous charge, le blocage est en aval (ACPM, thermique, OCP), pas dans le DTS.

### 1.5 Le plafond de la partition `boot`

La partition `boot` du `x1s` fait **61 865 984 octets** (59 MiB), pas 64 MiB :

| Source | Valeur |
|---|---|
| `blockdev --getsize64 /dev/block/by-name/boot`, SM-G981B, `G981BXXSNHYB1` | 61 865 984 |
| `BOARD_BOOTIMAGE_PARTITION_SIZE`, `android_device_samsung_universal9830-common/BoardConfigCommon.mk`, `lineage-23.0` et `lineage-23.2` | 61 865 984 |
| `boot.img` publié par LineageOS pour `x1s` | 61 865 984 |

Une image plus grande n'est pas écrite : `dd` s'arrête à 59 Mo de 64 avec
`No space left on device`, et l'ancien `boot` reste en place. Le contrôle est
dans le build, à quatre endroits :

| Fichier | Contrôle |
|---|---|
| `kernel/verify-boot.py` | `--max-boot-bytes` (défaut 61 865 984) : `FAIL` et sortie 1 |
| `kernel/build-kernel.sh` | même contrôle, puis sortie 8 avant d'écrire le zip ; `BOOT_MAX` dans `report.txt` |
| `ci/kernel-boot.sh` | refuse le `boot.img` récupéré s'il dépasse la limite (sortie 3) |
| `ci/build12.sh` | refuse de mettre un tel `boot.img` dans le zip de ROM |

Le noyau compilé ici donne **44 994 560 octets**, donc 16 871 424 octets de
marge. Aucune recompression n'est nécessaire, et il n'y a pas de build
« rev 23 » à faire : la taille de `boot` est la même sur les deux branches
LineageOS de la révision courante.

## 2. L'overclock : où sont les tables

### 2.1 Les quatre couches, de la source au silicium

| Couche | Fichier | Rôle |
|---|---|---|
| Plafond du noyau | `arch/arm64/boot/dts/exynos/exynos9830.dts`, nœuds `cpufreq_domain0/1/2` | `max-freq`, `min-freq` : le noyau marque `CPUFREQ_ENTRY_INVALID` au-delà |
| Liste des paliers | ECT, `0x90000000` (nœud `ect` du DTS, 0x4B000 octets), lu par `ect_parser.c` | blocs `DVFS`, `ASV`, `GEN` (`MINMAX_CPUCL2`) |
| Tension | groupes ASV gravés en efuse (`asv_exynos9830.h`, SMC `0x10009000`) + table de tension ECT | une tension par groupe ASV et par palier |
| Application | ACPM (firmware Cortex-M), via `cal-if/acpm_dvfs.c` | programme PLL et régulateur, peut refuser |

`exynos-acme.c` (`init_table()`) fait :
`cal_dfs_get_rate_table()` + `cal_dfs_get_asv_table()`, puis invalide tout
palier hors `[min-freq, max-freq]`, et envoie `cal_dfs_set_rate()` à chaque
changement. **Le noyau ne contient aucune table fréquence/tension pour les
cœurs.** Il n'y a rien à « éditer » dans `drivers/` pour l'overclock.

### 2.2 Les valeurs du plan d'horloge

Dans `exynos9830.dts` :

- `cpufreq_domain0` (cpus 0-3) : 2002 MHz max, 442 MHz min ;
- `cpufreq_domain1` (cpus 4-5) : 2600 MHz max, 507 MHz min ;
- `cpufreq_domain2` (cpus 6-7) : **2730 MHz** max, 546 MHz min ;
- `exynos-hiu` : `boost-max = <2730000>` (plafond du boost) ;
- `exynos-ocp` : `max-freq-wo-ocp = <2002000>` (protection surconsommation) ;
- table `mif-perf` de `cpufreq_domain2` : elle liste **3016000, 2834000,
  2730000, 2626000, 2522000**…

Autrement dit : 2834 et 3016 MHz existent dans le plan d'horloge Samsung et
sont connus du noyau, mais le plafond du nœud `cpufreq_domain2` les coupe.
C'est exactement ce que lèvent nos patches.

### 2.3 Le mécanisme ACPM, et la vérité sur 3016

`acpm_dvfs.c` envoie au firmware un message `{id, rate, FREQ_REQ, 0}`. Le
firmware choisit le PLL, la tension du groupe ASV et applique. Trois
conséquences :

1. Le noyau ne programme pas le PLL du CPUCL2 : il **demande**.
2. Un refus se voit mal. Le chemin d'erreur du noyau
   (`failed to scale frequency of domain%d`) ne se déclenche que si l'IPC
   échoue. Un palier refusé côté firmware peut être remplacé en silence par le
   palier inférieur, pendant que `scaling_cur_freq` affiche la valeur demandée.
3. La seule preuve acceptable est une **mesure** : cycles PMU sur un thread
   épinglé, ou un benchmark qui varie. Pas `scaling_cur_freq`.

Ce que les mesures publiques donnent sur Exynos 990 (XDA, S20/S20+/Ultra) :

| Palier | Résultat |
|---|---|
| 2730 MHz | stock |
| 2834 MHz | stable, gain réel mesuré (≈ +3,8 %) |
| 2912 MHz | stable sur au moins un exemplaire |
| 3016 MHz | stable au voltage d'origine sur certains exemplaires, reboot sur d'autres |
| 3068 MHz | démarre puis reboote |
| 3120 MHz | +12 % de tension, instable sous charge |
| 3341 MHz | annoncé puis **retiré** par son auteur : l'ACPM refusait, le CPU tournait à 2834 |

Donc : **2834 = objectif probablement atteignable. 3016 = à tester, pas promis.
Au-delà = non.** Le facteur limitant n'est pas la température mais la livraison
de puissance (SMPL_WARN 3,1 V, batterie 4 000 mAh sur le S20).

### 2.4 Comment on modifie les tables proprement

Ce qu'on fait :

- `kernel/patches/0001-oc-big-2834.patch` : `max-freq` 2730 → 2834 MHz et
  `exynos-hiu boost-max` idem ;
- `kernel/patches/0002-oc-big-3016.patch` : les deux à 3016 MHz ;
- `kernel/patches/0003-uv-big-margin.patch` : marge de tension par défaut du
  gros cluster (voir §4).

Ce qu'on ne fait pas :

- modifier les blocs ECT (ils sont dans la RAM réservée, écrits par le
  bootloader ; toute retouche est perdue au reboot) ;
- ajouter une entrée fréquence inventée (le noyau n'a pas de table à éditer) ;
- toucher `exynos-ocp max-freq-wo-ocp` : c'est une protection, pas un plafond
  de performance. La baisser ou la monter change le comportement en cas de
  surconsommation, pas la fréquence max.

## 3. Objectif progressif

Quatre étapes, chacune testable seule. Ne saute pas d'étape : chaque build
répond à une question différente.

### Étape 0 — noyau d'origine recompilé (aucun overclock)

```bash
OC=none UV=0 bash kernel/build-kernel.sh     # ou le workflow, inputs none / 0
```

Question : est-ce que ma chaîne de build produit un `boot.img` que le téléphone
démarre ? Le noyau est fonctionnellement identique à celui de la ROM.

Réussi si : logo Samsung, boot animation, `uname -r` se termine par
`-stock`, Wi-Fi et réseau OK, pas de reboot en 30 min.

### Étape 1 — 2834 MHz

```bash
OC=2834 UV=0
```

Vérifier : `dmesg | grep "CPUFREQ of domain2"` montre 2834000 ; sous charge
(`taskset` + boucle, ou un jeu) `scaling_cur_freq` atteint 2834000 ; une
mesure de cycles confirme le gain. Stable 10 min de charge, puis veille/réveil.

### Étape 2 — 3016 MHz

```bash
OC=3016 UV=0
```

Même vérification. Si le téléphone reboote sous charge, ou si la mesure montre
2834 malgré 3016 affiché, l'ACPM refuse : reste à l'étape 1.

### Étape 3 — undervolt

```bash
OC=2834 UV=1     # puis UV=2, puis UV=3
```

Marge de tension en pourcent, appliquée au gros cluster au démarrage
(`/sys/kernel/percent_margin/big_margin` accepte -100..100 ; le patch pose la
valeur initiale). Vérifier avec `dmesg | grep -i margin`, puis une charge
longue : un undervolt trop fort se voit en erreur corrigible, en reboot ou en
gel, pas en message.

L'undervolt ne rend pas l'overclock plus atteignable : il réduit la
consommation à fréquence égale. Teste-le **après** avoir validé la fréquence.

## 4. Tension et marge

Il n'y a **pas** de table de tension par palier dans le noyau. La tension vient
du groupe ASV du SoC (efuse) et de la table ECT. Le seul levier propre est la
marge :

- `/sys/kernel/percent_margin/big_margin` (idem `mid`, `lit`, `mif`, `g3d`),
  écriture root, `-100..100`, envoyée à l'ACPM en `MARGIN_REQ` ;
- `early_param("big=")` existe dans `fvmap.c`, mais la cmdline du `boot.img`
  est ignorée par le bootloader du S20 ; il faudrait passer par
  `chosen/bootargs` du DTS ;
- notre patch pose la valeur **au démarrage** via `init_margin_table`.

Deux réserves à vérifier sur l'appareil :

- l'ACPM peut perdre la marge après une mise en veille (rapport communautaire,
  non vérifié ici) : rejoue l'écriture au réveil si besoin ;
- la sémantique exacte de `MARGIN_REQ` (pourcent ou µV) n'est pas documentée :
  le nom du nœud et la plage -100..100 indiquent un pourcentage. Commence par
  -1 %, une heure de charge, puis -2 %.

## 5. Risque et retour arrière

### 5.1 Ne jamais perdre le boot d'origine

Avant **tout** flash, dans TWRP :

```bash
adb shell "mkdir -p /sdcard/kernel-backup"
adb shell "dd if=/dev/block/by-name/boot of=/sdcard/kernel-backup/boot-orig.img"
adb shell "dd if=/dev/block/by-name/dtbo of=/sdcard/kernel-backup/dtbo-orig.img"
adb pull /sdcard/kernel-backup ./kernel-backup
```

Garde `boot-orig.img` sur le PC **et** sur la carte. L'installeur de la ROM
sauvegarde déjà `boot` et `dtbo` dans `/sdcard/OriginOS7-backup/`, mais ce
dossier peut être effacé par un formatage de `/data`.

Notre zip de noyau n'écrit que `boot`. Il n'écrit ni `dtbo`, ni `vbmeta`, ni
`system` : un mauvais noyau ne casse pas la ROM, et le retour arrière est un
seul fichier.

### 5.2 Retour arrière

```bash
# TWRP: Install > Install Image > boot-orig.img > Boot
# ou en shell :
adb shell "dd if=/sdcard/kernel-backup/boot-orig.img of=/dev/block/by-name/boot"
adb shell sync && adb reboot
```

Si le téléphone ne va plus en recovery : mode download, puis firmware stock
complet du modèle exact (AP + BL + CP + CSC) avec Odin. C'est la seule méthode
garantie. Point de vigilance : après un flash stock, `vbmeta` revient avec la
vérification active ; il faut reflasher le `vbmeta` désactivé du pack
[odin/](../odin/README.md) pour redémarrer sur une image modifiée. Un
`KG Status: PRENORMAL` bloque les binaires non signés, pas le firmware
officiel : c'est pour ça que le stock reste la sortie de secours.

### 5.3 Diagnostiquer un noyau qui ne démarre pas

Le S20 garde deux traces du boot précédent :

| Source | Chemin | Remarque |
|---|---|---|
| Samsung `last_kmsg` | `/proc/last_kmsg` | région `debug_snapshot/log_kernel` à `0xfd910000`, 2 Mo, `CONFIG_SEC_DEBUG_LAST_KMSG=y` |
| pstore / ramoops | `/sys/fs/pstore/console-ramoops-0`, `dmesg-ramoops-0` ou `dmesg-ramoops-0.enc.z` | `CONFIG_PSTORE_RAM`, `PSTORE_CONSOLE` |

Procédure : après l'échec, démarrer **directement** en TWRP, sans laisser
Android démarrer, puis :

```bash
adb shell ls -l /sys/fs/pstore
adb pull /sys/fs/pstore ./pstore
adb shell cat /proc/last_kmsg > last_kmsg.txt
```

Lire `console-ramoops-0` en premier (texte brut). `dmesg-ramoops-0.enc.z` est du
DEFLATE brut, sans en-tête zlib :

```bash
python3 -c "import zlib,sys; d=open(sys.argv[1],'rb').read().split(b'\n',1)[1]; \
  sys.stdout.buffer.write(zlib.decompress(d,-15))" dmesg-ramoops-0.enc.z > dmesg.txt
```

Deux pièges :

- TWRP a son propre noyau. Si celui-ci réutilise la même région, `/proc/last_kmsg`
  peut contenir le log de TWRP. Regarde `/sys/fs/pstore` d'abord, et l'horodatage.
- Une coupure d'alimentation réelle perd la RAM. Un reset forcé
  (Volume bas + Power) la garde.

Symptômes typiques : écran noir avant le logo = noyau ou DTB refusé par le
bootloader ; logo puis reboot = panic tôt (souvent le DTB ou la marge de
tension) ; boot animation puis reboot = plus loin, souvent `vendor`/`system`,
pas le noyau.

## 6. Les builds réels (12 décembre 2026)

Deux runs du workflow **Build S20 kernel (Exynos 990)**, sur `main` (commit
`c244284`), inputs `kernel_ref=bpf111`, `model=x1s`, `uv=0`. Noyau
`bpf111` @ `0fc53c9`. Runner `ubuntu-24.04`, `JOBS=4`, clang-r450784d.

| | Run `oc=none` | Run `oc=2834` |
|---|---|---|
| Run | [49010911626](https://github.com/florojidfj/originos7-s20/actions/runs/49010911626) | [49012361634](https://github.com/florojidfj/originos7-s20/actions/runs/49012361634) |
| Résultat | **succès** | **succès** |
| Durée du job | 13 min 40 s | 14 min 50 s |
| Dont étape de build | 12 min 02 s | 13 min 44 s |
| `LOCALVERSION` | `-ArtisanKRNL-v5.0.0-stock` | `-ArtisanKRNL-v5.0.0-stock-oc2834` |
| `uname -r` dans l'image | `4.19.325-cip119-st3-ArtisanKRNL-v5.0.0-stock+` | `4.19.325-cip119-st3-ArtisanKRNL-v5.0.0-stock-oc2834+` |
| `max-freq` du gros cluster dans le DTB | 2 730 000 kHz | 2 834 000 kHz |
| `Image` | 43 954 192 octets | 43 954 192 octets |
| `boot.img` | 44 994 560 octets | 44 994 560 octets |
| `boot.img` SHA256 | `d94329b497b430d4da14b04f41058299fcd56b7abc87651ebf7a651e46070556` | `f112ddf911c1e82479b15c734c9f678556d997e4804390aa265ae124974de52c` |
| Artefact | `kernel-x1s-none-uv0` | `kernel-x1s-2834-uv0` |
| Zip | `ArtisanKRNL-x1s-stock-20261212-1837.zip` | `ArtisanKRNL-x1s-stock-oc2834-20261212-1850.zip` |
| Taille du zip | 21 531 479 octets | 21 532 297 octets |
| SHA256 du zip | `7acfb6850377ae58245ec3920efd14adc65d19ae45a441ad150f3f03460e7c20` | `5f7d798f8ab55ec32d6d2b533eef6c7f4842965a75a876bdb8e3e6f9d448f583` |
| `verify-boot.py` | tout PASS | tout PASS |

Chaque artefact contient le zip, son `.sha256` et `dtbo-x1s-*.img` (le `dtbo`
**n'est pas** nécessaire au noyau : le plafond est dans le DTB de `boot.img` ;
le zip ne l'écrit pas).

Erreurs trouvées et corrigées pendant ces runs :

1. **Run 1** ([49007185140](https://github.com/florojidfj/originos7-s20/actions/runs/49007185140),
   échec) : `configure` tombait avec
   `drivers/Kconfig:258: can't open file "drivers/kernelsu/Kconfig"`. Cause :
   clone sans sous-module. Correction : `--recurse-submodules`, plus
   `git submodule update --init` sur un arbre réutilisé.
2. **Message d'erreur invisible** : l'étape finissait par `| tail -5`, qui
   coupait le message de `conf`. Correction : `run_logged` garde le log entier
   et imprime les 80 dernières lignes ; les logs sont dans l'artefact.
3. **Zip dangereux** : l'`updater-script` du dépôt noyau écrit `boot` **et**
   `dtbo`, alors que le zip ne contient que `boot.img`. Le script aurait touché
   `dtbo` puis échoué. Correction : `kernel/zip/updater-script` (boot seul) et
   contrôle bloquant dans le script de build. Le run stock a été relancé pour
   produire un zip correct.
4. Un run `oc=2834` lancé avant la correction 3 a été annulé et relancé.

Reproduire : **Actions > Build S20 kernel (Exynos 990) > Run workflow**, puis
`oc=none` / `uv=0` et `oc=2834` / `uv=0`.

### 6.1 Le run du 14 décembre 2026 : `boot.img` sous la limite de la partition

Un run de plus, sur `main` à `b51b9d83`, inputs `kernel_ref=bpf111`,
`model=x1s`, `oc=none`, `uv=0`, avec le contrôle de taille en place :

| | |
|---|---|
| Run | [49376770166](https://github.com/camzzz67/originos7-s20/actions/runs/49376770166) |
| Résultat | **succès** |
| Durée du job | 15 min 13 s, dont 12 min 20 s de compilation |
| `Image` | 43 954 192 octets |
| `boot.img` | **44 994 560 octets** |
| `boot.img` SHA256 | `3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652` |
| Limite de la partition `boot` | 61 865 984 octets |
| Marge | **16 871 424 octets** |
| `verify-boot.py` | tout PASS, dont `boot.img fits the boot partition` |
| Zip | `ArtisanKRNL-x1s-stock-20261214-1950.zip` 21 532 166 octets, sha256 `7f15359fccbd4ae4c5eb5f0985238615fc0a46c5816433c013232da84d1e92bb` |
| Artefact | `kernel-x1s-none-uv0` |

Le même fichier est épinglé dans `kernel/boot-pinned.txt` : c'est ce `boot.img`
que `ci/kernel-boot.sh` récupère et que `ci/build12.sh` met dans le zip de ROM.
Tout autre fichier est refusé (sortie 2), et un fichier plus gros que la
partition est refusé aussi (sortie 3).

## 7. Ce qui reste à essayer sur l'appareil

1. Flasher `ArtisanKRNL-x1s-stock-20261214-1950.zip` (noyau stock, 44,99 Mo).
   Attendu : `uname -r` finit par `-stock`.
2. Flasher `ArtisanKRNL-x1s-stock-oc2834-20261212-1850.zip`. Attendu :
   `dmesg | grep "CPUFREQ of domain2"` montre 2 834 000 kHz. Puis mesurer sous
   charge (`scaling_cur_freq` ne suffit pas).
3. Si 2834 est stable : `oc=3016`, puis `uv=1`, `uv=2`, `uv=3`.

Non vérifié : les fréquences réelles, la stabilité, la valeur de marge acceptée
par l'ACPM, et le comportement du noyau sur la ROM.

Le premier point qui bloque est le premier à corriger. Un seul changement par
build.

## 8. What the shipped image proves

Everything below was read back from the artifact of run `49376770166`, artifact
`kernel-x1s-none-uv0`, file `stock/boot.img`:

| Field | Value |
|---|---|
| `boot.img` | 44 994 560 bytes, sha256 `3521f615…dd9013652` |
| kernel section (`Image`) | 43 954 192 bytes |
| ramdisk | 693 594 bytes (gzip, 1 507 328 bytes unpacked) |
| device tree | 340 940 bytes, one entry |
| `dtbo.img` in the zip | 1 115 448 bytes, five entries |

The boot image is the one pinned in `kernel/boot-pinned.txt`. The copy inside
`ArtisanKRNL-x1s-stock-20261214-1950.zip` was extracted again and has the same
sha256, so both packages carry the same kernel.

### 8.1 Kernel configuration, read from the binary

The kernel was built with `CONFIG_IKCONFIG=y` and `CONFIG_IKCONFIG_PROC=y`, so the
configuration it was compiled with is embedded in the kernel section: the gzip
stream between `IKCFG_ST` and `IKCFG_ED` starts at offset 20 314 664 of the
`Image` and decompresses to 183 327 bytes, 6 755 lines. That is the configuration
of this exact binary, not the `.config` file of the source tree.

| Option | Value | Needed for |
|---|---|---|
| `CONFIG_EROFS_FS` | `y` | mounting `system`, `product`, `vendor`, `odm` as EROFS |
| `CONFIG_EROFS_FS_XATTR` | `y` | extended attributes on EROFS |
| `CONFIG_EROFS_FS_SECURITY` | `y` | `security.selinux` labels on EROFS files |
| `CONFIG_EROFS_FS_ZIP` | `y` | compressed EROFS (`mkfs.erofs -zlz4hc`) |
| `CONFIG_LZ4_DECOMPRESS` | `y` | the decompressor that compressed EROFS uses here |
| `CONFIG_ZSTD_DECOMPRESS` | `y` | not used by our images, available |
| `CONFIG_EROFS_FS_ZIP_LZMA` | absent | correct: no such option in 4.19; our images are not LZMA |
| `CONFIG_BLK_DEV_DM` | `y` | device mapper, hence `dm-linear` for the logical partitions |
| `CONFIG_DM_VERITY` | `y` | `dm-verity` target |
| `CONFIG_DM_VERITY_FEC` | `y` | forward error correction for `dm-verity` |
| `CONFIG_EXT4_FS` | `y` | `prism`, `optics`, `metadata`, `cache`, `efs`, `keydata`, `keyrefuge` |
| `CONFIG_EXT4_FS_POSIX_ACL`, `CONFIG_EXT4_FS_SECURITY` | `y` | ACL and SELinux labels on those ext4 partitions |
| `CONFIG_F2FS_FS` | `y` | `/data` |
| `CONFIG_F2FS_FS_XATTR`, `_POSIX_ACL`, `_SECURITY` | `y` | labels and quota on `/data` |
| `CONFIG_QUOTA`, `CONFIG_QFMT_V2` | `y` | the `quota` flag of the `/data` line |
| `CONFIG_ANDROID_BINDERFS` | `y` | binder devices for Android 13 userspace |
| `CONFIG_SECURITY_SELINUX_DEVELOP` | `y` | SELinux |
| `CONFIG_OVERLAY_FS`, `CONFIG_TMPFS_XATTR` | `y` | overlay mounts used by the system |
| `CONFIG_KSU` | `y` | the KernelSU driver is inside this image |
| `CONFIG_SQUASHFS` | absent | not used by this port |

Cross-check on the binary itself: the kernel section holds `erofs` 45 times,
`dm-verity` 10, `linear` 16, `f2fs` 130 and `EXT4-fs` 33. Strings alone prove
little; they agree with the configuration above, which is the proof.

`dm-linear` has no configuration symbol of its own: it is always part of
`dm-mod`, which is present as `CONFIG_BLK_DEV_DM=y`. `CONFIG_DM_VERITY` covers the
verity target that the dynamic partitions of an Android 13 image are built with.

### 8.2 What the ramdisk asks for

The ramdisk of the same `boot.img` contains `fstab.exynos990` (2 917 bytes). The
four dynamic partitions are listed three times each, EROFS first:

```
system   /system   erofs  ro  wait,logical,first_stage_mount
system   /system   ext4   ro  wait,logical,first_stage_mount
system   /system   f2fs   ro  wait,logical,first_stage_mount
product  /product  erofs  ro  wait,logical,first_stage_mount
vendor   /vendor   erofs  ro  wait,logical,first_stage_mount
odm      /odm      erofs  ro  wait,logical,first_stage_mount
```

The rest of the table mounts `prism` and `optics` as ext4, `metadata` as ext4,
`/data` as f2fs with `quota,reservedsize=128M,checkpoint=fs,length=-20480`, and
`efs`, `cpefs`, `keydata`, `keyrefuge` as ext4. First-stage init maps the logical
partitions through `dm-linear` and mounts them read-only, EROFS first.

So the kernel of this build carries every read path that the `fstab` of this
`boot.img` can take: EROFS read with xattr, SELinux xattr and LZ4 decompression,
`dm-linear`, `dm-verity`, ext4 and f2fs.

### 8.3 What section 8 does not prove

- That the EROFS images inside the ROM zip use the on-disk format of Linux 4.19.
  An image written by a recent `mkfs.erofs` with 5.4-era features is refused with
  `unsupported feature` even by a kernel with `CONFIG_EROFS_FS=y`.
- That first-stage init reaches the end of the `fstab` and hands over to
  `system/bin/init`.
- That the SELinux policy of the port accepts the labels carried by the images.
- That the bootloader accepts the image, and that the phone boots. Nothing was
  flashed here.

## 9. Command line and device tree

The header of `boot.img` carries `androidboot.hardware=exynos990 loop.max_part=7`.
The S20 bootloader ignores it: LineageOS says so in the field it leaves
commented, and the kernel tree does the same. The command line that reaches the
kernel is the `chosen/bootargs` of the device tree inside `boot.img`:

```
androidboot.hardware=exynos990 bcm_setup=0xffffff80f8e00000 firmware_class.path=/vendor/firmware
reserve-fimc=0xffffff90f9fe0000 nohugeiomap epx_activate=true fpsimd_check_context=y
rcupdate.rcu_expedited=1 corememsize=8G cgroup.memory=nokmem loop.max_part=7
```

Read back from the `dtb` of this image: container of 340 940 bytes with one
entry, a 340 876-byte flattened tree, 1 817 nodes and 11 737 properties, root
`compatible = "samsung,armv8"`, `dtb-hw_rev = 0`, and the `/chosen` node holding
the line above plus `linux,initrd-start` and `linux,initrd-end`.

What the userspace needs from it:

| Parameter | Consumer |
|---|---|
| `androidboot.hardware=exynos990` | `ro.boot.hardware`, matched against the `vendor` partition by init and the HALs |
| `firmware_class.path=/vendor/firmware` | request_firmware for the Wi-Fi, modem and camera blobs |
| `loop.max_part=7` | loop devices for the vendor images |
| `cgroup.memory=nokmem` | the memory cgroup layout Android 13 expects |
| `corememsize=8G` | the reserved memory layout of the board |

Nothing the system asks for is missing from this tree. The properties that do
not appear here (`androidboot.selinux`, `androidboot.veritymode`,
`androidboot.serialno`, the slot and boot-mode flags) are not in any `boot.img`:
the bootloader adds them at boot. This tree is the one the port's vendor layer was
built against, and the tree was kept as it is apart from the two frequency
values.

Not proven: that this bootloader passes exactly these properties with
verification disabled, and that the vendor layer accepts the result.

## 10. Flashing `boot` alone

Two packages carry the same `boot.img`:

| Package | Path | Use |
|---|---|---|
| `boot-x1s-fit.tar` | Odin, **AP** slot, nothing else selected | writes `boot` only |
| `ArtisanKRNL-x1s-stock-20261214-1950.zip` | TWRP, *Install*, zip | `package_extract_file("files/boot.img", "/dev/block/by-name/boot")`, nothing else |

Both fit the partition: 44 994 560 bytes written into 61 865 984. Neither touches
`super`, `dtbo`, `vbmeta` or `userdata`.

### 10.1 From a shell with root, without Odin

Works in TWRP (already root) or in a booted ROM with `su`:

```bash
adb push boot.img /tmp/boot.img
adb shell "sha256sum /tmp/boot.img"
# 3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652  /tmp/boot.img
adb shell "blockdev --getsize64 /dev/block/by-name/boot"
# 61865984
adb shell "dd if=/tmp/boot.img of=/dev/block/by-name/boot bs=1M"
# 44994560 bytes (42 MiB) copied, ...
adb shell sync
adb reboot
```

Read the `dd` output: it must report 44 994 560 bytes copied. A short write leaves
a mix of the old and the new kernel in the partition. The partition is not A/B:
there is no slot to fall back to, and `boot` is the only copy.

With `su` on a booted ROM, prefix the three `adb shell` commands with `su -c`.

### 10.2 From Odin

1. Power off. Hold **Volume down + Power** until the warning screen, then
   **Volume up** to enter download mode.
2. In Odin, load `boot-x1s-fit.tar` in **AP**. Leave `BL`, `CP`, `CSC` and `USERDATA`
   empty, and leave *Repartition*, *Nand Erase* and *EFS Clear* unchecked.
3. Start. Odin writes one partition, `boot`, and reboots.

A wrong `boot` does not brick the phone: download mode stays reachable with
Volume down + Power, and the stock `boot.img` of the ROM puts it back.

### 10.3 Check the package before writing it

```bash
sha256sum boot-x1s-fit.tar    # must match the value in sha256sums.txt
 tar -tvf boot-x1s-fit.tar    # one member: boot.img, 44994560 bytes
```

A tar with any other member is not an AP package for this job.
