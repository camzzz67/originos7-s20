# `hw/vivo/` — neutraliser les services vivo sur le S20

Ce dossier coupe les services vivo qui ne peuvent pas marcher sur un `vendor`
Samsung `x1s`. Il ne touche ni `hw/vendor/`, ni `hw/boot/`, ni `hw/display/`,
ni `ci/`.

Le raisonnement, les mesures et les chiffres sont dans
[docs/VIVO-SERVICES.md](../../docs/VIVO-SERVICES.md).

## Le script

```sh
# lire seulement, ne rien écrire
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --check

# appliquer : renomme 22 fichiers .rc en .rc.off
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --apply

# retirer aussi les 11 paquets de targets/packages-off.tsv
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --apply --with-packages

# remettre tout en place
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --revert
```

`--tree` est la racine de l'image montée : `<tree>/system`, `<tree>/vendor`.

| Point | Comportement |
|---|---|
| Écriture | seulement avec `--apply` ou `--revert` ; `--check` n'écrit rien |
| Idempotent | un second `--apply` répond `deja neutralise` et ne change rien |
| Garde | refuse (code 3) si `system/build.prop` n'a pas `ro.build.version.sdk=37` et `ro.system.build.fingerprint=vivo/`, ou si `system/etc/init/hw/init.rc` ou `system/etc/init/vdfs.rc` manquent |
| Cible absente | erreur (code 2), sauf si le script l'a déjà déplacée : un mauvais arbre ne passe pas pour « déjà fait » |
| Sauvegarde | `../vivo-off-<arbre>/` par défaut, jamais dans l'arbre ; `--backup` pour choisir |
| Paquets | déplacés dans la sauvegarde, avec leur taille ; `--revert` les remet |

## Les deux listes

| Fichier | Contenu |
|---|---|
| `targets/services-off.tsv` | 22 fichiers `.rc` de `/system/etc/init`, avec le nom du service et la raison |
| `targets/packages-off.tsv` | 11 paquets, avec le chemin, la raison et la taille mesurée |

Une ligne n'entre dans ces listes que si le fichier ou le paquet est lu dans
l'image vivo réelle. Ajouter une ligne « parce que ça a l'air vivo » est
interdit : `docs/DEBLOAT.md` rappelle pourquoi.

## Ce que le script ne fait pas

- Il ne coupe pas les 29 `.rc` MediaTek de `system_ext/etc/init` : ce sont des
  services de la plateforme vivo, pas des services vivo nommés. Les couper
  demande un test, et ce n'est pas la demande du propriétaire.
- Il ne garde pas le partage de fichiers, la boutique, le cloud, les thèmes,
  la musique et `JoviIme` : il ne les touche pas du tout.
- Il ne reconstruit pas l'image. Lancer `ci/` après, et exclure le dossier de
  sauvegarde.
- Il ne dit rien du comportement de l'image sur le téléphone : il compare des
  fichiers et des lignes `.rc`.
