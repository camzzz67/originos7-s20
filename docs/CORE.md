# Son, capteurs, torche, vibration, USB : ce qui marchera, ce qui casse

État au 2026-12-12. Tout ce qui suit sur l'appareil est un plan ou une
déduction, pas un résultat.

Ce document couvre quatre chaînes matérielles et la stabilité quotidienne. Pour
chaque chaîne : les composants, ce qui casse dans un port inter-constructeur, ce
qu'une configuration peut corriger, et ce qui restera cassé.

Marquage utilisé partout :

- **Certain** — lu dans un dépôt, une liste de fichiers ou la doc AOSP.
- **Probable** — suit d'un fait certain, non vu sur cet appareil.
- **À tester** — demande le téléphone.

Fichiers associés : [`hw/core/`](../hw/core/README.md). Rien de `hw/core/` n'est
dans le zip. Le câblage se fait dans `ci/`, qui appartient à un autre chat.

---

## 1. Son

### 1.1 Les deux moitiés

| Moitié | Source | Rôle |
|---|---|---|
| `audioserver`, `AudioService`, `AudioFlinger` | vivo X500, `system` | politique audio, volumes, routage, effets |
| `audio.primary.exynos990.so`, `android.hardware.audio.service` | vendor ArtisanROM | ouvre les flux ALSA/ABOX vers le DSP |
| `mixer_paths.xml`, `audio_policy_configuration.xml` | vendor ArtisanROM | routes et politique que le HAL accepte |
| Amplis | `cs35l40` (Cirrus), firmware `cs35l40-*` | haut-parleurs |
| DSP | ABOX, `abox_tplg.bin`, `calliope_*` | traitement, appel |

**Certain** pour les noms de fichiers côté Samsung (liste de blobs Exynos 990) :
`/vendor/lib64/hw/audio.primary.exynos990.so`,
`/vendor/lib64/hw/vendor.samsung.hardware.audio@1.0-impl.so`,
`/vendor/lib64/vendor.samsung.hardware.audio@1.0.so`,
`/vendor/lib/vndk/libtinyalsa.so`, `/vendor/lib/vndk/libaudioroute.so`,
`/vendor/lib/libaudio-ril.so`, `/vendor/lib64/soundfx/libswdap.so` (Dolby).

**Probable** pour les fichiers de politique, relevés sur un vendor Exynos 990
voisin (SM-G986B, même famille `universal9830`) :
`/vendor/etc/audio_policy_configuration.xml`,
`/vendor/etc/audio_policy_configuration_base.xml`,
`/vendor/etc/mixer_paths.xml`, `/vendor/etc/mixer_gains.xml`,
`/vendor/etc/audio_effects.xml`, `/vendor/etc/audio_board_info.xml`,
et les fragments `usb_`, `bluetooth_`, `a2dp_`, `r_submix_`,
`hearing_aid_audio_policy_configuration.xml`.

Le probe donne la liste réelle : `hw/core/probe/core-probe.sh`, fichier
`03-audio-files.txt`.

### 1.2 Le point dur : HIDL contre AIDL

Le framework d'Android 17 ne connaît plus le HAL audio HIDL dans sa matrice de
compatibilité. La matrice AOSP `compatibility_matrix.202604.xml` déclare
`android.hardware.audio.core` (AIDL) et `android.hardware.audio.effect` (AIDL),
et **aucune** entrée HIDL `android.hardware.audio` (**certain**, doc AOSP
« HIDL to AIDL » et matrice 202604).

Trois cas, et un seul est simple :

| Cas | Ce que le probe montre | Conséquence |
|---|---|---|
| A. Le vendor ArtisanROM a un HAL audio **AIDL** | `lshal` liste `android.hardware.audio.core.IConfig/default` | chemin normal : la politique vient du HAL (CAP) ou du XML |
| B. Le vendor a un HAL **HIDL** `@6.x` ou `@7.x` | `lshal` liste `android.hardware.audio@6.0::IDevicesFactory/default` | `getAudioPolicyConfig()` échoue, repli sur le XML ; le framework peut refuser le HAL au `checkvintf` |
| C. Aucun des deux | rien dans `lshal` | silence total, et la cause est le vendor ou SELinux |

En cas B, le repli XML existe encore dans `libaudiohal` (le code Android 17
garde `HalDeathHandlerHidl.cpp`), donc le son **peut** démarrer. Mais un vendor
HIDL n'est pas dans la matrice du framework, et certains builds bloquent le
service avant même le repli. Ce n'est pas réparable par une propriété : il faut
soit un vendor AIDL, soit une entrée de matrice côté `system` (hors de ce
périmètre).

**Première mesure, avant tout le reste** : `lshal | grep -i audio`. Elle décide
si la suite est de la configuration ou du portage.

### 1.3 Ce qui se corrige par configuration

| Levier | Fichier ou propriété | Effet | Risque |
|---|---|---|---|
| Choix du fichier de politique | `persist.bluetooth.a2dp_offload.disabled`, `persist.bluetooth.bluetooth_audio_hal.disabled` | change le nom cherché : `audio_policy_configuration_a2dp_offload_disabled.xml`, `..._bluetooth_legacy_hal.xml` | **élevé** : Samsung ne livre pas ces variantes. Une variante absente fait tomber la politique sur un défaut « haut-parleur seul » |
| Ordre de recherche | figé dans `libaudiohal` : `/odm/etc`, `/vendor/etc/audio/sku_<sku>`, `/vendor/etc`, `/system/etc` | explique quel XML gagne | aucun, c'est de la lecture |
| Mixer | `mixer_paths.xml`, `mixer_gains.xml`, `audio_board_info.xml` | routes haut-parleur, écouteur, casque, micro | moyen : une route fausse coupe un flux, elle ne casse pas le boot |
| Effets | `audio_effects.xml` | chaîne Samsung (Dolby `libswdap.so`, SoundAlive `libaudiosaplus_sec.so`) | moyen : un effet absent fait échouer sa création, pas la lecture |
| Volume | `sec_audio_volume_curve.xml`, `audio_policy_volumes.xml` | courbes et crans | faible |

Règle pratique : **ne pas toucher aux propriétés `persist.bluetooth.*` pour
« simplifier »**. Sur un vendor qui n'a pas la variante correspondante, cela
supprime l'écouteur, le casque et l'USB de la liste des sorties d'un coup.

### 1.4 Les quatre sorties

| Sortie | Ce qu'il faut | État attendu |
|---|---|---|
| Haut-parleur | route `speaker` dans `mixer_paths.xml`, ABOX, 2× `cs35l40`, firmware chargé | probable. Le premier son à tester : une sonnerie, puis une vidéo |
| Casque filaire | détection jack (driver `sec_jack`), route `headset`, impédance | probable. La détection est souvent la partie cassée, pas le son |
| Micro | route `main-mic` / `sub-mic`, `bidirmic.bin`, permission `RECORD_AUDIO` | probable en enregistrement. Différent en appel |
| Appel | routes `voice-call`, `libaudio-ril.so`, mode `MODE_IN_CALL` envoyé par `AudioService` | **difficile**. Le HAL d'appel Samsung attend des paramètres RIL Samsung |

Le son d'appel est le point le plus incertain de cette section. Il dépend de
trois couches à la fois : la radio Samsung, le HAL audio Samsung, et le
téléphone vivo qui doit basculer le mode audio. Deux sur trois peuvent marcher
et l'appel rester muet.

### 1.5 Ce qui restera cassé

- **Dolby Atmos, SoundAlive, SoundBooster** : `vendor.samsung.hardware.audio@1.0`
  n'est appelé que par le framework Samsung. Le framework vivo ne le lit pas.
  Les fichiers restent dans le vendor, sans client.
- **Effets Samsung dans les réglages vivo** : aucune entrée de menu, aucune
  propriété ne les crée.
- **Volume par situation** (`situation_audio_policy_volumes_sec.xml`) : même
  raison.
- **Son d'appel** : possible, non garanti, et il faut un vrai appel pour le
  savoir.

---

## 2. Torche et vibration

### 2.1 La torche n'a pas de service à elle

**Certain** : sur ce vendor, la LED arrière est pilotée par la pile caméra.
`FlashlightManager` (framework) appelle `CameraManager.setTorchMode(id, true)`,
le provider caméra Samsung ouvre l'appareil et écrit dans le driver flash. Il
n'y a pas de HAL `light` pour la torche : le HAL `light` Samsung ne gère que le
rétroéclairage et les LED de notification, et le S20 n'a pas de LED de
notification.

Conséquence directe : **si la caméra ne s'ouvre pas, la torche ne s'allume
pas.** Les deux tombent ensemble.

Chaîne complète :

1. La tuile du panneau (SystemUI vivo) appelle `FlashlightManager`.
2. `CameraService` demande au provider la liste des appareils.
3. L'appareil `0` (arrière) doit déclarer `FLASH_INFO_AVAILABLE = true`.
4. Le HAL ouvre le capteur et règle le flash.
5. Le driver expose `/sys/class/camera/flash/rear_flash` (**probable** sur x1s,
   certain sur Exynos 9820 de la même famille).

### 2.2 Pourquoi elle casse souvent dans les ports

| Cause | Symptôme | Où le voir |
|---|---|---|
| Provider caméra non enregistré | tuile absente ou grisée | `dumpsys media.camera`, `lshal \| grep camera` |
| Aucun appareil ne déclare le flash | tuile présente, rien ne s'allume | `dumpsys media.camera \| grep FLASH_INFO` |
| SELinux refuse l'ouverture du capteur | tuile qui bascule puis revient | `avc: denied` avec `hal_camera` |
| Le nœud sysfs n'appartient pas au bon groupe | échec seulement en mode manuel | `ls -l /sys/class/camera/flash/` |
| Gestes vivo non câblés | tuile OK, geste sans effet | réglages vivo, ressources framework |

La tuile et le geste sont deux chemins séparés. La tuile passe par le framework
AOSP et a une chance. Le geste (« double appui sur Power » ou « appui long »)
est une fonctionnalité vivo : elle lit une ressource de `framework-res.apk` et
un service vivo. **À tester** : le nom exact de la ressource n'est pas connu. La
commande qui le donne, sur la machine de build :

```sh
aapt2 dump resources out/system/framework/framework-res.apk \
  | grep -i -B2 -A6 -E 'torch|flashlight'
```

Sans entrée, aucun réglage ne crée le geste. Il faudrait patcher le framework,
donc hors périmètre.

### 2.3 Test manuel de la LED (écriture, root, hors probe)

Le probe est en lecture seule. Pour prouver que la LED et le driver vivent,
faire **un seul** essai, en root, et noter la valeur d'origine avant :

```sh
adb shell su -c 'cat /sys/class/camera/flash/rear_flash'   # valeur d'origine
adb shell su -c 'echo 200 > /sys/class/camera/flash/rear_flash'   # 350 mA continu
adb shell su -c 'echo 0 > /sys/class/camera/flash/rear_flash'
```

Sur Exynos 9820, `2001` à `2015` donnent 20 à 300 mA par pas de 20, et `200`
donne 350 mA. **À confirmer sur x1s** : lire les valeurs d'origine avant
d'écrire. Si le nœud n'existe pas, la torche ne peut venir que du HAL caméra.

### 2.4 Vibration

| Élément | Valeur | État |
|---|---|---|
| HAL attendu côté vendor | `vendor.samsung.hardware.vibrator@2.0-service` (HIDL) | probable |
| HAL côté système Android 17 | `android.hardware.vibrator.IVibrator/default` (AIDL) | certain côté AOSP |
| Nœuds | `/sys/class/timed_output/vibrator/enable`, `.../intensity`, `.../cp_trigger_index` | certain (HAL Samsung AOSP) |
| Intensité | 1000 à 10000, écrit `amplitude * 10000` | certain |
| Effets | `/sys/class/vib_info_class/vib_support_info/functions`, input-FF `sec_vibrator_inputff` | certain |

Le même problème que l'audio se répète : un HAL HIDL 2.0 en face d'un framework
qui parle AIDL. Deux issues :

- le framework vivo garde un chemin HIDL (probable, comme pour l'empreinte) :
  la vibration marche sans configuration ;
- il ne le garde pas : il faut un HAL AIDL, donc du code vendor, hors périmètre.

Aucune propriété ne corrige cela. Ce qui **peut** se régler par configuration :
l'intensité par défaut et les courbes, dans le HAL Samsung (fichiers vendor) ou
dans les réglages vivo. À faire seulement après une vibration de base qui
fonctionne.

### 2.5 Ce qui restera cassé

- **Geste torche vivo** si la ressource n'existe pas : non réparable sans patch
  du framework.
- **Retour haptique fin** (effets par usage, `cp_trigger_index`) : dépend du HAL
  et des identifiants d'effet. La vibration simple est le seul objectif sûr.
- **Torche si la caméra reste morte** : les deux sont la même chaîne.

---

## 3. Capteurs

### 3.1 La chaîne

```
app -> SensorManager (vivo) -> SensorService (vivo)
     -> android.hardware.sensors (AIDL v3 sur Android 17)
     -> multihal -> sensors.sensorhub.so -> /dev/shub -> MCU capteur
```

**Certain** : les capteurs ne sont pas déclarés par une ressource framework,
contrairement à l'empreinte. `SensorService` interroge le HAL et publie ce qu'il
trouve. Il n'y a donc **pas** de `config_sensors` à remplir : soit le HAL
répond, soit il n'y a aucun capteur.

### 3.2 Fichiers vendor nécessaires

Liste détaillée : [`hw/core/sensors/required-files.txt`](../hw/core/sensors/required-files.txt).

| Fichier | Rôle | État |
|---|---|---|
| `/vendor/bin/hw/android.hardware.sensors@2.1-service.multihal` | HAL principal | probable (sibling Samsung) |
| `/vendor/etc/sensors/hals.conf` | liste des sous-HAL | certain sur les Samsung voisins |
| `/vendor/lib64/sensors.sensorhub.so` | accéléromètre, gyroscope, lumière, proximité, magnéto | certain (liste x1s) |
| `/vendor/lib64/sensors.grip.so` | détection de poche | certain (liste x1s) |
| `/vendor/lib64/sensors.flicker.so` | anti-scintillement caméra | certain (commun exynos990) |
| `/vendor/firmware/shub.bin` | firmware du hub | nom certain (noyau), présence à tester |
| `/vendor/bin/hw/android.hardware.contexthub@1.0-service` | hub contextuel | certain côté LineageOS |

Le capteur de lumière n'a pas de fichier à lui : il est dans le hub, exposé par
`sensors.sensorhub.so`.

### 3.3 Les cinq capteurs, un par un

| Capteur | Chaîne | Ce qui casse | Réparable par configuration |
|---|---|---|---|
| Accéléromètre | hub, `SENSOR_TYPE_ACCELEROMETER` | HAL absent, ou handshake vidéo qui tombe | non |
| Gyroscope | même hub | idem | non |
| Lumière | hub, puis `DisplayPowerController` vivo | capteur présent mais courbes de brillance vivo inadaptées au panneau Samsung | **partiellement** : courbes dans une RRO |
| Proximité | hub, puis `ProximitySensor` en appel | seuil ou calibration vendor différent | non ; seuil dans le vendor |
| Magnétomètre | hub, boussole logicielle | calibration absente dans `/persist` | non |

Point important sur la luminosité : même quand le capteur marche, la
**régulation** peut être mauvaise. vivo applique ses courbes
(`config_autoBrightnessLcdBacklightValues`, `config_autoBrightnessLevels`) au
panneau Samsung, qui n'a ni la même échelle ni le même gamma. Le résultat est
une brillance qui saute ou qui reste trop sombre. La seule correction propre est
une superposition de ressources (RRO), donc côté framework, pas côté vendor.

### 3.4 Ce qui restera cassé

- **Étalonnage usine** : la calibration magnéto et proximité est dans
  `/persist` du téléphone. Elle survit à un flash de ROM, donc elle peut très
  bien fonctionner. À vérifier, pas à supposer.
- **Capteurs vivo sans équivalent** (capteur de couleur, capteur de
  scintillement pour l'appareil photo) : absents du S20.
- **AOD et gestes d'écran** qui dépendent de la proximité : dépendent du HAL
  écran vivo, pas de ce travail.

---

## 4. USB et ADB

### 4.1 La chaîne USB

| Élément | Valeur | État |
|---|---|---|
| Contrôleur | DWC3, UDC `10e00000.dwc3` | certain (device tree Exynos 990) |
| Racine gadget | `/config/usb_gadget/g1` | certain (AOSP) |
| Fonctions | `mtp.gs0`, `ptp.gs1`, `ffs.adb`, `rndis.gs4` | certain |
| HAL USB vendor | `android.hardware.usb@1.3-service.samsung` (HIDL) | probable |
| HAL USB Android 17 | `android.hardware.usb.IUsb/default` (AIDL v3) | certain côté AOSP |
| Politique du port | `UsbDeviceManager` + HAL USB | certain |

`adb` a une propriété utile : **il ne dépend pas du HAL USB**. `adbd` démarre
si `sys.usb.config` contient `adb` et si la fonction `ffs.adb` est liée au
contrôleur. On peut donc récupérer des journaux même avec un HAL USB cassé.

MTP, lui, dépend de `UsbDeviceManager`, donc du HAL. Sans HAL, le téléphone
reste en charge seule.

### 4.2 Les modes

| Mode | Fonctions | Ce qu'il faut |
|---|---|---|
| Charge seule | `none` | rien |
| Fichiers (MTP) | `mtp` | HAL USB, `com.android.mtp`, `sys.usb.controller` correct |
| Photo (PTP) | `ptp` | idem |
| Débogage | `adb` | `adbd`, `ffs.adb`, `ro.adb.secure` cohérent |
| Fichiers + débogage | `mtp,adb` | les deux |
| Partage de connexion USB | `rndis` | pilote réseau côté PC |

### 4.3 Les propriétés de mise au point, et le retour

Elles sont lues **au démarrage** : `ro.*` ne se change pas à chaud. Il faut donc
les écrire dans le fichier de propriétés au build, puis refaire un build pour
revenir en arrière.

| Propriété | Mise au point | Usage quotidien | Effet |
|---|---|---|---|
| `ro.debuggable` | `1` | `0` | `adb root`, `adbd` au boot, journaux complets |
| `ro.adb.secure` | `0` | `1` | `0` : aucune fenêtre d'autorisation. `1` : clé RSA obligatoire |
| `persist.sys.usb.config` | `mtp,adb` | `mtp` | fonctions demandées au démarrage |

Fichiers prêts : [`hw/core/props/20-usb-debug.prop`](../hw/core/props/20-usb-debug.prop)
et [`hw/core/props/30-usb-release.prop`](../hw/core/props/30-usb-release.prop).

`ro.adb.secure=0` veut dire que **tout** câble USB peut piloter le téléphone
sans confirmation. C'est acceptable sur un téléphone de test, pas sur un
téléphone quotidien. Remettre `1` avant de s'en servir tous les jours.

`persist.sys.usb.config` est le seul des trois qui se change à chaud :

```sh
adb shell su -c 'setprop persist.sys.usb.config mtp,adb'
```

Débrancher et rebrancher le câble pour appliquer.

### 4.4 Ce qui restera cassé

- **MTP si le HAL USB est HIDL et le framework AIDL** : le mode fichiers peut
  ne pas s'offrir. Le partage de connexion USB tombe avec.
- **USB OTG** : dépend du contrôleur et du noyau, pas de ce travail. À tester
  avec une clé, pas à supposer.
- **Menu « options USB » vivo** : peut afficher des choix que le vendor ne
  connaît pas. Aucun correctif par propriété.

---

## 5. Stabilité et usage quotidien

### 5.1 SELinux permissif, sans toucher à Knox

**Le point Knox d'abord.** Le bit de garantie Knox est écrit par le bootloader
au déverrouillage. Il est déjà passé. Changer SELinux ne l'écrit pas une
deuxième fois et ne change rien à Knox. Les applications Knox (Secure Folder,
Samsung Pay) ne tournent de toute façon pas sur un framework vivo. Le risque
Knox est donc **déjà consommé**, et permissif n'ajoute rien.

Deux façons d'être permissif :

| Méthode | Portée | Coût |
|---|---|---|
| `androidboot.selinux=permissive` dans la ligne de commande du noyau | permanent, dès le premier instant | modifier `boot.img`, donc un build et un flash |
| `su -c setenforce 0` après le boot | jusqu'au prochain redémarrage | root (Magisk), une commande |

La deuxième suffit pour la mise au point. Elle est aussi plus sûre : un
redémarrage revient en enforcing, donc un problème oublié ne reste pas caché.

Ce que permissif cache :

- les refus `avc` continuent d'être journalisés, mais ne bloquent plus ;
- un domaine qui échoue pour une autre raison (fichier absent, mauvais
  propriétaire) échoue quand même ;
- un téléphone permissif qui « marche » peut casser en enforcing sans qu'on
  sache pourquoi.

La bonne séquence : permissif pour démarrer, collecter les `avc: denied`,
ajouter les règles exactes dans le `vendor_sepolicy`, puis repasser en
enforcing. Modèle de règles :
[`hw/core/sepolicy/core_vendor.te`](../hw/core/sepolicy/core_vendor.te). Les
règles vont dans le vendor, donc côté `ci/` : on ne peut pas les ajouter à
l'image system repackée sans toucher à `system`.

**Ne pas toucher** : `ro.boot.warranty_bit`, `ro.warranty_bit`,
`ro.boot.verifiedbootstate`, `ro.boot.flash.locked`. Ces valeurs viennent du
bootloader. Les falsifier ne répare rien et peut faire refuser des services.

### 5.2 Mémoire : zram et lmkd

Le S20 a 8 Gio (SM-G980F) ou 12 Gio (SM-G981B). Le système vivo est plus lourd
que One UI. Trois choses comptent :

1. **zram** : Samsung le configure dans `/vendor/etc/fstab.exynos990`, pas dans
   une propriété. Il ne faut donc rien « activer » à la main. Le probe lit
   `/proc/swaps` et `/sys/block/zram0/disksize`. Si zram est absent, c'est un
   problème de fstab vendor, hors périmètre.
2. **lmkd** : Android 17 utilise `lmkd` avec PSI, pas l'ancien
   `/sys/module/lowmemorykiller/parameters/minfree`. Écrire dans ce nœud ne
   sert à rien sur ce noyau. Les réglages vivent dans `lmkd` et dans
   `persist.device_config.lmkd_native.*`.
3. **`ro.config.low_ram`** : doit rester `false`. Passer à `true` coupe des
   fonctionnalités et ne libère pas de mémoire utile.

Ce qui est sûr à faire : mesurer. `dumpsys meminfo`, `/proc/pressure/memory`,
et les lignes `lmkd` de `logcat -b events`. Un réglage sans mesure est un
risque, pas une optimisation.

### 5.3 Démarrage

Le boot est le premier obstacle. Trois leviers, du moins risqué au plus risqué :

| Levier | Effet | Risque |
|---|---|---|
| Attendre 15 minutes au premier boot | un port fait souvent un redémarrage automatique | aucun |
| `ro.hw_timeout_multiplier=10` | multiplie les délais d'init : un service lent ne tue pas le boot | faible, aucun effet si tout va bien |
| permissif au démarrage | enlève les refus SELinux du chemin critique | moyen : cache les erreurs |

Le reste (ordre des services init, montages, `ueventd`) est dans `boot` et dans
le vendor. Y toucher sans test est le meilleur moyen de ne plus démarrer du
tout. À éviter.

### 5.4 Performance au quotidien

Ce qui fait une différence réelle, dans l'ordre :

1. **120 Hz en FHD.** Le S20 ne fait pas 120 Hz en QHD. Forcer QHD garde 60 Hz
   et chauffe. Le réglage est dans l'écran vivo, pas dans une propriété.
2. **zram présent et utilisé.** Vérifié par le probe, pas réglé à la main.
3. **Pas de dégraissage sauvage.** Retirer des services vivo pour gagner de la
   mémoire casse souvent plus qu'il n'apporte.
4. **Éviter les propriétés `debug.sf.*`, `persist.sys.*` de benchmark** : elles
   changent le compositeur ou les fréquences, et une valeur fausse donne un
   écran noir ou un reboot.

Aucun de ces points ne demande de toucher au noyau.

---

## 6. Fichiers préparatoires

| Fichier | Rôle |
|---|---|
| [`hw/core/README.md`](../hw/core/README.md) | index et liste de câblage pour le chat du build |
| [`hw/core/props/10-core-port.prop`](../hw/core/props/10-core-port.prop) | propriétés sûres, une seule active |
| [`hw/core/props/20-usb-debug.prop`](../hw/core/props/20-usb-debug.prop) | profil de mise au point USB |
| [`hw/core/props/30-usb-release.prop`](../hw/core/props/30-usb-release.prop) | valeurs à remettre après la mise au point |
| [`hw/core/audio/README.md`](../hw/core/audio/README.md) | fichiers audio à vérifier, piège des variantes de politique |
| [`hw/core/sensors/required-files.txt`](../hw/core/sensors/required-files.txt) | fichiers vendor, un par ligne, avec rôle et état |
| [`hw/core/torch-vibrator/README.md`](../hw/core/torch-vibrator/README.md) | chaîne torche et vibration, test manuel |
| [`hw/core/usb/README.md`](../hw/core/usb/README.md) | modes, gadget, propriétés |
| [`hw/core/stability/README.md`](../hw/core/stability/README.md) | SELinux, zram, lmkd, démarrage |
| [`hw/core/sepolicy/core_vendor.te`](../hw/core/sepolicy/core_vendor.te) | modèle de règles, à activer seulement après un refus |
| [`hw/core/probe/core-probe.sh`](../hw/core/probe/core-probe.sh) | script hôte en lecture seule |
| [`hw/core/probe/core-checklist.md`](../hw/core/probe/core-checklist.md) | plan de test numéroté |

---

## 7. Ce qui restera cassé

1. **Son d'appel** tant que la chaîne RIL Samsung + HAL audio Samsung + mode
   d'appel vivo n'est pas prouvée. C'est le point le plus incertain.
2. **Dolby, SoundAlive, effets Samsung** : sans client vivo, ils restent
   dormants.
3. **Geste torche vivo** si `framework-res.apk` n'a pas la ressource.
4. **Vibration** si le vendor est HIDL 2.0 et le framework sans chemin HIDL.
5. **Luminosité automatique** : le capteur peut marcher et la régulation rester
   mauvaise, faute de courbes adaptées au panneau.
6. **MTP et partage USB** si le HAL USB ne correspond pas au framework.
7. **SELinux enforcing** au quotidien : possible seulement après une campagne
   de collecte d'`avc`. Tant que ce n'est pas fait, le téléphone reste
   permissif, avec les risques que cela cache.

---

## 8. Prochaine action

1. Flasher, attendre le premier boot, puis lancer le probe depuis un PC :

   ```sh
   bash hw/core/probe/core-probe.sh
   ```

2. Lire `00-vintf.txt` en premier. Il donne la réponse aux trois questions qui
   décident de tout le reste : audio AIDL ou HIDL, capteurs AIDL ou HIDL,
   vibrateur AIDL ou HIDL.
3. Si l'audio est AIDL, passer à `03-audio-files.txt` et au test de sonnerie.
   Si l'audio est HIDL, noter le blocage : le corriger demande une entrée de
   matrice côté `system`, donc hors de ce périmètre.
4. Pour la torche, vérifier dans `05-camera-torch.txt` qu'un appareil déclare
   `FLASH_INFO_AVAILABLE`. Si oui, tester la tuile. Si non, la caméra est le
   problème, pas la torche.
5. Remplir le tableau de [`core-checklist.md`](../hw/core/probe/core-checklist.md)
   avec les résultats réels, puis mettre à jour `docs/STATUS.md`. Aucune ligne
   ne passe à « Working » sans un contrôle sur SM-G980F ou SM-G981B.
