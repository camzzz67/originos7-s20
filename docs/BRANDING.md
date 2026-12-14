# Branding : propriétés modifiables

Les propriétés viennent du `build.prop` de `system` ou `product`. Le build pose
déjà l'identité S20 dans `ci/brand.sh` :

- `ro.product.model`, `ro.product.system.model`, `ro.product.vendor.model`,
  `ro.product.odm.model` = `S20`
- `ro.product.device`, `ro.product.system.device` = `x1s`
- `ro.build.display.id` = `Origin OS 7 for S20 by camzzz | TikTok: flobrg59`
- `ro.build.flavor` = `camzzz_x1s-user`
- `ro.camzzz.rom`, `ro.camzzz.author`, `ro.camzzz.tiktok`

`ro.build.display.id` porte la ligne de build. Ce n'est pas le nom du modèle.

Une propriété fausse peut bloquer le démarrage. Change une propriété à la fois,
flashe, démarre, lis `getprop`, puis passe à la suivante. Garde une sauvegarde
de `boot` et `dtbo` et le zip d'origine pour revenir.

## Ce qu'on peut changer

| Propriété | Effet | Risque |
|---|---|---|
| `ro.product.model` | Nom du modèle affiché. Déjà `S20` | Faible. Certaines applis lisent ce nom |
| `ro.product.brand` | Marque affichée | Faible |
| `ro.product.manufacturer` | Fabricant affiché | Faible |
| `ro.product.marketname` | Nom commercial dans `À propos` | Faible si l'app de réglages lit cette clé |
| `ro.soc.manufacturer` | Fabricant du processeur dans `À propos` | Faible |
| `ro.soc.model` | Processeur affiché, par exemple `Exynos 990` | Faible |
| `ro.build.display.id` | Ligne de build affichée | Faible. Déjà posée par le build |

`ro.soc.manufacturer` et `ro.soc.model` ne pilotent que l'affichage. Le nom du
SoC dans le noyau ne change pas.

Pour afficher « Origin OS 7 », il faut savoir quelle clé lit l'écran `À propos`.
Si c'est `ro.vivo.os.version` (voir la liste à ne pas toucher), un changement de
propriété ne suffit pas : il faut modifier l'app ou le framework. Ne pas inventer
une clé au hasard.

## Ce qu'il ne faut pas toucher

| Propriété | Pourquoi |
|---|---|
| `ro.build.fingerprint` | Sert au matching `vendor`/`system`, à dexopt, au Play Store et à l'attestation. Une valeur incohérente casse le boot ou les services |
| `ro.build.version.sdk` | Version d'API attendue par le framework et les applis. La changer ne change pas le système |
| `ro.product.cpu.abilist`, `abilist32`, `abilist64` | Doit refléter les bibliothèques réellement présentes. Une valeur fausse provoque des erreurs natives |
| `ro.hardware` | Choisit les HAL chargés par `hwservicemanager`. Une valeur fausse laisse des services absents |
| `ro.board.platform` | Lu par l'init du `vendor` et par les modules noyau |
| `ro.product.device`, `ro.product.name` | Lus par VINTF, l'installateur et le `vendor`. Le build les met à `x1s` : garder `x1s`, ne pas mettre un autre nom de code |
| `persist.*` | Écrit une fois, survit au flash. Une mauvaise valeur est difficile à récupérer |
| `ro.vivo.*` | Lus par le framework vivo, l'IMS, le compte et la caméra. Les changer casse ces services. Pour un autre libellé, patcher l'app concernée |

## Méthode de test

1. Une propriété par build.
2. Noter la valeur avant et après : `adb shell getprop <clé>`.
3. Vérifier le démarrage complet, pas seulement le logo.
4. Si le téléphone ne démarre plus : restaurer `boot` et `dtbo`, ou flasher le
   firmware stock.
5. Écrire le résultat dans `docs/STATUS.md` et, si le correctif est testé, dans
   `docs/FEASIBILITY.md` section « Ce qui a changé depuis ».
