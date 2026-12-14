# `hw/look/` — l'aspect OriginOS sur une base AOSP (plan B)

Ce dossier est le plan B du port : **une base AOSP qui démarre déjà**
(LineageOS 24.0, Evolution X) reçoit un zip qui installe un lanceur libre, des
fonds d'écran, une police et des sons qui sont à nous, et un profil de
réglages. Rien de vivo n'est copié, rien de la base n'est remplacé.

Le système visé étant **OriginOS 7 vivo**, le dossier porte aussi
`apply-look.sh`, qui travaille sur un **arbre vivo extrait** et n'y écrit que
les clés de réglages dont le nom *et* le lecteur sont prouvés : flou, échelles
d'animations, bornes de taux. Le zip Magisk reste le plan B AOSP ; l'outil est
le chemin vivo. Le tableau des clés et la preuve de chacune sont dans
[docs/LOOK.md](../../docs/LOOK.md) section 4.

L'analyse, les licences et les limites sont dans
[docs/LOOK.md](../../docs/LOOK.md). Lire le document avant les fichiers : il
sépare ce qui est récupérable légalement, ce qui est récupérable
techniquement, et ce qui restera différent.

**Rien ici n'a été flashé sur un S20.** Ce qui est prouvé l'est par
`selftest.sh`, sur un faux téléphone.

## Le zip, en une phrase

`out/OriginOS7-look-<version>.zip` est un **module Magisk**. Il ne contient
aucun arbre `system/` : au démarrage suivant, il installe Lawnchair, le pose
comme accueil, copie les fichiers sur la carte SD et applique trois réglages
d'animation, après avoir sauvé ce qu'il remplace. Le retirer dans l'app Magisk
remet tout en place.

Un paquet Magisk se flashe dans l'app Magisk, pas dans TWRP. C'est ce qui
permet « sans rien casser » : aucun fichier système n'est écrit, donc aucun
label SELinux n'est perdu et le démarrage ne dépend pas de ce zip.

## Contenu

| Chemin | Ce que c'est | Prêt |
|---|---|---|
| `sources.tsv` | chaque fichier tiers : URL figée, SHA-256, taille, licence, droit de redistribution | oui |
| `fetch-sources.sh` | télécharge, vérifie le SHA-256, la taille et le contenu, refuse une licence qui interdit la redistribution | oui |
| `build-look-zip.sh` | assemble le module et écrit le zip ; `--stub` pour un test sans réseau | oui |
| `module/` | `module.prop`, `customize.sh`, `service.sh`, `uninstall.sh`, `lib/` | oui |
| `module/lib/settings.tsv` | le profil de réglages écrit sur l'appareil (animations) | oui |
| `profile/look-profile.sh` | même chose par adb, sans Magisk ; densité, taux, thème sombre en option | oui, avec un appareil |
| `sounds/gen-tones.py` | génère les quatre sons (aucune sample tierce) | oui |
| `wallpapers/gen-wallpapers.py` | dessine les deux fonds 1440x3200 (dégradé, halos, vignettage), MIT | oui |
| `licenses/` | licences et sources de ce qui voyage dans le zip | oui |
| `check/check-device.sh` | rapport en lecture seule sur le téléphone | oui, avec un appareil |
| `apply-look.sh` | arbre vivo extrait : `--check`, `--apply`, `--revert` ; n'écrit que les clés prouvées du §4.0 de `docs/LOOK.md` | oui, sans téléphone |
| `selftest-apply-look.sh` | 59 contrôles sur un arbre d'essai : refus, application, idempotence, annulation avec `cmp` octet pour octet | oui |
| `selftest.sh` | 55 contrôles sans téléphone : syntaxe, images et sons, build reproductible, application et retour arrière sur un faux appareil, refus | oui |
| `verify-look.sh` | relit `SHA256SUMS` | oui |

## Les trois commandes

```sh
bash hw/look/fetch-sources.sh      # Lawnchair + Inter, SHA-256 vérifié
bash hw/look/build-look-zip.sh     # out/OriginOS7-look-1.0.0.zip
bash hw/look/selftest.sh           # ce qui est prouvable sans téléphone

# arbre vivo extrait (OriginOS 7), sans téléphone :
bash hw/look/apply-look.sh --check  --tree DIR
bash hw/look/apply-look.sh --apply  --tree DIR
bash hw/look/apply-look.sh --revert --tree DIR
bash hw/look/selftest-apply-look.sh
```

Puis, sur le téléphone : app Magisk → Modules → Installer depuis le stockage →
`OriginOS7-look-1.0.0.zip` → redémarrer. Et pour lire le résultat :

```sh
bash hw/look/check/check-device.sh
```

Sans Magisk, même payload par adb :

```sh
bash hw/look/profile/look-profile.sh --apply
bash hw/look/profile/look-profile.sh --revert
```

## Ce que ce dossier ne fait pas

- Il ne touche ni à `ci/`, ni à `assets/`, ni à `hw/boot/`, ni à
  `hw/display/`. Le taux de rafraîchissement réel reste la décision de
  `hw/display/` ; ici on ne lit que les deux bornes de réglage.
- Il ne remplace pas la police du système : `fonts.xml` est le chemin le plus
  court vers une ROM qui ne démarre plus.
- Il ne force pas le flou : `apply-look.sh` autorise celui de vivo
  (`disable_window_blurs=0`, propriété de SurfaceFlinger) et ne dessine rien.
  La bascule «高级材质» du système vivo n'a pas de clé publique : elle se
  touche à la main.
- Il ne promet pas un look identique. Les icônes, la police `vivo Sans`, les
  sons et les composants atomiques d'OriginOS sont propriétaires ; la
  section 5 de `docs/LOOK.md` dit ce qui restera différent.

## Les deux pièges rencontrés, écrits ici pour ne pas les rechercher

1. `grep -q` dans un pipeline casse un script en `set -o pipefail` : `grep`
   ferme le tube après la première correspondance, et le statut du pipeline
   devient 141. `fetch-sources.sh` compte les lignes au lieu de s'arrêter au
   premier résultat.
2. En `sh`, les variables sont globales. `look_copy` utilisait `src` et
   `dest`, qui écrasaient le paramètre `src` de `look_files_place` : après le
   premier fichier, la boucle cherchait dans un fichier au lieu d'un dossier.
   Les variables internes sont préfixées `_`.
