# Peut-on retirer `product` et tout déplacer dans `system` ?

Décision à vérifier : la référence `y2s` n'écrit que `boot`, `vendor` et
`system`, et elle démarre. Donc `product` (371 MiB mesurés) ne serait pas
nécessaire non plus, et la marge deviendrait confortable.

**Réponse : oui, `product` peut sortir.** `SystemConfig` saute un dossier
`product` absent comme il saute `system_ext` (`SystemConfig.java:794-801`),
`init` n'y lit aucun script dans ce système (pas de `product/etc/init`), et un
APEX posé dans `product/apex` peut aller dans `system/apex` : `apexd` balaie
les cinq dossiers de la même façon (`apex_constants.h:28-46`) et le nom de
partition ne sert qu'à une chose, la vérification `vndkVersion`, qui ne
s'applique qu'aux partitions `Vendor`, `Odm` et `Product`. Trois choses sont à
déplacer, pas à perdre : l'APEX GMS (146,5 Mo), les XML de permissions et de
sysconfig (67 Ko), et les applications Google.

## 1. Contenu de `product`, mesuré

Partition du payload : **389 165 319 o** (371,1 MiB). Somme logique des
fichiers : ≈ 526 Mo (l'image EROFS est compressée).

| Dossier | Taille logique | Fichiers |
|---|---:|---:|
| `app/` | 336 224 986 | 16 |
| `apex/` | 146 501 632 | 1 |
| `priv-app/` | 41 793 507 | 16 |
| `lib64/` | 1 152 760 | 1 |
| `etc/` | 253 898 | 46 |
| `overlay/` | 221 201 | 15 |
| `bin/` | 84 952 | 1 |
| `camera/` | 21 019 | 3 |

**Pas de `etc/init/`. Pas de `etc/vintf/`.** `init` ne lit donc rien dans
`product` pour ce système, et `hwservicemanager` non plus.

### 1.1 `apex/`

| Fichier | Octets |
|---|---:|
| `com.google.android.gmssystem.prodvic.apex` | 146 501 632 |

C'est l'APEX GMS, celui dont le Play Store a besoin. Il est à sa place dans
`product/apex`, et c'est le seul.

### 1.2 `app/` et `priv-app/`

`app/` (6 paquets) :

| Paquet | Octets |
|---|---:|
| `WebViewGoogle64` | 252 402 443 |
| `talkback` | 54 591 711 |
| `SwitchAccess` | 17 696 973 |
| `GoogleCalendarSyncAdapter` | 8 803 783 |
| `GoogleLocationHistory` | 2 717 486 |
| `ModuleMetadata` | 12 590 |

`priv-app/` (6 paquets) :

| Paquet | Octets |
|---|---:|
| `GmsCore` | 29 543 426 |
| `AndroidAutoStub` | 4 191 968 |
| `ConfigUpdater` | 3 970 757 |
| `ANGLE_settings` | 2 125 237 |
| `StatementService` | 1 936 872 |
| `GooglePlayServicesUpdater` | 25 247 |

### 1.3 `etc/` : ce qui est lu au démarrage

| Chemin | Octets | Contenu |
|---|---:|---|
| `etc/permissions/` | 38 037 | 5 fichiers |
| `etc/sysconfig/` | 29 448 | 9 fichiers |
| `etc/build.prop` | 3 653 | propriétés `ro.product.product.*` |
| `etc/selinux/` | 687 | 16 fichiers (sans `.cil` de politique) |
| `etc/security/` | 2 906 | 2 fichiers |
| `etc/aconfig/` | 176 | 4 fichiers |
| `etc/default-permissions/` | 4 238 | 1 fichier |

`etc/permissions/` :

| Fichier | Octets |
|---|---:|
| `privapp-permissions-google-product.xml` | 34 499 |
| `product-permissions-mediatek.xml` | 1 832 |
| `com.android.statementservice.xml` | 1 021 |
| `android.software.angle.xml` | 397 |
| `split-permissions-google.xml` | 288 |

`etc/sysconfig/` :

| Fichier | Octets |
|---|---:|
| `preinstalled-packages-platform-overlays.xml` | 12 825 |
| `google.xml` | 6 247 |
| `preinstalled-packages-platform-handheld-product.xml` | 3 480 |
| `initial-package-stopped-states-aosp.xml` | 2 460 |
| `preinstalled-packages-platform-telephony-product.xml` | 1 566 |
| `preinstalled-packages-media-product.xml` | 1 017 |
| `preinstalled-packages-base-product.xml` | 1 046 |
| `allowed_apex_com.google.android.gmssystem.xml` | 642 |
| `cn_feature.xml` | 165 |

Le fichier d'`allowed_apex` est décisif pour la mise à jour de GMS :

```xml
<config>
    <!-- Allow GMS System, a 1P non-mainline module APEX, to install automatic updates from Play using the vendor codepath. -->
    <allowed-vendor-apex package="com.google.android.gmssystem" installerPackage="com.android.vending" />
    <whitelisted-staged-installer package="com.android.vending" isModulesInstaller="true" />
</config>
```

`etc/build.prop` porte `ro.product.product.brand/device/name` (vivo,
`mssi_64_64only_cn_armv82`) et surtout
`ro.product.build.fingerprint=vivo/PD2609/PD2609:17/CP2A.260605.016/260919185055:user/release-keys`.

### 1.4 `overlay/` : 15 entrées, 221 201 o

Des RRO de ressources : `DisplayCutoutEmulationCorner/Double/Hole/Tall/Waterfall`,
`FontNotoSerifSource`, `NavigationBarMode3Button/Gestural`, `NotesRoleEnabled`,
`TransparentNavigationBar`, `WifiSystemResMainlineOverlay`, `WifiSystemResOverlay`,
plus deux APK à la racine : `GmsConfigOverlayCommon.apk` (20 790) et
`TelecomResOverlay.apk` (12 517), et `VivoWifiResOverlay.apk` (16 812).

## 2. Le code : `product` absent, est-ce fatal ?

### 2.1 Permissions : non, même chemin que `system_ext`

`SystemConfig.java:749-767` déclare les permissions de `product` :

```java
749        int productPermissionFlag = ALLOW_FEATURES | ALLOW_LIBS | ALLOW_PERMISSIONS
750                | ALLOW_APP_CONFIGS | ALLOW_PRIVAPP_PERMISSIONS | ALLOW_SIGNATURE_PERMISSIONS
...
753        if (Build.VERSION.DEVICE_INITIAL_SDK_INT <= Build.VERSION_CODES.R) {
754            productPermissionFlag = ALLOW_ALL;
755        }
756        readPermissions(parser, Environment.buildPath(
757                Environment.getProductDirectory(), "etc", "sysconfig"), productPermissionFlag);
758        readPermissions(parser, Environment.buildPath(
759                Environment.getProductDirectory(), "etc", "permissions"), productPermissionFlag);
```

et la fonction appelée est la même que pour `system_ext` :

```java
794    public void readPermissions(final XmlPullParser parser, File libraryDir, int permissionFlag) {
796        if (!libraryDir.exists() || !libraryDir.isDirectory()) {
797            if (permissionFlag == ALLOW_ALL) {
798                Slog.w(TAG, "No directory " + libraryDir + ", skipping");
800            return;
```

Notre vendor est à `DEVICE_INITIAL_SDK_INT = 30`, donc `ALLOW_ALL` et le
message `No directory ... skipping`. **Pas de refus.**

### 2.2 `init` : rien à lire

`product/etc/init` n'existe pas dans ce système (§1). `init` importe les
fichiers `.rc` de `/{system,system_ext,product,vendor,odm}/etc/init` s'ils
existent ; un dossier absent ne fournit aucun script. Aucune ligne de
`/system/etc/init/hw/init.rc` ne cite `product/etc/init` explicitement.

## 3. L'APEX de `product/apex` peut-il aller dans `system/apex` ?

**Oui.** Trois lignes le prouvent.

1. `apexd/apex_constants.h:28-46` — les cinq dossiers, à égalité :

   ```cpp
   28  enum class ApexPartition { System, SystemExt, Product, Vendor, Odm };
   35  static constexpr const char* kApexPackageSystemDir = "/system/apex";
   37  static constexpr const char* kApexPackageProductDir = "/product/apex";
   40  static const std::unordered_map<ApexPartition, std::string>
   42          {ApexPartition::System, kApexPackageSystemDir},
   44          {ApexPartition::Product, kApexPackageProductDir},
   ```

2. `apexd/apex_file_repository.cpp:167-175` — `AddPreInstalledApex` balaie
   chaque dossier de la table : `ScanBuiltInDir(dir, partition)`. Et un dossier
   absent est ignoré (`:68-71`) :

   ```cpp
   68    if (access(dir.c_str(), F_OK) != 0 && errno == ENOENT) {
   69        LOG(WARNING) << dir << " does not exist. Skipping";
   70        return {};
   ```

3. Le nom de fichier ne compte pas : `apexd.cpp:989-997` construit le point de
   montage avec `manifest.name()`, pas avec le nom du fichier. Le suffixe
   `.prodvic` de `com.google.android.gmssystem.prodvic.apex` disparaît donc à
   l'usage : l'APEX se monte en `/apex/com.google.android.gmssystem`.

Ce que la partition change, et c'est une seule chose : `VerifyVndkVersion`
(`apexd.cpp:635-663`) refuse un `vndkVersion` sur un APEX des partitions
`Vendor`, `Odm` ou `Product`. Passer de `Product` à `System` **retire** une
restriction au lieu d'en ajouter une. L'APEX GMS n'a de toute façon pas de
`vndkVersion`.

Attention : l'`allowed_apex` du §1.3 est indexé sur le **nom** du paquet
(`package="com.google.android.gmssystem"`), pas sur la partition. Il faut donc
le garder, même après le déplacement de l'APEX, sinon le Play Store ne pourra
plus mettre GMS à jour.

## 4. Verdict et liste des déplacements

**Retirer `product` est possible.** Ce qu'il faut déplacer, exactement :

| Source dans `product` | Destination | Taille | Pourquoi |
|---|---|---:|---|
| `apex/com.google.android.gmssystem.prodvic.apex` | `system/apex/` | 146 501 632 | Play Store ne démarre pas sans GMS |
| `etc/permissions/privapp-permissions-google-product.xml` | `system/etc/permissions/` | 34 499 | permissions privilégiées de GmsCore, ConfigUpdater, StatementService |
| `etc/permissions/split-permissions-google.xml` | `system/etc/permissions/` | 288 | permissions fractionnées Google |
| `etc/sysconfig/allowed_apex_com.google.android.gmssystem.xml` | `system/etc/sysconfig/` | 642 | autorise Play à mettre GMS à jour |
| `etc/sysconfig/google.xml` | `system/etc/sysconfig/` | 6 247 | configuration GMS/GSF |
| `etc/sysconfig/preinstalled-packages-*.xml` (5) | `system/etc/sysconfig/` | 19 934 | paquets préinstallés de `product` |
| `priv-app/GmsCore` | `system/priv-app/` | 29 543 426 | Play Services |
| `priv-app/ConfigUpdater`, `StatementService`, `GooglePlayServicesUpdater`, `ANGLE_settings` | `system/priv-app/` | 8 058 113 | compagnons de GMS |
| `app/WebViewGoogle64` | `system/app/` | 252 402 443 | WebView Google (ou garder celui de `system`) |
| `app/GoogleCalendarSyncAdapter`, `GoogleLocationHistory`, `ModuleMetadata` | `system/app/` | 11 533 859 | synchronisation Google |
| `overlay/*.apk` (3) | à décider | 50 119 | ressources ; ne bloquent rien |

**Rien d'obligatoire au démarrage.** Ce qui disparaît sans déplacement :
`talkback` (54,6 Mo), `SwitchAccess` (17,7 Mo), `AndroidAutoStub` (4,2 Mo), les
12 RRO de découpe d'écran et de barre de navigation, `camera/` (21 019),
`bin/` (84 952), `lib64/` (1 152 760), `product-permissions-mediatek.xml`
(1 832), et `product/etc/build.prop` — ce dernier porte
`ro.product.build.fingerprint` de vivo, qui n'est de toute façon pas le
fingerprint final de notre port.

**Ce qu'on perd, et qu'il faut savoir :**

- `ro.product.product.*` et `ro.product.build.fingerprint` : le fingerprint se
  construira sans la contribution de `product`. Visible dans
  `getprop ro.build.fingerprint`, sans effet sur le démarrage.
- `talkback`, `SwitchAccess`, `AndroidAutoStub` : accessibilité et Android Auto.
  À réinjecter depuis le zip GApps si on en veut.
- Les RRO de découpe d'écran : l'écran garde la découpe par défaut.
- Le `product-permissions-mediatek.xml` : permissions MediaTek de `product`,
  inutiles sur un Exynos.

**Gain : 371 MiB** (389 165 319 o de charge utile). Avec `system_ext` en plus,
c'est **682 MiB** de gagnés, pour un déplacement réel de 146,5 Mo d'APEX et de
quelques centaines de Ko de XML.

## 5. Ce que notre script GApps écrit déjà dans `product`

`hw/gapps/gapps-inject.sh` écrit dans un arbre `product` par défaut
(`--tree work/vivo/root/product`), et son `packages.tsv` liste 24 modules. Les
trois « requis » pour un Play Store qui marche :

| Module | Paquet | Taille annoncée | Destination actuelle |
|---|---|---:|---|
| `apex:com.google.android.gmssystem.prodvic.apex` | `com.google.android.gms` | 139,7 MiB | `product/apex` |
| `Phonesky` | `com.android.vending` | 102,0 MiB | `product/priv-app` |
| `GoogleServicesFramework` | `com.google.android.gsf` | 1,1 MiB | `product/priv-app` |

Si `product` disparaît, ces trois-là doivent aller dans `system` : le script a
déjà une option `--partition`, mais elle n'accepte que `product` et
`system_ext` (`gapps-inject.sh:116`). Il faudra lui apprendre `system`.

## 6. Ce que je n'ai pas pu lire

- La conclusion s'appuie sur le code, sur la mesure de la partition et sur la
  référence ; rien n'est observé sur un téléphone dans ce chantier.
- L'`overlay/` de `product` n'a pas de destination vérifiée dans `system` :
  je n'ai pas lu la liste des dossiers d'overlays que `PackageManager` balaie.
- Les fichiers de `product/etc/permissions` et `etc/sysconfig` n'ont pas été
  ouverts un par un : noms et tailles seulement (seul l'`allowed_apex` a été
  lu en entier).
- Le `system.img` de `y2s` n'a pas été décompressé : je ne sais pas si son
  arbre porte un `/product` vide ou absent, ni s'il a fusionné le contenu.
- Le contenu de `product/lib64/` et `product/bin/` (un fichier chacun) n'a pas
  été nommé.
