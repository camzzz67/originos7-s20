# Root et GApps

## Root : Magisk seul

La voie retenue est **Magisk**, patché sur le `boot.img` d'ArtisanROM.

1. Extraire `boot.img` de `OriginOS7-S20.zip` (c'est celui d'ArtisanROM).
2. Copier `boot.img` sur le téléphone.
3. Dans Magisk : `Install` > `Select and Patch a File`, choisir `boot.img`.
4. Récupérer `magisk_patched-*.img`.
5. Flasher l'image sur la partition `boot` : TWRP > `Install` > `Install Image`,
   ou Odin avec un tar en **AP**.

Garde une copie du `boot.img` d'origine. Le flash du zip de ROM écrase `boot` :
il faut refaire le patch après chaque mise à jour de la ROM.

### KernelSU-Next et ReSukiSU : dans le noyau, compilé ici

Le noyau 4.19 n'est pas GKI, donc le mode LKM de KernelSU est hors jeu. Le
pilote se compile dans l'arbre à la place :

```sh
ROOT_DRIVER=ksunext  bash kernel/build-kernel.sh   # CONFIG_KSU_SYSCALL_TABLE_HOOK
ROOT_DRIVER=resukisu bash kernel/build-kernel.sh   # + les cinq hooks manuels
```

`hw/root/ksu-check.sh` relit le `.config` résolu et refuse un noyau où le
pilote n'est pas réellement activé. Les détails, les applis à installer et le
retour arrière : [ROOT.md](ROOT.md).

### APatch : image `boot`, clé du propriétaire

`hw/root/root-image.sh --root apatch` produit `boot-apatch.img` avec les outils
KernelPatch épinglés, à condition que `APATCH_SUPERKEY` soit posé : la clé est
celle du propriétaire et n'est jamais écrite dans le dépôt. Voir [ROOT.md](ROOT.md).

### Un seul root à la fois

- **Ne pas installer deux roots.** Ils se disputent la politique SELinux et les
  modules. Le résultat est un téléphone qui ne démarre pas ou qui perd le root
  après un redémarrage.
- Chaque méthode a sa sauvegarde : `out/boot-stock.img`, et celle que
  l'installeur écrit dans `/sdcard/OriginOS7-backup/`.

Magisk ne masque pas l'état du téléphone : le bootloader reste déverrouillé et
le `vbmeta` patché. Cela a un effet sur Play Integrity (voir plus bas).

## GApps

Les GApps doivent être **injectées avant le premier démarrage**, dans `product`
ou `system_ext`. Pas après, pas par une app d'installation.

Raison : `system_server` lit les permissions privilégiées au démarrage. Une app
Google installée après coup ne reçoit pas ces permissions. Sur ce port, l'OTA
vivo ne contient pas de GApps, donc c'est au build de les ajouter.

### Ce qu'il faut dans l'image

| Élément | Où | Remarque |
|---|---|---|
| `GmsCore` (`com.google.android.gms`) | `product/priv-app` ou `system_ext/priv-app` | signé par Google, ne pas re-signer |
| `Google Services Framework` (`com.google.android.gsf`) | idem | idem |
| `Play Store` (`com.android.vending`) | idem | idem |
| `privapp-permissions-*.xml` | `product/etc/permissions/` ou `system_ext/etc/permissions/` | une entrée par permission privilégiée |
| bibliothèques natives | `lib64` de la partition choisie | architecture `arm64` |

### Règles

- Une seule partition d'accueil : `product` ou `system_ext`. Ne pas répartir.
- Les noms de paquets et les chemins des XML doivent correspondre exactement.
  Une permission manquante bloque le démarrage de l'app, pas celui du système.
- Ne jamais re-signer un APK Google : la signature casse les mises à jour et
  Play Integrity.
- La marge de `super` est d'environ 340 MiB (8 660 sur 9 000 Mio). Mesurer
  avant d'ajouter.
- Tester dans cet ordre : boot sans GApps, puis GApps, puis Play Store. Un
  problème par étape.

## Play Integrity

| Niveau | État attendu |
|---|---|
| `BASIC` | Au mieux. Dépend de la build et du `fingerprint` |
| `DEVICE` | Non. Il faut une build certifiée et un boot vérifié |
| `STRONG` | Non. Il faut un bootloader verrouillé et une chaîne de confiance complète |

Le port a un bootloader déverrouillé, un `vbmeta` patché et un `fingerprint`
vivo. `DEVICE` et `STRONG` ne sont pas atteignables par des propriétés. Les
modules de contournement ne sont pas une solution : ils cassent au premier
changement côté Google.

Conséquence pratique : les applis bancaires et certaines applis Google peuvent
refuser de démarrer. C'est une limite du port, pas un réglage à corriger.
