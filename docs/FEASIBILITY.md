# Faisabilité du port

Synthèse de la recherche technique du 2026-12-12, remise en forme. Elle dit ce
qui est réaliste, ce qui est difficile et ce qui ne l'est pas. Rien ici n'a été
testé sur un S20 : aucun boot n'a eu lieu. « Réaliste » veut dire « vu dans
d'autres ports ou cohérent avec l'architecture », pas « vérifié ».

## Réaliste

| Point | Pourquoi | Réserve |
|---|---|---|
| Démarrer l'interface vivo | `system` vivo sur le `vendor`, le noyau et le `dtbo` d'ArtisanROM `x1s` | `vbmeta` patché (flag 2), verity désactivée, noyau permissif. Sans noyau permissif, RKP et Knox redémarrent le téléphone |
| Wi-Fi, Bluetooth | HAL et pilotes dans le `vendor` Samsung, framework vivo par-dessus | Partiel. Dépend des interfaces entre le framework vivo et les HAL Samsung |
| Écran, tactile | Panneau et touchscreen gérés par le `vendor` | Partiel. Résolution et densité à vérifier |
| USB, ADB | Fonction du noyau et du `vendor` | Partiel |

L'appareil photo principal peut fonctionner avec une application tierce
(GCam pour Exynos). Pas avec l'application vivo.

## Difficile

| Point | Difficulté |
|---|---|
| Données mobiles et appels | Il faut un `ImsService` lié au framework et un `CarrierConfig` par opérateur |
| VoLTE | Même travail que les appels, avec la pile radio Samsung et les services vivo. Le résultat change selon l'opérateur |
| Les trois capteurs et le zoom optique | Samsung restreint l'accès direct aux capteurs. Le framework vivo ne connaît pas cette API |
| 120 Hz | Le mode 120 Hz n'existe qu'en FHD sur ce modèle. Tenue thermique à mesurer |
| Stabilité | Après une mise à jour ou un redémarrage, un port cross-vendor peut se bloquer sur un HAL absent ou un manifeste VINTF incohérent |

## Irréaliste en l'état

| Point | Raison |
|---|---|
| Empreinte digitale | La chaîne va du HAL à la TA dans le TEE, puis au jeton KeyMint. Elle ne se porte pas par copie de fichiers. La TA vivo ne tourne pas sur le TEE Exynos |
| Appareil photo vivo, avec son traitement et son zoom | Dépend du matériel et de la TA vivo. Une app tierce ne rend pas le même résultat |
| AOD | Dépend du `vendor` Samsung et du framework vivo, avec un état d'écran propre à chaque couche |
| VoWiFi | Même pile IMS que VoLTE, plus le support opérateur |
| RCS | Dépend des services Google et de l'IMS de l'opérateur |
| Double SIM IMS | Deux piles IMS à faire cohabiter |
| Overclock stable à 3 GHz | Les noyaux annoncent 3016 MHz, mais l'ACPM refuse : la mesure réelle plafonne vers 2834 MHz. Le stable réel est proche de 2 GHz. L'undervolt est calibré pour One UI, pas garanti ici |
| Un téléphone quotidien fiable, « sans brick » | Aucune garantie de ce type |

## Conclusion

Le projet produit une démonstration qui démarre, pas un téléphone pour tous les
jours. Les vrais verrous sont le couple TEE/empreinte et la pile IMS. Le zip
TWRP et la procédure d'installation ne sont pas les points bloquants.

## Ce qui a changé depuis

Section vide. À remplir quand un correctif est testé sur l'appareil. Une ligne
par correctif :

```
date | correctif | ce qui change | test sur l'appareil | log
```

## Sources

- Port HyperOS vers S20 Exynos (même développeur qu'ArtisanROM) :
  <https://github.com/Android-Artisan/HyperOS-S20x>
- Port OriginOS 5 vers A21s :
  <https://xdaforums.com/t/shared-originos-5-0-for-samsung-galaxy-a21s.4796748>
- Port OriginOS vers S10 :
  <https://xdaforums.com/t/shared-originos-for-s10-series.4759010>
- Méthode de port cross-vendor :
  <https://gist.github.com/minhmc2007/5a2853b39e635c1545af49f3510f5bd3>
- AOSP : Verified Boot, dm-verity, IMS, Camera HAL, Fingerprint HAL :
  <https://source.android.com>
- Overclock Exynos 990 :
  <https://xdaforums.com/t/ragnarok-sweep-cpu-gpu-overclock-for-exynos-990samsung-galaxy-s20-s20-s20-ultra-exynos-990.4810472>
