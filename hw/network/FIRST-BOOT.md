# First boot: check the network in order

Short document. Run it once, just after the first successful boot. A step passes only after real use, not after a command.

Prerequisites: the phone booted, ADB active, a French SIM inserted, active plan.

## 1. Single command

```sh
bash hw/network/check-data.sh --wifi-off
```

`--wifi-off` turns off Wi-Fi during the test, then turns it back on. Without it, the internet test can pass through Wi-Fi while mobile data is dead.

The script runs six checks in order and stops counting at the first logical failure:

| # | Check | What it reads |
|---|---|---|
| 1 | SIM card | `gsm.sim.state`, SIM MCC/MNC |
| 2 | Network attached | `gsm.operator.numeric`, `gsm.network.type` |
| 3 | Data enabled | airplane mode, `mobile_data` |
| 4 | APN | `content://telephony/carriers` database for this MCC/MNC |
| 5 | IP address | `rmnet*` / `ccmni*` interface and its IPv4 address |
| 6 | Internet | ping `1.1.1.1`, then name resolution |

Expected output when everything works:

```
Données mobiles : OK — les 6 contrôles passent.
```

Each failure prints two lines: `cause probable` and `action`.

## 2. If a check fails

Fix **the first** failure. The following failures almost always follow from it.

| Symptom | Probable cause | Action |
|---|---|---|
| "no phone answers adb" | charge-only cable, USB debugging off, authorization refused | original cable, Developer options > USB debugging, accept on screen |
| SIM `ABSENT` | SIM inserted incorrectly, or SIM HAL not bound | test the SIM in another phone, then `adb shell logcat -b radio -d \| grep -i sim` |
| SIM `PIN_REQUIRED` | locked card | enter the code on screen, rerun the script |
| SIM `NOT_READY` | reading in progress, or SIM HAL not bound | wait 30 s; otherwise `bash hw/ims/probe.sh` |
| no MCC/MNC | radio HAL not bound, bands, or no coverage | `adb shell lshal \| grep -i radio`; manual network search |
| type `EDGE` or `GPRS` | 2G is closed in France; attachment fails | force LTE/3G in Settings > Network |
| "airplane mode active" | airplane mode | `adb shell cmd connectivity airplane-mode disable` |
| "mobile data off" | `mobile_data=0` setting | `adb shell svc data enable` |
| "no APN for 208xx" | `apns-conf.xml` absent or not read at first boot | see section 3, then rebuild the image |
| "APN present but none of type default" | only the MMS APN exists | add the data APN, reset APNs |
| "no IPv4 address" | PDP session refused: wrong APN, protocol, or suspended data | `adb shell logcat -b radio -d \| grep -i -E 'apn\|pdp'` |
| "no reply from 1.1.1.1" | an IP exists but no traffic leaves | `adb shell dumpsys connectivity \| grep -i mobile` |
| "a name does not resolve" | no DNS or wrong private DNS | `getprop net.dns1`, turn off private DNS |

## 3. Fix a missing APN

If check 4 fails after the phone has **already** booted, the APN will not return by itself: the database is already created.

In order, cheapest first:

1. Settings > Network > SIM > APN > menu > **Reset to default**.
2. Check that the operator APN is in the list. If it is still missing, add it by hand with the values in [apns/OPERATORS.md](apns/OPERATORS.md).
3. Rebuild the image with the merged file (see [README.md](README.md)) and flash it again, or delete the telephony database with root: `rm /data/user_de/0/com.android.providers.telephony/databases/telephony.db*`, then reboot.

## 4. Two tests the script does not run

The script reads state. It does not prove use.

1. **SMS**: send an SMS to another number, then receive one. Send failure: message centre (SMSC) missing from the SIM. `adb shell dumpsys isms | head -40`
2. **Call**: call a landline, then receive a call back. Sound must work both ways. Failure: `IRadioVoice` not bound, or call audio route.

In France at the end of 2026, 2G is closed: a call uses 3G or VoLTE. 3G is planned until 2028-2029. VoLTE is not expected on this port; see `docs/NETWORK.md` section 4.3.

## 5. If every check fails from check 1

This is a radio problem, not a network problem. Go to `hw/ims/test-plan.md`, step 0: `adb shell lshal | grep -i radio`. That result decides the rest.

To attach a report:

```sh
bash hw/ims/probe.sh -o probe-report
```

The folder contains `summary.txt` and all `dumpsys` outputs.
