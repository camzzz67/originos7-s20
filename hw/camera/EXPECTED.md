# Caméra : ce qui est attendu, ce qui reste incertain

Chaque ligne dit ce que le montage devrait donner, quelle preuve la confirme, et
ce qu'aucun fichier du dépôt ne couvre encore.

L'appareil : SM-G980F ou SM-G981B (x1s), vendor Samsung, système OriginOS 7.
L'app caméra : GCam LMC8.4 R15, paquet `com.samsung.android.ruler`, installée
dans `/product/app/GCam/`.

## 1. Attendu

| Fonction | Attendu | Pourquoi | Preuve à faire |
|---|---|---|---|
| Principal | photo 12 MP, HDR+, autofocus | Camera2 ID 0, capteur S5K2LD, GCam fait son propre HDR+ | une photo nette, 4000x3000 ou la taille max annoncée |
| Ultra grand-angle | photo 12 MP, champ large | Camera2 ID 2, capteur S5K2LA, visible dans la liste normale | une photo au champ plus large que la principale |
| Téléobjectif | photo par l'ID 52, ou 3x par recadrage | capteur S5KGW2 64 MP, mais objectif 29 mm : le 3x est surtout un recadrage | une photo par le bouton 3x, champ plus étroit ; vérifier si l'ID 52 ouvre |
| Avant | photo 10 MP | Camera2 ID 1, capteur S5K3J1 | une photo avant ; l'échec est fréquent sur vendor One UI |
| Torche | LED allumée et éteinte | la torche passe par le HAL caméra Samsung | basculer la torche, regarder la LED |
| Vidéo | 1080p30, 4K30 ; 4K60 non activé | 4K60 est rarement disponible sur ce vendor avec GCam | enregistrer 10 s en 1080p30 et en 4K30, lire les fichiers |
| Zoom | 3x et 10x produisent une image | zoom numérique de GCam au-delà du dernier objectif | deux photos, noter la qualité |

## 2. Ce qui est prouvé sans téléphone

- L'APK est le bon : taille 138 425 688 octets, SHA256
  `bafd9a5737fafc2e5fd02f72e1de21e03a1ed685fadb34c61221a409c6c4af31`,
  paquet `com.samsung.android.ruler` lu dans `AndroidManifest.xml`.
- Le fichier de réglages est un XML valide, et ses 23 clés existent toutes dans
  cet APK. `apkcheck.py` le vérifie.
- LMC8.4 lit ses réglages dans `/sdcard/LMC8.4/`, pas dans
  `/sdcard/GCam/Configs/`. Le chemin est dans l'APK.
- L'installeur pose les fichiers, les modes et les empreintes dans un arbre
  product de contrôle. Le script de vérification tourne de bout en bout sur un faux
  téléphone et produit quatre fichiers de preuve.
- Rien de tout cela ne prouve qu'un capteur donne une image.

## 3. Ce qui reste incertain

1. **L'application des réglages.** LMC8.4 n'a pas de chargement automatique.
   Le fichier est en place au premier démarrage, mais il faut l'importer une
   fois (double appui à côté du déclencheur, puis `Import`).
2. **L'ID 52.** Le provider Samsung le cache aux frameworks non Samsung. Sans
   le provider de LineageOS ou un patch du framework, le téléobjectif peut
   rester absent. Le bouton 3x peut alors être un simple recadrage.
3. **La caméra avant.** Les rapports GCam sur S20 parlent d'une caméra avant
   perdue depuis One UI 2.5. Le risque est réel.
4. **La vidéo.** 4K30 est probable, 4K60 et la stabilisation ne le sont pas.
5. **La torche.** Elle dépend du HAL ; aucune raison de douter, aucune preuve.
6. **Le rendu.** GCam n'a ni SEF, ni Super Night, ni le look Samsung. Ce n'est
   pas un défaut du port, c'est le choix de la voie GCam.
7. **SELinux.** Le service de premier démarrage a besoin de
   `gcam/sepolicy/gcam_config.te`. S'il n'est pas compilé, le service est
   refusé ; le fichier peut encore être poussé par adb.

## 4. À vérifier sur le téléphone

1. `adb logcat -s GCamBoot` : le fichier est-il copié ?
2. `adb shell ls -l /sdcard/LMC8.4/` : le fichier est-il là, avec la bonne
   empreinte ?
3. Importer le fichier dans GCam. La rangée de zoom montre-t-elle `0.6x`,
   `1x`, `3x` ?
4. `python3 hw/camera/verify/verify-camera.py --capture all` : quatre photos,
   une par objectif, dans `camera-report/<date>/proof/`.
5. Torche et vidéo à la main, comme dans `gcam/README.md`, section 4.
6. Remplir `sensors.tsv` avec les IDs et les focales mesurés. Ne jamais écrire
   « marche » sans un fichier ou une photo qui le montre.
