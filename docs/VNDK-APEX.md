# Les APEX du VNDK : le fichier, sa place, sa liaison

Le `vendor` d'usine du `x1s` déclare `<vendor-ndk><version>30</version></vendor-ndk>`
dans `vendor/etc/vintf/manifest.xml`, et son `/default.prop` porte
`ro.vndk.version=30`. Ses 48 HAL sont bâties contre le VNDK 30. Sans
`com.android.vndk.v30`, aucune ne se lie, et l'écran même dépend du
compositeur du `vendor`.

## 0. La conclusion, en trois lignes

1. **Il faut** `com.android.vndk.v30.apex` dans `/system/apex`, nom exact, et
   un manifeste **sans** champ `vndkVersion` : mesuré, le fichier de la
   référence ne l'a pas (§7), et `ro.vndk.version=30` est déjà en place.
2. **On a** le fichier, identifié : 114 761 728 o, sha256
   `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b`,
   manifeste `com.android.vndk.v30` version 1, signé par un certificat
   « Android » auto-signé.
3. **Donc oui, c'est faisable**, à une condition : le build le télécharge
   lui-même avec l'empreinte épinglée et s'arrête si elle ne correspond pas
   (§9). Aucun binaire n'entre dans le dépôt.

**Conclusion ferme (§12.4) : l'APEX posé dans `/system/apex` avant l'emballage
suffit, parce que `apexd` monte toujours avant que `linkerconfig` ne génère son
fichier, et parce que rien d'autre — ni le `linker.config.pb` de vivo, ni un
`ld.config` absent — ne peut éteindre le namespace `vndk`.**

## 1. `base-v1.0.0` : mesuré, pas de VNDK

Asset `OriginOS7-base-x1s.zip` de la release `base-v1.0.0`, 938 658 219 o.
Répertoire central lu : 9 entrées, pas une de plus.

| Entrée | Octets |
|---|---|
| `boot.img` | 67 108 864 |
| `dtbo.img` | 8 388 608 |
| `vendor.img` | 1 072 431 104 |
| `odm.img` | 540 672 |
| `check-base.sh` / `images.sha256` / `FLASH-INFO.txt` | 2 138 / 340 / 998 |
| `META-INF/com/google/android/update-binary` / `updater-script` | 7 523 / 412 |

Pas de `system.img`, pas de `super.img`, pas un `*.apex`. `FLASH-INFO.txt` :
« This zip writes FOUR partitions and nothing else ». `images.sha256` redonne
`vendor.img` `1c08aef3b437…48c321a2` et `odm.img` `3036ebe2d526…3c8fdad`.

## 2. `vendor.img` et `odm.img` du `x1s` d'origine

- `odm.img` : contenu entier listé, `etc/` seulement (`NOTICE.xml.gz`,
  `build.prop`, `fs_config_dirs`, `fs_config_files`, `group`, `passwd`,
  `selinux/`). Aucun APEX, aucun `apex/`.
- `vendor.img` : lus seulement `/etc/vintf`, `/etc/selinux`, `/build.prop`,
  `/default.prop`. L'image n'a pas été conservée, donc l'absence de
  `vendor/apex/` n'est pas prouvée.

## 3. Le système vivo n'en a aucun

Ses 36 APEX de `/system/apex` sont `adbd`, `adservices`, `apex.cts.shim`,
`appsearch`, `art`, `bt`, `configinfrastructure`, `conscrypt`, `crashrecovery`,
`devicelock`, `extservices`, `healthfitness`, `i18n`, `ipsec`, `media`,
`media.swcodec`, `mediaprovider`, `neuralnetworks`, `npumanager`,
`ondevicepersonalization`, `os.statsd`, `permission`, `profiling`, `resolv`,
`rkpd`, `runtime`, `scheduling`, `sdkext`, `telephonycore`, `tethering`,
`tzdata`, `uprobestats`, `uwb`, `virt`, `webapp`, `wifi`. Aucun `vndk`.

## 4. Un APEX préinstallé est-il acceptable ? Oui

Oui, et sans magasin de clés. La clé de confiance d'un APEX préinstallé est
celle qu'il porte lui-même :

- `apex_file_repository.cpp:456-474` (`GetPublicKey`) : si le nom est connu, il
  rend `return it->second.GetBundledPublicKey();` ; sinon
  `No preinstalled apex found for package`.
- `apex_file_repository.cpp:144-156` : le magasin est construit en scannant les
  partitions ; seul un même nom avec deux clés différentes est fatal —
  `LOG(FATAL) << "Public key of apex package " … "has unexpectedly changed"`.
- `apexd.cpp:443-445` : « for APEXes in immutable partitions, we don't need to
  mount them on dm-verity … However, note that we don't skip verification to
  ensure that APEXes are correctly signed. » Seul le montage dm-verity est
  sauté.

Les deux conditions restantes sont dans le fichier : le nom, que
`apexd.cpp:178-181` construit en `"com.android.vndk.v" + ro.vndk.version`, et
l'absence de `vndkVersion` sur une partition qui n'est ni `Vendor`, ni `Odm`,
ni `Product` (`VerifyVndkVersion`, `apexd.cpp:635-663`).

Le système vivo ne range pas ces clés ailleurs : `/system/etc/security` =
`cacerts`, `cotacerts.zip`, `fsverity`, `otacerts.zip` ; `/system/etc/apexd` =
`empty_erofs.img` seul. Rien ne manque, le mécanisme n'en a pas besoin.

## 5. Ce que ça coûte sans le VNDK

Sans `com.android.vndk.v30`, les 48 HAL du `vendor` ne se lient pas. Ce qui
suit vient du manifeste du `vendor` et de la règle du VNDK, pas d'un appareil.

**Ne fonctionnera pas :**

| Pièce du `vendor` | Ce qui tombe |
|---|---|
| `android.hardware.graphics.composer@2.3` | pas de compositeur → SurfaceFlinger n'a pas d'écran à piloter, rien ne s'affiche |
| `android.hardware.audio@6.0` (+ effets) | pas de son, pas de micro |
| `camera.provider@2.6`, `camera.device@*` | pas de caméra |
| capteurs (`sensors@*`, `vendor.samsung.hardware.sensors`) | pas de rotation, pas de luminosité auto, pas de podomètre |
| `wifi`, `bluetooth`, `gnss` | pas de réseau sans fil, pas de position |
| radio, `telephony` (`vendor.samsung.hardware.radio*`) | pas de réseau mobile, pas d'IMEI |
| `keymaster@4.0`, `gatekeeper` | pas de trousseau de clés, pas de verrouillage d'écran |
| `vibrator`, `lights`, `thermal`, `memtrack`, `power` | pas de retour haptique, pas de rétroéclairage, pas de gestion thermique |
| `gralloc` / `allocator` | pas d'allocation graphique, même en logiciel |

**Peut fonctionner quand même :** le noyau, `init` premier et second étage, le
montage des partitions, SELinux (la politique compile avec
`mapping/30.0.cil`, 1 534 334 o), `apexd`, les APEX côté système, `adbd` par
USB, `logcat`, un shell, `fastboot` et le recovery. `zygote` et
`system_server` démarrent, mais leurs services tombent un par un.

## 6. Les cinq APEX de la référence

Mesurés dans `system.img` de la référence `y2s` (7 585 669 120 o, ext4),
extraits par `debugfs`, puis effacés.

| Fichier | Octets | SHA256 |
|---|---|---|
| `com.android.vndk.v30.apex` | 114 761 728 | `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b` |
| `com.android.vndk.v31.apex` | 41 906 176 | `ce99aef450485c9a4e92594a0d69790654879e06388857cb67e78cc286794635` |
| `com.android.vndk.v32.apex` | 42 008 576 | `dbe99c82afaecd4610c2fe731f27685a2d1bb19d74ed7970b9987eeddae0dec1` |
| `com.android.vndk.v33.apex` | 47 661 056 | `31ff4ae851793037f5f81bb253b3e6caf450fa68bd2395c95b4b41278ab7e455` |
| `com.android.vndk.v34.apex` | 42 319 872 | `dcfbe3a942dd63d6d98855936dcee4dbe4e89e8bb6801ea951526071aea94df6` |

**Seul `v30` sert à ce `vendor`.** `apexd.cpp:178-181` ne demande que
`"com.android.vndk.v" + ro.vndk.version`, et le vendor déclare 30.

## 7. Le manifeste du v30 : pas de `vndkVersion`

`apex_manifest.pb` fait 24 octets, tout compris :

```
0a 14 63 6f 6d 2e 61 6e 64 72 6f 69 64 2e 76 6e 64 6b 2e 76 33 30 10 01
```

Décodé : champ 1 (string, 20 o) = `com.android.vndk.v30`, champ 2 (varint) = `1`.
**Aucun autre champ : `vndkVersion` est absent.**

## 8. Signature : ce qu'on sait, ce qu'on ne sait pas

- Signature v1 : `META-INF/CERT.RSA` (2 373 o), `CERT.SF` (779 o),
  `MANIFEST.MF` (644 o).
- Certificat auto-signé, sujet et émetteur :
  `C=US, ST=California, L=Mountain View, O=Android, OU=Android, CN=com.android.vndk, emailAddress=android@android.com`.
- Clé embarquée `apex_pubkey` : 1 032 o, sha256
  `19d2131d80d4238098af9969233ab821199f0cfd059d817bc01c028ddf03e2f1`.

Un préinstallé est vérifié contre sa propre clé (§4) : rien à faire. **Je ne
peux pas conclure** que c'est exactement la clé AOSP : aucune comparaison à
une clé publiée, et la signature v2/v3 de l'archive n'a pas été vérifiée.

## 9. Import : le fichier, sa place, la commande

### 9.1 Où le build le pose

`system/apex/com.android.vndk.v30.apex` dans l'arbre système, ou
`/system/apex/com.android.vndk.v30.apex` dans `system.img`. Rien d'autre : pas
de `.sha256` à côté, pas de configuration VINTF. Place dans `super` :
114 761 728 o.

### 9.2 Contrôles avant de le poser

1. taille exactement 114 761 728 o ;
2. sha256 exactement `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b` ;
3. manifeste : `com.android.vndk.v30`, version 1, **aucun** `vndkVersion` ;
4. marge libre de `super` supérieure à 114 761 728 o (`lpdump`).

### 9.3 Récupération au moment du build, sans binaire dans le dépôt

```
sh hw/vndk/fetch.sh out/
```

Le script enchaîne, et rien d'autre :

```sh
set -eu
ZIP=https://pixeldrain.com/api/file/Ue82KWZf
DATA=971401169            # premier octet de images/system.img.gz
CSIZE=4486410610
SHA=af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b
OUT=${1:-out}

python3 hw/vndk/pdl.py "$OUT/system.img.gz" "$ZIP" "$DATA" "$CSIZE"
gzip -dc "$OUT/system.img.gz" > "$OUT/system.img"
debugfs -R "dump /system/apex/com.android.vndk.v30.apex $OUT/com.android.vndk.v30.apex" \
        "$OUT/system.img"
echo "$SHA  $OUT/com.android.vndk.v30.apex" | sha256sum -c - || {
    echo "REFUSED: vndk v30 does not match the pinned sha256" >&2; exit 1; }
```

`pdl.py` télécharge par tranches de 4 Mio, 8 connexions, fichier sparse, état
des tranches finies pour reprendre. `fetch.sh` efface les deux images à la
sortie et rend 1 si l'empreinte ne correspond pas.

### 9.4 Ce que ça coûte, mesuré

| Étape | Durée |
|---|---|
| 632 Mio à 33 Mio/s, puis HTTP 403 (trop de connexions) | 20 s |
| le reste, 8 à 32 connexions, ~2,5 Mio/s | 1 640 s |
| total, 4 486 410 610 o, 0 tranche manquante | **1 660 s** |
| `gzip -dc` vers 7 585 669 120 o | 63 s |
| `debugfs` sur les cinq APEX | < 1 s |

Les quatre minutes annoncées ne sont pas atteintes : le serveur limite après
un pic. Compter une demi-heure.

## 10. Liaison après montage : ce que le v30 fournit, et qui le cherche où

### 10.1 Ce que le `v30` contient, mesuré

Payload `apex_payload.img` : 114 651 136 o, ext4. Monté par `apexd` sur
`/apex/com.android.vndk.v30/`. Contenu :

- `/lib64` : **286** bibliothèques `.so` ; `/lib` : **286** aussi (32 bits).
  Elles apparaissent à `/apex/com.android.vndk.v30/lib64/<nom>.so` et
  `/apex/com.android.vndk.v30/lib/<nom>.so`.
- `/etc/` : cinq listes.

| Liste | Octets | Entrées |
|---|---|---|
| `llndk.libraries.30.txt` | 335 | **22** |
| `vndkcore.libraries.30.txt` | 8 124 | **254** |
| `vndkprivate.libraries.30.txt` | 65 | **5** |
| `vndksp.libraries.30.txt` | 854 | **36** |
| `vndkproduct.libraries.30.txt` | 0 | 0 |

Les 36 de `vndk-sp` : `android.hardware.common-V1-ndk_platform.so`,
`android.hardware.graphics.common-V1-ndk_platform.so`,
`android.hardware.graphics.common@1.0`, `@1.1`, `@1.2`,
`android.hardware.graphics.mapper@2.0`, `@2.1`, `@3.0`, `@4.0`,
`android.hardware.renderscript@1.0`, `android.hidl.memory.token@1.0`,
`android.hidl.memory@1.0-impl`, `android.hidl.memory@1.0`,
`android.hidl.safe_union@1.0`, `libRSCpuRef`, `libRSDriver`, `libRS_internal`,
`libbacktrace`, `libbase`, `libbcinfo`, `libblas`, `libc++`, `libcompiler_rt`,
`libcutils`, `libgralloctypes`, `libhardware`, `libhidlbase`, `libhidlmemory`,
`libion`, `libjsoncpp`, `liblzma`, `libprocessgroup`, `libunwindstack`,
`libutils`, `libutilscallstack`, `libz` (tous en `.so`).

Les 22 de `llndk` : `libEGL`, `libGLESv1_CM`, `libGLESv2`, `libGLESv3`,
`libRS`, `libandroid_net`, `libbinder_ndk`, `libc`, `libcgrouprc`,
`libclang_rt.asan-aarch64-android`, `libclang_rt.asan-arm-android`, `libdl`,
`libft2`, `liblog`, `libm`, `libmediandk`, `libnativewindow`,
`libneuralnetworks`, `libselinux`, `libsync`, `libvndksupport`, `libvulkan`.

Tailles des bibliothèques que tu cites, lues dans `/lib64` :
`libui.so` 289 200 o, `libcutils.so` 70 344 o, `libbase.so` 254 048 o,
`libutils.so` 122 920 o, `libbinder.so` 551 736 o.

`libui.so` **n'est pas** dans le VNDK : il est dans `vndkcore` (254 noms) et
apparaît donc à `/apex/com.android.vndk.v30/lib64/libui.so`, cherché via le
namespace `vndk`. `libcutils.so` est à la fois dans `vndk-sp` et dans `lib64`.
`libc.so`, `liblog.so`, `libbinder_ndk.so` sont LLNDK : ce sont des liens vers
le système, pas des fichiers du payload.

### 10.2 La condition de liaison, et les lignes

Le seul endroit qui décide est le fichier de configuration du linker, produit
au démarrage par `linkerconfig`. Trois faits, trois lignes :

1. **Un VNDK existe-t-il sur l'appareil ?** `system/linkerconfig/contents/context/context.cc:87`,
   `IsVndkAvailable()` :

   ```cpp
   for (auto& apex : GetApexModules()) {
     if (StartsWith(apex.name, "com.android.vndk.")) {
       return true;
     }
   }
   return false;
   ```

   Il suffit qu'un APEX nommé `com.android.vndk.*` soit dans la liste des APEX
   montés. C'est notre cas dès que le fichier est dans `/system/apex`.

2. **La partition a-t-elle une version VNDK ?** `context.cc:113`,
   `IsSectionVndkEnabled()` : `IsVndkAvailable()`, puis
   `IsVendorVndkVersionDefined()` pour la section `vendor`. Ce dernier lit
   `ro.vndk.version`, que le `vendor` du `x1s` pose à `30` dans
   `/default.prop`.

3. **Le chemin est alors ajouté** — `system/linkerconfig/contents/namespace/vndk.cc:82` :

   ```cpp
   // 2. VNDK APEX
   ns.AddSearchPath("/apex/com.android.vndk.v" + vndk_version + "/${LIB}");
   ```

   C'est exactement `/apex/com.android.vndk.v30/lib64` pour un processus 64 bits.
   LLNDK est branché juste après, `contents/common/system_links.cc:64-74`,
   `AddLlndkLibraries` → `AddRequires(LLNDK_LIBRARIES_VENDOR)`, liste lue dans
   `/apex/com.android.vndk.v30/etc/llndk.libraries.30.txt`.

Côté binaire, le linker choisit son fichier de configuration dans cet ordre
(`bionic/linker/linker.cpp:3589-3620`) : config propre à l'APEX, puis
`/system/etc/ld.config.<arch>.txt`, puis **`/linkerconfig/ld.config.txt`**
(`kLdGeneratedConfigFilePath`), puis `get_ld_config_file_vndk_path()`
(`:3546-3557`), qui insère la version VNDK dans le nom —
`/system/etc/ld.config.30.txt` —, et enfin `/system/etc/ld.config.txt`.

### 10.3 Ce que le système vivo a, mesuré

- `/system/etc` ne contient **aucun** fichier `ld.config*` : ni `ld.config.txt`,
  ni `ld.config.30.txt`, ni `ld.config.arm64.txt`.
- `/linkerconfig` existe mais est **vide** dans l'image : c'est le point de
  montage rempli au démarrage par `linkerconfig`.
- `/system/etc/linker.config.pb` existe : 1 610 o. C'est l'entrée de
  `linkerconfig` pour la plateforme (décodé au §11).
- `/system/lib64` ne contient **aucun** dossier `vndk-30`, `vndk-sp-30` ni
  `vndk`, et aucun `lib64/vndk*`.
- `ro.vndk.version` dans `system/build.prop` : **non lu**. Le fichier est en
  disposition EROFS compressée que notre lecteur ne décompresse pas. La
  propriété est de toute façon fournie par le `vendor`
  (`vendor/default.prop`, `ro.vndk.version=30`).

Conclusion pour la liaison : le linker de ce système n'utilisera pas
`/system/etc/ld.config.30.txt`, qui n'existe pas ; il utilisera le fichier
généré `/linkerconfig/ld.config.txt`, et ce fichier n'aura le chemin
`/apex/com.android.vndk.v30/lib64` que si `IsVndkAvailable()` est vrai au
moment où `linkerconfig` tourne, c'est-à-dire si l'APEX est déjà monté.

### 10.4 Conclusion en une phrase

Avec `com.android.vndk.v30.apex` posé dans `/system/apex`, **oui, les HAL du
vendor se lient** : le VNDK est trouvé par la seule présence de l'APEX, le
chemin est ajouté par `linkerconfig` (`vndk.cc:82`), et le `ro.vndk.version=30`
du vendor suffit. Ce qui pourrait encore manquer n'est ni une autre version, ni
un `ld.config` absent, ni une matrice : c'est que `linkerconfig` du système
vivo sache encore traiter un VNDK (le code AOSP `main` le fait, la branche
exacte de vivo n'a pas été lue), et que l'APEX soit présent **avant** que
`linkerconfig` ne génère son fichier, c'est-à-dire dans l'image, pas ajouté
après le démarrage.

## 11. Le `linker.config.pb` de vivo, décodé

Fichier lu dans `system.img` : 1 610 o, sha256
`697dec5f23ac06f522f896c1d8abaf46793bb4d93592a6dc14a9b928bbfab4dc`.
Le format est donné par `platform/build/soong/linkerconfig/proto/linker_config.proto` :

```proto
message LinkerConfig {
  repeated string permittedPaths = 1;   // chemins permis en plus
  bool visible = 2;                     // force le namespace de l'APEX visible
  repeated string provideLibs = 3;      // bibliothèques fournies
  repeated string requireLibs = 4;      // bibliothèques demandées
}
```

Décodage, champ par champ, sur les 1 610 octets :

| Champ | Présent | Contenu |
|---|---|---|
| 1 `permittedPaths` | **non** | — |
| 2 `visible` | **non** | — |
| 3 `provideLibs` | oui | **61** entrées : 41 `.so` et 20 `.so.hbtf` |
| 4 `requireLibs` | oui | **23** entrées, toutes `.so` |

Aucun autre champ, aucune imbrication. Les 20 `.hbtf` de `provideLibs` sont des
profils (`libui.so.hbtf`, `libgui.so.hbtf`, `libbase.so.hbtf`, …). Les 23 de
`requireLibs` sont celles que la plateforme attend des APEX :
`libandroidicu`, `libdexfile`, `libdexfiled`, `libicu`, `libjdwp`,
`libnativebridge`, `libnativehelper`, `libnativeloader`, `libsigchain`,
`libicui18n`, `libicuuc`, `libnetd_resolv`, `libnetd_updatable`, `libstatspull`,
`libstatssocket`, `libadb_pairing_auth`, `libadb_pairing_connection`,
`libadb_pairing_server`, `libcom.android.media.swcodec.apexcodecs`,
`libcom.android.npumanager`, `libavf`,
`libcom.android.tethering.connectivity_native`, `libneuralnetworks` (tous `.so`).

### 11.1 Qui lit ce fichier, et ce qu'il en fait

- `system/linkerconfig/main.cc:230-236` : `system_config_path = args.root +
  "/system/etc/linker.config.pb"`, `ParseLinkerConfig(...)`, puis
  `ctx.SetSystemConfig(*system_config)`. Rien d'autre.
- `modules/basecontext.cc:69-77`, `SetSystemConfig` : remplit seulement
  `system_provide_libs_` (`config.providelibs()`) et `system_require_libs_`
  (`config.requirelibs()`).
- Ces deux listes servent à `AddProvides`/`AddRequires` sur les namespaces de la
  plateforme : `contents/namespace/system.cc:39-40` et
  `contents/namespace/systemdefault.cc:111-112`. C'est la liste des
  bibliothèques que le namespace `system` déclare fournir ou attendre, pour que
  le linker sache quel stub prendre.
- `permittedPaths` n'est lu que pour les APEX : `modules/apex.cc:170-171`
  (`linker_config->permittedpaths()`), jamais pour le fichier système.

### 11.2 Peut-il empêcher le namespace `vndk` de s'activer ? Non

Non, et c'est mécanique. Le fichier ne touche que les attributs de
bibliothèques des namespaces `system` et `systemdefault`. Il ne peut pas :

- éteindre le VNDK : `IsVndkAvailable()` (`context.cc:87`) et
  `IsSectionVndkEnabled()` (`context.cc:113`) ne lisent ni le fichier, ni
  `SetSystemConfig` ; ils ne regardent que la liste des APEX et
  `ro.vndk.version` ;
- retirer le chemin du VNDK : `vndk.cc:82` l'ajoute dès que la section est
  VNDK-active, sans consulter la configuration ;
- retirer un chemin permis : `permittedPaths` est absent du fichier, et ce
  champ n'ajoute des chemins qu'aux APEX.

Sa portée est donc étroite : il décrit ce que la plateforme fournit (61) et ce
qu'elle attend des APEX (23). Au pire, une entrée fausse rend un stub invisible
et une bibliothèque ne se trouve pas ; au pire seulement, et pas pour le
`vndk`.

## 12. L'ordre de montage : `apexd` avant `linkerconfig`

Lu dans `system/core/rootdir/init.rc` (AOSP `main`, 1 340 lignes) :

| Ligne | Contenu |
|---|---|
| `init.rc:65-68` | écrit un `ld.config.txt` **vide** dans `/linkerconfig/bootstrap` et `/linkerconfig/default` |
| `init.rc:71` | `mount none /linkerconfig/bootstrap /linkerconfig bind rec` |
| `init.rc:81` | `exec_start apexd-bootstrap` |
| `init.rc:82` | `perform_apex_config --bootstrap` |
| `init.rc:732-733` | `on post-fs-data` : `setprop apexd.status ""` puis `restart apexd` (tous les APEX) |
| `init.rc:998-999` | `wait_for_prop apexd.status activated` puis `perform_apex_config` |

`perform_apex_config` appelle `do_perform_apex_config`
(`system/core/init/builtins.cpp:1235-1262`), qui appelle
`do_update_linker_config` → `GenerateLinkerConfiguration()`
(`builtins.cpp:1180-1198`) et lance :

```cpp
const char* linkerconfig_binary = "/apex/com.android.runtime/bin/linkerconfig";
const char* arguments[] = {linkerconfig_binary, "--target", "/linkerconfig"};
```

`linkerconfig` vit donc lui-même dans un APEX : il ne peut pas tourner avant
qu'`apexd-bootstrap` n'ait monté `/apex`. L'ordre est **monter, puis générer**,
et il est répété deux fois : une passe bootstrap juste après le montage des
APEX critiques, une passe complète après `apexd.status=activated`.

### 12.1 Ce que `linkerconfig` voit à la seconde passe

`main.cc:214-221`, `ScanActiveApexes(args.root)` lit `/apex/apex-info-list.xml`,
publié par `apexd`. Seuls les APEX qui ont `has_bin` ou `has_lib` entrent dans
la liste (`main.cc:219`). Notre `v30` a des `.so` dans `/lib64` : il entre.

### 12.2 Un ordre défavorable peut-il laisser les HAL sans chemin ?

Pas par l'ordre : la génération vient toujours après le montage. Le seul cas
où les HAL restent sans chemin est un **échec de montage**, pas un ordre :
APEX absent, nom faux, signature refusée par `apexd`, ou `v30` posé après le
démarrage (dans `/data`, pas dans l'image). Dans ces cas `IsVndkAvailable()`
reste faux, et c'est le montage qui a manqué, pas la génération.

### 12.3 Le `linker.config.pb` ne change rien à cet ordre

Il est lu par `linkerconfig` (`main.cc:230`), donc après le montage, et il ne
parle que des listes de bibliothèques. Il ne peut ni avancer, ni retarder, ni
empêcher le montage.

### 12.4 Conclusion ferme

**L'APEX posé dans `/system/apex` avant l'emballage suffit, et voici pourquoi :**

1. `apexd` monte les APEX préinstallés avant toute génération — `init.rc:81`
   `exec_start apexd-bootstrap`, puis `init.rc:82` `perform_apex_config`, et
   `builtins.cpp:1181` montre que `linkerconfig` est lui-même dans
   `/apex/com.android.runtime` ;
2. la présence d'un APEX `com.android.vndk.*` suffit à activer le VNDK —
   `context.cc:87` (`StartsWith(apex.name, "com.android.vndk.")`) ;
3. le chemin est alors écrit dans le fichier généré — `vndk.cc:82`
   `ns.AddSearchPath("/apex/com.android.vndk.v" + vndk_version + "/${LIB}")` ;
   et le `linker.config.pb` de vivo (61 fournies, 23 attendues, aucun
   `permittedPaths`) ne touche qu'aux namespaces `system`, jamais au `vndk`.

## 13. La limite honnête

Rien de tout ceci n'a été chargé par un téléphone. Le fichier est mesuré, son
manifeste est lu, sa clé est lue ; ce que `apexd` et `linkerconfig` en feront
sur un appareil n'est pas mesuré. Les lignes du code citées viennent d'AOSP
`main`, pas de la branche exacte du système vivo : ni son `init.rc`, ni son
`linkerconfig` n'ont été lus. Le `linker.config.pb` de vivo, lui, a bien été
lu (1 610 o, décodé au §11) — c'est le seul fichier de cette chaîne que j'aie
sous les yeux. Les 48 HAL n'ont pas été vérifiées une à une, et l'ordre
`init.rc` cité est celui d'AOSP, pas celui, peut-être modifié, de vivo.
