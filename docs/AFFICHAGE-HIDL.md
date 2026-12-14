# L'affichage : un compositeur HIDL 2.3 sous un système Android 17

Question : le `vendor` Android 11 du `x1s` ne fournit un compositeur que par
HIDL, `android.hardware.graphics.composer@2.3`. Le système Android 17
l'accepte-t-il encore, ou attend-il seulement l'AIDL
(`android.hardware.graphics.composer3`) ?

**Réponse : il l'accepte.** AOSP `main` garde les deux chemins côte à côte :
`HidlComposerHal.cpp` (65 170 o) implémente les versions 2.2, 2.3 et 2.4
(`:982`, `:1083`, `:1205`), et `ComposerHal.cpp` ne choisit l'AIDL que si un
service AIDL est **déclaré** sur l'appareil. Notre `vendor` ne déclare pas
`composer3` : le chemin HIDL est donc celui qui s'ouvre. La référence `y2s`
le prouve en pratique : `composer@2.3`, système Android 17, et elle affiche.

## 1. Ce que le `vendor` déclare, ligne par ligne

Fichier `/vendor/etc/vintf/manifest.xml` (532 lignes). Trois entrées
graphiques, toutes `format="hidl"` :

```xml
140    <hal format="hidl">
141        <name>android.hardware.graphics.allocator</name>
142        <transport>hwbinder</transport>
143        <version>2.0</version>
144        <interface>
145            <name>IAllocator</name>
146            <instance>default</instance>
147        </interface>
148        <fqname>@2.0::IAllocator/default</fqname>
149    </hal>
150    <hal format="hidl">
151        <name>android.hardware.graphics.composer</name>
152        <transport>hwbinder</transport>
153        <version>2.3</version>
154        <interface>
155            <name>IComposer</name>
156            <instance>default</instance>
157        </interface>
158        <fqname>@2.3::IComposer/default</fqname>
159    </hal>
160    <hal format="hidl">
161        <name>android.hardware.graphics.mapper</name>
162        <transport arch="32+64">passthrough</transport>
163        <version>2.1</version>
164        <interface>
165            <name>IMapper</name>
166            <instance>default</instance>
167        </interface>
168        <fqname>@2.1::IMapper/default</fqname>
169    </hal>
```

Ce qui **n'est pas** là :

| Attendu | Présent ? |
|---|---|
| `android.hardware.graphics.composer@2.4` | non |
| `android.hardware.graphics.composer3` en AIDL (`format="aidl"`) | **non** |
| `android.hardware.graphics.mapper@4.0` | **non** (le manifeste dit 2.1) |
| `android.hardware.graphics.allocator@3.0` ou `4.0` | non (2.0) |
| `android.hardware.graphics.common@1.x` | pas d'entrée : c'est une bibliothèque de types, pas un service |

Aucun autre fichier de `vendor/etc/vintf/manifest/` ne parle de graphique
(`grep -l graphics` : aucun). L'`odm` n'a aucune entrée graphique.

### 1.1 Les binaires correspondants, mesurés

| Chemin dans le `vendor` | Octets |
|---|---:|
| `bin/hw/android.hardware.graphics.composer@2.3-service` | (binaire) |
| `lib64/hw/hwcomposer.exynos990.so` | 71 864 |
| `bin/hw/android.hardware.graphics.allocator@2.0-service` | (binaire) |
| `lib64/hw/android.hardware.graphics.allocator@2.0-impl.so` | 20 976 |
| `lib64/hw/android.hardware.graphics.mapper@2.0-impl-2.1.so` | 34 864 |
| `lib64/hw/gralloc.exynos990.so` | 80 024 |
| `lib64/hw/gralloc.default.so` | 20 640 |
| `lib64/libhwc2on1adapter.so` | (présent) |
| `lib64/libgrallocusage.so` | (présent) |
| `lib64/libExynosHWCService.so` | (présent) |

`strings` sur `android.hardware.graphics.mapper@2.0-impl-2.1.so` ne rend que
`android.hardware.graphics.mapper@2.0` et `@2.1` : ce module n'enregistre
**pas** de mapper 4.0. Le « mapper@4.0 » de la question n'existe pas dans ce
`vendor` ; c'est 2.1.

## 2. Le compositeur HIDL 2.3 en Android 17 : accepté, et par quelle ligne

Le choix se fait dans `frameworks/native/services/surfaceflinger/DisplayHardware/ComposerHal.cpp`,
42 lignes, AOSP `main` :

```cpp
#include "AidlComposerHal.h"
#include "HidlComposerHal.h"

std::unique_ptr<Composer> Composer::create(const std::string& serviceName) {
    if (AidlComposer::isDeclared(serviceName)) {
        return std::make_unique<AidlComposer>(serviceName);
    }
    return std::make_unique<HidlComposer>(serviceName);
}
```

- `AidlComposer::isDeclared` est `AidlComposerHal.cpp:236-238` :
  `return AServiceManager_isDeclared(instance(serviceName).c_str());` — c'est
  une question de **déclaration VINTF**, pas de disponibilité.
- Notre `vendor` ne déclare pas `composer3` (§1) : `isDeclared` rend faux, donc
  `HidlComposer` est construit.

Et le chemin HIDL est complet dans `HidlComposerHal.cpp`, toujours dans AOSP
`main` (65 170 o) :

| Ligne | Contenu |
|---|---|
| `:30` | `#include <android/hardware/graphics/composer/2.1/types.h>` |
| `:32` | `#include <composer-command-buffer/2.2/ComposerCommandBuffer.h>` |
| `:982` | `// Composer HAL 2.2` |
| `:1083` | `// Composer HAL 2.3` |
| `:1205` | `// Composer HAL 2.4` |

**Aucune version d'Android n'a retiré l'HIDL graphique côté client.** Mesure
sur les tags, fichier `DisplayHardware/ComposerHal.cpp` :

| Tag | Octets | Références HIDL |
|---|---:|---:|
| `android-12.0.0_r1` | 51 612 | 68 |
| `android-13.0.0_r1` | 1 103 | 2 |
| `android-14.0.0_r1` | 1 103 | 2 |
| `android-15.0.0_r1` | 1 103 | 2 |
| `android-16.0.0_r1` | 1 119 | 2 |
| `android-17.0.0_r1` | 1 074 | 2 |
| `main` | 1 103 | 2 |

La chute brutale entre 12 et 13 n'est pas une suppression : c'est un
**découpage**. Depuis Android 13, `ComposerHal.cpp` n'est plus que
l'aiguillage, et le code HIDL vit dans `HidlComposerHal.cpp`, présent dans le
répertoire `DisplayHardware/` à `android-13.0.0_r1` comme à `main`.

## 3. `mapper` et `allocator` : le système n'attend pas l'AIDL

### 3.1 Mapper

`frameworks/native/libs/ui/GraphicBufferMapper.cpp` essaie les versions dans
l'ordre, `main` :

```cpp
54    Gralloc2Mapper::preload();
55    Gralloc3Mapper::preload();
56    Gralloc4Mapper::preload();
57    Gralloc5Mapper::preload();
...
61    mMapper = std::make_unique<const Gralloc5Mapper>();
63        mMapperVersion = Version::GRALLOC_5;
...
76    mMapper = std::make_unique<const Gralloc2Mapper>();
78        mMapperVersion = Version::GRALLOC_2;
```

Le mapper 2.x est donc toujours un candidat. Et il correspond exactement à
notre `vendor`, qui est en **passthrough** — `Gralloc2.cpp:79-90` :

```cpp
void Gralloc2Mapper::preload() {
    android::hardware::preloadPassthroughService<hardware::graphics::mapper::V2_0::IMapper>();
}
...
    if (mMapper->isRemote()) {
        LOG_ALWAYS_FATAL("gralloc-mapper must be in passthrough mode");
```

Le manifeste du `vendor` dit `transport arch="32+64" passthrough` (ligne 162) :
c'est la forme attendue.

### 3.2 Allocator

`GraphicBufferAllocator.cpp:52-67` choisit l'allocateur d'après la version du
mapper :

```cpp
    switch (mMapper.getMapperVersion()) {
        case Version::GRALLOC_5: mAllocator = Gralloc5Allocator…
        case Version::GRALLOC_4: mAllocator = Gralloc4Allocator…
        case Version::GRALLOC_3: mAllocator = Gralloc3Allocator…
        case Version::GRALLOC_2: mAllocator = Gralloc2Allocator…
```

`Gralloc2.cpp` parle `allocator@2.0`
(`using …allocator::V2_0::IAllocator;`). L'`allocator@2.0` du `vendor`
(`…@2.0-impl.so`, 20 976 o) est donc le bon interlocuteur. **Le système n'a
pas besoin d'un `allocator@3.0`, ni d'un `allocator` AIDL**, pour un vendor qui
n'a que du 2.0.

## 4. Verdict : l'affichage a une chance, et elle est bonne

Oui. Rien dans Android 17 ne refuse ce que ce `vendor` propose :

| Maillon | Ce que le `vendor` a | Ce qu'Android 17 demande | Verdict |
|---|---|---|---|
| Compositeur | HIDL 2.3 | HIDL 2.1 à 2.4, ou AIDL `composer3` | accepté |
| Mapper | HIDL 2.1 passthrough | HIDL 2.0/2.1, 3.0, 4.0, ou AIDL | accepté |
| Allocator | HIDL 2.0 | celui de la version du mapper | accepté |

Ce qui manque encore n'est pas la version du HAL, c'est le reste de la chaîne,
déjà traité ailleurs :

1. le **VNDK 30** ([`VNDK-APEX.md`](VNDK-APEX.md)) : sans lui, ni
   `hwcomposer.exynos990.so` ni `gralloc.exynos990.so` ne se lient ;
2. les liens du binaire `composer@2.3-service` avec les bibliothèques du
   système (`libui`, `libhidlbase`, `libbase`, `libsync`…) ;
3. SELinux : `surfaceflinger` doit pouvoir trouver le service
   `android.hardware.graphics.composer@2.3::IComposer` (`hwservice_contexts`
   du `vendor`, présent : `vendor_hwservice_contexts`, 10 970 o).

**Aucun pont n'est nécessaire.** Il n'y a pas de `hwc2` compatible à écrire, ni
de service AIDL à ajouter : le chemin HIDL existe déjà des deux côtés.

### 4.1 Ce que la référence `y2s` prouve

Le port `y2s` utilise le **même `vendor` d'usine Android 11** (S20+,
`G986BXXSNHYB1`), qui déclare lui aussi `graphics.composer@2.3`
([`REFERENCE-VENDOR-VINTF.md`](REFERENCE-VENDOR-VINTF.md) §0, ligne 58), et il
**démarre sous Android 17 avec l'écran**. C'est la preuve par l'exemple que
l'HIDL 2.3 est accepté par ce système : la même combinaison fonctionne sur le
même matériel de la même génération. Ce n'est pas une mesure faite ici, c'est
un port qui tourne.

## 5. Ce que le système vivo porte pour le HIDL graphique

Lu dans `/system/lib64` de l'image vivo (Android 17), tailles réelles :

| Fichier | Octets |
|---|---:|
| `android.hardware.graphics.composer@2.1.so` | 303 264 |
| `android.hardware.graphics.composer@2.2.so` | 219 968 |
| `android.hardware.graphics.composer@2.3.so` | **303 392** |
| `android.hardware.graphics.composer@2.4.so` | 353 160 |
| `android.hardware.graphics.composer3-V5-ndk.so` | 252 512 |
| `android.hardware.graphics.mapper@2.0.so` | 118 984 |
| `android.hardware.graphics.mapper@2.1.so` | 119 056 |
| `android.hardware.graphics.mapper@3.0.so` | 119 272 |
| `android.hardware.graphics.mapper@4.0.so` | 152 416 |
| `android.hardware.graphics.allocator@2.0.so` | 102 496 |
| `android.hardware.graphics.allocator@3.0.so` | 102 496 |
| `android.hardware.graphics.allocator@4.0.so` | 102 392 |
| `android.hardware.graphics.allocator-V2-ndk.so` | 69 072 |
| `libgralloctypes.so` | 101 680 |
| `libui.so` | 460 480 |
| `libgui.so` | 2 247 536 |

Le système porte donc **les deux mondes** : les quatre clients HIDL du
compositeur (2.1 à 2.4), l'AIDL `composer3`, et les quatre mappers HIDL. Rien
n'a été retiré de l'image vivo.

Absents de `/system/lib64` : `libhwc2on1adapter.so` et `libgrallocusage.so`.
Les deux sont dans le `vendor` du `x1s` — c'est leur place.

## 6. Ce que je n'ai pas pu vérifier

- Le code cité est AOSP `main` et les tags publics, pas la branche exacte du
  système vivo. Une OEM peut retirer un chemin ; l'image vivo montre les
  bibliothèques, pas le code.
- Le `composer@2.3-service` du `vendor` n'a pas été exécuté : ses dépendances
  de linkage n'ont pas été vérifiées symbole par symbole.
- Le mapper 2.1 du `vendor` n'a pas été chargé par un `SurfaceFlinger` réel :
  la chaîne `preloadPassthroughService` est lue, pas exécutée.
- La référence `y2s` est un port communautaire qui démarre : je n'ai pas
  mesuré son écran, je reprends la documentation du projet.
