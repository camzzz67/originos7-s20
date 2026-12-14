# SELinux : l'empreinte de la précompilée du `vendor`, et le démarrage

Question : la politique SELinux précompilée du `vendor` LineageOS 24.0 `x1s`
porte une autre empreinte que celle du système vivo `PD2609` (OriginOS 7,
Android 17). **Est-ce que cette différence empêche le démarrage ?**

Réponse : **non.**

Verdict en une phrase : l'écart d'empreinte n'empêche pas le démarrage, parce
que c'est exactement le test qui fait échouer `FindPrecompiledSplitPolicy()` —
`init` journalise l'écart et compile les `.cil` à la volée ; le seul arrêt
possible est un échec de cette compilation, pas l'écart lui-même.

Tout ce qui suit vient des vraies images, et les deux voies de correctif ont été
essayées sur fichiers. Le verdict porte sur le code d'`init` et sur ces fichiers :
c'est la limite de cette page.

## 1. La formule de l'empreinte, et sa preuve

L'empreinte n'est pas un hachage de la politique binaire : c'est un SHA256
calculé sur les **sources CIL**. La règle de construction est dans
`system/sepolicy/Android.bp` (branche `android17-release`), cible
`plat_sepolicy_and_mapping.sha256_gen` :

```
srcs : [ ":plat_sepolicy.cil", ":plat_mapping_file" ]
cmd  : "cat $(in) | sha256sum | cut -d' ' -f1 > $(out)"
```

Donc `plat_sepolicy_and_mapping.sha256` = SHA256 des octets de
`plat_sepolicy.cil` **suivis** de ceux de `mapping/<version>.cil`. Même règle
pour `system_ext` et `product`. Le `<version>` est celui du `vendor` :
`/vendor/etc/selinux/plat_sepolicy_vers.txt`, ici `202604`.

Recalcul sur les fichiers du système vivo, avec la commande exacte :

| Fichiers hachés (dans cet ordre) | SHA256 obtenu | Fichier du système |
|---|---|---|
| `plat_sepolicy.cil` + `mapping/202404.cil` | `73e15abe510729475274b2d169ceac7dccc23365c2af44c5f9b86e56620e3b06` | non |
| `plat_sepolicy.cil` + `mapping/202504.cil` | `6c59d6ca9017634ce19deee8dbace9f427810a8368db5fd446beed50bc407c6b` | non |
| **`plat_sepolicy.cil` + `mapping/202604.cil`** | **`0756670a58b2a62b3484b82538f32dc3a96d94e51018d69b029daafa5dddc29f`** | **oui, identique** |
| `system_ext_sepolicy.cil` + `system_ext/mapping/202604.cil` | `962eb95a6750c6b22bc06b24b93bdbf082bccd63ba905b46930bba1b97d7980a` | oui, identique |

La formule est donc reproduite au bit près, et elle désigne sans ambiguïté la
version de mappage utilisée : `202604`. C'est cette valeur-là que `init`
compare à la copie rangée à côté de la précompilée.

## 2. L'écart exact, partie par partie

Les trois valeurs, telles quelles, sur les images mesurées
(`system`/`system_ext`/`product` = OTA vivo `17.0.14.9.W10.V000L1` ;
`vendor` = LineageOS 24.0 nightly `20261211` ; `odm` = base Android 11) :

```
plat        système     0756670a58b2a62b3484b82538f32dc3a96d94e51018d69b029daafa5dddc29f
plat        vendor      ff3041d3a7edff36c930712e8b316d1746f0d9bb178cba6215705d64257e51ad
plat        odm         ce604792a5d11583da397cdeed1a82a7ca4871b12b626997ca4d7032b0e74078

system_ext  système     962eb95a6750c6b22bc06b24b93bdbf082bccd63ba905b46930bba1b97d7980a
system_ext  vendor      265b8dffa67596afc5835589bd0e982c41c7c3cd4dc001381722850bae0363bb
system_ext  odm         91879628b93e72ae66d7341f1fae021985e5c6759f98cb8193d7a85fd1fe779d

product     système     (aucun fichier)
product     vendor      75a11da44c802486bc6f65640aa48a730f0f684c5c07a42ba3cd1735eb3fb070
product     odm         e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  (= sha256 de rien)
```

L'écart est total : sur les 256 bits de chaque empreinte, aucune ne partage de
préfixe avec celle du système. Ce n'est pas un décalage de version de mappage
(une version voisine donnerait `73e15abe…` ou `6c59d6ca…`, pas `ff3041d3…`) :
le `vendor` a été compilé contre **une autre politique plateforme**, celle de
LineageOS, et non contre celle de vivo.

Trois constats qui changent la conclusion :

1. `init` lit **l'`odm` d'abord** (`/odm/etc/selinux/precompiled_sepolicy`),
   avant le `vendor` (`selinux.cpp:141-146`). Sur ce téléphone, l'`odm` a une
   précompilée : c'est elle que `init` examine, et elle est refusée aussi
   (`ce604792…` ≠ `0756670a…`).
2. Le `product` du système vivo **n'a pas** de fichier d'empreinte, alors que
   les deux précompilées en portent un. `init` traite ce cas comme une erreur
   (`selinux.cpp:163`), donc la comparaison échoue même si le `plat`
   correspondait.
3. La précompilée de l'`odm` date d'Android 11 (`ro.odm.build.version.sdk=30`).
   Elle ne doit jamais être chargée sur Android 17 : le refus par empreinte est
   ici une protection, pas un défaut.

## 3. La ligne de code qui décide, et la conséquence réelle

Ce n'est pas `libselinux` qui refuse la précompilée : `libselinux` ne reçoit
que des octets et les passe au noyau (`security_load_policy()`,
`selinux.cpp:650`). Le test d'empreinte est dans **`init`**, fichier
`system/core/init/selinux.cpp`, branche `android17-release` (lu le 2026-12-13).

```cpp
// selinux.cpp:141
if (access(odm_precompiled_sepolicy, R_OK) == 0) {          // /odm d'abord
// selinux.cpp:180
    return Error() << actual_id_path << " and " << precompiled_id_path << " differ";
// selinux.cpp:250
if (auto res = FindPrecompiledSplitPolicy(); res.ok()) {    // empreintes égales
// selinux.cpp:258
} else { LOG(INFO) << res.error(); }                        // l'écart est journalisé
// selinux.cpp:263
LOG(INFO) << "Compiling SELinux policy";                    // puis on compile
// selinux.cpp:424
LOG(FATAL) << "Unable to open SELinux policy";              // l'arrêt réel
// selinux.cpp:651
PLOG(FATAL) << "SELinux:  Could not load policy";           // ou ici
```

La chaîne, telle qu'elle s'exécute sur ce téléphone :

1. `init` ouvre `/odm/etc/selinux/precompiled_sepolicy`.
2. Il lit `/system/etc/selinux/plat_sepolicy_and_mapping.sha256`
   (`0756670a…`) et la copie de l'`odm` (`ce604792…`) : ligne 180, `differ`.
3. `FindPrecompiledSplitPolicy()` renvoie une erreur ; ligne 258, `init`
   l'écrit dans le journal (`INFO`, pas `FATAL`).
4. Ligne 263, `init` compile : `/system/bin/secilc` avec
   `plat_sepolicy.cil`, `mapping/202604.cil`, `system_ext`, `product`,
   `plat_pub_versioned.cil`, `vendor_sepolicy.cil`, les étiquettes genfs.
5. Le noyau reçoit une politique **complète** (ligne 650).

Il n'y a donc ni politique vide, ni politique permissive : soit une politique
complète, soit `init` s'arrête (`FATAL`, lignes 424 ou 651) et le téléphone ne
démarre pas. L'écart d'empreinte seul ne produit jamais ce cas.

## 4. Le correctif : deux voies, mesurées

### Voie A — recompiler la précompilée : mesurée, **rejetée**

Les sources CIL du `vendor` sont bien là (`vendor_sepolicy.cil`,
`plat_pub_versioned.cil`), et la compilation de l'ensemble à partir de la
politique vivo réussit. Mesure, avec `secilc` construit depuis
`platform/external/selinux` (libsepol AOSP 3.7) :

```sh
secilc -m -M true -G -N -c 33 \
  plat_sepolicy.cil mapping/202604.cil \
  system_ext_sepolicy.cil system_ext/mapping/202604.cil \
  product_sepolicy.cil product/mapping/202604.cil \
  plat_pub_versioned.cil vendor_sepolicy.cil plat_sepolicy_genfs_202604.cil \
  -o policy -f /dev/null
# 3 essais : EXIT=0, 528 / 530 / 581 ms, politique de 1 139 690 octets
# sha256 b580855dea6474d8285c68ef6182904df808226253d540a1d20b006ddc77a768 (identique aux 3 essais)
```

Pourquoi elle est rejetée malgré ce succès :

1. Le compilateur de la machine **ne sait pas lire la politique vivo telle
   quelle** : `plat_sepolicy.cil:13` porte `(policycap functionfs_seclabel)`,
   que cette libsepol refuse (`Invalid policycap`). Une ligne a dû être retirée
   pour compiler. Une précompilée obtenue en retirant une ligne de la politique
   n'est pas la politique du téléphone.
2. La valeur de `-c` qu'`init` passe est une constante de sa compilation, pas
   un fichier de l'image : impossible de la lire ici. Un `-c` faux fait refuser
   la politique par le noyau (`Could not load policy`, ligne 651), c'est-à-dire
   un arrêt au démarrage, exactement ce qu'on veut éviter.
3. Un `secilc` d'hôte (x86, libsepol 3.7) n'est pas celui du téléphone
   (`/system/bin/secilc`, 403 848 octets, mode 0700). Rien ne prouve que les
   deux produisent la même politique, et aucun téléphone n'est là pour le
   vérifier.
4. Même parfaite, cette précompilée ne serait **pas lue** : `init` prend
   l'`odm` d'abord. Il faudrait aussi retirer celle de l'`odm`, donc on
   retombe sur la voie B pour une moitié du problème.

### Voie B — retirer la précompilée : **retenue**

C'est la voie sûre, parce que c'est déjà ce que fait `init` aujourd'hui :
l'écart d'empreinte l'oblige à compiler. Le correctif rend ce chemin
**volontaire** au lieu d'accidentel, et supprime une politique Android 11 qui
ne doit jamais être chargée.

Coût mesuré : une compilation par démarrage. Sur cette machine x86,
**0,53 s** et **1 139 690 octets** de sortie (voir la mesure de la voie A : même
commande, mêmes entrées). Sur un S20, la durée n'est pas mesurée ; le
compilateur du téléphone est celui de l'image vivo, donc plus proche de sa
politique que le nôtre.

Ce qu'il faut sur le téléphone, et qui est présent : `/system/bin/secilc`
(403 848 o, mode 0700), `plat_sepolicy.cil` (3 306 141 o),
`mapping/202604.cil` (234 191 o), `system_ext_sepolicy.cil` (923 920 o),
`vendor_sepolicy.cil` (423 637 o), `plat_pub_versioned.cil` (594 560 o), les
étiquettes genfs `202604`.

L'outil : `hw/sepolicy/precompiled.sh`.

```sh
sh hw/sepolicy/precompiled.sh --check  --tree work/vivo/root   # ne touche à rien
sh hw/sepolicy/precompiled.sh --apply  --tree work/vivo/root   # retire ce qui ne peut pas correspondre
sh hw/sepolicy/precompiled.sh --revert --tree work/vivo/root   # remet tout
```

`--check` applique les tests d'`init` dans son ordre, recalcule l'empreinte à
partir des CIL (la formule du §1) et écrit une ligne `INIT:`. Sorties mesurées
sur l'arbre réel :

```
odm  precompiled_sepolicy  plat=differ  system_ext=differ  product=differ  -> init rejects it (selinux.cpp:180)
vendor  precompiled_sepolicy  plat=differ  system_ext=differ  product=differ  -> init rejects it (selinux.cpp:180)
plat: hash 0756670a…c29f, recomputed from the CIL: same
system_ext: hash 962eb95a…980a, recomputed from the CIL: same
INIT: compile (odm/etc/selinux/precompiled_sepolicy rejected)
OK: the compile has its 6 files, mapping 202604
```

`--apply` ne retire que les précompilées que les empreintes rejettent (une
précompilée dont les trois empreintes correspondent est gardée : elle est plus
rapide qu'une compilation). Il range les fichiers sous
`<arbre>/.sepolicy-precompiled-backup/<partition>/`. Deux exécutions de suite
donnent `nothing to drop, already applied`, et `--revert` remet l'arbre
**identique au bit près** (`diff -r` vide) : les trois commandes sont
idempotentes et réversibles.

Pour le build : lancer `--apply` sur l'arbre `vendor/` + `odm/` extrait avant
l'empaquetage. Aucun binaire n'entre dans le dépôt : l'outil ne fait que
déplacer des fichiers dans l'arbre de travail.

## 5. Ce qui reste incertain

- **Le verdict est celui du code d'`init` et des fichiers réels.** Le premier
  `dmesg` est ce qui le confirmera sur un téléphone : il doit montrer
  `Compiling SELinux policy`, puis l'absence de `Unable to open SELinux policy`
  et de `Could not load policy`.
- La durée de la compilation sur l'appareil n'est pas mesurée. 0,53 s est la
  valeur de cette machine x86, avec un `secilc` différent de celui du
  téléphone. C'est un ordre de grandeur, pas une mesure du S20.
- La ligne `(policycap functionfs_seclabel)` de la politique vivo n'a pas été
  compilée ici ; elle est absente de la libsepol du banc. `init`, lui, utilise
  un `secilc` de la même version que sa politique : ce problème n'existe pas
  sur le téléphone.
- Le noyau doit accepter la version de politique produite (`-c`), et un
  service peut encore être refusé à l'exécution. Ce sont d'autres mesures, avec
  un téléphone.

## 6. Les fichiers

| Fichier | Rôle |
|---|---|
| `hw/sepolicy/precompiled.sh` | `--check`, `--apply`, `--revert` sur un arbre ; recalcul de l'empreinte ; idempotent |
| `docs/SEPOLICY-VENDOR.md` | cette page |
| `docs/SEPOLICY-PROBE.md` | la mesure précédente : la compilation est possible, pièce par pièce |
| `hw/sepolicy/probe/probe.sh` | la même réponse en une ligne (`OK` / `MANQUE: <fichier>`) |
