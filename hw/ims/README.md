# hw/ims — réseau, données et appels pour le port OriginOS 7

Tout ce qui est ici a été préparé **sans le téléphone**. Rien n'est injecté dans
le zip : le câblage appartient à `ci/`, qui n'est pas dans ce périmètre. Ce
dossier contient les fichiers prêts à injecter dans un arbre extrait, et les
outils de diagnostic.

Lire d'abord [../../docs/NETWORK.md](../../docs/NETWORK.md). Il explique ce que le
framework vivo attend, ce que le vendor Samsung fournit, et ce qui casse.

Chaque « attendu » vient d'AOSP, de LineageOS ou des fichiers du vendor, et
chaque étape dit quelle preuve il faut sur l'appareil.

## Contenu

| Chemin | Ce que c'est | Prêt à injecter |
|---|---|---|
| `props/10-ims-port.prop` | propriétés radio. Aucune n'est active | oui, mais à activer une par une après preuve |
| `vintf/device_manifest_radio.xml` | ce que le vendor doit déclarer, en référence de contrôle | non, c'est une référence |
| `vintf/framework_compatibility_matrix_radio.xml` | fragment HIDL à ajouter à la matrice du système vivo | oui |
| `vintf/patch_fcm_radio.py` | retire les exigences AIDL radio de la matrice, ajoute le HIDL | oui, dry-run par défaut |
| `sepolicy/radio_vendor.te` | règles SELinux pour le client radio | non : à ajouter après un `avc: denied` |
| `sepolicy/file_contexts.add` | contextes des fichiers ajoutés | oui, si les chemins diffèrent |
| `carrierconfig/` | surcharge `CarrierConfig` pour Orange, SFR, Bouygues, Free | oui, à compiler en RRO |
| `apns/apns-conf-fr.xml` | APN des quatre opérateurs | oui, après contrôle sur l'appareil |
| `compat/README.md` | plan du service `sehradiomanager` (extensions Samsung) | non : se compile hors dépôt |
| `probe.sh` | collecte l'état radio dans `probe-report/` | oui, demande un appareil |
| `inject/inject.sh` | injecte le kit dans un arbre extrait | oui, dry-run par défaut |
| `test-plan.md` | plan de contrôles numéroté avec les décisions | oui |

## Câblage (pour qui tient `ci/`)

Le zip ne lit pas ce dossier. Pour rendre le contenu réel, il faut :

1. **Les propriétés.** Ajouter les lignes actives de
   `props/10-ims-port.prop` au fichier de propriétés vendor que le build écrit
   déjà. Aujourd'hui il n'y en a aucune : c'est volontaire.

2. **La matrice VINTF.** Lancer `vintf/patch_fcm_radio.py` sur
   `out/system/etc/vintf/compatibility_matrix.xml`. Sans cette étape, le
   framework exige une HAL radio AIDL que ce vendor n'a pas.

3. **La surcharge CarrierConfig.** Compiler `carrierconfig/` en RRO, signée
   plateforme, et la préinstaller dans `product/overlay/`. Le paquet cible doit
   être relevé sur l'image vivo : il s'appelle peut-être
   `com.android.carrierconfig`, peut-être autrement.

4. **Les APN.** Comparer `apns/apns-conf-fr.xml` avec l'`apns-conf.xml` du
   système vivo, puis remplacer ou compléter. Ne pas remplacer à l'aveugle : le
   fichier vivo peut contenir des APN d'autres pays utiles au roaming.

5. **SELinux.** Compiler `sepolicy/radio_vendor.te` dans la politique vendor
   seulement si un `avc: denied` le demande. Un `.te` copié dans une image ne
   fait rien.

## Ce que ce dossier ne fait pas

- Il n'écrit pas de pont AIDL vers le HIDL. C'est un projet C++, pas un fichier.
- Il ne fournit pas de pile IMS. La VoLTE reste hors de portée sans elle.
- Il ne mesure rien. Chaque « attendu » vient d'AOSP, de LineageOS ou du vendor
  Samsung, jamais de notre appareil.
