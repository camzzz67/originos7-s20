# Règles de dégraissage

> **À corriger dans le build :** `ci/debloat.txt` retire `VivoEasyShare` et
> `BBKCloud`, alors que ce document dit de les garder. Corriger la liste avant
> le prochain build. Ne pas modifier `ci/` sans lancer un build ensuite.

Le dégraissage sert à faire tenir le `system` vivo dans le budget `super` du S20
(8 660 Mio de partitions sur 8 996 Mio). Il ne doit pas casser un service dont
le téléphone a besoin pour démarrer ou pour fonctionner.

Règle de base : **désactiver, tester, puis retirer de l'image** au build suivant.
Jamais retirer directement.

## À garder absolument

| Élément | Paquet ou rôle | Pourquoi |
|---|---|---|
| Partage vivo | `com.vivo.easyshare` | Transfert de fichiers entre téléphones. Utilisé par le port |
| Comptes BBK | Paquets de compte BBK (dont le cloud BBK) | Connexion du compte système et services liés |
| Gestion d'alimentation | Services d'économie d'énergie | Sans eux, le téléphone se coupe ou ne se réveille pas |
| Notifications | Service de notifications et `SystemUI` | Sans eux, pas d'interface utilisable |
| Bluetooth | `com.android.bluetooth` et son HAL | Sans lui, pas de Bluetooth et parfois pas de démarrage complet |
| Installateur de paquets | `com.android.packageinstaller` ou `com.google.android.packageinstaller` | Sans lui, aucune installation d'app |
| Play Store et services Google | `com.android.vending`, `com.google.android.gms`, `com.google.android.gsf` | Requis par les applis Google et par beaucoup d'applis tierces |

Ces paquets ne sont pas des options. Un retrait se fait seulement après un test
sur l'appareil, avec un log qui montre que rien ne manque.

## À retirer

| Élément | Exemple dans la liste du build | Remarque |
|---|---|---|
| Navigateur vivo | `VivoBrowser` | Remplaçable par un navigateur tiers |
| CarLife | `CarLife` | Utile seulement avec un véhicule compatible |
| Services réservés à la Chine | `VivoShop`, `VivoWallet`, `VivoCommunity`, `VivoGuide`, `VivoAIGC` | Compte, paiement et services locaux. Inutiles hors de Chine |

Chaque retrait se mesure : la taille de `system` doit baisser, et le téléphone
doit démarrer et fonctionner sans le paquet.

## Zone grise : ne pas supprimer sans test

| Paquet | Rôle | Recommandation |
|---|---|---|
| `com.vivo.pushservice` | Push vivo, utilisé par des applis tierces | Garder l'APK, bloquer son accès réseau |
| `com.vivo.vms` | Service de messagerie vivo | Garder l'APK, bloquer son accès réseau |

Le blocage réseau arrête le trafic et la télémétrie sans casser les applis qui
attendent un service de push. Le retrait, lui, casse ces applis sans prévenir.
Bloquer par pare-feu ou par restriction réseau, puis tester les notifications.

## Paquets matériels

Les paquets matériels du X500 ne se suppriment pas : ils se **remplacent** par
ceux du S20.

| Domaine | Source attendue |
|---|---|
| Caméra | HAL Samsung du `vendor` ArtisanROM |
| Capteurs | HAL Samsung du `vendor` |
| Empreinte | Chaîne Samsung (non portable, voir `docs/FEASIBILITY.md`) |
| Audio | HAL Samsung du `vendor` |
| Radio et IMS | Pile Samsung, avec un `ImsService` adapté |

Un paquet matériel vivo laissé en place échoue au démarrage ou bloque un service
Samsung. Un paquet retiré sans remplacement laisse un trou dans le framework.

## Écart à corriger

`ci/debloat.txt` retire aujourd'hui `VivoEasyShare` et `BBKCloud`. C'est
contraire aux règles ci-dessus. La liste du build doit être corrigée avant le
prochain build, puis vérifiée sur l'appareil. Ne pas modifier `ci/` sans lancer
un build ensuite.

## Vérifier un retrait

1. Désactiver : `pm disable-user --user 0 <paquet>`.
2. Redémarrer et utiliser le téléphone : notifications, Bluetooth, partage,
   installation d'une app.
3. Lire `adb logcat` et chercher le nom du paquet.
4. Si rien ne manque, retirer le dossier du `system` au build suivant.
5. Noter la taille avant et après dans le rapport.

Un paquet absent ne doit pas être remplacé par une supposition : si le rôle
n'est pas connu, le garder.

## Coupe mesurée du 2026-12-14

Une seule passe, le **2026-12-14**, sur l'arbre `work/vivo/root/system/system`
extrait de l'image `system` de l'OTA vivo du 2026-09-19.

Chaque taille est lue avec `du -sb` sur le chemin **avant** de le supprimer.
C'est une taille mesurée, pas une estimation. Le total en bas est la somme
des lignes, et il égale la baisse de l'arbre.

| | octets |
|---|---|
| Arbre avant la coupe | 13761051806 |
| Arbre après la coupe | 7903370463 |
| Baisse mesurée de l'arbre | 5857681343 |
| Somme des 92 lignes ci-dessous | 5857681343 |

La somme des lignes égale la baisse de l'arbre, à l'octet : `du -sb` compte
la taille apparente d'un répertoire avec son contenu. Aucun fichier n'est
compté deux fois, et aucun chemin de la liste n'est le parent d'un autre.

### Applis demo et tutoriels

| Chemin | Octets |
|---|---|
| `custom/app/BehaviorSkyLight` | 41839984 |
| `custom/app/VivoTips` | 28459200 |
| `custom/app/BehaviorMountain` | 23447211 |
| `custom/app/Feedback` | 22085357 |
| `etc/vivolegal` | 19102773 |
| `custom/app/MoodCube` | 16493960 |
| `custom/app/BehaviorCity` | 15918337 |
| `app/vivoDemoVideo` | 7077632 |
| `app/VHomeGuide` | 1798071 |
| `app/BaseCopilot` | 1393704 |
| `etc/vivolegal_os6` | 1264261 |

### CarLife et liaison PC

| Chemin | Octets |
|---|---|
| `app/UpnpServer` | 47662263 |
| `custom/app/RemoteControl` | 42562063 |
| `app/PcLauncher` | 38094666 |
| `custom/app/CarNetworking` | 29861138 |
| `custom/app/CarLauncher` | 26817385 |
| `custom/app/RemoteAssistant` | 26257380 |

### Doublons de ressources

| Chemin | Octets |
|---|---|
| `app/LiveWallpaperBoxRes` | 145874542 |
| `etc/shaders_cache` | 109882529 |
| `etc/custom` | 93638309 |
| `etc/gamekit` | 79319648 |
| `etc/gamecube` | 48150217 |
| `res/game` | 30194384 |
| `custom/priv-app/DesktopStickers` | 26841988 |
| `app/LiveWallpaperBox` | 13421280 |
| `app/LiveWallpaperBoxConfig` | 25218 |

### Navigateur vivo

| Chemin | Octets |
|---|---|
| `priv-app/VivoBrowser` | 367323618 |

### Services chinois inutilises

| Chemin | Octets |
|---|---|
| `app/AIService` | 283149395 |
| `custom/app/SmartOffice` | 257247706 |
| `custom/app/JoviCopilot` | 247777560 |
| `custom/app/ihealth` | 247042925 |
| `app/HybridPlatform` | 214434382 |
| `app/VivoGptAgent` | 206901606 |
| `custom/app/VideoPlayer` | 175282399 |
| `app/VisionAid` | 153422082 |
| `app/VivoUnionApk` | 149431198 |
| `custom/priv-app/Baidu` | 143686454 |
| `app/VivoAssistant` | 126226558 |
| `app/Favorite` | 121583059 |
| `app/GameCube` | 114462295 |
| `custom/app/vivogame` | 108938818 |
| `custom/app/vivospace-v2` | 102986405 |
| `app/VoiceWakeup` | 94058696 |
| `custom/app/VTouch` | 90099024 |
| `custom/app/VideoEditor` | 87290780 |
| `app/GlobalSearch` | 81867075 |
| `custom/app/vivoWallet` | 79513064 |
| `custom/app/BBKWeather` | 76953911 |
| `app/BBKFileManager` | 73816882 |
| `app/NightPearlUI` | 64336953 |
| `app/vibrator4d` | 63696076 |
| `app/Vivo3rdAlgoService` | 53591477 |
| `app/ImageEcoKit` | 53444575 |
| `app/VivoTws` | 51733931 |
| `app/vivogamespace` | 48620685 |
| `custom/app/VivoCalendar` | 47788454 |
| `custom/app/VivoDeformer` | 46024593 |
| `app/SuperCard` | 41815338 |
| `custom/app/FamilyCare` | 41164933 |
| `custom/priv-app/Email` | 39219135 |
| `app/VoiceRecognition` | 38573286 |
| `app/GameLib` | 38327693 |
| `custom/app/BBKSoundRecorder` | 37103974 |
| `custom/app/iRoaming` | 36543135 |
| `app/FindPhone` | 36288263 |
| `app/SmartShot` | 35889723 |
| `app/SmartService` | 33868925 |
| `app/MagazineService` | 33659354 |
| `app/FamilyCareLocal` | 32056223 |
| `app/FuelSummary` | 29690286 |
| `app/VTouchBase` | 29362657 |
| `app/VivoMusicWidgetMix` | 29055739 |
| `app/AlphaCamera` | 27751626 |
| `app/AgentScreen` | 27710301 |
| `custom/app/AiTranslate` | 27612376 |
| `app/AiTranslateBase` | 24952388 |
| `app/XSpace` | 24165591 |
| `app/AppBehaviorEngine` | 23477023 |
| `app/AiWidgetGenerate` | 23386362 |
| `app/vivoPay` | 22432326 |
| `app/GameKit` | 22305459 |
| `custom/app/healthwidget` | 22011307 |
| `app/asvit` | 20314671 |
| `custom/app/BBKTimer` | 14668654 |
| `custom/app/PureSearch` | 13944604 |
| `custom/app/BBKWidgetWeather` | 13395675 |
| `custom/app/DoubleTimezoneClock` | 11519458 |
| `custom/app/SuggestionComponent` | 10992286 |
| `custom/app/iRoamingService` | 10716566 |
| `custom/app/SmartRemote` | 10676852 |
| `custom/priv-app/LifeService` | 2765785 |
| `custom/priv-app/AppRecommendation` | 47233 |

### Total par catégorie

| Catégorie | Octets |
|---|---|
| Doublons de ressources | 547348115 |
| Navigateur vivo | 367323618 |
| CarLife et liaison PC | 211254895 |
| Applis demo et tutoriels | 178880490 |
| Services chinois inutilises | 4552874225 |

### Total

**92 chemins, 5857681343 octets retirés.**

### Ce qui n'a pas été touché, et pourquoi

| Chemin | Octets | Raison |
|---|---|---|
| `priv-app/JoviIme` | 179078633 | interdit |
| `custom/priv-app/EasyShare` | 79404079 | interdit |
| `app/VivoThemeRes` | 165719789 | thèmes, interdits |
| `custom/app/BBKTheme` | 89841748 | thèmes, interdits |
| `app/BBKThemeLite` | 64992471 | thèmes, interdits |
| `app/BBKAppStore` | 96171610 | boutique vivo, interdite |
| `app/BBKCloud` | 66707164 | cloud, interdit |
| `custom/app/BBKMusic` | 142700705 | VivMusic, interdit |
| `priv-app/VivoShare` | 46860225 | partage, gardé |
| `fonts/*` | 311456880 | langues et polices : **rien retiré**, voir plus bas |

### Langues et polices : rien retiré

La catégorie était ouverte. Rien n'a été coupé, pour une raison mesurée :
la base est chinoise, et les gros fichiers de `fonts/` sont les polices CJK
(trois `DroidSansFallback` à 42 234 356 octets, `NotoSansCJK-Regular.ttc`
32 355 424, `NotoSerifCJK-Regular.ttc` 26 273 008). Sans elles, un texte
chinois s'affiche en carrés vides. Les autres polices pèsent moins de
10 Mio chacune, et les retirer ne change pas le budget.

### Play Store et Play Services

Ils ne sont pas dans `system` : `priv-app/Phonesky` et `priv-app/GmsCore`
vivent dans l'image `product`, qui n'a pas été coupée.
