# Journal des demandes

Carnet de bord du projet : chaque demande de Matt, ce qu'elle visait, ce
qu'elle a donné. Du plus ancien au plus récent. Les heures sont en UTC.

## 1. Cadrage du projet

**Demande.** Créer un dépôt propre pour porter OriginOS 7 (vivo X500) sur
Samsung Galaxy S20 `x1s`, avec un README bilingue, le branding `Origin OS 7 for
S20 by camzzz | TikTok: flobrg59`, et `ro.product.model=S20`.

**But.** Poser les bases : structure du dépôt, documentation, périmètre
(SM-G980F / SM-G981B uniquement).

**Résultat.** Dépôt `originos7-s20` créé, README EN/FR/ZH, LICENSE MIT,
`docs/` (base, méthode, flash, suivi, firmware, branding, build sans PC),
boutons de langue. Aucune image produite à ce stade.

## 2. Analyse des sources

**Demande.** Vérifier ce que contient vraiment l'OTA vivo et le zip ArtisanROM,
et dire si le portage est possible.

**But.** Connaître les tailles et le format avant de promettre quoi que ce soit.

**Résultat.** L'OTA (`17.0.14.9.W10.V000L1`) fait ~12 570 Mo et contient un
`payload.bin` A/B avec `system`, `product`, `system_ext` en erofs. ArtisanROM
Aether 4.0.2 fournit `vendor` (1 019 Mo), `odm`, `boot` (64 Mo) et `dtbo`
(8 Mo). Constat bloquant : `system` vivo fait 9 348 Mo, le budget `super` du S20
est de 8 996 Mio. Il faut dégraisser.

## 3. Premier pipeline de build

**Demande.** Construire les images et un zip flashable, sans PC, dans le cloud.

**But.** Obtenir un `super.img` qui tienne dans le budget.

**Résultat.** Scripts `ci/build2.sh` à `ci/build13.sh` et workflow GitHub
Actions. Plusieurs itérations : extraction erofs, dégraissage, `mkfs.erofs`,
`lpmake`, assemblage du zip. Le premier `system.img` reconstruit fait 9 348 Mo,
puis 7 249, puis 6 922 Mo après deux passes de dégraissage.

## 4. Réduction des tailles

**Demande.** Faire tenir `system` dans le budget sans casser le système.

**But.** Retirer les paquets vivo inutiles sans toucher au framework.

**Résultat.** `ci/debloat.txt` + listes dans `build6.sh` et `build9.sh` :
paquets contenant `vivo`, `jovi`, `bbk`, `iqoo`, plus LiveWallpaperBoxRes,
GameCube, NightPearlUI, HiBoard, VoiceWakeup, VivoThemeRes, BBKAppStore.
Total des cinq partitions : 8 660 Mio sur 8 996.

## 5. `super.img` et zip TWRP

**Demande.** Produire une ROM flashable, pas seulement des images.

**But.** Un zip qui s'installe dans TWRP et écrit toutes les partitions.

**Résultat.** `lpmake` construit `super.img` (8 996 Mio). `build12.sh` assemble
le zip avec le `update-binary` d'Artisan, `update_dynamic_partitions`, les
images erofs brutes pour system/product/system_ext et les sdat d'origine pour
vendor/odm. `img2sdat` est abandonné (modules Python absents sur le runner).

## 6. Publication de la release

**Demande.** Mettre la ROM dans les releases GitHub et documenter taille et
SHA256.

**But.** Une page de téléchargement publique.

**Résultat.** Release `v0.1.0-pre` avec 4 parties de 1 900 Mo + `sha256.txt`.
GitHub plafonne un fichier de release à 2 Go, donc le zip complet ne peut pas y
être en un seul morceau.

## 7. Objectif resserré par Matt

**Demande.** « Faire le repo complet, la ROM dans les releases, juste flasher
le zip et reboot system et avoir Origin OS 7. » Pas de recollage, pas d'images
une par une. Trois chantiers : un seul fichier, prouver les labels SELinux,
rédduire le risque du premier boot.

**But.** Rendre la ROM utilisable par une personne qui ne veut rien comprendre
au portage.

**Résultat.**
- Zip unique hébergé sur gofile (GitHub refuse un asset de 7 Go).
- `assets/updater-script` : contrôle modèle, sauvegarde `boot`/`dtbo` dans
  `/sdcard/OriginOS7-backup/` avant écriture.
- `docs/INSTALL.md` : installation et retour arrière complets.
- Première preuve des labels par montage noyau.

## 8. Découverte du défaut des labels

**Demande.** Prouver les labels SELinux autrement que par `getfattr`, et
corriger s'ils sont faux.

**But.** Sans labels corrects, le zip flashe puis laisse un écran noir.

**Résultat.** Le montage noyau montre que **tous** les fichiers sortent en
`u:object_r:system_file:s0`, y compris `bin/app_process64`. Cause : les chemins
de `plat_file_contexts` étaient réécrits sans le préfixe `/system/`, donc
chaque règle précise ratait et la règle générale s'appliquait.

## 9. Correction et nouvelle image

**Demande.** Corriger et relivrer.

**But.** Avoir `zygote_exec` sur `app_process64`, `toolbox_exec` sur `toybox`,
`file_contexts_file` sur `plat_file_contexts`.

**Résultat.** `build9.sh` utilise `--file-contexts` avec les chemins d'origine
et `--mount-point=/system`. Nouveau run : les trois types spécifiques sortent
correctement, plus `system_file` sur les jars et les props. Zip reconstruit,
nouveau lien gofile, README/INSTALL/STATUS/CHANGELOG/RELEASE_NOTES mis à jour.

## 10. Contrôle de complétude du zip

**Demande.** Vérifier que rien ne manque dans le zip.

**But.** Éviter un zip incomplet qui flashe à moitié.

**Résultat.** `build12.sh` liste les 13 fichiers obligatoires et refuse de créer
le zip si un seul est absent ou vide. `build13.sh` contrôle aussi les labels de
`product.img`. `build7.sh` reconstruit `product.img` avec ses contextes
(`product_file_contexts`, sinon règle générale `system_file`).

## 11. Pack de reprise

**Demande.** Préparer un pack pour un autre agent IA sur la machine de Matt,
avec le S20 branché en TWRP.

**But.** Que l'agent suivant puisse continuer sans rien redemander.

**Résultat.** `docs/HANDOFF.md`, ce journal, `handoff/GET-THE-ROM.txt`, et
`handoff/OriginOS7-S20-handoff.zip` construit par le workflow `handoff.yml`
(le dépôt sans binaires, avec les rapports et les scripts). Section
« Continue on your machine » dans le README.

## 12. Ce que ces demandes n'ont pas donné

- Aucune fonction mesurée sur un téléphone (écran, Wi-Fi, appels, caméra…).
- Le portage peut encore échouer sur VINTF, HAL caméra, IMS ou empreinte.

Ces points sont dans `docs/STATUS.md` et dans la section 10 de
`docs/HANDOFF.md`.
