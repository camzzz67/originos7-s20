# Caméra : ce que le système vivo demande, et ce qu'on peut espérer

Question : la caméra du S20 peut-elle fonctionner avec le système vivo et le
vendor Samsung ? C'est la fonction que le propriétaire utilise le plus.

**Réponse courte : incertain, plutôt non pour la voie vivo, plutôt oui pour la
voie Android standard.** Le `cameraserver` de vivo est modifié : il est lié en
dur à des bibliothèques vivo dont le service vit dans la partition vendor de
vivo, absente chez nous. Le chemin standard (`android.hardware.camera.provider`
HIDL 2.4 à 2.7) est toujours compilé dans ce même binaire, et notre vendor
déclare 2.6. Rien ne le prouve à l'exécution.

Mesures : `/system/bin/cameraserver` et `/system/lib64` du payload `PD2609`,
lus par HTTP Range. Le binaire est compressé dans l'image EROFS ; il a été
extrait par `fsck.erofs` 1.9.4 (`--nid`) : **4 498 312 o**.

## 0. Ce qui est livré : Open Camera 1.57

Le build pose **une** application caméra : Open Camera, de Mark Harman, sous
GPLv3, qui parle au matériel par l'API Camera2 standard.

| Fait | Valeur |
|---|---|
| Paquet | `net.sourceforge.opencamera` |
| Version | 1.57, `versionCode` 97 |
| Licence | GPLv3 ; source <https://sourceforge.net/p/opencamera/code/> |
| Page de l'éditeur | <https://f-droid.org/packages/net.sourceforge.opencamera/> |
| APK téléchargé | <https://f-droid.org/repo/net.sourceforge.opencamera_97.apk> |
| Taille | 5 187 066 o |
| SHA-256 de l'APK | `4a9c6d8c98d536e8858bb15c15aa405124e4190a23fe641e6e53cbeb35a930d9` |
| SHA-256 du certificat signataire | `438991c968e8d308ca34078d37511c90c502d596baf9f0d0c5fbd1c9bf67df6d` |
| `minSdk` / `targetSdk` | 23 / 36 (Android 17 est le SDK 37 : la plage passe) |
| Code natif | aucun : Java pur, donc aucune ABI à choisir |
| Permissions demandées | 8, toutes de runtime ou déclarées par l'appli |
| Allowlist `privapp-permissions` | aucune : 0 des 8 est `signature` ou `signature|privileged` |

D'où viennent les deux empreintes : l'index signé de F-Droid (`index-v1.jar`)
donne le SHA-256 de l'APK, et son index des signataires (`signer-index.json`)
donne, paquet par paquet, le certificat qui a signé l'APK. Les deux valeurs sont
figées dans [`hw/camera/opencamera/opencamera.conf`](../hw/camera/opencamera/opencamera.conf) ;
[`apkcheck.py`](../hw/camera/opencamera/apkcheck.py) relit l'APK (manifeste
binaire, permissions, filtres d'intention, certificat) et refuse tout autre
fichier avant l'écriture.

### 0.1 Où il va, et quand

`ci/build9.sh` appelle `hw/camera/opencamera/install.sh` avant la dernière image
`system`, donc avant le `mkfs.erofs` qui la fige :

- `/system/priv-app/OpenCamera/OpenCamera.apk`, `root:root`, mode 0644 ;
- aucune allowlist : l'APK ne demande aucune permission privilégiée. `CAMERA`
est une permission de runtime ; une entrée d'allowlist ne donnerait rien et
déclencherait un avertissement au démarrage ;
- le label SELinux vient de `plat_file_contexts` (`/system/priv-app(/.*)?`),
comme pour les autres applis ;
- coût : 5,2 Mo dans l'image. `ci/build12.sh` garde 40 Mio libres sous la taille
de la partition `system` et refuse le zip au-delà.

### 0.2 Les trois intentions, et comment c'est mesuré

`IMAGE_CAPTURE`, `STILL_IMAGE_CAMERA` et `VIDEO_CAPTURE` vont à l'appli qui les
déclare. La ROM ne pose ni rôle `RoleManager`, ni activité préférée, ni overlay
qui nomme une appli caméra : le mécanisme disponible est la résolution
d'intention. Open Camera déclare les trois, à la priorité 0.

[`scan-intents.py`](../hw/camera/opencamera/scan-intents.py) lit le manifeste de
chaque APK de l'arbre et fait échouer le build si un autre paquet déclare une
des trois intentions à une priorité égale ou plus haute : dans ce cas Android
demanderait à l'utilisateur au lieu d'ouvrir une caméra. La ligne
`FAIL handler:` nomme le paquet et le fichier ; retirer cet autre paquet ou
accepter le choix est une décision du propriétaire, pas du script.

### 0.3 Ce qui dépend du HAL Samsung, et ce qui ne dépend pas de vivo

- **Dépend du HAL Samsung :** tout ce qui ouvre un capteur. L'appli appelle
l'API Camera2, `cameraserver` joint le fournisseur HIDL
`android.hardware.camera.provider@2.6` que notre `vendor` déclare, et c'est le
service Samsung qui pilote les objectifs. Les modes (photo, vidéo, torche), les
résolutions et l'accès aux objectifs secondaires dépendent de ce que ce
fournisseur expose.
- **Ne dépend pas de vivo :** l'appli elle-même. Elle n'appelle aucun service
vivo, ne charge aucune bibliothèque vivo, et n'utilise ni
`vivocameraserver` ni `vendor.vivo.hardware.camera.*`.
- **Reste le point ouvert de la §4 :** le `cameraserver` de vivo est patché, et
son énumération des fournisseurs standard est ce qu'il faut lire au premier
journal (`tools/diag/diag.sh`, bloc `hals`).

### 0.4 L'appli caméra vivo

Ce kit ne supprime rien et ne remplace rien : autre paquet, autre dossier, aucun
fichier de l'appli vivo n'est écrasé. Quand `/system/app/VivoCamera` ou
`/system/app/AlphaCamera` existe encore, `install.sh` l'écrit dans le journal et
n'y touche pas.

Ce qui retire `VivoCamera`, c'est le dégraissage par nom de `ci/build6.sh`
(`*vivo*`), antérieur à ce travail et inchangé ici. Le dossier pèse 540 Mio dans
l'arbre (`reports/last-run.md` §11, mesure du 2026-12-13). Le garder en plus de
l'appli caméra est donc une question de place, à trancher par le propriétaire :
ce n'est pas un effet de cette page.

## 1. Ce que `cameraserver` demande

Bibliothèques liées, lues par `readelf -d` (liste choisie) :

| Bibliothèque | Rôle |
|---|---|
| `libcamera_client.so` | API camera2 côté client |
| `libcamera_metadata.so` | métadonnées de caméra |
| `libcameracompatbilityinfo.so` | table de compatibilité vivo |
| `camera_platform_flags_c_lib.so` | drapeaux de plateforme |
| `android.hardware.camera.device@3.3.so` | client HIDL device 3.3 |
| `android.hardware.camera.device@3.5.so` | client HIDL device 3.5 |
| `android.hardware.camera.device@3.6.so` | client HIDL device 3.6 |
| `android.hardware.camera.device@3.7.so` | client HIDL device 3.7 |
| `vendor.vivo.hardware.vivocameraprovider-V1-ndk.so` | client AIDL vivo |
| `vendor.vivo.hardware.camera.provider@1.0.so` | client HIDL vivo |
| `vendor.vivo.hardware.camera.vivodevice@1.0.so` | client HIDL vivo |
| `vendor.vivo.hardware.camera.vif-V1-ndk.so` | client AIDL vivo |
| `vendor.mediatek.hardware.camera.atms@1.0.so` | client MediaTek |
| `libvivocameraservice.so` | code vivo du serveur caméra |

Le binaire est donc **lié en dur** à la pile vivo : ce n'est pas un réglage,
c'est du code.

Chaînes d'interface trouvées dans le binaire, avec leur nombre d'occurrences :

| Chaîne | Occurrences |
|---|---:|
| `android.hardware.camera.provider@2.4` | 4 |
| `android.hardware.camera.provider@2.5` | 2 |
| `android.hardware.camera.provider@2.6` | 4 |
| `android.hardware.camera.provider@2.7` | 3 |
| `android.hardware.camera.provider.ICameraProvider` (AIDL) | 1 |
| `android.hardware.camera.provider.ICameraProviderCallback` (AIDL) | 1 |
| `android.hardware.camera.device.ICameraDevice` (AIDL) | 1 |
| `V3_7` (négociation de version HIDL device) | 5 |
| `V3_5` / `V3_4` / `V3_2` | 17 / 13 / 20 |

**Conclusion de cette partie : les deux chemins sont présents.** Le binaire
cherche un fournisseur HIDL `android.hardware.camera.provider@2.4` à `2.7`, et
il connaît aussi l'AIDL `ICameraProvider`. Il lie directement les clients
`camera.device@3.3` à `3.7`.

## 2. Ce que le système porte

`/system/lib64` :

| Fichier | Octets |
|---|---:|
| `android.hardware.camera.device@3.7.so` | 301 608 |
| `android.hardware.camera.device@3.6.so` | 268 624 |
| `android.hardware.camera.device@3.5.so` | 268 680 |
| `android.hardware.camera.device@3.4.so` | 169 112 |
| `android.hardware.camera.device@3.3.so` | 119 064 |
| `android.hardware.camera.device@3.2.so` | 235 704 |
| `android.hardware.camera.device-V4-ndk.so` (AIDL) | 185 488 |
| `android.hardware.camera.metadata@3.6.so` | 35 464 |
| `android.hardware.camera.metadata-V3-ndk.so` | 35 352 |
| `android.hardware.camera.common@1.0.so` | 35 440 |
| `android.hardware.camera.common-V1-ndk.so` | 51 808 |
| `libcamera_client.so` | 682 552 |
| `libcamera_metadata.so` | 90 704 |
| `libcamera2ndk.so` | 356 240 |
| `libcameracompatbilityinfo.so` | 35 608 |
| `libvivocameraservice.so` | 946 176 |

**Aucun `android.hardware.camera.provider@2.x.so` dans `/system/lib64`** : le
client du fournisseur est compilé dans `cameraserver`, pas dans une
bibliothèque séparée.

`/system_ext/lib64` (246 entrées) porte la pile vivo :

| Fichier | Octets |
|---|---:|
| `vendor.vivo.hardware.camera.provider@1.0.so` | 218 552 |
| `vendor.vivo.hardware.camera.vivoreprocess@1.0.so` | 202 224 |
| `vendor.vivo.hardware.camera.vif@1.0.so` | 202 064 |
| `vendor.vivo.hardware.camera.vivodevice@1.0.so` | 152 288 |
| `vendor.vivo.hardware.camera.cameralog@1.0.so` | 152 280 |
| `vendor.vivo.hardware.nativecamera.provider@1.0.so` | 118 704 |
| `vendor.mediatek.hardware.camera.atms@1.0.so` | 102 304 |

Face au vendor Samsung : notre manifeste déclare
`android.hardware.camera.provider` **HIDL 2.6** (`ICameraProvider`), dans la
plage 2.4-2.7 que le binaire connaît. Les clients device 3.5, 3.6 et 3.7 sont
présents, donc la négociation `V3_7` est possible.

## 3. Le fournisseur attendu par vivo

Déclarations du système vivo :

| Où | Ce qui est déclaré |
|---|---|
| `/system/etc/vintf/manifest.xml` (2 718 o) | `vendor.vivo.hardware.camera.provider` HIDL `@1.0::IVivoCameraProvider/default`, `camera.vop`, `camera3rd.provider`, `nativecamera.provider`, `osccamera.provider`, `cameralog` |
| `/system/etc/init/cameraserver.rc` | `service cameraserver /system/bin/cameraserver`, interface AIDL `android.frameworks.cameraservice.service.ICameraService/default` |
| `/system/etc/init/vivocameraserver.rc` | `service vivocameraserver /system/bin/vivocameraserver`, interface AIDL `android.frameworks.vivocameraservice.service.IVivoCameraService/default` |
| `/system/etc/init/vendor.vivo.hardware.nativecamera.provider@1.0-service.rc` | `/system/bin/hw/vendor.vivo.hardware.nativecamera.provider@1.0-service`, `disabled`, démarré par `persist.sys.nativecamera=1` |
| `/system/etc/init/virtual_camera.hal.rc` | `android.hardware.camera.provider.ICameraProvider/virtual/0` (AIDL) |
| `/system/etc/init/vendor.vivo.hardware.camera.cameralog@1.0-service.rc` | service `hal_cameralog_default` |

Deux faits en découlent :

1. Le nom vivo est **câblé en dur** : `cameraserver` ne peut pas démarrer sans
   `vendor.vivo.hardware.camera.provider@1.0.so` (lien `NEEDED`). Ce n'est pas
   un fichier de configuration à corriger.
2. Le **service** de ce fournisseur, sur un téléphone vivo, est dans la
   partition vendor de vivo. Notre vendor est celui de Samsung : il ne contient
   ni `vendor.vivo.hardware.camera.provider@1.0-service`, ni
   `vendor.vivo.hardware.camera.vif`, ni `vivodevice` côté service.

Bonne nouvelle : les bibliothèques clientes sont dans `system_ext/lib64`, donc
`cameraserver` **démarre** ; c'est la découverte du fournisseur vivo qui
échouera.

## 4. Verdict et conditions

**Incertain.** La caméra peut fonctionner par la voie Android standard, pas par
la voie vivo.

| Chemin | Pronostic | Raison |
|---|---|---|
| Fournisseur vivo (`IVivoCameraProvider`) | ne marchera pas | service absent du vendor Samsung, client lié en dur |
| Fournisseur HIDL 2.6 Samsung | incertain, possible | notre vendor le déclare ; le binaire connaît 2.4-2.7 et lie device 3.7 |
| Fournisseur AIDL (`ICameraProvider`) | ne marchera pas | notre vendor n'en déclare aucun |
| Application photo vivo | ne marchera pas | elle attend `vivocameraserver` et les services vivo |

Conditions pour que la voie standard marche :

1. `android.hardware.camera.provider@2.6-service` démarre côté vendor et sert
   l'instance attendue (`internal/0` ou `legacy/0`).
2. SELinux autorise `cameraserver` à joindre `hal_camera_default`, et le
   domaine du service vendor à ouvrir `/dev/video*`.
3. Le `cameraserver` de vivo énumère encore les fournisseurs système quand le
   fournisseur vivo manque. C'est le point non prouvé : le code est patché.
4. Une application photo existe : GCam (voir l'annexe), car l'app vivo
   n'aura pas ses services.

Le port de référence `y2s` a la même limite : même système vivo, même genre de
vendor Samsung, et son auteur ne cite jamais la caméra. Le seul indice voisin
est le port ColorOS 16 d'un autre auteur, qui liste « Camera » comme
fonctionnel — autre ROM, autre auteur.

## 5. Correction possible par fichier

**Il n'y en a pas pour le fournisseur.** Le manque est un binaire vendor
(`vendor.vivo.hardware.camera.provider@1.0-service`), pas un XML.

Deux pistes à tester, sans garantie :

- Propriété `persist.sys.nativecamera=1` : elle démarre
  `/system/bin/hw/vendor.vivo.hardware.nativecamera.provider@1.0-service`,
  présent dans le système vivo. À poser dans `vendor/build.prop` ou par
  `setprop` au démarrage. C'est un fournisseur vivo « natif », pas le
  fournisseur principal ; il peut servir de test.
- Ne pas retirer `system_ext/lib64/vendor.vivo.hardware.camera.*.so` : sans
  elles, `cameraserver` ne se charge même pas.

---

# Annexe : GCam LMC8.4 sur le S20 (x1s)

État au 2026-12-12. Cette annexe décrit le montage et les contrôles à faire.
Elle ne dit pas que la caméra marche.

Fichiers : [`hw/camera/`](../hw/camera/README.md), en particulier
[`EXPECTED.md`](../hw/camera/EXPECTED.md), le fichier de réglages
[`LMC8.4_R15_S20.xml`](../hw/camera/gcam/configs/LMC8.4_R15_S20.xml) et le
vérificateur [`verify-camera.py`](../hw/camera/verify/verify-camera.py).

L'analyse détaillée de la voie vivo, du HAL Samsung et des restrictions est
conservée dans l'historique Git de ce fichier :
<https://github.com/florojidfj/originos7-s20/commits/main/docs/CAMERA.md>.

## A.0 Au premier lancement : importer le XML à la main

**LMC8.4 n'applique pas un fichier de réglages tout seul.** Le premier
démarrage copie le fichier dans `/sdcard/LMC8.4/LMC8.4_R15_S20.xml`, mais
l'app ne le lit pas. Il faut faire ce geste une fois :

1. Ouvrir GCam.
2. Double-appuyer sur la zone vide entre le déclencheur et la galerie. Sur
   certains builds, maintenir cette zone appuyée.
3. Choisir `LMC8.4_R15_S20.xml`, puis `Import` (ou `Restore`). L'app redémarre.
4. Contrôler la rangée de zoom : elle doit montrer `0,6x`, `1x` et `3x`.

Si la rangée montre seulement `1x`, les identifiants sont faux ou l'ID 52 est
caché par le provider. Sans cette étape, l'app est installée mais les réglages
ne sont pas appliqués. Ce n'est pas automatisable sans modifier l'APK.

Avant l'import, vérifier que le fichier est là :

```bash
adb shell ls -l /sdcard/LMC8.4/
adb shell sha256sum /sdcard/LMC8.4/LMC8.4_R15_S20.xml
sha256sum hw/camera/gcam/configs/LMC8.4_R15_S20.xml
```

Les deux empreintes doivent être égales. Si le fichier manque, lire
`adb logcat -s GCamBoot` et `adb shell cat /sdcard/LMC8.4/.gcam-first-boot.log`.

## A.1 Où GCam lit ses réglages

LMC8.4 lit **`/sdcard/LMC8.4/`**, à la racine du stockage interne. Ce n'est pas
`/sdcard/GCam/Configs/` : ce dossier appartient aux anciens ports Arnova. Le
chemin est dans l'APK (`/LMC8.4/`, `/storage/emulated/0/LMC8.4/`) et sur la
page des configs R15 de Hasli.

Le fichier est un dump `SharedPreferences` : `<map>`, puis des
`<string name="pref_...">valeur</string>`. Chaque clé est vérifiée contre l'APK
par `apkcheck.py` ; une faute de frappe fait échouer l'installation.

## A.2 Ce que pose `install.sh`

L'installeur vérifie l'APK (taille, SHA256, paquet), puis pose :

| Source | Destination dans `product` |
|---|---|
| `cache/LMC8.4_R15_ruler.apk` | `/product/app/GCam/LMC8.4_R15_ruler.apk` |
| `configs/LMC8.4_R15_S20.xml` | `/product/etc/gcam/LMC8.4_R15_S20.xml` |
| `product/bin/gcam-first-boot.sh` | `/product/bin/gcam-first-boot.sh` |
| `product/etc/init/gcam-first-boot.rc` | `/product/etc/init/gcam-first-boot.rc` |

Modes 0644 pour les fichiers de données, 0755 pour le script, owner `0:0`.
L'installeur échoue si un fichier, une empreinte ou une clé manque.

Le service de premier démarrage copie le XML de `/product/etc/gcam/` vers
`/sdcard/LMC8.4/`, après `sys.boot_completed=1`. Il est idempotent.

## A.3 La ligne exacte pour le chat du build

`ci/build7.sh` appelle déjà `install.sh` avant le `mkfs.erofs` de product.
Il reste à compiler la politique SELinux. Donner ces lignes au chat du build :

```bash
P="$W/vivo/root/product"; [ -d "$P/app" ] || P="$P/product"
sudo bash hw/camera/gcam/install.sh --product "$P" --download

# Politique vendor : le .te est dans hw/camera/gcam/sepolicy/gcam_config.te
# Le compiler dans vendor_sepolicy, puis vérifier les labels :
ls -Z "$P/app/GCam/LMC8.4_R15_ruler.apk" \
     "$P/etc/gcam/LMC8.4_R15_S20.xml" \
     "$P/bin/gcam-first-boot.sh" \
     "$P/etc/init/gcam-first-boot.rc"
```

Sans la compilation de `hw/camera/gcam/sepolicy/gcam_config.te` dans la
politique vendor, init refuse le service de premier démarrage. La copie init
reste possible, et `verify-camera.py --push-config` peut pousser le fichier
par adb. C'est le seul câblage manquant.

## A.4 Ce qui est attendu, ce qui reste incertain

| Fonction | Attendu | Incertain |
|---|---|---|
| Principal | photo 12 MP, HDR+ | netteté, exposition |
| Ultra grand-angle | photo par l'ID 2 | champ réel |
| Téléobjectif | photo par l'ID 52, ou 3x par recadrage | l'ID 52 peut être caché |
| Avant | photo 10 MP, ID 1 | risque élevé sur ce vendor |
| Torche | LED allumée et éteinte | dépend du HAL |
| Vidéo | 1080p30, 4K30 | 4K60 et stabilisation |

Détail complet : [`hw/camera/EXPECTED.md`](../hw/camera/EXPECTED.md).

## A.5 Vérifier sur le téléphone

```bash
adb devices
adb shell getprop sys.boot_completed
adb shell pm list packages | grep ruler
adb shell dumpsys media.camera | head -40
python3 hw/camera/verify/verify-camera.py --capture all
```

Le vérificateur écrit `camera-report/<date>/` : IDs, focales, résolutions,
liste des objectifs, et un JPEG par objectif dans `proof/`. Une photo ne compte
que si un JPEG plus récent que le marqueur apparaît, est tiré vers le PC, fait
plus de 50 kB, et a une taille JPEG lisible.

Puis, à la main :

1. Torche : l'allumer et l'éteindre depuis les réglages rapides.
2. Vidéo : 10 s en 1080p30 et 10 s en 4K30, puis lire les fichiers.
3. Téléobjectif : comparer la photo `3x` avec la principale à l'œil. Un bouton
   `3x` ne prouve pas que l'optique a été utilisée.

## A.6 Limites

- L'import du XML est manuel ; le premier démarrage ne peut pas le faire.
- L'ID 52 peut être caché ; le 3x peut être un recadrage.
- La caméra avant peut manquer.
- 4K60 et la stabilisation ne sont pas garantis.
- La torche dépend du HAL.
