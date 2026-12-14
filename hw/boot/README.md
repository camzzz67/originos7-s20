# `hw/boot/` — le kit de démarrage

Outils et cibles pour faire démarrer le système vivo sur le `vendor` Samsung
`x1s`. Le raisonnement, les sources et les limites sont dans
[docs/BOOT-PATCHES.md](../../docs/BOOT-PATCHES.md).

**Rien ici n'a été testé sur un S20.** Les scripts ont été essayés sur un arbre
de test et sur un petit DEX construit pour l'occasion. Aucun téléphone n'a
démarré avec ce kit.

## Ordre

| Ordre | Script | Ce qu'il change | Annulation |
|---|---|---|---|
| 1 | `01-boot-triplet.sh` | `system/bin/init`, `system/lib64/libfs_mgr.so`, `system/lib64/libfs_mgr_binder.so` | `--revert` |
| 2 | `02-vivo-services.sh` | retire les paquets de `targets/vivo-services.tsv` | `--revert` |
| 3 | `03-framework-smali.sh` | `services.jar` : `LogicalDisplayMapper` ; `framework.jar` : `PrebakedSegment.getEffectId` | `--revert` |
| 4 | `04-radio-ims.sh` | matrice VINTF radio, puis APK IMS patché si fourni | `--revert` |
| — | `verify-boot-kit.sh` | ne modifie rien | — |

Chaque script est en simulation par défaut. Il faut `--apply` pour écrire.
`--revert` remet les fichiers d'origine et efface ses lignes d'état.

Les fichiers de ce dossier sont livrés en mode 644 dans le dépôt. Lancer avec
`bash hw/boot/<script>.sh`, pas avec `./<script>.sh`.

## Usage

```sh
# 1. remplacer le trio de boot (inspecter d'abord, puis un fichier par essai)
bash hw/boot/01-boot-triplet.sh --tree out --source /chemin/vers/base-x1s
bash hw/boot/01-boot-triplet.sh --tree out --source /chemin/vers/base-x1s --only init --apply
bash hw/boot/01-boot-triplet.sh --tree out --only init --revert

# 2. retirer le service qui boucle
bash hw/boot/02-vivo-services.sh --tree out --apply

# 3. patcher le framework (baksmali et smali sont requis)
export BAKSMALI=/chemin/baksmali.jar
export SMALI=/chemin/smali.jar
# lire les méthodes candidates avant de choisir
bash hw/boot/03-framework-smali.sh --tree out --target display --list-candidates
bash hw/boot/03-framework-smali.sh --tree out --target display --apply
bash hw/boot/03-framework-smali.sh --tree out --target vibration --apply

# 4. radio et IMS
bash hw/boot/04-radio-ims.sh --tree out --apply

# contrôle, sans rien écrire
bash hw/boot/verify-boot-kit.sh --tree out
```

`01` inspecte chaque fichier avant de le remplacer : architecture, type,
`SONAME`, bibliothèques réclamées, marqueur Android, SDK des deux
`build.prop`. Verdicts : `COMPATIBLE`, `DOUTEUX`, `INCOMPATIBLE`. Un
`DOUTEUX` demande `--accept-risky`. Un `INCOMPATIBLE` n'est jamais installé.
Si aucun fichier n'est `COMPATIBLE`, rien n'est écrit.

`03` ne devine pas la méthode : sans `--method`, il utilise l'unique méthode
candidate, ou s'arrête avec la liste et les signatures. `--list-candidates`
affiche cette liste sans rien modifier.

`03` a besoin de `java`, `baksmali` et `smali`. Les deux jarres se prennent sur
<https://github.com/baksmali/smali/releases> (`baksmali-*-fat-release.jar` et
`smali-*-fat-release.jar`). On peut aussi passer `--baksmali <jar>` et
`--smali <jar>`.

## État et annulation

Les scripts écrivent dans `<tree>/.boot-kit/` :

| Chemin | Contenu |
|---|---|
| `applied.tsv` | une ligne par action, avec les empreintes SHA-256 |
| `backup/` | les fichiers d'origine, au même chemin relatif |
| `work/` | espace de travail smali, supprimable |

`--revert` restaure depuis `backup/`. Le patch 5 porte sur `services.jar`, le
patch 6 sur `framework.jar` : `--revert` sur une cible ne remet que son jarre
et efface ses propres lignes.

Avec `01 --only <fichier> --revert`, seul ce fichier revient en arrière. Les
autres lignes restent. C'est ce qu'il faut pour un essai fichier par fichier.

Le dossier `.boot-kit/` est un état de travail. Il ne doit pas entrer dans
l'image finale : `ci/` reconstruit les images à partir des fichiers, pas de ce
dossier.

## Ce que le kit ne fait pas

- Il ne construit pas le zip, ne flashe rien, ne touche pas à `ci/`.
- Il ne prouve pas que les trois fichiers de boot conviennent à Android 17.
  Voir la section 3 de `docs/BOOT-PATCHES.md`.
- Il ne lie pas l'IMS au framework : la ressource `config_ims_mmtel_package`
  est dans `Telephony.apk`, et son nom de paquet vivo se lit sur le téléphone.
- Il ne corrige pas SELinux. Un arbre extrait perd les labels ; il faut monter
  l'image pour les vérifier.

## Règles

- Ne pas écrire « démarre » avant un boot réel sur SM-G980F ou SM-G981B.
- Ne pas appliquer deux patchs sans redémarrer entre les deux.
- Ne pas lancer `--revert` sur un arbre où quelqu'un a modifié les fichiers
  depuis : `verify-boot-kit.sh` le signale avant.
- Un fichier `DOUTEUX` accepté avec `--accept-risky` ne vaut pas une preuve.
  Noter le verdict et la raison dans le rapport de build.
