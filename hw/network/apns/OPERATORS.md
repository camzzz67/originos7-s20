# Opérateurs mobiles français : valeurs et sources

Ce fichier donne les valeurs exactes des APN, une source par valeur, et ce qui
reste incertain. Le fichier prêt à injecter est [apns-fr.xml](apns-fr.xml).

## La source unique

Toutes les valeurs viennent du même fichier, donc elles sont cohérentes entre
elles :

- Dépôt : `LineageOS/android_vendor_lineage`
- Branche : `lineage-22.1`
- Fichier : `prebuilt/common/etc/apns-conf.xml`
- URL brute :
  `https://raw.githubusercontent.com/LineageOS/android_vendor_lineage/lineage-22.1/prebuilt/common/etc/apns-conf.xml`
- Copie lue le 2026-12-12 : 618 652 octets, 126 blocs `mcc="208"`.

Pourquoi cette source et pas une page d'opérateur : c'est la liste qui tourne
réellement sur des téléphones non Samsung en France. Une page d'assistance
donne souvent l'APN d'un modèle ancien, ou oublie le proxy MMS. Chaque ligne de
`apns-fr.xml` cite le nom du bloc d'origine, par exemple « Orange FR-MMS ».

Ce que cette source **ne** prouve pas : elle ne prouve pas qu'Android 17 de vivo
lit ce fichier, ni que le réseau accepte la session. Cela se voit seulement sur
le téléphone (voir `docs/NETWORK.md`, section 1.5).

## Tableau des valeurs

`Type` : `default,supl` = données ; `mms` = messages multimédia.
`Protocole` : `IP`, valeur par défaut d'Android. LineageOS ne pose aucun
attribut `protocol` pour ces blocs, donc son réglage effectif est `IP`.

### Orange France — MCC 208

| MNC | Nom affiché | APN | Type | Protocole | MMS : centre / proxy:port | Source (bloc LineageOS) |
|---|---|---|---|---|---|---|
| 01 | FR-Orange | `orange` | default,supl | IP | — | `Orange France`, user/password `orange` |
| 01 | FR-Orange MMS | `orange.acte` | mms | IP | `http://mms.orange.fr` / `192.168.10.200:8080` | `Orange FR-MMS` |
| 02 | FR-Orange | `orange.fr` | default,supl | IP | — | `Orange GPRS ISP` |
| 02 | FR-Orange MMS | `orange.acte` | mms | IP | `http://mms.orange.fr/` / `192.168.10.200:8080` | `MMS Orange GPRS` |

### SFR — MCC 208

| MNC | Nom affiché | APN | Type | Protocole | MMS : centre / proxy:port | Source (bloc LineageOS) |
|---|---|---|---|---|---|---|
| 09 | FR-SFR | `sl2sfr` | default,supl | IP | — | `SFR` |
| 09 | FR-SFR MMS | `mmssfr` | mms | IP | `http://mms1` / `10.151.0.1:8080` | `SFR MMS` |
| 10 | FR-SFR | `sl2sfr` | default,supl | IP | — | `SFR` |
| 10 | FR-SFR MMS | `mmssfr` | mms | IP | `http://mms1` / `10.151.0.1:8080` | `SFR MMS` |
| 11 | FR-SFR | `websfr` | default,supl | IP | — | `ACCESS DATA` |
| 11 | FR-SFR MMS | `mmssfr` | mms | IP | `http://mms1` / `10.151.0.1:8080` | `MMS` |
| 13 | FR-SFR | `websfr` | default,supl | IP | — | `ACCESS DATA` |
| 13 | FR-SFR MMS | `mmssfr` | mms | IP | `http://mms1` / `10.151.0.1:8080` | `MMS` |

Attention : 208-11 et 208-13 n'utilisent pas `sl2sfr` mais `websfr` dans la
source. Recopier `sl2sfr` sur ces deux MNC casse la data.

### Bouygues Telecom — MCC 208

| MNC | Nom affiché | APN | Type | Protocole | MMS : centre / proxy:port | Source (bloc LineageOS) |
|---|---|---|---|---|---|---|
| 20 | FR-Bouygues | `mmsbouygtel.com` | default,supl,mms | IP | `http://mms.bouyguestelecom.fr/mms/wapenc` / `62.201.129.226:8080` | `Bouygues Telecom` |
| 21 | FR-Bouygues | `ebouygtel.com` | default,supl | IP | — | `BouyguesGPRS ISP` |
| 21 | FR-Bouygues MMS | `mmsbouygtel.com` | mms | IP | idem ci-dessus | `MMS Bouygues` |
| 88 | FR-Bouygues | `ebouygtel.com` | default,supl | IP | — | `BouyguesGPRS ISP` |
| 88 | FR-Bouygues MMS | `mmsbouygtel.com` | mms | IP | idem ci-dessus | `MMS Bouygues` |

Chez Bouygues, 208-20 tient la data et les MMS dans un seul APN. Sur 208-21 et
208-88, la source sépare les deux.

### Free Mobile — MCC 208

| MNC | Nom affiché | APN | Type | Protocole | MMS : centre / proxy:port | Source (bloc LineageOS) |
|---|---|---|---|---|---|---|
| 15 | FR-Free | `free` | default,supl | IP | — | `Free Mobile` |
| 15 | FR-Free MMS | `mmsfree` | mms | IP | `http://mms.free.fr` / aucun proxy dans la source | `Free Mobile MMS` |
| 16 | FR-Free | `free` | default,supl | IP | — | **dérivé** : copie de 208-15, pas dans la liste |

## Ce qui est dérivé ou incertain

| Point | État | Pourquoi |
|---|---|---|
| 208-16 Free | dérivé | MNC Free présent dans les tables, mais aucun bloc dans la source. Bloc inutilisé si la SIM est en 208-15 |
| Proxy MMS Free | absent | La source n'en donne pas. Si les MMS échouent, essayer `mmsproxy=192.168.0.254`, `mmsport=8080` : valeur **non vérifiée**, à ne pas mettre par défaut |
| `protocol` | IP | Choix explicite. `IPV4V6` est possible après un test qui montre que le réseau rend bien une adresse v6 |
| 208-09 Orange ? | — | 208-09 n'est pas Orange : c'est SFR. Le bloc AOSP « Orange » en 208-09 n'existe pas dans la source |
| MVNO | non traité | NRJ, Cdiscount, Auchan, Lebara, Lycamobile, La Poste Mobile ont leurs propres APN et souvent `mvno_type`. Utile seulement si la SIM est un MVNO : voir la liste dans la source |
| VoLTE | hors APN | Un APN `type="ims"` n'existe pas dans cette liste. La voix 4G dépend de la pile IMS, pas du fichier APN. Voir `docs/NETWORK.md`, section 4.2 |

## Ce qui manquait dans le travail IMS précédent

Le dossier `hw/ims/apns/` contient une première version, `apns-conf-fr.xml`,
qui n'est pas fausse mais qui est incomplète :

| Écart | Détail |
|---|---|
| Aucun APN MMS | Les quatre opérateurs ont des MMS. Le fichier précédent les laissait en commentaire, donc pas de photo par SMS au premier démarrage |
| Proxy MMS Orange | Le commentaire indiquait `192.168.10.106`. La source donne `192.168.10.200` |
| MNC SFR 11 et 13 | Le fichier précédent mettait `sl2sfr` sur les quatre MNC SFR. La source donne `websfr` en 11 et 13 |
| Fusion manuelle | « copier les lignes une par une » : pas reproductible. Remplacé par `build-apns-conf.sh` |
| Aucun contrôle | Rien ne disait, après le démarrage, si l'APN était présent et utilisé. C'est le rôle de `../check-data.sh` |

L'ancien fichier n'est pas supprimé : il appartient à `hw/ims/`. La référence
est maintenant `hw/network/apns/`.
