# CarrierConfig pour les opérateurs français

Surcharge `CarrierConfig` (RRO) pour Orange, SFR, Bouygues Telecom et Free
Mobile.

**Ce que ce paquet fait** : il rend la VoLTE *disponible* pour ces opérateurs et
coupe le Wi-Fi calling. Il ne crée aucune pile IMS. Sans pile IMS liée au
framework, ces valeurs ne changent rien de visible. Voir
[docs/NETWORK.md](../../../docs/NETWORK.md), section 4.2.

## Contenu

| Fichier | Rôle |
|---|---|
| `Android.bp` | module `runtime_resource_overlay` |
| `AndroidManifest.xml` | cible `com.android.carrierconfig`, statique |
| `res/xml/vendor.xml` | valeurs par MCC/MNC |
| `res/values/strings.xml` | libellé |

## Valeurs écrites, et pourquoi

| Clé | Valeur | Raison |
|---|---|---|
| `carrier_volte_available_bool` | `true` | les quatre opérateurs proposent la VoLTE |
| `carrier_wfc_ims_available_bool` | `false` | ce port n'a pas de pile ePDG. Une valeur `true` ferait apparaître un réglage qui échoue |
| `carrier_vt_available_bool` | `false` | l'appel vidéo demande la même pile IMS |
| `show_4g_for_lte_data_icon_bool` | `true` | affichage attendu en France |

Non écrit, volontairement :

- `carrier_volte_provisioning_required_bool` : dépend du contrat et de la ligne,
  pas du réseau. À relever sur un téléphone stock du même opérateur.
- `volte_replacement_rat_int` : la valeur par défaut d'AOSP convient.
- les clés MMS : elles dépendent de l'APN, voir `../apns/`.
- les clés d'appel d'urgence : le préfixe exact des clés récentes n'est pas
  vérifié, une clé inventée est ignorée sans bruit.

## Compiler et préinstaller

```sh
# dans un arbre de build Android qui accepte ce module
m CarrierConfigFranceOverlay
```

Puis copier l'APK dans `product/overlay/` de l'arbre extrait. L'overlay cible un
paquet système : **il doit être signé avec la clé plateforme** du système vivo,
sinon il est ignoré. Le certificat `platform` du `Android.bp` ne suffit que si
l'arbre possède cette clé.

## Avant de compiler, vérifier le nom du paquet cible

Le framework vivo peut renommer le paquet de configuration opérateur. Sur
l'appareil :

```sh
adb shell pm list packages | grep -i carrierconfig
adb shell dumpsys carrier_config | head -40
```

Si le paquet n'est pas `com.android.carrierconfig`, changer
`android:targetPackage` dans `AndroidManifest.xml`. Sinon l'overlay ne s'applique
à rien.

## Vérifier que la surcharge est lue

```sh
adb shell dumpsys carrier_config | grep -i -E 'volte|wfc|mcc|mnc'
```

La valeur affichée doit être celle du XML. Si elle ne l'est pas, l'overlay n'est
pas signé correctement, ou il n'est pas dans le bon dossier.

## Limite honnête

Ces valeurs viennent d'AOSP et des conditions commerciales publiques des
opérateurs. Aucune n'a été comparée à un dump `CarrierConfig` d'un S20 stock
avec une SIM française. Elles sont un point de départ, pas une vérité.
