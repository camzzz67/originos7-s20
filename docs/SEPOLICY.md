# SELinux : l'état du `vendor`, le premier démarrage permissif, la collecte

Le `vendor` du port devient celui de LineageOS 24.0 `x1s`. Ce `vendor` porte une
politique SELinux précompilée faite pour *son* système. Le système vivo a une
autre politique. Ce document mesure les deux côtés, dit ce qui arrête le
démarrage et ce qui ne l'arrête pas, et donne quatre outils pour passer le
premier démarrage puis revenir en `enforcing`.

Les outils sont dans [`hw/sepolicy/`](../hw/sepolicy/README.md).

Les valeurs ci-dessous sont mesurées dans les fichiers ; le comportement d'un
vrai démarrage est déduit du code d'`init`, pas observé.

## 0. Ce qui a été lu, et comment

Le 2026-12-13, à partir du zip officiel :

```sh
curl -LO https://mirrorbits.lineageos.org/full/x1s/20261211/lineage-24.0-20261211-nightly-x1s-signed.zip
# 1 222 111 228 octets
# sha256 e2ad35f2f789182b351649c0c3b017ef1c65eb2a5d485fd66f16749b02465480
unzip -o lineage-24.0-20261211-nightly-x1s-signed.zip vendor.new.dat.br vendor.transfer.list
# 171 582 813 octets -> brotli -> 253 452 288 octets -> sdat2img
```

| Objet | Valeur mesurée |
|---|---|
| `vendor.img` | 253 452 288 octets, sha256 `6c2103a13647cba3166ba19744908745ea0db5bb876f116261b48d653195246a` |
| système de fichiers | EROFS, bloc 4096, `LZ4_0PADDING` (`feature_incompat=0x1`), 60 698 blocs |
| `/vendor/etc/selinux` | 20 fichiers, listés en §1 |

Le sha256 est celui de `hw/vendor/vendor-images.sha256` : c'est bien l'image que
le dépôt docs décrit. `01-state.sh` reproduit ces valeurs et ajoute les
suivantes.

Limite de cette mesure : les fichiers stockés avec le « layout compact » d'EROFS
sont compressés en LZ4 et n'ont pas pu être décompressés ici (`erofs-utils`
n'était pas disponible). Leur **taille** est mesurée, leur **contenu** non. La
commande qui termine le travail, sur une machine qui a `erofs-utils` :

```sh
fsck.erofs --extract=work/x/lvend work/vendor/vendor.img
sha256sum work/x/lvend/etc/selinux/*
```

## 1. L'état mesuré de la politique

Fichiers de `/vendor/etc/selinux` dans le `vendor` LineageOS 24.0 :

| Fichier | Octets | Ce qu'il est |
|---|---|---|
| `plat_sepolicy_vers.txt` | 7 | version de politique plateforme attendue : **`202604`** |
| `genfs_labels_version.txt` | 7 | `202604` |
| `precompiled_sepolicy` | 951 840 | politique binaire toute faite, pour son système |
| `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` | 65 | attendu : `ff3041d3a7edff36c930712e8b316d1746f0d9bb178cba6215705d64257e51ad` |
| `precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256` | 65 | attendu : `265b8dffa67596afc5835589bd0e982c41c7c3cd4dc001381722850bae0363bb` |
| `precompiled_sepolicy.product_sepolicy_and_mapping.sha256` | 65 | attendu : `75a11da44c802486bc6f65640aa48a730f0f684c5c07a42ba3cd1735eb3fb070` |
| `plat_pub_versioned.cil` | 594 560 | interfaces publiques versionnées |
| `vendor_sepolicy.cil` | 423 637 | source de la politique `vendor`, compilée au démarrage |
| `vendor_file_contexts` | 49 496 | étiquettes de fichiers |
| `vendor_service_contexts` | 3 845 | étiquettes de services AIDL |
| `vendor_hwservice_contexts` | 1 373 | étiquettes de services HIDL |
| `vndservice_contexts` | 938 | services vnd |
| `vendor_property_contexts` | 3 748 | étiquettes de propriétés |
| `vendor_mac_permissions.xml` | 2 059 | `mac_permissions` |
| `vendor_keystore2_key_contexts` | 171 | clés keystore2 |
| `vendor_tee_service_contexts` | 169 | services TEE |
| `selinux_denial_metadata` | 0 | vide |
| `vendor_seapp_contexts` | 0 | vide |

Empreintes des fichiers que cette machine a pu lire en entier :

| Fichier | sha256 |
|---|---|
| `plat_sepolicy_vers.txt` | `9ccf1380024ff3eada859a5835f3358166aa75c36cb0b2c16dcfccad7131940a` |
| `genfs_labels_version.txt` | `9ccf1380024ff3eada859a5835f3358166aa75c36cb0b2c16dcfccad7131940a` |
| `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` | `152105f88754b281b2400f2ad367095d8e9e38dceaed41532ef7ed811842a3f9` |
| `precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256` | `c98c99fa2b3d41ab22c78d3d6c4beb76670203bb62af4b678968c443d04b9561` |
| `precompiled_sepolicy.product_sepolicy_and_mapping.sha256` | `c94f4b432da8b59c46dc555a91b033ff28fca1e2b5a1ecdadf56fd59f96e2c1e` |
| `vendor_hwservice_contexts` | `e643d319fe1440df0ee43fe27838eadc7ca7aa7c17fdde3e4d80f771c03842b3` |
| `vendor_property_contexts` | `0bed15b9c71a09533c4cff75f2da6319d269bfdb439712c830d829000e3ac46d` |
| `vendor_service_contexts` | `f0970924607f02e70c45ebab5dd49b75d88657a0b187fa8999627d8126b095ab` |

Le contenu de `vendor_service_contexts` et `vendor_hwservice_contexts` montre
que ce `vendor` sert toujours les extensions Samsung :
`vendor.samsung.hardware.keymint.ISehKeyMintFactory`,
`vendor.samsung.hardware.radio.bridge.ISehRadioBridge`,
`vendor.samsung.hardware.biometrics.fingerprint::ISecBiometricsFingerprint`.
Le `vendor` est Lineage, mais les blobs Samsung sont là.

## 2. En quel mode le téléphone démarre

**`enforcing`, toujours.** Ce n'est pas un réglage : c'est la compilation
d'`init`.

- `system/core/init/selinux.cpp` : `IsEnforcing()` ne lit
  `androidboot.selinux=permissive` que si `ALLOW_PERMISSIVE_SELINUX` est vrai.
- `system/core/init/Android.bp` : cette constante vaut `1` seulement pour les
  constructions `debuggable`, donc `userdebug` et `eng`. Une construction
  `user` la met à `0` et ignore la ligne de commande du noyau.

Le `vendor` Lineage n'ajoute rien : aucun fichier `etc/selinux` ne rend un
domaine permissif, et aucune propriété ne change le mode. Un `setenforce 0`
depuis `adb shell` échoue, faute de la permission `security setenforce`.

Conséquence : « démarrer en permissif » ne s'obtient pas par une option de
démarrage ici. Il faut l'écrire dans la politique (§4).

## 3. Ce que le système vivo doit fournir

`init` choisit entre deux chemins, et c'est la seule chose qui décide du
démarrage.

### 3.1 La politique précompilée, si les empreintes correspondent

`init` lit `/system/etc/selinux/plat_sepolicy_and_mapping.sha256` et le compare
au texte du fichier `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` du
`vendor`. Même principe pour `system_ext` et `product`. Ces empreintes sont
celles du système pour lequel le `vendor` a été construit. Le système vivo
modifie sa politique plateforme, donc son empreinte sera différente de
`ff3041d3…e51ad` : **la politique précompilée du `vendor` sera refusée.**

### 3.2 La compilation au démarrage, sinon

`init` lance alors `/system/bin/secilc` avec, dans cet ordre :

```
/system/etc/selinux/plat_sepolicy.cil
/system/etc/selinux/mapping/202604.cil        <- la version vient du vendor
[/system_ext/etc/selinux/system_ext_sepolicy.cil]
[/product/etc/selinux/product_sepolicy.cil]
/vendor/etc/selinux/plat_pub_versioned.cil    <- obligatoire
/vendor/etc/selinux/vendor_sepolicy.cil       <- obligatoire
[/odm/etc/selinux/odm_sepolicy.cil]
```

Deux conditions vivent donc **côté système**, et le `vendor` ne peut pas les
remplir :

1. `/system/etc/selinux/mapping/202604.cil` doit exister. C'est la version que
   réclame `plat_sepolicy_vers.txt`. Un système Android 17 bâti sur la même
   révision AOSP la fournit ; un système plus ancien ne l'a pas.
2. `plat_sepolicy.cil` doit accepter, avec `plat_pub_versioned.cil`, les types
   que le `vendor` référence.

### 3.3 Les deux pannes, et ce qu'elles font

| Panne | Ce que fait `init` | Ce que ça donne |
|---|---|---|
| le fichier `mapping/202604.cil` manque, ou `secilc` refuse un type | `init: /system/bin/secilc: …`, puis `init: Unable to open SELinux policy`, puis `LOG(FATAL)` | redémarrage en boucle **avant** tout journal Android. Aucun `avc:` n'apparaît : aucune politique n'a été chargée. |
| la politique compile, mais des services sont refusés | la politique est chargée, les refus sont tracés | écran noir, ou interface qui se fige, avec des `avc: denied` plein `dmesg` |

Le mode permissif ne couvre que la deuxième panne. Sur la première, il ne change
rien : sans politique chargée, il n'y a pas de refus à autoriser.

### 3.4 L'`odm` : à regarder avant le `vendor`

`init` lit `/odm/etc/selinux/precompiled_sepolicy` **avant** celui du `vendor`.
L'`odm` de ce port est encore l'image Android 11, et elle contient justement
`precompiled_sepolicy` et `odm_sepolicy.cil` (`docs/VENDOR.md` §1). Avec le
nouveau `vendor`, `init` passera donc d'abord par l'`odm`, dont la version ne
correspond pas, puis compilera `odm_sepolicy.cil` (Android 11) avec la
plateforme Android 17. C'est le candidat le plus probable à l'échec de
compilation. `01-state.sh --odm odm.img` le signale.

## 4. Le correctif : permissif sur le `vendor` seulement

### 4.1 Ce qu'il écrit

`02-vendor-permissive.sh` ajoute à `vendor_sepolicy.cil` un bloc de déclarations
`typepermissive`, une par domaine :

```
; --- OriginOS7 first-boot permissive (hw/sepolicy/02-vendor-permissive.sh)
(typepermissive hal_audio_default)
(typepermissive hal_camera_default)
```

Le mot-clé CIL est `typepermissive`, pas `permissive` : `(permissive x)` est une
erreur de syntaxe et ferait échouer la compilation, donc le démarrage.

Par défaut, la liste ne contient que les domaines **déclarés par le `vendor`
lui-même** (`(typeattributeset domain (…))` dans son CIL) : aucun nom n'est
inventé, donc la compilation ne peut pas échouer sur un type inconnu. Pour
couvrir les domaines matériels de la plateforme, il faut les nommer :

```sh
sh hw/sepolicy/02-vendor-permissive.sh --tree work/x/lvend \
    --domain-preset hal --allow-unknown --apply
```

Un nom de type qui n'existe pas fait échouer **toute** la compilation, donc le
démarrage. C'est pour cela que le script refuse par défaut un nom qu'il ne
trouve pas, et qu'il faut `--allow-unknown` pour passer outre.

Pourquoi ce bloc est actif : `init` ne lit `vendor_sepolicy.cil` que lorsqu'il
compile (§3.2). Comme les empreintes ne correspondent pas (§3.1), c'est le cas.
Si un jour la précompilée était acceptée, ce bloc serait ignoré sans erreur.

### 4.2 Le risque, en une phrase

Pendant ce premier démarrage permissif, chaque refus SELinux devient un accès
autorisé sans trace bloquante : un service peut lire ou écrire ce qu'il ne
devrait pas, et la panne peut simplement se déplacer plus loin dans le
démarrage.

### 4.3 Revenir en `enforcing`

```sh
sh hw/sepolicy/02-vendor-permissive.sh --img work/vendor/vendor.img --revert
```

`--apply` garde l'image d'origine en `vendor.img.orig`. `--revert` la copie en
place et vérifie son sha256 : le retour est identique à l'octet. En mode
`--tree`, le CIL d'origine est gardé en `vendor_sepolicy.cil.orig` et le retour
est vérifié de la même façon.

Le moment de revenir : quand `03` et `04` ne produisent plus de refus
`permissive=0` qui compte.

### 4.4 Ce qu'il ne fait pas

- Il ne rend pas permissif un démarrage qui échoue à la compilation (§3.3).
- Il ne touche ni la plateforme, ni `odm`, ni `boot`.
- Il ne remplace pas une règle juste par une règle large.

## 5. La collecte des preuves

```sh
sh hw/sepolicy/03-collect-denials.sh --wait 240 --out reports/selinux-1
```

`--wait` attend que le téléphone réponde, pour être déjà là au premier
démarrage. Le script ne lit que `getprop`, `getenforce`, `dmesg`, `logcat` et
`/data/misc/audit/audit.log`. Il écrit :

| Fichier | Contenu |
|---|---|
| `raw/props.txt` | mode réel, `policyvers`, type de build |
| `raw/dmesg.txt` | journal noyau, là où arrivent les `avc:` |
| `raw/logcat.txt` | tous les tampons |
| `denials.raw` | toutes les lignes `avc:`, telles quelles |
| `denials.tsv` | une ligne par refus distinct, compté, trié |
| `denials.txt` | le même, lisible, 40 premiers |
| `REPORT.md` | résumé et commande suivante |

Les permissions d'un même refus varient d'une ligne à l'autre (`read` puis
`open`) : elles sont fusionnées, pas comptées deux fois. `pid`, `comm`, `path`,
`ino` et l'horodatage sont écartés, sinon un refus en boucle compte comme
mille refus différents.

`dmesg` demande le root sur une build `user` : `adb root` ou Magisk. Sans lui,
le script le dit et continue avec `logcat`.

## 6. Des refus aux règles candidates

```sh
python3 hw/sepolicy/04-gen-allow.py --input reports/selinux-1/denials.raw \
    --out reports/selinux-1/rules
```

Sortie : `candidate.te` et `REPORT.md`. Une règle par couple
(source, cible, classe), permissions réunies, triée par fréquence. Exemple sur
une entrée de test :

```
# 3 hit(s), 3 denied, 0 permissive=1
# WARNING: target `vendor_configs_file` is a whole class of files: narrow it
allow hal_audio_default vendor_configs_file:file { open read };
```

**Avertissements d'usage.** Une règle `allow` large masque un vrai problème :
elle fait marcher un service cassé et supprime la trace de la cause. L'outil
marque donc :

- une source du chemin de démarrage (`init`, `ueventd`, `vold`,
  `system_server`) : la règle déplace la panne, elle ne la répare pas ;
- une cible trop large (`vendor_file`, `sysfs`, `device`…) : il faut un type
  dédié ;
- une classe sensible (`security`, `property_service`, `capability`) : la règle
  change ce que le domaine peut faire sur tout le téléphone ;
- dix permissions et plus ;
- `write` sur un type partagé ;
- les lignes déjà en `permissive=1` : l'accès a eu lieu, seule la trace manque ;
- un `allow` voisin déjà présent dans une politique fournie avec
  `--policy-text`.

Méthode : **une règle, un démarrage, une collecte.** Une règle qui revient n'est
pas la règle qui manquait.

## 7. La politique de la caméra : compilée ou pas ?

Réponse mesurée pour le dépôt : **non, elle n'est compilée nulle part.**

- `hw/camera/gcam/sepolicy/gcam_config.te` déclare `gcam_config` et l'utilise
  par `u:r:gcam_config:s0` dans `product/etc/init/gcam-first-boot.rc`.
- Ce fichier n'est pas dans l'arbre de l'appareil LineageOS : il est dans ce
  dépôt, donc absent du `vendor` LineageOS 24.0.
- Aucun fichier de `ci/` ni de `.github/` ne cite `sepolicy`, `secilc`,
  `BOARD_SEPOLICY` ni `gcam_config` (vérifié par recherche dans les deux
  dossiers). Rien ne le compile donc dans la ROM actuelle.

Conséquence à l'exécution : `init` refuse de démarrer le service
`gcam-first-boot` (domaine inexistant), écrit une erreur, et les copies
`copy`/`symlink` de son `.rc` s'exécutent quand même. L'application peut
recevoir son fichier de configuration par `adb`.

`01-state.sh` vérifie l'autre moitié :

```sh
sh hw/sepolicy/01-state.sh --tree work/x/lvend --check-type gcam_config
# WARN gcam_config: MISSING from the compiled vendor policy
```

Le jour où il répond `compiled into vendor_sepolicy.cil`, la politique est
réellement dans l'image.

**Comment l'installer.** Trois voies, de la plus propre à la plus risquée :

1. Compiler la politique avec le fichier : mettre `gcam_config.te` dans l'arbre
   de l'appareil (`device/samsung/exynos990-common/sepolicy/vendor/`), construire
   `vendor.img`, vérifier avec `01-state.sh`. C'est la seule voie qui produit
   une politique cohérente.
2. Ajouter le CIL équivalent à la main dans `vendor_sepolicy.cil`. Possible,
   car les macros de `.te` (`init_daemon_domain`, `unix_socket_connect`) sont
   déjà développées dans ce CIL. À faire avec `secilc` sous la main pour
   vérifier la compilation : une erreur de syntaxe ici arrête le démarrage.
3. Ne pas installer la politique et laisser le `.rc` faire ses copies : le
   service échoue, le reste marche. Aucun risque de démarrage.

`vendor_file_contexts` n'a pas non plus d'entrée pour
`/product/bin/gcam-first-boot.sh` : le fichier garde `product_file`, ce qui
suffit à la lecture. Aucun changement n'est nécessaire là.

## 8. Ce qui reste incertain sans téléphone

| Point | Pourquoi | Comment le lever |
|---|---|---|
| la version de politique plateforme du système vivo | son image n'est pas publiée | `adb shell cat /system/etc/selinux/plat_policy_vers.txt`, et `ls /system/etc/selinux/mapping/` |
| la présence de `mapping/202604.cil` | c'est la condition du §3.3 | même commande |
| `init` compile-t-il vraiment ? | déduit des empreintes, non observé | `dmesg` doit montrer `Compiling SELinux policy` ou `init: /system/bin/secilc` |
| le contenu de `vendor_sepolicy.cil` | compressé, non décompressé ici | `fsck.erofs -x` puis `head` |
| les noms de domaines du `vendor` | idem : ils sont dans ce CIL | `grep typepermissive`/`grep typeattributeset` après extraction |
| l'effet du bloc permissif | aucune politique n'a été compilée ici | un démarrage, puis `dmesg | grep avc` |
| le comportement de l'`odm` Android 11 | non mesuré | `dmesg` au démarrage, ou vider `odm/etc/selinux` |

Aucun de ces points ne se règle par une ligne dans ce dépôt : il faut le
téléphone, ou l'image du système vivo.
