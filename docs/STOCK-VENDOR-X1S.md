# La recette : `vendor` d'usine du `x1s` + système vivo

Question : avec le `vendor` d'usine du `x1s` (`G981BXXSNHYB1`) et le système vivo
`PD2609`, `init` d'Android 17 peut-il lire la politique SELinux, et quels
fichiers du système doivent changer ?

Réponse : **oui, et le vrai fichier existe.** Le `system.img` de la référence
`y2s` — lu ici en entier — contient
`/system/etc/selinux/mapping/30.0.cil` (123 876 o) et son
`30.0.compat.cil` (2 759 o). Ces deux fichiers compilent contre la politique
**vivo** et donnent une politique plus complète que le contournement du tour
précédent. Le second fichier manquant, `compatibility_matrix.4.xml`, **n'existe
pas non plus dans la référence**, qui démarre pourtant : il ne bloque pas le
démarrage.

## 1. Le système vivo `PD2609` : ce qui existe, ce qui manque

Lu sur `system.img` de l'OTA vivo `17.0.14.9.W10.V000L1` (9 803 005 952 o).

### 1.1 `/system/etc/selinux/mapping/` — 13 fichiers, **sans `30.0.cil`**

| Fichier | Octets |
|---|---|
| `202404.cil` | 167 343 |
| `202404.compat.cil` | 572 |
| `202504.cil` | 170 261 |
| `202504.compat.cil` | 1 742 |
| `202604.cil` | 234 191 |
| `31.0.cil` | 142 585 |
| `31.0.compat.cil` | 347 |
| `32.0.cil` | 142 693 |
| `32.0.compat.cil` | 347 |
| `33.0.cil` | 150 573 |
| `33.0.compat.cil` | 1 090 |
| `34.0.cil` | 156 924 |
| `34.0.compat.cil` | 1 317 |

**Absents : `29.0.cil`, `30.0.cil`, `30.0.compat.cil`.** Le plus ancien mappage
par version est `31.0` (Android 12).

Contrôle du lecteur : `/system/etc/selinux/plat_sepolicy.cil` fait 3 306 141 o,
sha256 `6192f5c5d84fda70…4dcbd`, même valeur que la mesure sur l'image complète.

### 1.2 `/system/etc/vintf/` — 7 entrées, **sans `compatibility_matrix.4.xml`**

| Fichier | Octets |
|---|---|
| `compatibility_matrix.7.xml` | 103 664 |
| `compatibility_matrix.8.xml` | 100 167 |
| `compatibility_matrix.202404.xml` | 59 657 |
| `compatibility_matrix.202504.xml` | 60 859 |
| `compatibility_matrix.202604.xml` | 23 115 |
| `compatibility_matrix.device.xml` | 58 511 |
| `manifest.xml` | 2 718 |
| `manifest/` | dossier |

**Absents : `.4.xml`, `.5.xml`, `.6.xml`.**

### 1.3 `/system/apex` — 36 APEX, **aucun `com.android.vndk.*`**

`adbd`, `adservices`, `apex.cts.shim`, `appsearch`, `art`, `bt`,
`configinfrastructure`, `conscrypt`, `crashrecovery`, `devicelock`,
`extservices`, `healthfitness`, `i18n`, `ipsec`, `media`, `media.swcodec`,
`mediaprovider`, `neuralnetworks`, `npumanager`, `ondevicepersonalization`,
`os.statsd`, `permission`, `profiling`, `resolv`, `rkpd`, `runtime`,
`scheduling`, `sdkext`, `telephonycore`, `tethering`, `tzdata`, `uprobestats`,
`uwb`, `virt`, `webapp`, `wifi`.

## 2. Le `vendor` et l'`odm` d'usine du `x1s`

Source : `OriginOS7-base-x1s.zip`, release `base-v1.0.0` (938 658 219 o),
images en clair :

- `vendor.img` : 1 072 431 104 o, sha256 `1c08aef3b437…48c321a2`
- `odm.img` : 540 672 o, sha256 `3036ebe2d526…3c8fdad`

### 2.1 `vendor/etc/vintf` — identique à la référence, au bit près

| Fichier | Octets | SHA256 | Identique à `y2s` |
|---|---|---|---|
| `manifest.xml` | 17 795 | `73e17976374463e007219e36d98c1e8466abdf8f746aecf39f977bff61a425bb` | **oui** |
| `compatibility_matrix.xml` | 3 423 | `7c32e35722958fb94e7962121b9572fbcad8ec35db1f296a5f2b099e67098d59` | **oui** |

Contenu : `<manifest version="2.0" type="device" target-level="4">`, 48 `<hal>`
(84 avec les 35 fragments), `<sepolicy><version>30.0</version>` ; matrice
`version="2.0" type="device"`, 12 HAL toutes `optional="true"`, **0 `required`**,
`<vendor-ndk>30</vendor-ndk>`, `<system-sdk>29</system-sdk>`.

### 2.2 `vendor/etc/selinux` — identique à la référence, sauf une ligne

13 fichiers, 2 904 927 o. `plat_pub_versioned.cil` (954 205 o, `949fc934…`),
`vendor_sepolicy.cil` (1 470 342 o, `2575ead5…`), les 7 fichiers de contextes,
`vendor_mac_permissions.xml`, `selinux_denial_metadata`, `sk/authorize.xml`,
`plat_sepolicy_vers.txt` (`30.0`, `166983be…`) : **tous identiques** à la
référence. Seul `vendor_sepolicy_version` diffère :
`VE=SEPF_SM-G981B_12_0001` (référence `SM-G986B`), `BD=Thu Feb 27 10:12:10 2025`
(référence `10:17:41`) ; `HS`, `PA`, `MP`, `MV` identiques.

**Pas de `precompiled_sepolicy`** dans ce `vendor`, pas de `.sha256`, pas de
`mapping/`. `init` compile donc toujours.

### 2.3 `odm` — une politique A11, pas de VINTF

`odm/etc` = `NOTICE.xml.gz`, `build.prop`, `fs_config_dirs`, `fs_config_files`,
`group`, `passwd`, `selinux/`. `odm/etc/selinux` = `precompiled_sepolicy`
(994 310 o, sha256 `d39d98c3…`, la valeur `HS=` du `vendor`) et trois `.sha256` :

```
plat        ce604792a5d11583da397cdeed1a82a7ca4871b12b626997ca4d7032b0e74078
system_ext  91879628b93e72ae66d7341f1fae021985e5c6759f98cb8193d7a85fd1fe779d
product     e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
```

`odm/etc/build.prop` : SDK 30, release 11, `G981BXXSNHYB1`,
`Thu Feb 27 09:56:40 KST 2025`. Ni `odm/etc/vintf`, ni `odm_sepolicy.cil`.
La précompilée n'est jamais chargée : `ce604792…` ≠ l'empreinte du système,
donc `init` la refuse (`selinux.cpp:180`) et compile.

## 3. Référence contre `x1s` d'usine, ligne par ligne

| Propriété | `y2s` de référence | `x1s` d'usine | Égal |
|---|---|---|---|
| `ro.vendor.build.version.sdk` / release | 30 / 11 | 30 / 11 | oui |
| `ro.vendor.build.id` | `RP1A.200720.012` | `RP1A.200720.012` | oui |
| `ro.vendor.build.version.incremental` | `G986BXXSNHYB1` | `G981BXXSNHYB1` | non (modèle) |
| `ro.vendor.build.date` | `Thu Feb 27 09:58:32 KST 2025` | idem | oui |
| `ro.vendor.build.security_patch` | 2025-03-01 | 2025-03-01 | oui |
| `ro.product.vendor.device` / `model` | `y2s` / `SM-G986B` | `x1s` / `SM-G981B` | non (modèle) |
| `ro.vndk.version` / `first_api_level` | 30 / 29 | 30 / 29 | oui |
| `manifest.xml` | sha `73e17976…` | sha `73e17976…` | **oui** |
| `target-level`, `<hal>`, `<sepolicy><version>` | 4, 48/84, 30.0 | idem | oui |
| `compatibility_matrix.xml` | sha `7c32e357…`, 0 `required` | idem | **oui** |
| `plat_sepolicy_vers.txt` | `30.0` | `30.0` | oui |
| `vendor_sepolicy.cil` | sha `2575ead5…` | sha `2575ead5…` | **oui** |
| `precompiled_sepolicy` dans le vendor | absente | absente | oui |
| `vendor_sepolicy_version` `VE=` | `SEPF_SM-G986B_12_0001` | `SEPF_SM-G981B_12_0001` | non |

Seuls le modèle, l'empreinte et deux champs de version diffèrent.

## 4. `init` peut-il lire la politique ?

Chaîne lue dans `system/core/init/selinux.cpp` d'Android 17 : `init` construit
`/system/etc/selinux/mapping/<vers>.cil` (`:279`), ajoute
`<vers>.compat.cil` s'il existe, puis appelle `secilc` (`:355`). Il ne teste pas
si le fichier existe. Absent → `LOG(FATAL) << "Unable to open SELinux policy"`
(`:424`), aucune politique au noyau.

### 4.1 Le vrai `30.0.cil` compile contre la politique vivo

Compilation réelle, `secilc` d'Android, options d'`init` (`-m -M true -G -N -c 33`),
politique vivo + `system_ext` + `product` + `plat_pub_versioned.cil` +
`vendor_sepolicy.cil` du `x1s` :

| Mappage de plateforme | Résultat |
|---|---|
| aucun `30.0.cil` (état du système vivo) | **`init` s'arrête** : fichier absent |
| `31.0.cil` (vivo) | échec : `expandtypeattribute … 31.0.cil:58` |
| `34.0.cil` (vivo) | échec : `expandtypeattribute … 34.0.cil:23` |
| `202604.cil` (vivo) | succès, 1 430 971 o |
| `202604.cil` (vivo) copié en `30.0.cil` | succès, 1 430 971 o, 594 ms |
| **`29.0.cil` (référence)** | échec : `expandtypeattribute … 29.0.cil:94` |
| **`202604.cil` (référence)** | échec : `typeattributeset … 202604.cil:1072` |
| **`30.0.cil` (référence)** | **succès, 1 534 334 o** |
| **`30.0.cil` + `30.0.compat.cil` (référence)** | **succès, 1 553 746 o** |

Conclusion mesurée : le `30.0.cil` de la référence se résout contre la
plateforme **vivo**, alors que le `202604.cil` de la même référence n'y arrive
pas. Le fichier est bien celui d'Android 11 → 30.0. Il compile mieux que la
copie de `202604.cil` : 1 534 334 o de politique contre 1 430 971 o, et
1 553 746 o avec son `.compat.cil`. Le contournement du tour précédent est
abandonné, il ne reste que le vrai fichier.

Les deux fichiers sont versionnés dans `hw/sepolicy/mapping/`, avec leur
provenance et leur licence dans `hw/sepolicy/mapping/README.md`.

## 5. `compatibility_matrix.4.xml` : absent des deux systèmes

Le `system.img` de la référence, lu en entier, n'a **aucune** occurrence de
`compatibility_matrix.4.xml` : son `etc/vintf` contient exactement `7.xml`,
`8.xml`, `202404.xml`, `202504.xml`, `202604.xml`, `manifest.xml` (2 119 o,
`<manifest version="9.0" type="framework">`, **sans `target-level`**) et le
dossier `manifest/`. Il n'a pas non plus de `compatibility_matrix.device.xml`,
contrairement au système vivo.

La référence démarre pourtant. La matrice de niveau 4 n'est donc pas une
condition du démarrage : elle sert au contrôle VINTF, qui signale alors que le
`vendor` (`target-level="4"`) n'a pas de matrice de son niveau, mais ne bloque
pas `init`. La recette du tour précédent est corrigée sur ce point : ne pas
ajouter de matrice inventée.

## 6. La recette corrigée

1. Garder `system`, `system_ext`, `product` du système vivo `PD2609` tels quels.
2. Garder `vendor.img` et `odm.img` du zip `base-v1.0.0`, non modifiés.
3. Poser les deux fichiers de `hw/sepolicy/mapping/` — `30.0.cil`
   (123 876 o, sha256 `006abf97…`) et `30.0.compat.cil` (2 759 o, sha256
   `b4801a3a…`), extraits du `system.img` de la référence `y2s` — dans
   `/system/etc/selinux/mapping/` du système vivo :
   `sh hw/sepolicy/install-mapping.sh --apply --tree work/vivo/root`.
4. Ne pas ajouter `compatibility_matrix.4.xml` : la référence n'en a pas et
   démarre. L'erreur VINTF de niveau 4 reste possible, non bloquante.
5. Retirer `odm/etc/selinux/precompiled_sepolicy` et ses trois `.sha256`
   (`sh hw/sepolicy/precompiled.sh --apply`), puis lire `dmesg` :
   `Compiling SELinux policy` doit apparaître, `Unable to open SELinux policy`
   ne doit pas apparaître.

## 7. Ce que la recette ne règle pas : le VNDK

Le système vivo n'a **aucun** APEX `com.android.vndk.*` (36 APEX, aucun ne
porte `vndk`). La référence, elle, a les cinq :

| APEX | Octets |
|---|---|
| `com.android.vndk.v30.apex` | 114 761 728 |
| `com.android.vndk.v31.apex` | 41 906 176 |
| `com.android.vndk.v32.apex` | 42 008 576 |
| `com.android.vndk.v33.apex` | 47 661 056 |
| `com.android.vndk.v34.apex` | 42 319 872 |

Le `vendor` déclare `<vendor-ndk><version>30</version></vendor-ndk>` : ses 48
HAL sont bâtis contre le VNDK 30. Sans `com.android.vndk.v30.apex`, aucune ne
se liera. Le système peut compiler sa politique et démarrer sans elles ; il ne
fonctionnera pas (audio, caméra, wifi, radio).

Copier les cinq APEX de la référence dans `/system/apex` du système vivo est la
seule piste directe. **Non mesuré** : un APEX est signé, et `init` vérifie sa
signature et sa version contre la plateforme. Rien ne dit qu'un APEX de la
référence s'accepte sur le système vivo.

Le détail des vérifications à faire avant toute copie d'APEX est dans
`docs/VNDK-APEX.md`.

Autres points non résolus :

- **Refus SELinux à l'exécution** : la politique compile ; les règles Samsung
  de 2021 peuvent refuser des services de 2026 (`hw/sepolicy/03-collect-denials.sh`).
- **Version de politique** (`-c`) : constante de la compilation d'`init`, non
  lue ici ; la mesure utilise `-c 33`.
- **Les 48 HAL du `vendor`** n'ont pas été confrontées une à une à la matrice
  de plateforme.

## 8. Comment les fichiers ont été lus

- `system.img` de la référence : `images/system.img.gz` du zip (entrée stockée,
  `csize` 4 486 410 610, données à l'offset 971 401 169) décompressé en flux par
  requêtes `Range` de 8 Mio, `zlib.decompressobj(31)`, avec un fichier d'état
  (`compressed, image`) pour reprendre. Résultat : 7 585 669 120 o, `eof=True`,
  931,8 s, ratio 1,69. Contrôle : l'objet `decompressobj` a rendu `eof=True` sur toute la
  taille, donc le fichier est entier.
- L'image est **ext4**, pas EROFS : magie `53 ef` à 0x438, blocs de 4096 o,
  1 851 970 blocs, 21 888 inodes, features `ext_attr dir_index filetype extent
  flex_bg sparse_super large_file huge_file uninit_bg dir_nlink extra_isize`.
  Elle a donc été lue par `debugfs` (`ls -l`, `stat`, `dump`), en lecture
  seule. `/etc` y est un lien vers `/system/etc`.
- `vendor.img` et `odm.img` : EROFS, lus par `fsck.erofs --extract`.
- Système vivo : lecteur EROFS maison (`work/refv/erofs.py`) sur le
  `payload.bin` de l'OTA, par requêtes `Range` ; contrôle par le sha256 de
  `plat_sepolicy.cil`.
- L'image décompressée de la référence a été effacée après extraction.
- Toutes ces mesures portent sur les fichiers.
