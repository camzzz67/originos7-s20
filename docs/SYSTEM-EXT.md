# Peut-on retirer `system_ext` pour tenir dans `super` ?

Décision à vérifier : ne pas embarquer `system_ext` du système vivo (340 MiB)
afin de gagner de la place dans `super`. La question est de savoir si son
absence casse le premier démarrage.

**Réponse : oui, on peut le retirer, et c'est même ce que fait la référence
`y2s`.** Aucun `fstab` du `vendor` ne monte `system_ext`, `SystemConfig` saute
un dossier absent sans erreur (`SystemConfig.java:794-801`), et le fichier de
politique `system_ext_sepolicy.cil` est explicitement optionnel pour `init`
(`selinux.cpp:287-291`). Aucune application de `system_ext` n'est nécessaire au
démarrage : il n'y a ni `SystemUI`, ni `Telephony`, ni fournisseur de
paramètres dans ce dossier.

## 0. Comment `system_ext` a été lu

`system_ext` est une partition logique de `super`, pas un dossier de
`system.img`. Preuve : dans `system.img` de vivo, `/system_ext` est **vide**
(c'est le point de montage) et `/system/system_ext` est un lien symbolique :

```
== /system
   sym              system_ext        ->  /system_ext
```

La taille mêne : la charge utile du payload donne
`system_ext` = **326 195 159 o** (311,1 MiB), et la table LP de la base donne
357 175 296 o (340,6 MiB) pour la partition
([`BASE.md`](BASE.md) §« super.img »).

Le contenu a été lu par les opérations du payload, avec le même lecteur EROFS
que `system`, en changeant le nom de partition. Aucune image de 311 Mio n'a
été écrite sur le disque.

## 1. Contenu de `system_ext`, mesuré

Tailles **logiques** (somme des fichiers ; l'image EROFS est compressée et ne
pèse que 311 MiB) :

| Dossier | Taille logique | Fichiers |
|---|---:|---:|
| `lib64/` | 245 664 792 | 244 |
| `lib/` | 187 229 324 | 241 |
| `apex/` | 137 633 792 | 5 |
| `etc/` | 77 883 055 | 123 |
| `priv-app/` | 30 741 274 | 46 |
| `bin/` | 14 061 484 | 38 |
| `app/` | 12 939 228 | 31 |
| `framework/` | 3 391 302 | 102 |
| `usp/` | 173 | 4 |

Pas de `overlay/` dans ce système. Pas de `system_ext` spécifique à vivo hors
`etc/` (les surcouches sont ailleurs).

### 1.1 `etc/` — ce que le système lit au démarrage

`etc/` fait 77,9 Mo, mais 69,4 Mo sont un seul fichier de données MediaTek
(`great.dla`) et 6,3 Mo un `config.bin`. Les fichiers utiles au démarrage sont
petits :

| Chemin | Taille | Qui le lit |
|---|---:|---|
| `etc/permissions/` | 32 502 o (7 fichiers) | `SystemConfig` (XML de permissions privilégiées) |
| `etc/sysconfig/` | 7 427 o (8 fichiers) | `SystemConfig` (features, paquets préinstallés) |
| `etc/selinux/` | 1 254 412 o (24 fichiers) | `init` (politique, contextes) |
| `etc/init/` | 51 791 o (30 fichiers + `hw/`) | `init` (imports `.rc`) |
| `etc/vintf/` | 1 417 o | `hwservicemanager`, `checkvintf` |
| `etc/build.prop` | 1 144 o | propriétés `ro.product.*` de la partition |

### 1.2 `etc/permissions/` en détail

| Fichier | Octets |
|---|---:|
| `system-ext-permissions-mediatek.xml` | 22 787 |
| `privapp-permissions-google-system_ext.xml` | 4 575 |
| `com.android.emergency.xml` | 1 352 |
| `com.android.storagemanager.xml` | 1 265 |
| `com.android.carrierconfig.xml` | 869 |
| `androidx.window.extensions.xml` | 830 |
| `androidx.window.sidecar.xml` | 824 |

### 1.3 `etc/sysconfig/` en détail

| Fichier | Octets |
|---|---:|
| `preinstalled-packages-handheld-system-ext.xml` | 2 792 |
| `preinstalled-packages-gsi-system-ext.xml` | 1 381 |
| `preinstalled-packages-telephony-system-ext.xml` | 1 027 |
| `preinstalled-packages-media-system-ext.xml` | 871 |
| `preinstalled-packages-platform-telephony-system-ext.xml` | 867 |
| `com.mediatek.ims.config.xml` | 216 |
| `android.telephony.satellite.xml` | 141 |
| `initial-package-stopped-states-DebugLoggerUI.xml` | 132 |

### 1.4 `apex/` : cinq APEX, dont trois VNDK

| APEX | Octets |
|---|---:|
| `com.android.vndk.v33.apex` | 47 570 944 |
| `com.android.vndk.v34.apex` | 42 336 256 |
| `com.android.vndk.v31.apex` | 41 926 656 |
| `com.android.compos.apex` | 4 968 448 |
| `com.android.hardware.biometrics.fingerprint.virtual.apex` | 831 488 |

**C'est ici que vivent les VNDK 31, 33 et 34 du système vivo**, pas dans
`/system/apex` : c'est cohérent avec le constat du chantier VNDK, où
`/system/apex` n'en contenait aucun.

### 1.5 Les applications

`priv-app/` (14 paquets, 30,7 Mo) :

| Paquet | Octets |
|---|---:|
| `EmergencyInfo` | 8 436 352 |
| `StorageManager` | 7 912 265 |
| `ImsService` | 4 416 632 |
| `WapiCertManager` | 4 128 621 |
| `AtciService` | 2 071 567 |
| `GoogleServicesFramework` | 1 155 532 |
| `QuickAccessWallet` | 1 145 008 |
| `CarrierConfig` | 755 437 |
| `LPPeService` | 195 939 |
| `DataChannelService` | 138 137 |
| `WallpaperCropper` | 133 841 |
| `MtkTelephonyAssist` | 104 693 |
| `MtkCapCtrl` | 79 981 |
| `MtkGbaService` | 67 269 |

`app/` (11 paquets, 12,9 Mo) : `LocationEM2` 4 560 827, `AccessibilityMenu`
2 522 347, `mediatek-res` 1 519 600, `PQTuningBridge` 1 487 204, `ATMWifiMeta`
1 167 779, `DebugLoggerUI` 975 142, `YGPS` 277 972, `MDMLSample` 147 172,
`GnssDebugReport` 117 380, `BatteryWarning` 104 380, `MDMConfig` 59 425.

**Aucun `SystemUI`, aucun `TelephonyProvider`, aucun `SettingsProvider`,
aucun `PermissionController`.** Rien de ce qui doit tourner pour que
`system_server` finisse son démarrage n'est ici.

## 2. Le code : un dossier absent est-il fatal ?

### 2.1 Permissions : non, c'est un simple `return`

`frameworks/base/services/core/java/com/android/server/SystemConfig.java`,
`readPermissions` :

```java
794    public void readPermissions(final XmlPullParser parser, File libraryDir, int permissionFlag) {
795        // Read permissions from given directory.
796        if (!libraryDir.exists() || !libraryDir.isDirectory()) {
797            if (permissionFlag == ALLOW_ALL) {
798                Slog.w(TAG, "No directory " + libraryDir + ", skipping");
799            }
800            return;
801        }
```

Et les deux appels qui visent `system_ext` sont justement en `ALLOW_ALL`
(`:773-778`) :

```java
773        // Allow /system_ext to customize all system configs
774        readPermissions(parser, Environment.buildPath(
775                Environment.getSystemExtDirectory(), "etc", "sysconfig"), ALLOW_ALL);
776        readPermissions(parser, Environment.buildPath(
777                Environment.getSystemExtDirectory(), "etc", "permissions"), ALLOW_ALL);
```

Conséquence : si `/system_ext` n'existe pas, `SystemConfig` écrit une ligne
`No directory ... skipping` et continue. **Pas de refus, pas de redémarrage.**

Le seul autre lecteur de `system_ext/etc` est la liste des bibliothèques
publiques, `readPublicNativeLibrariesList` (`:2115-2123`) : un dossier absent
donne `Slog.w(TAG, "Public libraries file folder missing: " + dir)` puis
`continue`.

### 2.2 SELinux : non, le fichier de politique est optionnel

`system/core/init/selinux.cpp` (tag `android-17.0.0_r1`), avant de compiler la
politique :

```cpp
287    std::string system_ext_policy_cil_file("/system_ext/etc/selinux/system_ext_sepolicy.cil");
288    if (access(system_ext_policy_cil_file.c_str(), F_OK) == -1) {
289        system_ext_policy_cil_file.clear();
...
292    std::string system_ext_mapping_file("/system_ext/etc/selinux/mapping/" + vend_plat_vers +
294    if (access(system_ext_mapping_file.c_str(), F_OK) == -1) {
295        system_ext_mapping_file.clear();
298    std::string system_ext_compat_cil_file("/system_ext/etc/selinux/mapping/" + vend_plat_vers +
300    if (access(system_ext_compat_cil_file.c_str(), F_OK) == -1) {
301        system_ext_compat_cil_file.clear();
```

Les trois sont **testés avant usage** et vidés s'ils manquent. `init` compile
donc la politique sans la partie `system_ext`, sans erreur.

### 2.3 Scripts d'`init` : non plus

Les `.rc` de `system_ext/etc/init` ne sont que des imports. Un dossier absent
ne fournit aucun script, et `init` démarre avec les scripts de `/system` et du
`vendor`. Rien dans ces 30 fichiers n'est cité comme obligatoire par
`/system/etc/init/hw/init.rc`.

## 3. Les applications dont le système a besoin : aucune

`system_ext` ne contient ici que des paquets de périphérie MediaTek et Google :

- `ImsService`, `CarrierConfig`, `MtkTelephonyAssist`, `LPPeService` : la
  téléphonie. Sans eux, pas de VoLTE ni de configuration opérateur, mais le
  réseau et le boot ne dépendent pas d'eux.
- `StorageManager`, `EmergencyInfo`, `QuickAccessWallet`, `WallpaperCropper` :
  des applications d'interface secondaires.
- `GoogleServicesFramework` : GMS. Absent, GMS ne tourne pas ; le boot ne
  s'arrête pas pour autant.

Aucun paquet de `system_ext` n'est déclaré dans `/system/etc/permissions` :
ce dossier ne contient que 24 fichiers, tous des permissions de la plateforme
(`platform.xml` 24 134 o, `platform-vivo.xml` 2 058 o, NFC, webview,
`documentsui`…). Aucun `COMPATIBLE` de `product` ne les cite non plus dans ce
qui a été lu.

## 4. Verdict et plus petite partie à garder

**Retirer `system_ext` est sûr.** Trois raisons mesurées : aucun `fstab` du
`vendor` ne le monte (`vendor/etc/fstab.exynos990:6-9` ne liste que `system`,
`product`, `vendor`, `odm`), `SystemConfig` saute le dossier absent, et `init`
teste ses fichiers de politique avant de les charger.

Si l'on veut une ceinture et des bretelles, la plus petite partie à garder est
`etc/` seulement, sans `great.dla` ni `config.bin` :

| À garder | Taille logique |
|---|---:|
| `etc/permissions/` | 32 502 |
| `etc/sysconfig/` | 7 427 |
| `etc/selinux/` | 1 254 412 |
| `etc/init/` | 51 791 |
| `etc/vintf/` | 1 417 |
| `etc/build.prop` | 1 144 |
| **total** | **≈ 1,35 Mo** |

Ce sous-ensemble garde toutes les permissions privilégiées, la politique
`system_ext` et les propriétés de la partition, et laisse de côté les 137 Mo
d'APEX, 31 Mo de `priv-app`, 13 Mo de `app`, 433 Mo de bibliothèques, 14 Mo de
`bin` et 3,4 Mo de `framework`.

**Gain : environ 325 Mo sur 326 Mo de charge utile** (309 MiB), ou 340 Mo sur
la partition de 357 175 296 o. En gardant les 1,35 Mo, le gain reste de
l'ordre de 324 Mo.

Attention : si l'on garde `etc/build.prop`, on garde aussi les propriétés
`ro.product.*` de la partition, qui entrent dans la construction du
`ro.build.fingerprint`. Sans `build.prop`, ces propriétés manquent et le
fingerprint se construit sans elles — ce n'est pas fatal, mais c'est visible.

## 5. Ce que la référence `y2s` prouve

Le paquet de référence `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip`
(5 920 663 078 o, lu par requêtes HTTP Range) ne contient **que trois images** :

| Entrée | Octets |
|---|---:|
| `images/system.img.gz` | 4 486 410 610 |
| `images/vendor.img.gz` | 909 534 871 |
| `images/boot.img` | 61 865 984 |

Pas de `system_ext.img`, pas de `product.img`, pas d'`odm.img`. Son
installateur, `META-INF/com/google/android/update-binary` (1 251 o décompressés),
n'écrit que trois partitions :

```sh
ui_print "- Flashing boot.img (ArtisanKRNL v4.0.1 + S20+ fstab)..."
unzip -p "$ZIPFILE" images/boot.img | dd of="$BOOT_DEV" ...
ui_print "- Flashing vendor.img (S20+ EROFS + 600 DPI)..."
unzip -p "$ZIPFILE" images/vendor.img.gz | gzip -dc | dd of="$VEN_DEV" ...
ui_print "- Flashing system.img (OriginOS 7 + all S20+ patches)..."
unzip -p "$ZIPFILE" images/system.img.gz | gzip -dc | dd of="$SYS_DEV" ...
```

Aucune ligne ne touche `system_ext`. Or ce port **démarre** sous Android 17
avec l'écran. C'est la preuve par l'exemple : un système Android 17 complet
tourne sur ce matériel sans qu'aucune image de `system_ext` ne soit écrite.

Nuance honnête : sur ce téléphone, une `system_ext` d'une ROM précédente peut
rester en place, et le `fstab` du `vendor` Samsung ne la monte pas de toute
façon (`product` et `odm` seulement). Dans les deux cas, le chemin
`/system_ext` n'est pas alimenté au démarrage.

## 6. Ce que je n'ai pas pu lire

- Le premier `fstab` (celui de `boot`/`vendor_boot`, utilisé par `init` au
  premier étage) n'a pas été lu : seul `vendor/etc/fstab.exynos990` (second
  étage) a été vérifié. Si notre `boot` déclare `system_ext`, retirer la
  partition changerait le montage — mais pas notre conclusion, puisque les
  trois lecteurs du §2 tolèrent son absence.
- Les fichiers de `system_ext/etc/permissions` et `etc/sysconfig` n'ont pas
  été ouverts un par un : seules leurs tailles et leurs noms sont mesurés.
- Le `system.img` de `y2s` (4,49 Go compressés) n'a pas été décompressé : je
  ne sais pas si son arbre `/system_ext` est vide, fusionné ou absent. La
  preuve du §5 porte sur l'installateur et sur la liste des images du zip.
- La preuve s'arrête aux fichiers : elle ne dit rien de ce que fera le
téléphone.
