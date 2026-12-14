# Services du premier démarrage

Ce que le premier démarrage doit servir, garder ou retirer. Trois fichiers :

| Fichier | Rôle |
|---|---|
| [`hw/vendor/gaps/boot-services.tsv`](../hw/vendor/gaps/boot-services.tsv) | la liste : une ligne par entrée de la matrice, l'action, la raison |
| [`hw/vendor/gaps/apply-gaps.sh`](../hw/vendor/gaps/apply-gaps.sh) | écrit la liste dans un arbre, ou lit l'image et écrit la matrice ailleurs |
| [`hw/vendor/gaps/serve-required.py`](../hw/vendor/gaps/serve-required.py) | mesure la paire et produit la liste |

La liste n'est pas une opinion : chaque ligne vient de la sortie de
`serve-required.py` sur la vraie paire, `vendor` LineageOS 24.0 `x1s` et système
vivo `PD2609` (OriginOS 7, Android 17) lu depuis son OTA. Le détail des preuves
est dans [`VENDOR-GAPS.md`](VENDOR-GAPS.md) §2bis.

## Les neuf entrées

| Entrée | Action | Raison |
|---|---|---|
| `android.frameworks.sensorservice@1.0::ISensorManager/default` | servir | déclarée par vivo, `system/etc/vintf/manifest.xml`, `max-level="8"` |
| `android.hidl.memory@1.0::IMapper/ashmem` | servir | déclarée par vivo, `max-level="7"` |
| `android.system.wifi.keystore@1.0::IKeystore/default` | servir | déclarée par vivo |
| `android.hidl.allocator@1.0::IAllocator/ashmem` | servir | déclarée par vivo, fragment `allocator@1.0-service.xml` |
| `android.hidl.manager@1.0::IServiceManager/default` | remplacer par `1.2` | vivo sert 1.2 ; la matrice demande 1.0, une offre 1.2 couvre 1.0 |
| `android.frameworks.displayservice@1.0::IDisplayService/default` | retirer | absente des 19 manifestes vivo, aucune bibliothèque ; le `vendor` ne la lie pas |
| `android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default` | retirer | même constat |
| `android.hardware.graphics.composer@2.1::IComposer/vr` | retirer | aucun manifeste vivo ne déclare `composer`, ni l'instance `vr` ; le `vendor` a `2.4/default` |
| `android.hidl.token@1.0::ITokenManager/default` | retirer | déclarée par vivo, mais son `hwservicemanager` refuse de l'enregistrer |

## Ce que le système fait déjà bien tout seul

Quatre des neuf entrées n'ont besoin d'aucune écriture : vivo les déclare et les
sert. Le `vendor` exigera donc des HAL que le système fournit :

- les capteurs (`sensorservice`), la mémoire HIDL (`hidl.memory`), le magasin de
  clés Wi-Fi (`wifi.keystore`) et le partage ashmem (`hidl.allocator`).

Deux remarques, parce qu'elles changent la lecture de l'ancien document :

- `hidl.allocator` était annoncée comme « non servie ». C'était vrai du système
  LineageOS, faux de vivo. Le risque annoncé tombe : le seul client du `vendor`
  (`android.hardware.neuralnetworks@1.3-service.eden-drv`) trouvera un service.
- `hwservicemanager` de vivo est le seul binaire qui parle de `hidl.token`, et
  il en parle pour refuser : « Not registering android.hidl.token service
  because it is no longer supported ». La déclaration de vivo est périmée.

## Les deux retraits qui surprennent

- **`composer@2.1::IComposer/vr`** : `/vr` est l'instance du casque. Ce téléphone
  n'en a pas. L'affichage passe par `hwc3` AIDL côté `vendor`, et vivo ne déclare
  aucun `composer` du tout. L'entrée vient de l'arbre commun `universal9830`.
- **`hidl.token`** : le `vendor` la lie (`lib64/libmedia_omx.so`). Le retrait ne
  crée pas l'échec, il le rend visible dans la matrice : l'échec existe déjà à
  l'exécution, puisque Android 17 refuse d'enregistrer le service. La ligne
  `remove` écrit cette situation au lieu de la taire.

## Comment appliquer

```sh
# 1. lire seulement : la matrice demanderait-elle un changement ?
bash hw/vendor/gaps/apply-gaps.sh --check  --tree work/vendor/root

# 2. écrire l'arbre (garde <matrice>.orig et un état JSON)
bash hw/vendor/gaps/apply-gaps.sh --apply  --tree work/vendor/root

# 3. revenir en arrière, avec vérification du sha256
bash hw/vendor/gaps/apply-gaps.sh --revert --tree work/vendor/root

# 4. sur l'image, sans l'extraire : la matrice est lue dedans
bash hw/vendor/gaps/apply-gaps.sh --check --vendor-img work/vendor/vendor.img \
    --system-img work/system.img --system-img work/system_ext.img

# 5. l'image n'est pas modifiable en place : la matrice corrigée sort dans un dossier
bash hw/vendor/gaps/apply-gaps.sh --apply --vendor-img work/vendor/vendor.img --out out/vendor
```

`--system-img` est facultatif. Donné, il vérifie chaque ligne `serve` contre les
manifestes de l'image : une entrée marquée `serve` que le système n'offre pas
fait échouer la commande.

Codes de sortie : 0 rien à faire ou fait, 1 erreur d'usage ou de fichier,
2 vérification ratée, 3 un changement est nécessaire (`--check`).

## Garanties du script

- le script n'écrit que ce que la liste dit : aucune décision, aucun nom deviné ;
- `--check` ne modifie rien, même pas un fichier temporaire dans l'arbre ;
- il est idempotent : un second `--apply` écrit « RIEN A CHANGER » et sort 0 ;
- `--apply` garde `<matrice>.orig`, écrit `<matrice>.boot-services.json`
  (empreintes avant et après, entrées retirées, remplacées, servies, raisons) ;
- `--revert` remet l'original et compare son sha256 à celui de l'état ;
- une ligne `serve` ou `replace` qui ne trouve pas son entrée arrête tout :
  la liste et la matrice ont divergé, rien n'est écrit ;
- une ligne `remove` dont l'entrée a déjà disparu est normale, pas une erreur.

Mesure du 2026-12-13 sur l'arbre réel : 9 entrées deviennent 5, 34 lignes
changées, sha256 `eefdf0657bcbfd19` → `95d30bcb4aabf4a8`, puis retour à
`eefdf0657bcbfd19…` par `--revert`, identique à l'original au `cmp`.

## La limite honnête

Cette configuration dit ce que les fichiers exigent ; elle ne dit pas ce que
fera l'appareil. Ce qui reste dehors :

1. **SELinux.** La politique précompilée du `vendor` porte l'empreinte de son
   système d'origine. Celle de vivo sera différente ; `init` devra reconstruire
   la politique. C'est la première cause d'échec probable, et rien ici ne la
   corrige.
2. **Les matrices de compatibilité de vivo ne sont pas lisibles** : seuls ses
   manifestes le sont. Une entrée peut donc être exigée par le système sans que
   ce document le sache, dans l'autre sens.
3. **213 fichiers du `vendor`** et une partie de `/system/bin` ne se décodent pas
   (blocs LZ4 décalés). Un « absent » veut dire « absent des fichiers lus ».
4. **Les binaires.** `hidl.manager` 1.2, `hidl.token` refusée, `allocator` servie :
   les trois reposent sur des chaînes lues dans des binaires, pas sur un essai.
5. **Le reste du système.** Le framework vivo appelle ses propres services
   `vendor.vivo.*` et ses extensions Samsung d'origine. Ce `vendor` ne les a pas.
