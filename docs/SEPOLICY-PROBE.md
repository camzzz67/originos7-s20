# SELinux au premier démarrage : la mesure décisive

Question : **avec le `vendor` LineageOS 24.0 `x1s`, le système vivo Android 17
peut-il compiler sa politique SELinux au démarrage ?**

Réponse : **oui.** Tous les fichiers qu'`init` donne à `secilc` sont présents
dans le vrai système vivo, dont la pièce qui décidait de tout,
`/system/etc/selinux/mapping/202604.cil`. La compilation a été faite ici avec
ces fichiers réels, et elle produit une politique binaire.

Rien n'est déduit d'un raisonnement : tout ce qui suit vient des images
publiées, et la compilation a été lancée ici.

## 0. Les trois images mesurées

| Objet | Source | Taille | SHA256 |
|---|---|---|---|
| `system` vivo | OTA vivo `17.0.14.9.W10.V000L1` | 9 803 005 952 | `63764f191d1fa43021f262375019478eb30da596ebadb94cf8b3bb05dbad62d3` |
| `system_ext` vivo | même OTA | 357 175 296 | `5b60383b102257b080bb2acabd0ca552ac8b0452489351912fa512950337f902` |
| `product` vivo | même OTA | 398 643 200 | `a27190ef81d845c4f196c59241950530cfaa16f8b91b0aca138449415098617c` |
| `vendor` LineageOS 24.0 | nightly `20261211` | 253 452 288 | `6c2103a13647cba3166ba19744908745ea0db5bb876f116261b48d653195246a` |
| `odm` Android 11 | `OriginOS7-base-x1s.zip`, `base-v1.0.0` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` |

Comment elles ont été obtenues, sans rien déballer de plus que nécessaire :

```sh
# l'OTA vivo : payload.bin est stocké sans compression à l'offset 61 du zip
curl -r 61-12971539666 -o payload.bin \
  https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip
# payload.bin 12 971 539 606 octets, sha256 f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1
payload-dumper-go -p system,system_ext,product payload.bin   # 9,8 Go + 357 Mo + 399 Mo

# le vendor LineageOS
unzip lineage-24.0-20261211-nightly-x1s-signed.zip vendor.new.dat.br vendor.transfer.list
brotli -d vendor.new.dat.br && sdat2img vendor.transfer.list vendor.new.dat vendor.img

# les fichiers de politique, seuls, avec erofs-utils
fsck.erofs --extract=sysx --path=/system/etc/selinux system.img
fsck.erofs --extract=vendx --path=/etc/selinux vendor.img
fsck.erofs --extract=odmx --path=/etc/selinux odm.img
```

Piège rencontré : dans l'image `system` vivo, `/etc` est un **lien
symbolique** vers `/system/etc`. `fsck.erofs --path=/etc/selinux` échoue
(`failed to lookup`). Le chemin à lire est `/system/etc/selinux`.

## 1. Ce qui est présent, valeur par valeur

### 1.1 `/system/etc/selinux` du système vivo

| Fichier | Octets | SHA256 |
|---|---|---|
| `plat_sepolicy.cil` | 3 306 141 | `6192f5c5d84fda7027b53d64db536d10ae1cee31c52ba38ed3d673b75c14dcbd` |
| `plat_sepolicy_and_mapping.sha256` | 65 | `fd73d5f61b57c5a5b40a747d391d4b9a61007122def418a45fbd5d94350523e6` |
| `plat_sepolicy_genfs_202504.cil` | 142 | — |
| `plat_sepolicy_genfs_202604.cil` | 234 | — |
| `plat_sepolicy_genfs_202704.cil` | 303 | — |
| `mapping/202404.cil` | 167 343 | `af4552504d575dcbf1f710f434106bf1cc6af047d214fe1845f563a20bffcc5e` |
| `mapping/202404.compat.cil` | 572 | — |
| `mapping/202504.cil` | 170 261 | `12a33727f2997d6f2a0f6a58250a002d0fd97c691a80c8a8f680a4d337f6fc3d` |
| `mapping/202504.compat.cil` | 1 742 | — |
| **`mapping/202604.cil`** | **234 191** | **`34f9db1571f43aab25ee785130fb2a080c99a49bd87a8a8a4f5c574969b5365e`** |
| `mapping/31.0.cil` + `.compat.cil` | 142 585 + 347 | — |
| `mapping/32.0.cil` + `.compat.cil` | 142 693 + 347 | — |
| `mapping/33.0.cil` + `.compat.cil` | 150 573 + 1 090 | — |
| `mapping/34.0.cil` + `.compat.cil` | 156 924 + 1 317 | — |
| `plat_file_contexts` | 50 553 | — |
| `plat_property_contexts` | 127 757 | — |
| `plat_service_contexts` | 47 192 | — |
| `plat_hwservice_contexts` | 8 865 | — |
| `vivodebug_plat_sepolicy.cil` | 3 449 505 | — |

Les versions de mappage présentes : **`202404`, `202504`, `202604`, `31.0`,
`32.0`, `33.0`, `34.0`**. Il n'y a **pas** de `202604.compat.cil` ; `init`
teste ce fichier et l'ignore quand il manque, sans erreur.

Valeurs brutes qui comptent :

```
/system/etc/selinux/plat_sepolicy_and_mapping.sha256
0756670a58b2a62b3484b82538f32dc3a96d94e51018d69b029daafa5dddc29f

/system/bin/secilc   403 848 octets, mode 0700
```

**`/system/etc/selinux/plat_sepolicy_vers.txt` n'existe pas.** Ce n'est pas une
anomalie : le seul exemplaire qu'`init` lit est
`/vendor/etc/selinux/plat_sepolicy_vers.txt`
(`system/core/init/selinux.cpp`, `GetVendorMappingVersion()`). Le système vivo
ne pose pas ce fichier, et `init` ne le cherche pas là.

### 1.2 `system_ext` et `product` vivo

| Fichier | Octets |
|---|---|
| `system_ext_sepolicy.cil` | 923 920 |
| `system_ext_sepolicy_and_mapping.sha256` = `962eb95a6750c6b22bc06b24b93bdbf082bccd63ba905b46930bba1b97d7980a` | 65 |
| `system_ext/mapping/202604.cil` | 28 390 |
| `product_sepolicy.cil` | 1 (un saut de ligne) |
| `product/mapping/202604.cil` | 1 |

L'`product` vivo ne porte aucune politique et pas de fichier d'empreinte
`product_sepolicy_and_mapping.sha256`.

### 1.3 `/vendor/etc/selinux` du `vendor` LineageOS 24.0

| Fichier | Octets | Valeur / SHA256 |
|---|---|---|
| `plat_sepolicy_vers.txt` | 7 | **`202604`** |
| `genfs_labels_version.txt` | 7 | `202604` |
| `plat_pub_versioned.cil` | 594 560 | `cbd8205a1ca900502d7fa5d8c3ff4c28f2951eb3fa26c5a4b9d6076488463769` |
| `vendor_sepolicy.cil` | 423 637 | `92cb11727f28a5d3cc370d7de8fa053147cdf90b53c25c4d2a4fb1409a4320ec` |
| `precompiled_sepolicy` | 951 840 | `9e96f8ea091affc4bc4dc18144e9791265742c72bcdfac82a5cac713e36af0f3` |
| `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` | 65 | `ff3041d3a7edff36c930712e8b316d1746f0d9bb178cba6215705d64257e51ad` |
| `precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256` | 65 | `265b8dffa67596afc5835589bd0e982c41c7c3cd4dc001381722850bae0363bb` |
| `precompiled_sepolicy.product_sepolicy_and_mapping.sha256` | 65 | `75a11da44c802486bc6f65640aa48a730f0f684c5c07a42ba3cd1735eb3fb070` |

### 1.4 L'`odm` Android 11, et pourquoi il est lu en premier

`odm.img` ne contient que dix fichiers et une politique précompilée :

| Fichier | Octets | SHA256 |
|---|---|---|
| `etc/selinux/precompiled_sepolicy` | 994 310 | `d39d98c3051408c417fc69bb1f77122297a254cd081b1f5dfc080d6eda588609` |
| `etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` | 65 | `da13f4f748fa13de69ccba12eb00c59f83fb7a3e5311ecef2126c8233e699488` |
| `etc/selinux/precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256` | 65 | `cdb5ba6a8a2a5d276451126ced611cd57ef786d0529d28509577c5e040903d62` |
| `etc/selinux/precompiled_sepolicy.product_sepolicy_and_mapping.sha256` | 65 | `38acb15d02d5ac0f2a2789602e9df950c380d2799b4bdb59394e4eeabdd3a662` |

Contenu des trois fichiers d'empreinte :

```
plat       ce604792a5d11583da397cdeed1a82a7ca4871b12b626997ca4d7032b0e74078
product    e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855   (sha256 de rien)
system_ext 91879628b93e72ae66d7341f1fae021985e5c6759f98cb8193d7a85fd1fe779d
```

Le `build.prop` de cet `odm` dit `ro.odm.build.version.sdk=30`, release `11`,
empreinte `samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys`.

Deux points mesurés, et une correction de `docs/SEPOLICY.md` :

- cet `odm` **ne contient pas** `odm_sepolicy.cil`, ni `odm_file_contexts`, ni
  `plat_sepolicy_vers.txt`. Sa politique est uniquement la précompilée. `init`
  teste `odm_sepolicy.cil` et l'ignore quand il manque : rien à compiler côté
  `odm`.
- `init` lit `/odm/etc/selinux/precompiled_sepolicy` **avant**
  `/vendor/etc/selinux/precompiled_sepolicy` (`FindPrecompiledSplitPolicy()`,
  `access()` sur les deux chemins dans cet ordre). C'est le seul effet de
  l'`odm` sur SELinux.

Pourquoi cette précompilée ne peut pas être chargée : `init` la garde seulement
si les empreintes du système égales à celles écrites à côté d'elle. Ici :

| Partie | Système vivo | À côté de la précompilée (odm Android 11) |
|---|---|---|
| `plat` | `0756670a…c29f` | `ce604792…4078` |
| `system_ext` | `962eb95a…980a` | `91879628…779d` |
| `product` | fichier absent | `e3b0c442…b855` |

Les trois diffèrent, et le `product` fait même échouer la comparaison
(`init` renvoie une erreur quand le fichier annexe existe sans son homologue
système). `init` journalise l'écart puis compile. La précompilée de l'`odm` est
donc un faux départ sans conséquence, pas un blocage.

## 2. Verdict : oui, `secilc` peut produire la politique

La liste exacte qu'`init` passe à `secilc` dans ce port, et l'état mesuré :

| Argument d'`init` | Fichier | État |
|---|---|---|
| politique plateforme | `/system/etc/selinux/plat_sepolicy.cil` | présent, 3 306 141 o |
| mappage du `vendor` | `/system/etc/selinux/mapping/202604.cil` | **présent, 234 191 o** |
| mappage `plat` `.compat` | `/system/etc/selinux/mapping/202604.compat.cil` | absent → ignoré par `init` |
| `system_ext` | `/system_ext/etc/selinux/system_ext_sepolicy.cil` | présent, 923 920 o |
| mappage `system_ext` | `/system_ext/etc/selinux/mapping/202604.cil` | présent, 28 390 o |
| `product` | `/product/etc/selinux/product_sepolicy.cil` | présent, vide |
| mappage `product` | `/product/etc/selinux/mapping/202604.cil` | présent, vide |
| interfaces publiques versionnées | `/vendor/etc/selinux/plat_pub_versioned.cil` | présent, 594 560 o |
| politique `vendor` | `/vendor/etc/selinux/vendor_sepolicy.cil` | présent, 423 637 o |
| `odm` | `/odm/etc/selinux/odm_sepolicy.cil` | absent → ignoré par `init` |
| étiquettes genfs | `/system/etc/selinux/plat_sepolicy_genfs_202604.cil` | présent |
| le compilateur | `/system/bin/secilc` | présent, 403 848 o |

Compilation réelle, avec la même ligne d'options qu'`init`
(`-m -M true -G -N`) :

```sh
secilc -m -M true -G -N -c 33 -o policy \
  plat_sepolicy.cil mapping/202604.cil \
  system_ext_sepolicy.cil mapping/202604.cil product_sepolicy.cil mapping/202604.cil \
  plat_pub_versioned.cil vendor_sepolicy.cil plat_sepolicy_genfs_202604.cil
# EXIT=0, politique de 1 139 690 octets
```

Résultat : **aucune erreur, aucun type inconnu, aucune règle refusée.** La
politique `vendor` de Lineage et la plateforme vivo se compilent ensemble.

Deux écarts de banc d'essai, qui ne changent pas la conclusion :

1. Le `secilc` de Debian (libsepol 3.12) **ne sait pas** lire `(nlmsg …)`,
   l'extension `allowxperm` d'Android 17 (`app_neverallows.te`,
   `auditctl.te`). La compilation ci-dessus utilise donc `secilc` construit
   depuis `platform/external/selinux` (libsepol AOSP, qui connaît `nlmsg`).
2. Cette libsepol ne connaît pas encore le `(policycap functionfs_seclabel)`
   du système vivo. Une ligne retirée pour le test (`cil_verify` refuse un nom
   de *capability* inconnu de la bibliothèque). Ce n'est pas un type, pas une
   règle : cela ne peut pas créer ni masquer un conflit entre `vendor` et
   plateforme.

L'`init` réel du téléphone n'a aucun de ces deux problèmes : son `secilc` est
celui de l'image vivo, compilé avec la même libsepol que sa politique.

## 3. Si une pièce manquait : les options, classées

Aucune ne manque ici. L'ordre reste utile le jour où le système change.

### Option 1 — retirer la politique précompilée de l'`odm` (sans risque)

Supprimer `odm/etc/selinux/precompiled_sepolicy` et ses trois `.sha256`.

- Ce que ça casse : rien à l'exécution. `init` saute l'`odm` et va au `vendor`,
  dont la précompilée est elle aussi refusée par les empreintes, puis compile.
- Pour un premier démarrage : acceptable, et même propre. Cela supprime une
  ligne d'erreur et une ambiguïté. Ici c'est inutile (les empreintes la
  rejettent déjà), donc à garder pour un autre jour.
- À ne pas faire en revanche : supprimer seulement un `.sha256`. `init` renvoie
  alors une erreur de lecture, toujours sans conséquence, mais le diagnostic
  devient faux.

### Option 2 — copier `mapping/202604.cil` depuis un système LineageOS 24.0 (dangereux)

- Ce que ça casse : le mappage n'est pas un fichier neutre. Il est calculé à
  partir de la politique plateforme : il associe les anciens noms de types à
  ceux de la plateforme. Le mappage de Lineage décrit les types de Lineage, pas
  ceux de vivo. Au mieux `secilc` refuse (`type in mapping not defined`), au
  pire il compile et la politique `vendor` s'applique aux mauvais types.
- Pour un premier démarrage : non. C'est la fausse bonne idée de ce dossier :
  elle a l'air de compléter une pièce manquante alors qu'elle en casse une
  présente.

### Option 3 — changer la version déclarée dans le `vendor` (inutile ici)

Écrire `202504` dans `/vendor/etc/selinux/plat_sepolicy_vers.txt` pour prendre
le mappage `202504` du système.

- Ce que ça casse : `plat_pub_versioned.cil` du `vendor` est bâti pour
  `202604`. `init` le passe quand même, et les types de la version 202604 que
  la politique `vendor` référence n'existent pas dans le mappage 202504 →
  échec de compilation, donc panique d'`init`. `genfs_labels_version.txt`
  resterait en plus sur `202604` : `init` prendrait
  `plat_sepolicy_genfs_202604.cil` avec un mappage 202504, donc des étiquettes
  d'une révision plus récente que la politique compilée.
- Pour un premier démarrage : non. C'est bon seulement si le `vendor` est
  reconstruit pour la version choisie.

## 4. `probe.sh` : la réponse en une ligne

`hw/sepolicy/probe/probe.sh` applique les tests d'`init`, dans son ordre, et
n'écrit qu'une ligne : `OK` ou `MANQUE: <fichier>`.

```sh
# sur un arbre (system/, vendor/, odm/)
sh hw/sepolicy/probe/probe.sh --root work/vivo/root

# directement sur les images, avec erofs-utils dans PATH
sh hw/sepolicy/probe/probe.sh --img work/vivo/out

# la même, avec le détail sur stderr
sh hw/sepolicy/probe/probe.sh --root work/vivo/root -v
```

Résultats mesurés sur les fichiers réels de cette page :

| Cas | Sortie |
|---|---|
| système vivo + `vendor` Lineage 24.0 + `odm` Android 11 | `OK` |
| le même sans `mapping/202604.cil` | `MANQUE: system/etc/selinux/mapping/202604.cil` |
| le même sans `vendor/etc/selinux/plat_sepolicy_vers.txt` | `MANQUE: vendor/etc/selinux/plat_sepolicy_vers.txt` |

Codes de sortie : `0` OK, `1` MANQUE, `2` l'outil n'a pas pu regarder (usage,
image absente, `erofs-utils` absent). Un `2` n'est pas un verdict.

Ce qu'il ne fait pas : il ne compile pas. Il vérifie les fichiers et les
empreintes, pas les conflits de types. La compilation du §2 est la preuve que
ces fichiers compilent ; `probe.sh` dit si on a encore le droit d'essayer.

Préflight : `probe.sh` n'est pas branché sur `tools/preflight/`. Cette tâche
était limitée à `hw/sepolicy/probe/` et à ce document. Le branchement est une
ligne dans `tools/preflight/checks.tsv` plus un appel, à faire dans une tâche
séparée.

## 5. Ce qui n'est pas vérifié

- **Aucun démarrage réel.** La politique compile ; le noyau peut encore la
  refuser (version de politique du noyau), et un service peut être refusé à
  l'exécution. Le premier `dmesg` reste la seule preuve.
- La `policycap functionfs_seclabel` n'a pas été compilée (absente de la
  libsepol utilisée ici).
- Le `-c` d'`init` est une constante de sa compilation, que je ne peux pas
  lire dans les fichiers. La compilation passe de `-c 30` à `-c 33` ; au-delà,
  c'est la libsepol du banc qui refuse, pas la politique.
- `system_dlkm` et `vendor_dlkm` n'ont pas de politique propre ; non regardés.
