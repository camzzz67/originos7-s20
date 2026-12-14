# Ce que l'`init` d'Android 17 fait des scripts du `vendor` Android 11

Question : les `.rc` du `vendor` d'usine du `x1s` (Android 11, non modifiés)
peuvent-ils empêcher le téléphone de démarrer sous un `init` Android 17 ?

**Réponse : non.** Aucune des 23 commandes employées n'a disparu de `init`
entre Android 11 et Android 17 (mesuré, §2), et un `setprop` refusé ne fait
jamais échouer une action : `do_setprop` appelle `SetProperty` puis rend
toujours succès (`builtins.cpp:707-719`). Les propriétés refusées (§3) coûtent
des réglages, pas le démarrage. La référence `y2s` le confirme : même `vendor`
Android 11 d'usine, système Android 17, et il démarre
([`REFERENCE-VENDOR-VINTF.md`](REFERENCE-VENDOR-VINTF.md), §0).

## 0. Comment le `vendor` a été lu

`vendor.img` (1 072 431 104 o) et `odm.img` (540 672 o) sont extraits du zip de
la release `base-v1.0.0` (`OriginOS7-base-x1s.zip`, 938 658 219 o, téléchargé
en 20 s). Les deux images sont **EROFS**, pas ext4 : `debugfs` les refuse.

`dump.erofs` n'est pas installé et nous n'avons pas les droits root. La lecture
s'est donc faite avec `fsck.erofs` 1.7.1 (paquet Alpine), lancé par le
chargeur `musl` extrait à côté :

```
/tmp/apkr/lib/ld-musl-x86_64.so.1 --library-path /tmp/apkr/usr/lib:/tmp/apkr/lib \
  /tmp/apkr/usr/bin/fsck.erofs --extract=/tmp/vx img/vendor.img
```

Résultat : 1,4 Gio extraits en **3,6 s**. Les fichiers lus ici sont les vrais
octets de l'image, pas une reconstruction.

## 1. Les fichiers `.rc` du `vendor` et de l'`odm`

Tous sont dans `vendor/etc/init`. Les autres emplacements cherchés sont vides :

| Emplacement | Fichiers `.rc` |
|---|---|
| `vendor/etc/init` | **89** |
| `vendor/etc/init/hw` | 0 |
| `vendor/bin/hw` | 0 |
| `odm/etc/init` | 0 |
| `odm` entier | 0 |

Total : **144 569 o** de scripts. Hors `etc/init`, un seul fichier de même
famille : `vendor/ueventd.rc` (13 567 o), qui ne s'adresse pas à `init`.

Les 89 fichiers, avec leur taille en octets :

| Octets | Fichier |
|---:|---|
| 406 | `android.hardware.audio.service.rc` |
| 371 | `android.hardware.bluetooth@1.0-service.rc` |
| 413 | `android.hardware.cas@1.2-service-lazy.rc` |
| 302 | `android.hardware.configstore@1.1-service.rc` |
| 311 | `android.hardware.drm@1.0-service.rc` |
| 705 | `android.hardware.drm@1.3-service.clearkey.rc` |
| 1048 | `android.hardware.drm@1.3-service.widevine.rc` |
| 305 | `android.hardware.dumpstate@1.1-service-lazy.rc` |
| 274 | `android.hardware.gatekeeper@1.0-service.rc` |
| 380 | `android.hardware.graphics.allocator@2.0-service.rc` |
| 285 | `android.hardware.graphics.composer@2.3-service.rc` |
| 194 | `android.hardware.health@2.1-service-samsung.rc` |
| 481 | `android.hardware.keymaster@4.0-service.rc` |
| 163 | `android.hardware.keymaster@4.0_strongbox-service.rc` |
| 232 | `android.hardware.media.omx@1.0-service.rc` |
| 195 | `android.hardware.memtrack@1.0-service.rc` |
| 159 | `android.hardware.neuralnetworks@1.3-service.eden-drv.rc` |
| 148 | `android.hardware.secure_element@1.2-service.rc` |
| 279 | `android.hardware.sensors@2.0-service-multihal.rc` |
| 872 | `android.hardware.usb@1.3-service.coral.rc` |
| 920 | `android.hardware.wifi.supplicant-service.rc` |
| 448 | `android.hardware.wifi@1.0-service.rc` |
| 200 | `argos.rc` |
| 751 | `boringssl_self_test.rc` |
| 58 | `camera.unihal.rc` |
| 169 | `cass.rc` |
| 200 | `emservice.rc` |
| 1588 | `fingerprint_common.rc` |
| 807 | `hostapd.android.rc` |
| 236 | `hyper-default-sec.rc` |
| 1315 | `init.baseband.rc` |
| **59859** | `init.exynos990.rc` |
| **26893** | `init.exynos990.usb.rc` |
| 1588 | `init.fingerprint.rc` |
| 2113 | `init.gps.rc` |
| 943 | `init.nfc.samsung.rc` |
| 94 | `init.ramplus.rc` |
| 392 | `init.recovery.exynos990.rc` |
| 3851 | `init.rilmcpsd.rc` |
| 441 | `init.vendor.onebinary.rc` |
| 737 | `init.vendor.rilchip.rc` |
| 948 | `init.vendor.rilcommon.rc` |
| 823 | `init.vendor.sysfw.rc` |
| 146 | `lights-default-sec.rc` |
| 395 | `mppserver_ros.rc` |
| 286 | `pa_daemon_teegris.rc` |
| 256 | `power-default-sec.rc` |
| 221 | `samsung.software.media.c2@1.0-service.rc` |
| 458 | `sec.android.hardware.nfc@1.2-service.rc` |
| 1558 | `snap_utility.rc` |
| 1378 | `snaplite_utility.rc` |
| 665 | `teegris_v4.rc` |
| 411 | `vaultkeeper_common.rc` |
| 235 | `vendor.samsung.hardware.authfw@1.0-service.rc` |
| 334 | `vendor.samsung.hardware.biometrics.face@3.0-service.rc` |
| 335 | `vendor.samsung.hardware.biometrics.fingerprint@3.0-service.rc` |
| 1679 | `vendor.samsung.hardware.camera.provider@4.0-service_64.rc` |
| 133 | `vendor.samsung.hardware.gnss@2.1-service.rc` |
| 205 | `vendor.samsung.hardware.hqm@1.0-service.rc` |
| 134 | `vendor.samsung.hardware.miscpower@2.0-service.rc` |
| 152 | `vendor.samsung.hardware.securesnap-default.rc` |
| 435 | `vendor.samsung.hardware.security.drk@2.0-service.rc` |
| 138 | `vendor.samsung.hardware.security.engmode@1.0-service.rc` |
| 140 | `vendor.samsung.hardware.security.hdcp.wifidisplay-default.rc` |
| 224 | `vendor.samsung.hardware.security.sem@1.0-service.rc` |
| 228 | `vendor.samsung.hardware.security.skpm@1.0-service.rc` |
| 297 | `vendor.samsung.hardware.security.widevine.keyprov@1.0-service.rc` |
| 143 | `vendor.samsung.hardware.snap-default.rc` |
| 8526 | `vendor.samsung.hardware.sysinput@1.3-service.rc` |
| 393 | `vendor.samsung.hardware.thermal@1.0-service.rc` |
| 306 | `vendor.samsung.hardware.tlc.blockchain@1.0-service.rc` |
| 454 | `vendor.samsung.hardware.tlc.ddar@1.0-service.rc` |
| 457 | `vendor.samsung.hardware.tlc.hdm@1.1-service.rc` |
| 218 | `vendor.samsung.hardware.tlc.iccc@1.0-service.rc` |
| 291 | `vendor.samsung.hardware.tlc.payment@1.0-service.rc` |
| 220 | `vendor.samsung.hardware.tlc.snap@1.0-service.rc` |
| 213 | `vendor.samsung.hardware.tlc.ucm@2.0-service.rc` |
| 4233 | `vendor.samsung.hardware.vibrator-default.rc` |
| 437 | `vendor.samsung.hardware.wifi@2.0-service.rc` |
| 158 | `vendor.samsung_slsi.hardware.ExynosHWCServiceTW@1.0-service.rc` |
| 150 | `vendor.samsung_slsi.hardware.configstore@1.0-service.rc` |
| 317 | `vendor.samsung_slsi.hardware.eden_runtime@1.0-service.rc` |
| 129 | `vendor.samsung_slsi.hardware.epic@1.0-service.rc` |
| 183 | `vendor.samsung_slsi.hardware.geoTransService@1.0-service.rc` |
| 134 | `vendor.samsung_slsi.hardware.ofi@2.1-service.rc` |
| 301 | `vndservicemanager.rc` |
| 2440 | `wifi.rc` |
| 1291 | `wifi_brcm.rc` |
| 235 | `wsm-service.rc` |

## 2. Les commandes employées, confrontées à `init` 17

23 commandes distinctes, comptées sur les 89 fichiers :

| Commande | Fois | Dans `init` 17 (`builtins.cpp`) |
|---|---:|---|
| `chown` | 933 | oui, `:1289` |
| `write` | 324 | oui, `:1345` |
| `chmod` | 219 | oui, `:1288` |
| `setprop` | 147 | oui, `:1332` |
| `mkdir` | 135 | oui, `:1315` |
| `symlink` | 57 | oui, `:1339` |
| `start` | 45 | oui, `:1334` |
| `mount` | 11 | oui, `:1321` |
| `restart` | 9 | oui, `:1327` |
| `rm` | 6 | oui, `:1330` |
| `copy` | 5 | oui, `:1294` |
| `wait_for_prop` | 5 | oui, `:1344` |
| `restorecon` | 4 | oui, `:1328` |
| `exec_start` | 4 | oui, `:1300` |
| `wait` | 4 | oui, `:1343` |
| `restorecon_recursive` | 4 | oui, `:1329` |
| `stop` | 4 | oui, `:1335` |
| `mount_all` | 2 | oui, `:1320` |
| `exec` | 2 | oui, `:1298` |
| `rmdir` | 2 | oui, `:1331` |
| `export` | 1 | oui, `:1301` |
| `setrlimit` | 1 | oui, `:1333` |
| `class_start` | 1 | oui, `:1292` |
| `swapon_all` | 1 | oui, `:1336` |

**Aucune commande employée par le `vendor` n'est inconnue d'`init` 17.**

Mesure de la différence entre les deux tables, extraite des deux fichiers
`init/builtins.cpp` (tag `android-11.0.0_r48` contre `main`) :

| Retirées depuis Android 11 | Ajoutées depuis Android 11 |
|---|---|
| `class_reset_post_data` | `copy_per_line` |
| `class_start_post_data` | `load_exports` |
| `remount_userdata` | `swapoff` |

Les trois retirées ne sont employées par aucun des 89 fichiers. Les 54 entrées
de la table d'Android 11 et celles d'Android 17 ont été comparées nom par nom,
pas à l'œil.

Trois commandes gardent leur nom mais changent de portée :

- `mount` / `mount_all` : `builtins.cpp:1316-1319` porte encore le
  commentaire « TODO: Do mount operations in vendor_init ». Un montage lancé
  par un script `vendor` est filtré par SELinux (`vendor_init`), pas par la
  table des commandes.
- `setprop` : depuis Android 12, `init` vérifie aussi le **type** de la
  propriété (`CheckType`, `prop.cpp:537-541`). Une valeur hors type est
  refusée même si SELinux l'autorise.
- `chown`, `chmod`, `write`, `restorecon` : reconnues, mais soumises aux
  permissions de `vendor_init`. La politique du `vendor` (Android 11) les
  accorde ; c'est elle qui agit.

## 3. Les `setprop` : 147 lignes, 45 noms

Aucun `setprop` ne peut faire tomber `init` : `do_setprop`
(`builtins.cpp:707-719`) ignore le résultat de `SetProperty`. Un refus écrit
une ligne dans `logcat` et l'action continue.

Un `setprop` est refusé pour trois raisons, dans cet ordre :

1. **le nom est déjà pris** — `ro.*` est écrit une seule fois
   (`prop.cpp:405-409`, « Read-only property was already set ») ;
2. **aucun contexte SELinux** — `CheckMacPerms` rend faux si la propriété n'a
   pas d'entrée dans `property_contexts` (`prop.cpp:169-173`) ;
3. **SELinux refuse** — `vendor_init` n'a pas `set_prop` sur le type de la
   propriété (`prop.cpp:527-533`, « SELinux permission check failed »).

Les types cités viennent de la résolution des deux fichiers de contexte :
`system/sepolicy/private/property_contexts` d'AOSP `main` (plateforme) et
`vendor/etc/selinux/vendor_property_contexts` du `x1s` (11 508 o, Android 11).
Les autorisations viennent de deux endroits : la liste explicite d'AOSP `main`
(`vendor_init.te:272-312`) et la politique du `vendor` lui-même
(`vendor_sepolicy.cil`, 30 types accordés à `vendor_init`).

### 3.1 Ce qui passe

| Propriété(s) | Fichier:ligne | Type | Autorisation |
|---|---|---|---|
| `sys.usb.config`, `sys.usb.state`, `sys.usb.configfs` | `init.exynos990.usb.rc:43,84…561`, `init.exynos990.usb.rc:42,72`, `init.recovery.exynos990.rc:7,8` | `usb_control_prop` | AOSP `main` |
| `sys.usb.ffs.ready` | `init.exynos990.usb.rc:78` | `ffs_control_prop` | AOSP `main` |
| `log.tag.*` (40 lignes) | `snap_utility.rc:26-47`, `snaplite_utility.rc:19-40` | `log_prop` | AOSP `main` |
| `persist.radio.multisim.config` | `init.baseband.rc:28,31` | `radio_control_prop` | AOSP `main` |
| `vold.post_fs_data_done` | `init.exynos990.rc:405` | `vold_post_fs_data_prop` | AOSP `main` |
| `ro.bt.bdaddr_path` | `init.exynos990.rc:828` | `exported_bluetooth_prop` | AOSP `main` |
| `vendor.camera.unihal.enable`, `vendor.thermal.bt_completed`, `vendor.vts.native_server.on`, `persist.vendor.btcon.disable` | `camera.unihal.rc:2`, `vendor.samsung.hardware.thermal@1.0-service.rc:10,13`, `init.vendor.rilcommon.rc:14` | `vendor_default_prop` | AOSP `main` |
| `vendor.camera.ppp.erawtid`, `.nativetid`, `.erawstart`, `.nativestart` | `vendor.samsung.hardware.camera.provider@4.0-service_64.rc:17-20` | `vendor_camera_prop` | politique `vendor` |
| `persist.vendor.members.cp_sup` | `init.exynos990.rc:928` | `vendor_members_prop` | politique `vendor` |
| `vendor.TEEGRIS.loaded` | `init.exynos990.rc:387`, `teegris_v4.rc:8` | `vendor_teegris_prop` | politique `vendor` |
| `ro.vendor.nfc.feature.chipname` | `init.nfc.samsung.rc:36` | `vendor_sec_nfc_prop` | politique `vendor` |

### 3.2 Ce qui sera refusé

| Propriété | Fichier:ligne | Section | Type | Cause du refus |
|---|---|---|---|---|
| `wifi.interface` | `wifi.rc:54` | `boot` | `wifi_hal_prop` | aucun `set_prop` pour `vendor_init` |
| `ro.telephony.default_network` | `init.vendor.rilcommon.rc:35` | `post-fs-data` | `telephony_config_prop` | idem |
| `ro.crypto.fde_algorithm` | `init.exynos990.rc:964` | `fs` | `vold_config_prop` | idem |
| `ro.crypto.fuse_sdcard` | `init.exynos990.rc:965` | `fs` | `vold_prop` | idem |
| `ro.gms.dck.eligible_wcc` (29 lignes) | `init.exynos990.rc:1265,1267,…,1321` | `property:sys.boot_completed=1 && property:ro.csc.countryiso_code=…` | `dck_prop` | idem |
| `apexd.config.dm_create.timeout` | `init.vendor.sysfw.rc:21` | `late-init` | `apexd_config_prop` | idem |
| `apexd.config.dm_delete.timeout` | `init.vendor.sysfw.rc:22` | `late-init` | `apexd_config_prop` | idem |
| `apexd.config.loop_wait.attempts` | `init.vendor.sysfw.rc:23` | `late-init` | `apexd_config_prop` | idem |
| `service.adb.root` | `init.recovery.exynos990.rc:6` | `late-init` | `shell_prop` | type noyau, réservé à `init` |
| `ro.debuggable` | `init.recovery.exynos990.rc:5` | `late-init` | `userdebug_or_eng_prop` | type réservé, et déjà posé |
| `persist.rmnet.mux` | `init.exynos990.rc:992` | `fs` | *(aucun)* | aucune entrée de contexte |
| `persist.rmnet.data.enable` | `init.exynos990.rc:993` | `fs` | *(aucun)* | idem |
| `persist.data.wda.enable` | `init.exynos990.rc:994` | `fs` | *(aucun)* | idem |
| `persist.data.df.agg.dl_pkt` | `init.exynos990.rc:995` | `fs` | *(aucun)* | idem |
| `persist.data.df.agg.dl_size` | `init.exynos990.rc:996` | `fs` | *(aucun)* | idem |
| `ro.radio.noril` | `init.exynos990.rc:841` | `boot` | `telephony_config_prop` | déjà posé : `vendor/build.prop:104` |

### 3.3 Conséquence probable, propriété par propriété

| Refus | Ce qui manque | Service ou écran concerné |
|---|---|---|
| `wifi.interface` | le nom de l'interface Wi-Fi | `wificond` et le framework retombent souvent sur `wlan0` ; le Wi-Fi peut rester en place. Le plus visible des refus. |
| `ro.telephony.default_network` | le mode réseau par défaut | téléphonie : le mode reste celui du framework (LTE par défaut), pas de perte de réseau |
| `ro.crypto.fde_algorithm`, `ro.crypto.fuse_sdcard` | deux réglages de chiffrement **FDE** | appareil en FBE : aucun effet attendu |
| `ro.gms.dck.eligible_wcc` | un drapeau d'éligibilité GMS | GMS seulement, pas le démarrage |
| `apexd.config.*` | trois délais d'`apexd` | `apexd` garde ses valeurs par défaut ; montage des APEX un peu plus lent au pire |
| `service.adb.root`, `ro.debuggable` | `adb root` en recovery | recovery seulement, absent du démarrage normal |
| `persist.rmnet.*`, `persist.data.*` | cinq réglages de données mobiles | RIL : valeurs par défaut, pas de perte de service |
| `ro.radio.noril` | rien : la propriété existe déjà | aucun |

**Aucun de ces refus ne concerne un service dont dépend l'écran ou le
démarrage.** Les services d'affichage, d'audio, de capteurs et de radio sont
lancés par `start` / `exec_start` dans leurs `.rc`, et ces commandes passent.

## 4. Le démarrage est-il bloqué ? Non

Trois faits, mesurés :

1. **Aucune commande inconnue.** Les 23 commandes des 89 fichiers existent
   dans la table d'`init` 17 (§2). Une commande inconnue ne tue pas `init` de
   toute façon : il journalise `Unknown command` et passe à la ligne suivante.
2. **Un `setprop` refusé n'échoue pas.** `builtins.cpp:707-719` :
   `SetProperty(args[1], args[2]); return {};` — le résultat est jeté. Aucune
   action n'est interrompue, aucun service n'est empêché de démarrer par ce
   chemin.
3. **Le cas a déjà été réalisé.** La référence `y2s` du même chantier utilise
   le `vendor` d'usine Android 11 (`G986BXXSNHYB1`) sous un système Android 17,
   et démarre ([`REFERENCE-VENDOR-VINTF.md`](REFERENCE-VENDOR-VINTF.md) §0).
   Ce n'est pas une preuve pour `x1s`, c'est une preuve que la combinaison
   « `init` 17 + `vendor` 11 » n'est pas bloquante en soi.

## 5. La correction la moins invasive

**Aucune correction n'est nécessaire pour démarrer.** Garder les 89 fichiers
tels quels est la bonne option : ils sont les octets de Samsung, et les refus
listés au §3.2 coûtent des réglages, pas des services.

Si un symptôme apparaît (Wi-Fi qui ne voit pas `wlan0`), la correction la moins
invasive est **une ligne de politique maison**, pas une modification du
`vendor` : ajouter `set_prop(vendor_init, wifi_hal_prop)` dans notre propre
répertoire de politique, à côté de `mapping/30.0.cil`. Ne jamais éditer
`vendor.rc` : cela changerait les octets d'usine et casserait le `cmp` de
référence.

## 6. Ce que je n'ai pas pu vérifier

- La politique SELinux **de la plateforme vivo** (Android 17) n'a pas été lue :
  les autorisations citées viennent d'AOSP `main`. Si cette plateforme compile
  la règle large `not_compatible_property` (`vendor_init.te:258-265`), les
  types du §3.2 autres que `shell_prop`, `userdebug_or_eng_prop` et les
  propriétés sans contexte passeraient. Le verdict « refusé » est donc le cas
  strict.
- Le `plat_property_contexts` de vivo n'a pas été lu (image système de 7,5 Gio
  non téléchargée). Les cinq propriétés « sans contexte » le sont au regard
  d'AOSP `main` et du fichier du `vendor`.
- Ces scripts n'ont pas été exécutés sous `init` 17 : la chaîne est lue, pas
  exécutée.
- Le `vendor` de `y2s` n'a pas été comparé fichier par fichier au nôtre : la
  ressemblance est celle des deux références du même projet.
