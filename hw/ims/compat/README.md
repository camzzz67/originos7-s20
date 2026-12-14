# Paquet de compatibilité : `sehradiomanager`

Ce dossier décrit le seul pont connu entre un framework non-Samsung et le RIL
Samsung. Ce n'est pas un fichier à copier : c'est un service à compiler hors de
ce dépôt.

## Le problème qu'il résout

Le vendor Samsung expose deux couches :

- `android.hardware.radio@1.4/1.5::IRadio`, la HAL standard ;
- `vendor.samsung.hardware.radio@2.x::ISehRadio`, `...bridge@2.0::ISehBridge`,
  `...channel@2.0::ISehChannel` (instances `imsd`, `epdgd`), les extensions.

AOSP n'appelle jamais les extensions. Résultat : la téléphonie de base peut
marcher, mais les barres de signal détaillées, l'icône LTE+ / 5G, l'état IMS et
quelques fonctions Samsung manquent. C'est exactement ce que LineageOS a corrigé
avec `sehradiomanager`, dans `hardware/samsung/ril/sehradiomanager` (dépôt
`LineageOS/android_hardware_samsung`).

## Ce qu'il fait

`sehradiomanager` est un service vendor qui parle `ISehRadio` et expose au
framework ce que la HAL standard ne donne pas : état de signal par technologie,
indicateur LTE+/5G, informations SIM étendues. Il existe en deux variantes,
HIDL et AIDL.

## Pourquoi il ne suffit probablement pas ici

LineageOS ne se contente pas de ce service. Il patche aussi
`frameworks/opt/telephony` (base TrebleDroid) pour que la téléphonie consulte
`sehradiomanager`. Ces patches ne sont pas dans OriginOS, et on ne peut pas
recompiler le framework vivo dans ce projet.

Donc :

| Scénario | Résultat attendu |
|---|---|
| HAL standard liée, extensions ignorées | data, SMS et appels CS possibles. Icônes et état IMS dégradés |
| `sehradiomanager` copié sans patch framework | aucun changement visible : personne ne l'interroge |
| `sehradiomanager` + patches téléphonie | ce que LineageOS obtient, mais il faut recompiler le framework vivo |

Conclusion honnête : **ne pas commencer par là.** D'abord vérifier que la HAL
standard se lie (étape A de `docs/NETWORK.md`). Ce paquet ne sert que si la data
marche déjà et qu'il manque les indicateurs.

## Plan de compilation, si le besoin est prouvé

1. Prendre un arbre LineageOS 24 pour `x1s` (même base que le vendor cible).
2. Vérifier le nom exact du module dans
   `hardware/samsung/ril/sehradiomanager/Android.bp` : il peut être
   `sehradiomanager`, `sehradiomanager.hidl` ou `sehradiomanager.aidl`.
3. Compiler : `m <nom du module>`.
4. Copier dans le vendor extrait :
   - le binaire dans `/vendor/bin/hw/` ;
   - son fichier `.rc` dans `/vendor/etc/init/` ;
   - son fragment de manifeste dans `/vendor/etc/vintf/manifest/`.
5. Ajouter les règles SELinux correspondantes, après un `avc: denied`.
6. Tester : `lshal | grep -i sehradio`, puis `dumpsys telephony.registry`.

## Ce qui n'est pas fourni

- Aucun binaire : il dépend de la clé et de la politique du build LineageOS.
- Aucun patch du framework vivo : il n'est pas recompilable ici.
- Aucune garantie : le service n'a jamais tourné sur ce port.
