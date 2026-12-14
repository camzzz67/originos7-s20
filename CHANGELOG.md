# Journal des modifications

Ce journal suit [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/). Les
entrées sont classées de la plus récente à la plus ancienne. Ce qui a été
mesuré hors téléphone et ce qui reste non prouvé sont séparés.

## [non publié] — 2026-12-14

### Corrigé

- Le `code 46` sur un `super` correctement écrit était un faux positif. La
  relecture lisait la partition en blocs de 1 Mio avec `dd … count=` ; une
  lecture courte compte comme un bloc plein, donc le flux s'arrêtait avant la
  taille de l'image et le hash portait sur une plage plus courte. Elle lit
  maintenant les octets 0 … taille de `super.img` − 1 en une seule lecture
  (`head -c`, qui ne s'arrête pas sur une lecture courte), puis les compare à
  l'empreinte de l'image. L'installation enchaîne sur `boot` et `dtbo`
  (`assets/install-logical.sh:112-118`).
- Le banc de la relecture : `tools/install-test/super-readback.sh`, 10
  contrôles sur des fichiers, dont une cible tronquée et un flux à lectures
  courtes.

## [rom-v1] — 2026-12-13

### Ajouté

- VNDK v30 dans l'image : `com.android.vndk.v30.apex`, 114 761 728 octets,
  empreinte `af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b`,
  posé dans `/system/apex` avant l'emballage. Le build le télécharge et refuse
  une empreinte différente (`ci/vndk.sh`, `hw/vndk/fetch.sh`,
  `docs/VNDK-APEX.md`).
- Dégraissage en deux passes, puis dégraissage final : le `system` vivo passe
  de 9 348 MiB à 6 974 MiB (`ci/build6.sh`, `ci/build9.sh`, `docs/SOURCES.md`).
- GApps profil `playstore` : Play Store (`Phonesky`), `GoogleServicesFramework`
  et les services Play (apex GMS) sont écrits dans `product` avant le premier
  démarrage, avec leurs permissions privilégiées (`ci/build7.sh`,
  `hw/gapps/gapps-inject.sh`, `docs/GAPPS-MAGISK.md`).
- Nouvel installeur par partition logique : `system`, `system_ext`, `product`,
  `vendor` et `odm` étaient écrites une par une, puis relues et comparées
  (`assets/install-logical.sh`, `assets/updater-script`). **Remplacé depuis** :
  l'installateur actuel écrit `super.img` entier, table comprise, puis `boot`,
  puis `dtbo` (`assets/update-binary:98-101`,
  `assets/install-logical.sh:92-120`).
- Module look, plan B séparé de la ROM : module Magisk avec Lawnchair, deux
  fonds, la police Inter, quatre sons et un profil d'animations, avec retour
  arrière (`hw/look/`, `docs/LOOK.md`).
- Présentation publique : README en français, index de la documentation,
  crédits, licence et avertissement (`README.md`, `docs/INDEX.md`,
  `CREDITS.md`, `LICENSE`, `DISCLAIMER.md`).

### Vérifié hors téléphone

- Les cinq images se montent et `getfattr` lit `security.selinux` sur chaque
  fichier échantillonné : `system` 120/120, `system_ext` 120/120, `product`
  120/120, `vendor` 120/120, `odm` 10/10 (`docs/STATUS.md`).
- Les labels de `system` correspondent à l'image vivo d'origine sur les
  36 fichiers communs de l'échantillon, `product` sur 96, `system_ext` sur 120
  (`docs/STATUS.md`).
- L'apex VNDK v30 est dans l'arbre puis dans l'image, avec la même empreinte
  (`reports/last-run.md`).
- Le module look passe 55 contrôles sans téléphone (`hw/look/selftest.sh`) et
  l'outil d'application sur un arbre d'essai en passe 59
  (`hw/look/selftest-apply-look.sh`, `hw/look/README.md`).

### Non prouvé

- Le premier démarrage sur un S20 réel : aucun relevé (`docs/STATUS.md`).
- Écran, tactile, luminosité, Wi-Fi, Bluetooth, téléphonie, données, audio,
  caméra, capteurs, empreinte, Play Store et root : aucun relevé sur
  l'appareil (`docs/ETAT-DES-FONCTIONS.md`).
- Le module look n'a pas encore été flashé et le lanceur n'a pas encore été
  vu à l'écran (`docs/LOOK.md`).
- Play Integrity et les applications bancaires sont attendus en échec, à cause
  du bootloader déverrouillé et du `vbmeta` patché
  (`docs/ETAT-DES-FONCTIONS.md`).

## [v0.1.0-pre] — 2026-12-12

Première pré-version. Le zip se construit, les cinq images sont mesurées et
leurs labels sont relus.

### Ajouté

- Un zip flashable unique et un miroir en quatre parties.
- `super.img` construit avec `lpmake`, 8 996 MiB, dans le budget du S20.
- Sauvegarde de `boot` et `dtbo` par l'installateur.
- Contrôle du modèle dans l'installateur : SM-G980F et SM-G981B seulement.
- Labels SELinux écrits dans les images avec `mkfs.erofs --file-contexts`.

### Vérifié

- Labels relus par un montage `erofs` du noyau, sur l'image construite et sur
  l'image d'origine.

### Non prouvé

- Aucun démarrage sur un téléphone.
