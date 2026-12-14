# Index de la documentation

Les pages de `docs/` sont classées par thème, `INDEX.md` compris. Aucune
page n'a été supprimée : les pages périmées et les doublons restent en place,
avec une marque dans la colonne « Remarque ». Les liens cassés seraient un
défaut d'index, pas une raison de retirer une page.

Légende des remarques :

- **référence** : page à jour, qui fait foi sur son sujet.
- **doublon** : recouvre une autre page. La page indiquée reste la référence.
- **périmé** : contredit un fichier du dépôt. À lire pour l'historique.
- **anglais** : texte en anglais, non traduit.
- **publication** : chiffres et liens gérés par le travail de release.

## 1. Installation, flash et retour arrière

| Page | Sujet | Remarque |
|---|---|---|
| [`INSTALL.md`](INSTALL.md) | méthode de flash, rollback, partitions écrites | **anglais**. Il décrit l'ordre réel : `super` entier, puis `boot`, puis `dtbo`. Ses lignes `Size` et `SHA256` sont celles du dernier build, que `tools/release/verify-zip.sh` lit avant de publier. |
| [`INSTALL-FR.md`](INSTALL-FR.md) | notice pour le téléphone seul, sans PC | **référence** pour le propriétaire. Son chapitre 0 date du 13 décembre 2026 : à revérifier au moment de la publication. |
| [`QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md) | que faire quand le téléphone ne démarre pas, TWRP, Odin | **référence**. Son chapitre 11 donne les codes `E3004`, `E5001`, `E5002`, `E1100`, `E1001` et les codes internes 30 à 41 (`E1030`–`E1041`). |
| [`RESTORE-PARTITIONS.md`](RESTORE-PARTITIONS.md) | zip de restauration de la table `super` d'origine | **référence** |
| [`PARTITIONS.md`](PARTITIONS.md) | tailles réelles de `boot` et `super` du `x1s`, sources, CSC, révision, écart de 4 MiB | **référence** |
| [`BASE.md`](BASE.md) | remettre la base ArtisanROM depuis TWRP | **référence** |
| [`FLASH-MODE.md`](FLASH-MODE.md) | écrire chaque partition sur son périphérique, sans réécrire `super` | **référence** |
| [`FLASH-MODE-PROCEDURE.md`](FLASH-MODE-PROCEDURE.md) | procédure TWRP, retour arrière et limites de `hw/flash/` | **doublon partiel** de `FLASH-MODE.md` : c'est son mode d'emploi. |
| [`PREFLIGHT.md`](PREFLIGHT.md) | liste de contrôles avant un flash | **référence** |
| [`DOWNLOAD.md`](DOWNLOAD.md) | liens, tailles et empreintes de la release | **publication** : les chiffres sont réécrits par `tools/release/update-docs.sh`. Ne pas éditer à la main. |
| [`PC-TEST.md`](PC-TEST.md) | tester et flasher depuis un PC en USB | **référence** |
| [`AUDIT.md`](AUDIT.md) | audit de l'installateur : ce que le zip écrit | **référence** |

## 2. Diagnostic

| Page | Sujet | Remarque |
|---|---|---|
| [`BOOT-DIAG.md`](BOOT-DIAG.md) | collecte des preuves d'un démarrage raté, verdict en français | **référence** |
| [`DIAG.md`](DIAG.md) | diagnostic depuis un PC avec `adb`, un seul fichier | **référence** |
| [`DIAGNOSTIC-PREMIER-BOOT.md`](DIAGNOSTIC-PREMIER-BOOT.md) | diagnostic du premier démarrage sur la base `PD2609` | **doublon** de `BOOT-DIAG.md` et `DIAG.md` : les scripts cités vivent maintenant dans `tools/`. Gardé pour l'historique des mesures. |
| [`TESTING.md`](TESTING.md) | tester le premier démarrage, journaux, rollback | **référence** |
| [`SEPOLICY-PROBE.md`](SEPOLICY-PROBE.md) | mesure SELinux au premier démarrage | **référence** |
| [`VERIFY.md`](VERIFY.md) | une commande qui prouve que le dépôt fonctionne encore | **référence** |

## 3. Fonctions et état du port

| Page | Sujet | Remarque |
|---|---|---|
| [`ETAT-DES-FONCTIONS.md`](ETAT-DES-FONCTIONS.md) | état de chaque fonction, avec la preuve | **référence** |
| [`STATUS.md`](STATUS.md) | tableau d'état court, en anglais, et budget des partitions | **anglais**, **doublon partiel** de `ETAT-DES-FONCTIONS.md`. Les mesures de CI y sont à jour. |
| [`FEATURES.md`](FEATURES.md) | ancien tableau à quatre états (probable, difficile, impossible) | **périmé** : remplacé par `ETAT-DES-FONCTIONS.md`, et ses prévisions sur l'overclock contredisent les mesures de `KERNEL.md`. |
| [`FEASIBILITY.md`](FEASIBILITY.md) | faisabilité, réaliste / difficile / irréaliste | **périmé** : prévisions du 12 décembre, remplacées par `ETAT-DES-FONCTIONS.md`. |
| [`CAMERA.md`](CAMERA.md) | caméra : voie vivo perdue, voie HIDL Samsung, GCam | **référence** |
| [`FINGERPRINT.md`](FINGERPRINT.md) | empreinte : HAL Samsung, framework vivo, plans A/B/C | **anglais**, **référence** sur le sujet. |
| [`TELEPHONIE.md`](TELEPHONIE.md) | téléphonie : HIDL ou AIDL sous Android 17 | **référence**. Corrige `HAL-HIDL-ET-AIDL.md` §5 et §7. |
| [`AFFICHAGE-HIDL.md`](AFFICHAGE-HIDL.md) | compositeur HIDL 2.3 accepté par Android 17 | **référence** |
| [`DISPLAY.md`](DISPLAY.md) | 120 Hz, luminosité, couleurs, AOD | **référence** |
| [`UI.md`](UI.md) | interface : « À propos », flou, animations | **référence** |
| [`CORE.md`](CORE.md) | son, capteurs, torche, vibration, USB | **référence** |
| [`NETWORK.md`](NETWORK.md) | réseau, données mobiles, APN français | **référence** |
| [`LOOK.md`](LOOK.md) | plan B : le look OriginOS sur une base AOSP | **référence** |
| [`POLISH.md`](POLISH.md) | quatre défauts réglés avant le premier démarrage | **référence** |
| [`GAPPS-MAGISK.md`](GAPPS-MAGISK.md) | Play Store avant le premier boot, Magisk après | **référence** |
| [`ROOT-GMS.md`](ROOT-GMS.md) | décision root et GApps | **doublon partiel** de `GAPPS-MAGISK.md`. Garde la décision et les raisons. |
| [`ROOT-MAGISK.md`](ROOT-MAGISK.md) | notice Magisk pour le propriétaire | **référence** |

## 4. Technique

| Page | Sujet | Remarque |
|---|---|---|
| [`VNDK-APEX.md`](VNDK-APEX.md) | l'apex `com.android.vndk.v30`, sa place, sa liaison | **référence** |
| [`VENDOR.md`](VENDOR.md) | le vendor : ce qui bloque, les sources, le choix | **référence** |
| [`VENDOR-LEVEL.md`](VENDOR-LEVEL.md) | valeurs brutes du vendor, ligne par ligne | **référence**, complément de `VENDOR.md`. |
| [`VENDOR-INIT.md`](VENDOR-INIT.md) | ce que l'`init` Android 17 fait des scripts vendor Android 11 | **référence** |
| [`VENDOR-BOOT-SERVICES.md`](VENDOR-BOOT-SERVICES.md) | services du premier démarrage | **référence** |
| [`VENDOR-GAPS.md`](VENDOR-GAPS.md) | écarts entre le vendor LineageOS 24.0 et Android 17 | **référence** |
| [`REFERENCE-VENDOR-VINTF.md`](REFERENCE-VENDOR-VINTF.md) | VINTF et SELinux du vendor de référence `y2s` | **référence** |
| [`STOCK-VENDOR-X1S.md`](STOCK-VENDOR-X1S.md) | recette vendor d'usine `x1s` + système vivo | **référence** |
| [`SEPOLICY.md`](SEPOLICY.md) | politique SELinux, premier démarrage permissif, collecte | **référence** |
| [`SEPOLICY-VENDOR.md`](SEPOLICY-VENDOR.md) | empreinte de la politique précompilée du vendor | **doublon partiel** de `SEPOLICY.md` : même sujet, mesures plus fines. |
| [`HAL-HIDL-ET-AIDL.md`](HAL-HIDL-ET-AIDL.md) | les autres HAL du vendor face à Android 17 | **périmé** pour la téléphonie : `TELEPHONIE.md` §6 corrige sa conclusion. Le reste est utile. |
| [`SYSTEM-EXT.md`](SYSTEM-EXT.md) | peut-on retirer `system_ext` pour tenir dans `super` ? | **référence** |
| [`PRODUCT.md`](PRODUCT.md) | peut-on retirer `product` et tout déplacer dans `system` ? | **référence** |
| [`DEBLOAT.md`](DEBLOAT.md) | règles de dégraissage | **référence** |
| [`FRAMEWORK-PATCH.md`](FRAMEWORK-PATCH.md) | les deux patchs de jar, ligne par ligne | **référence** |
| [`BOOT-PATCHES.md`](BOOT-PATCHES.md) | patches de démarrage, liste exacte | **référence** |
| [`VIVO-IMAGE.md`](VIVO-IMAGE.md) | télécharger l'image vivo et reconstruire une partition | **référence** |
| [`VIVO-BOOT-MIN.md`](VIVO-BOOT-MIN.md) | le minimum vital du premier démarrage | **référence** |
| [`VIVO-SERVICES.md`](VIVO-SERVICES.md) | les 22 services vivo qui ne peuvent pas démarrer sur le S20 | **référence** |
| [`SOURCES.md`](SOURCES.md) | firmware vivo, TWRP requis, prérequis, outils et budget des partitions | **référence** |
| [`BUILD.md`](BUILD.md) | construction et CI | **anglais**, **référence** |
| [`KERNEL.md`](KERNEL.md) | noyau ArtisanKRNL : compilation, overclock, retour arrière | **référence** |
| [`REFERENCE-PORT-S20PLUS.md`](REFERENCE-PORT-S20PLUS.md) | le port `y2s` de redminote11tech, mesuré | **référence** |
| [`BRANDING.md`](BRANDING.md) | propriétés de branding modifiables | **référence** |

## 5. Historique

| Page | Sujet | Remarque |
|---|---|---|
| [`HANDOFF.md`](HANDOFF.md) | reprise du projet, état et commandes | **référence** pour reprendre le travail. |
| [`PROMPTS.md`](PROMPTS.md) | journal des demandes | **référence** historique. |
| [`BRANCHES.md`](BRANCHES.md) | branches : ce qu'elles apportaient, ce qui est fusionné | **référence** historique. |
| [`BUILD-LOG.md`](BUILD-LOG.md) | journal de construction | **anglais**, **référence** historique. |

## 6. Hors de cet index

Les fichiers de `tools/`, `hw/` et `ci/` ne sont pas de la documentation
publique : leur mode d'emploi est dans les pages ci-dessus, et les README de
`hw/` pour chaque outil. Une exception : [`../tools/install-test/README.md`](../tools/install-test/README.md)
décrit le banc de test de l'installateur logique, ses 49 vérifications et ce
qu'il ne prouve pas. Le README du dépôt est en français ; `README.fr.md` et
`README.zh-CN.md` sont les anciennes traductions et ne sont plus la référence.

Troisième exception, à la racine : [`../THIRD-PARTY.md`](../THIRD-PARTY.md)
donne chaque composant tiers, sa version, sa licence, sa provenance et son
empreinte. Il est vérifié par `tools/docs/check-third-party.sh`.
