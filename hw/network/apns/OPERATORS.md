# French mobile operators: values and sources

This file gives the exact APN values, one source per value, and what remains uncertain. The file ready for injection is [apns-fr.xml](apns-fr.xml).

## Single source

All values come from the same file, so they are consistent:

- Repository: `LineageOS/android_vendor_lineage`
- Branch: `lineage-22.1`
- File: `prebuilt/common/etc/apns-conf.xml`
- Raw URL: `https://raw.githubusercontent.com/LineageOS/android_vendor_lineage/lineage-22.1/prebuilt/common/etc/apns-conf.xml`
- Copy read on 2026-12-12: 618 652 bytes, 126 blocks with `mcc="208"`.

This list runs on non-Samsung phones in France. An operator help page often gives an APN for an old model, or omits the MMS proxy. Every line of `apns-fr.xml` cites the original block name, for example "Orange FR-MMS".

This source does not prove that vivo Android 17 reads the file, or that the network accepts the session. That is visible only on the phone (see `docs/NETWORK.md` section 1.5).

## Value table

`Type`: `default,supl` = data; `mms` = multimedia messages.
`Protocol`: `IP`, the Android default. LineageOS sets no `protocol` attribute for these blocks, so its effective setting is `IP`.

### Orange France: MCC 208

| MNC | Display name | APN | Type | Protocol | MMS: centre / proxy:port | Source (LineageOS block) |
|---|---|---|---|---|---|---|
| 01 | FR-Orange | `orange` | default,supl | IP | — | `Orange France`, user/password `orange` |
| 01 | FR-Orange MMS | `orange.acte` | mms | IP | `http://mms.orange.fr` / `192.168.10.200:8080` | `Orange FR-MMS` |
| 02 | FR-Orange | `orange.fr` | default,supl | IP | — | `Orange GPRS ISP` |
| 02 | FR-Orange MMS | `orange.acte` | mms | IP | `http://mms.orange.fr/` / `192.168.10.200:8080` | `MMS Orange GPRS` |

### SFR: MCC 208

| MNC | Display name | APN | Type | Protocol | MMS: centre / proxy:port | Source (LineageOS block) |
|---|---|---|---|---|---|---|
| 09 | FR-SFR | `sl2sfr` | default,supl | IP | — | `SFR` |
| 09 | FR-SFR MMS | `mmssfr` | mms | IP | `http://mms1` / `10.151.0.1:8080` | `SFR MMS` |
| 10 | FR-SFR | `sl2sfr` | default,supl | IP | — | `SFR` |
| 10 | FR-SFR MMS | `mmssfr` | mms | IP | `http://mms1` / `10.151.0.1:8080` | `SFR MMS` |
| 11 | FR-SFR | `websfr` | default,supl | IP | — | `ACCESS DATA` |
| 11 | FR-SFR MMS | `mmssfr` | mms | IP | `http://mms1` / `10.151.0.1:8080` | `MMS` |
| 13 | FR-SFR | `websfr` | default,supl | IP | — | `ACCESS DATA` |
| 13 | FR-SFR MMS | `mmssfr` | mms | IP | `http://mms1` / `10.151.0.1:8080` | `MMS` |

Warning: 208-11 and 208-13 use `websfr`, not `sl2sfr`, in the source. Copying `sl2sfr` to these two MNCs breaks data.

### Bouygues Telecom: MCC 208

| MNC | Display name | APN | Type | Protocol | MMS: centre / proxy:port | Source (LineageOS block) |
|---|---|---|---|---|---|---|
| 20 | FR-Bouygues | `mmsbouygtel.com` | default,supl,mms | IP | `http://mms.bouyguestelecom.fr/mms/wapenc` / `62.201.129.226:8080` | `Bouygues Telecom` |
| 21 | FR-Bouygues | `ebouygtel.com` | default,supl | IP | — | `BouyguesGPRS ISP` |
| 21 | FR-Bouygues MMS | `mmsbouygtel.com` | mms | IP | same as above | `MMS Bouygues` |
| 88 | FR-Bouygues | `ebouygtel.com` | default,supl | IP | — | `BouyguesGPRS ISP` |
| 88 | FR-Bouygues MMS | `mmsbouygtel.com` | mms | IP | same as above | `MMS Bouygues` |

For Bouygues, 208-20 holds data and MMS in one APN. On 208-21 and 208-88, the source separates them.

### Free Mobile: MCC 208

| MNC | Display name | APN | Type | Protocol | MMS: centre / proxy:port | Source (LineageOS block) |
|---|---|---|---|---|---|---|
| 15 | FR-Free | `free` | default,supl | IP | — | `Free Mobile` |
| 15 | FR-Free MMS | `mmsfree` | mms | IP | `http://mms.free.fr` / no proxy in the source | `Free Mobile MMS` |
| 16 | FR-Free | `free` | default,supl | IP | — | **derived**: copy of 208-15, not in the list |

## Derived or uncertain values

| Point | State | Reason |
|---|---|---|
| 208-16 Free | derived | Free MNC exists in the tables, but no block exists in the source. The block is unused if the SIM uses 208-15 |
| Free MMS proxy | absent | The source gives none. If MMS fails, try `mmsproxy=192.168.0.254`, `mmsport=8080`: value **unverified**, do not set it by default |
| `protocol` | IP | Explicit choice. `IPV4V6` is possible after a test shows the network returns an IPv6 address |
| 208-09 Orange? | — | 208-09 is SFR, not Orange. The AOSP "Orange" block at 208-09 does not exist in the source |
| MVNO | not handled | NRJ, Cdiscount, Auchan, Lebara, Lycamobile, La Poste Mobile have their own APNs and often `mvno_type`. Useful only if the SIM is an MVNO; see the list in the source |
| VoLTE | outside APN | An APN `type="ims"` does not exist in this list. 4G voice depends on the IMS stack, not the APN file. See `docs/NETWORK.md` section 4.2 |

## Gaps in the earlier IMS work

The folder `hw/ims/apns/` contains an earlier version, `apns-conf-fr.xml`. It is not wrong, but it is incomplete:

| Gap | Detail |
|---|---|
| No MMS APN | All four operators have MMS. The earlier file left them commented out, so no picture message at first boot |
| Orange MMS proxy | The comment gave `192.168.10.106`. The source gives `192.168.10.200` |
| SFR MNC 11 and 13 | The earlier file used `sl2sfr` on all four SFR MNCs. The source gives `websfr` for 11 and 13 |
| Manual merge | "Copy lines one by one": not reproducible. Replaced by `build-apns-conf.sh` |
| No check | Nothing said after boot whether the APN was present and used. That is the role of `../check-data.sh` |

The old file is kept in `hw/ims/`. The reference is now `hw/network/apns/`.
