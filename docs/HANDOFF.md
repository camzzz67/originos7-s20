# Reprise du projet : OriginOS 7 pour Galaxy S20

Document pour l'agent qui reprend le travail sur la machine de Matt, avec le
téléphone branché en mode TWRP. Tout ce qui est écrit ici a été mesuré ou
constaté. Ce qui n'a pas été testé est marqué comme tel.

## 1. Le but exact

Une ROM **OriginOS 7** (vivo, Android 17) flashable sur Samsung Galaxy S20
`SM-G980F` / `SM-G981B` (codename `x1s`, Exynos 990).

Le résultat attendu par Matt est simple :

1. il télécharge **un seul fichier** ;
2. il le flashe dans TWRP ;
3. il redémarre ;
4. il a Origin OS 7.

Pas de recollage de morceaux, pas d'image à flasher une par une.

Contraintes du projet :

- dépôt : <https://github.com/florojidfj/originos7-s20>
- tout le dépôt est en anglais (ce document est en français pour Matt) ;
- branding : `Origin OS 7 for S20 by camzzz | TikTok: flobrg59` ;
- `ro.product.model=S20` ;
- modèles supportés : **SM-G980F et SM-G981B uniquement**, le script refuse
  les autres ;
- ne jamais écrire qu'une fonction « marche » sans test réel sur l'appareil.

## 2. État réel au 12 décembre 2026

### Mesuré et vérifié

| Point | Valeur | Où c'est vérifié |
|---|---|---|
| `system` dégraissé et reconstruit | 6 922 Mio | `reports/last-run.md` |
| `product` reconstruit | 373 Mio | `reports/last-run.md` |
| `system_ext` (image stock vivo) | 341 Mio | `reports/last-run.md` |
| `vendor` (ArtisanROM) | 1 023 Mio | `reports/last-run.md` |
| `odm` (ArtisanROM) | moins de 1 Mio | `reports/last-run.md` |
| Total partitions | 8 660 Mio | section 15 du rapport |
| Budget `super` du S20 | 9 000 Mio (9 437 184 000 octets) | mesuré (`blockdev`), `BOARD_SUPER_PARTITION_SIZE` ; [PARTITIONS.md](PARTITIONS.md) |
| `super.img` construit par `lpmake` | 9 000 Mio | section 15 du rapport |
| Labels SELinux sur `system.img` | types corrects | section 18 du rapport |
| Labels SELinux sur `product.img` | contrôle ajouté le 12/12 | section 18 du rapport |
| Zip flashable unique | ~7,05 Gio | section 18 du rapport |

Labels lus par montage noyau (`mount -t erofs -o loop,ro`) puis `getfattr` :

| Fichier | Label attendu | Constaté |
|---|---|---|
| `bin/app_process64` | `u:object_r:zygote_exec:s0` | oui |
| `bin/toybox` | `u:object_r:toolbox_exec:s0` | oui |
| `etc/selinux/plat_file_contexts` | `u:object_r:file_contexts_file:s0` | oui |
| `framework/framework.jar` | `u:object_r:system_file:s0` | oui |
| `build.prop` | `u:object_r:system_file:s0` | oui |

### Ce que le build ne vérifie pas

- Les fonctions de l'appareil : écran, tactile, Wi-Fi, Bluetooth, données
  mobiles, appels, son, caméra, empreinte, capteurs, charge rapide.
- Le comportement du zip dans un TWRP réel.
- Le portage cross-vendor peut échouer plus loin que les labels : HAL caméra,
  IMS/VoLTE, empreinte, VINTF entre `system` vivo et `vendor` Samsung.

C'est pour ça que le pack contient un garde-fou (sauvegarde `boot` + `dtbo`) et
une procédure de retour arrière.

## 3. Arborescence du dépôt

```
.github/workflows/build.yml   build complet + publication de la release
assets/updater-script         script TWRP (edify) : contrôle modèle, sauvegarde,
                              update_dynamic_partitions, écriture des 7 partitions
ci/build2.sh                  outils, téléchargement OTA, extraction payload,
                              extraction des arbres erofs, budget
ci/build4.sh                  overlay + props (branding, ro.product.model=S20)
ci/build6.sh                  premier dégraissage du system vivo
ci/build7.sh                  dégraissage product + reconstruction product.img
                              (avec labels SELinux depuis le 12/12)
ci/build9.sh                  dégraissage final + reconstruction system.img
                              avec `mkfs.erofs --file-contexts`
ci/build12.sh                 system_ext.img, super.img, zip TWRP, contrôle de complétude
                              (seul propriétaire de ces trois fichiers)
ci/build13.sh                 preuve des labels par montage noyau, upload gofile
ci/debloat.txt                liste des paquets vivo retirés
ci/build14.sh                 étape du workflow, après build4.sh
ci/brand.sh                   branding, étape du workflow après build14.sh
ci/build15.sh                 vendor et odm d'usine du x1s, depuis le zip de base
ci/build16.sh                 boot/dtbo dans work/art, contrôle du mapping SELinux
docs/INSTALL.md               installation et retour arrière, pour Matt
docs/STATUS.md                ce que le build contrôle, étape par étape
docs/BUILD.md                 compilation locale
docs/SOURCES.md               sources, tailles, outils, budget super
docs/PROMPTS.md               journal des demandes successives
docs/HANDOFF.md               ce document
odin/README.md                pack Odin ArtisanROM : contenu, lien, flash
releases/README.md            index des releases, liens et sommes
tools/README.md               inventaire des outils
reports/last-run.md           rapport complet du dernier build (sections 1 à 18)
reports/download.txt          3 lignes : taille, sha256, lien gofile du zip
README.md / .fr.md / .zh-CN.md  présentation EN / FR / ZH
releases/RELEASE_NOTES.md     notes de la release v0.1.0-pre
releases/CHANGELOG.md         historique
CONTRIBUTING.md, CREDITS.md   contributions, crédits
```

Le workflow appelle, dans cet ordre :
`build2.sh → build4.sh → build14.sh → build6.sh → brand.sh → build7.sh →
build9.sh → build15.sh → build16.sh → build12.sh → build13.sh`.

Chaque fichier a un seul propriétaire, et ce propriétaire est appelé :
`out/super.img` et `out/system_ext.img` sortent de `build12.sh` seul, `out/vendor.img`
et `out/odm.img` de `build15.sh` seul. `ci/wiring-check.sh` échoue si un script de
`ci/` n'est appelé par aucun workflow.

`reports/last-run.md` est réécrit au début de `build2.sh`, puis chaque étape
ajoute sa section. C'est la source de vérité des tailles et des labels.

## 4. Sources

| Source | Détail | Taille |
|---|---|---|
| OTA vivo X500 | OriginOS 7 `PD2609`, build `17.0.14.9.W10.V000L1` | ~12 570 Mo |
| OTA, URL | `https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip` | |
| ArtisanROM Aether 4.0.2 (`x1s`) | vendor, odm, boot, dtbo, update-binary | vendor 1 019 Mo, boot 64 Mo, dtbo 8 Mo |
| ArtisanROM, URL | `https://pixeldrain.com/api/file/rdFK8ZWq?download` | |

Détail complet des sources, des outils et du budget : `docs/SOURCES.md`.

L'OTA vivo contient un `payload.bin` A/B : `payload-dumper-go -p
system,product,system_ext` en sort les trois images erofs. ArtisanROM est un zip
TWRP classique : `vendor.new.dat.br` + `vendor.transfer.list` (idem `odm`), plus
`boot.img` et `dtbo.img` en clair.

Le `update-binary` du zip final est celui d'ArtisanROM (binaire ELF TWRP). On ne
le recompile pas : `img2sdat` n'est pas utilisable sur le runner (modules Python
manquants), donc `system`, `product` et `system_ext` sont écrits en images erofs
brutes par `package_extract_file`, et `vendor`/`odm` en sdat par
`block_image_update`.

## 5. Budget `super`

Le S20 a un `super` de **9 437 184 000 octets = 9 000 Mio**.
Le system vivo d'origine fait **9 348 Mio à lui seul** : il ne rentre pas. Il
faut retirer au moins 2,2 Gio.

Deux passes de dégraissage (`build6.sh`, `build9.sh`) plus la liste
`ci/debloat.txt` amènent `system` à 6 922 Mio. Total des cinq partitions :
**8 660 Mio**, soit 336 Mio de marge.

`mkfs.erofs -zlz4hc` compresse, mais la taille qui compte pour `lpmake` est la
taille du fichier image, pas la taille de l'arbre.

## 6. Relancer un build complet

### Option A : GitHub Actions (aucune machine à préparer)

1. Ouvrir <https://github.com/florojidfj/originos7-s20/actions>.
2. Choisir **Build Origin OS 7 for S20** > **Run workflow**.
3. Les deux entrées ont déjà les bonnes URL par défaut : valider.
4. Le run dure ~45 min (téléchargement 12,5 Go, extraction, erofs, zip, upload).
5. À la fin : `reports/last-run.md` est poussé, la release `v0.1.0-pre` est
   recréée avec 4 parties + `sha256.txt`, et `reports/download.txt` donne le
   lien du zip unique.

Ne jamais lancer deux runs en même temps : les deux écrivent
`reports/last-run.md` et se écrasent.

### Option B : machine locale (Ubuntu 22.04/24.04, 120 Go libres)

```bash
sudo apt-get update
sudo apt-get install -y unzip zip erofs-utils erofsfuse brotli attr \
  android-sdk-libsparse-utils policycoreutils python3 curl git
sudo curl -fsSL -o /usr/local/bin/lpmake \
  https://raw.githubusercontent.com/Rprop/aosp15_partition_tools/main/linux_glibc_x86_64/lpmake
sudo chmod +x /usr/local/bin/lpmake
# payload-dumper-go (Go 1.22+)
go install github.com/ssut/payload-dumper-go@latest
export PATH="$HOME/go/bin:$PATH"

git clone https://github.com/florojidfj/originos7-s20
cd originos7-s20
export OTA_URL="https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip"
export ARTISAN_URL="https://pixeldrain.com/api/file/rdFK8ZWq?download"

# sudo est nécessaire : mkfs.erofs, fsck.erofs et mount tournent en root
sudo -E bash -c '
  export OTA_URL ARTISAN_URL
  bash ci/build2.sh
  bash ci/build4.sh
  bash ci/build6.sh
  bash ci/build7.sh
  bash ci/build9.sh
  bash ci/build12.sh
  bash ci/build13.sh
'
```

Sorties : `out/system.img`, `out/product.img`, `out/system_ext.img`,
`out/vendor.img`, `out/odm.img`, `out/super.img`, `out/OriginOS7-S20.zip`.

`build13.sh` monte les images et écrit les labels dans le rapport, puis envoie
le zip sur gofile et écrit `reports/download.txt` (taille, sha256, page). Il
saute l'envoi si le sha256 du zip est déjà celui de `reports/download.txt`.

## 7. Le problème des labels SELinux (important)

### Symptôme

`mkfs.erofs` sans `--file-contexts` écrit une image sans aucun xattr
`security.selinux`. Au boot, le noyau ne trouve pas d'étiquette : SELinux refuse
les accès, `init` n'arrive pas à lancer `zygote`, écran noir après le logo.

### Première tentative, fausse

Ajouter `--file-contexts=plat_file_contexts` en retirant le préfixe `/system/`
des chemins (`sed 's#^/system/#/#'`), en pensant que les chemins devaient être
relatifs à l'image. Résultat : `getfattr` répondait
`u:object_r:system_file:s0` **partout**, y compris sur `bin/app_process64`.

### Cause réelle

Avec `--mount-point=/system`, `mkfs.erofs` préfixe le chemin par `/system`
avant de chercher dans le fichier de contextes. Les règles réécrites en `/bin/...`
ne correspondaient donc plus à rien. Seule la règle générale `system_file`
(tous les fichiers non listés) s'appliquait. Le zip était flashable, mais
`app_process64` n'avait pas `zygote_exec`, et le démarrage était perdu.

### Correction

```bash
FC="$S/etc/selinux/plat_file_contexts"
sudo mkfs.erofs -zlz4hc --mount-point=/system --file-contexts="$FC" out/system.img "$S"
```

Les chemins gardent leur préfixe `/system/`. Ne pas les réécrire.
Même logique pour `product` (`--mount-point=/product` +
`product_file_contexts`, sinon une règle générale `system_file` en secours), et
pour `system_ext` quand il est reconstruit.

Important : `fsck.erofs --extract` **perd les xattrs**. Une vérification par
extraction dit toujours « pas de label » et ne prouve rien. Il faut monter
l'image.

### Vérifier le résultat

```bash
sudo mkdir -p /mnt/ero
sudo mount -t erofs -o loop,ro out/system.img /mnt/ero
sudo getfattr -n security.selinux --only-values /mnt/ero/bin/app_process64   # zygote_exec
sudo getfattr -n security.selinux --only-values /mnt/ero/bin/toybox          # toolbox_exec
sudo getfattr -n security.selinux --only-values /mnt/ero/etc/selinux/plat_file_contexts  # file_contexts_file
sudo umount /mnt/ero
```

`build13.sh` fait exactement ça sur `system.img`, sur l'image stock et sur
`product.img`, et écrit les valeurs dans la section 18 du rapport.

## 8. Contenu du zip

```
META-INF/com/google/android/update-binary   update-binary TWRP (Artisan)
META-INF/com/google/android/updater-script  script edify du projet
dynamic_partitions_op_list                  remove_all_groups + 5 partitions
unsparse_super_empty.img                    métadonnées super vierges
system.img / system_ext.img / product.img   images erofs brutes
vendor.new.dat.br / vendor.transfer.list    sdat Artisan
odm.new.dat.br / odm.transfer.list          sdat Artisan
boot.img / dtbo.img                         kernel + overlays Artisan
```

`build12.sh` refuse de créer le zip si un de ces fichiers est absent ou vide, et
liste chacun avec sa taille dans le rapport.

Le script TWRP fait, dans l'ordre : contrôle `ro.boot.em.model`
(SM-G980F/SM-G981B) et `ro.product.device` (`x1s`), sauvegarde `boot` et `dtbo`
dans `/sdcard/OriginOS7-backup/`, `update_dynamic_partitions`, écriture des cinq
partitions, écriture de `boot` et `dtbo`, message final.

## 9. Tester sur l'appareil

Prérequis : bootloader déverrouillé, TWRP pour `x1s` déjà installé, batterie
au-dessus de 50 %, sauvegarde des données (le flash formate `/data`).

```bash
# 1. le téléphone doit être vu
adb devices

# 2. redémarrer en recovery
adb reboot recovery
adb wait-for-device
adb devices                 # doit afficher "recovery"

# 3. pousser le zip et le flasher
adb push OriginOS7-S20.zip /sdcard/
adb shell twrp install /sdcard/OriginOS7-S20.zip

# 4. récupérer le journal du flash
adb pull /tmp/recovery.log recovery.log

# 5. formater les données puis redémarrer
adb shell twrp wipe data
adb reboot
```

Après le reboot, si adb répond :

```bash
adb wait-for-device
adb shell getprop sys.boot_completed
adb logcat -d > logcat.txt
```

Si le téléphone reste noir ou boucle, retourner en TWRP et récupérer :

```bash
adb shell "cat /proc/last_kmsg" > last_kmsg.txt        # si présent
adb shell "ls /sys/fs/pstore"                          # sinon ramoops
adb shell "cat /sys/fs/pstore/console-ramoops-0" > ramoops.txt
adb pull /tmp/recovery.log recovery.log
```

### Retour arrière

Les deux fichiers sont dans `/sdcard/OriginOS7-backup/` (créés par le zip avant
toute écriture) :

```bash
adb shell "dd if=/sdcard/OriginOS7-backup/boot.img of=/dev/block/by-name/boot"
adb shell "dd if=/sdcard/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo"
adb shell twrp wipe data
adb reboot
```

Retour complet : flasher le firmware stock Android 13 du modèle exact
(AP + BL + CP + CSC) avec Odin. C'est la seule méthode garantie.

## 10. Ce qui reste à faire, par priorité

1. **Premier boot** : flasher, récupérer `recovery.log` et le dernier log noyau,
   identifier le point de blocage (SELinux, VINTF, HAL, props).
2. **VINTF** : comparer `system/etc/vintf/manifest.xml` (vivo) avec le manifest
   vendor Samsung. Un HAL déclaré côté system et absent côté vendor bloque
   `hwservicemanager`.
3. **Props** : `ro.product.model=S20`, `ro.product.device=x1s`,
   `ro.build.fingerprint` cohérent avec le vendor.
4. **Caméra / IMS / empreinte** : à traiter seulement après un boot réussi.
5. Mettre à jour `docs/STATUS.md` après chaque test réel, avec le log.

## 11. Liens et commits utiles

- Dépôt : <https://github.com/florojidfj/originos7-s20>
- Release : <https://github.com/florojidfj/originos7-s20/releases/tag/v0.1.0-pre>
- Zip unique : voir `handoff/GET-THE-ROM.txt` et `reports/download.txt`
- Rapport du dernier build :
  <https://github.com/florojidfj/originos7-s20/blob/main/reports/last-run.md>
- Commits qui comptent :
  - `81065242` contrôle de complétude du zip (`build12.sh`)
  - `eeb5cc98` labels SELinux sur `product.img` (`build7.sh`)
  - `411d2d79` contrôle des labels product (`build13.sh`)
  - `02264b9d` correction des labels system : chemins `/system/` conservés
  - `ddf9b669` envoi gofile seulement si le zip change

## 12. Règles à garder

- Ne jamais écrire « fonctionne » sans test sur un SM-G980F ou SM-G981B.
- Ne jamais réécrire les chemins de `file_contexts` : garder `/system/`,
  `/product/`, `/system_ext/`.
- Ne jamais vérifier les labels avec `fsck.erofs --extract` : monter l'image.
- Un seul run de build à la fois.
- Le zip doit rester un seul fichier pour Matt. Les 4 parties de la release ne
  sont qu'un miroir.
