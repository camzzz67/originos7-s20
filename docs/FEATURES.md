# Ce que le build fournit, fonction par fonction

Ce tableau décrit ce que le build met dans l'image et ce qui manque dans les
fichiers. Il ne donne aucun résultat d'appareil : il n'annonce pas un
démarrage, et il n'en refuse pas un non plus.

## Comment lire les colonnes

| Colonne | Sens |
|---|---|
| Ce que le build fournit | les fichiers, services et configurations présents dans les images produites |
| Ce qui manque | la pièce absente, ou la condition que le dépôt ne peut pas remplir seul |
| Preuve | le fichier ou le script qui établit la ligne |

## Tableau

| Fonction | Ce que le build fournit | Ce qui manque | Preuve |
|---|---|---|---|
| Chaîne de démarrage | `boot.img` compilé depuis `kernel/`, empreinte épinglée ; `dtbo` d'ArtisanROM ; `vbmeta` patché, vérification désactivée, noyau permissif | rien de plus dans le dépôt : le noyau permissif est nécessaire, sinon RKP et Knox redémarrent le téléphone | `kernel/boot-pinned.txt`, `ci/build16.sh`, `docs/BOOT-PATCHES.md` |
| Wi-Fi | `vendor` Samsung avec ses HAL et ses pilotes | l'interface entre le framework vivo et le `vendor` Samsung | `service-wifi.jar`, `docs/VNDK-APEX.md` |
| Bluetooth | idem, plus la pile Bluetooth Samsung | même dépendance que le Wi-Fi | `libbluetooth_jni.so`, 54 symboles `HIDL::IBluetoothHci` |
| Écran | panneau et `vendor` Samsung, compositeur HIDL 2.3 | la résolution et la densité sont réglées dans `build.prop`, à confronter au panneau | `docs/AFFICHAGE-HIDL.md` |
| Tactile | pilote tactile du `vendor` | les zones mortes et le multi-touch ne se règlent pas dans le dépôt | `vendor/etc/fstab.exynos990` |
| USB et ADB | noyau et `vendor`, `adbd` du système vivo | rien : le mode ADB sert aussi à récupérer des journaux | `docs/DIAG.md` |
| Réseau mobile et appels | le RIL d'Android 17, qui essaie HIDL `V1_6`, `V1_5`, `V1_4` avant l'AIDL ; pile radio Samsung | un `ImsService` lié au framework et les `CarrierConfig` de l'opérateur | `RIL.java:728-754`, `docs/TELEPHONIE.md` |
| VoLTE et appels Wi-Fi | même pile IMS | l'IMS de vivo attend la radio de vivo | `docs/TELEPHONIE.md` |
| Empreinte digitale | capteur Samsung et sa puce de sécurité dans le `vendor` ; HAL Samsung 2.3 | le pont avec le framework vivo : la TA vivo ne tourne pas sur le TEE Exynos | `docs/FINGERPRINT.md` |
| Appareil photo principal | `vendor` qui déclare `android.hardware.camera.provider` 2.6 ; le binaire connaît 2.4 à 2.7 | une app tierce, par exemple GCam pour Exynos : l'app vivo attend ses services | `docs/CAMERA.md` |
| Ultra grand-angle et téléobjectif | les mêmes objectifs, exposés par le `vendor` Samsung | l'exposition des objectifs cachés par Samsung | `docs/CAMERA.md` |
| App caméra vivo avec ses modes | l'app est dans l'image (540 Mio) | le matériel vivo et sa TA : `cameraserver` est lié à `vendor.vivo.hardware.camera.provider@1.0.so` | `docs/CAMERA.md` |
| 120 Hz | mode FHD déclaré, `vendor` Samsung | la chauffe se mesure sur l'appareil | `docs/DISPLAY.md` |
| AOD | service vivo et service Samsung dans les deux images | un seul état d'écran pour les deux services : ils sont séparés | `docs/DISPLAY.md` |
| Root | quatre méthodes au choix : Magisk et APatch patchés sur le `boot.img` du dépôt, KernelSU-Next et ReSukiSU compilés dans le noyau par `kernel/build-kernel.sh ROOT_DRIVER=…` | un seul root à la fois ; la prise de main dépend du noyau, de Knox et de RKP, et se lit dans le journal après le flash | `docs/ROOT.md` |
| Play Store | GApps injectées dans `product` avant `mkfs.erofs`, avec leurs permissions privilégiées | l'injection doit rester dans `product` ou `system_ext` : ailleurs, rien n'arrive sur le téléphone | `docs/GAPPS-MAGISK.md` |
| Overclock à 3 GHz | rien : le build ne touche pas aux fréquences | un noyau et une alimentation qui suivent ; l'étiquette des noyaux annonce 3016 MHz, environ 2834 en réel | `docs/KERNEL.md` |

## Voir aussi

- Limites détaillées : [docs/FEASIBILITY.md](FEASIBILITY.md)
- Contrôles que le build lance : [docs/STATUS.md](STATUS.md)
- Root et GApps : [docs/ROOT-MAGISK.md](ROOT-MAGISK.md), [docs/GAPPS-MAGISK.md](GAPPS-MAGISK.md)
