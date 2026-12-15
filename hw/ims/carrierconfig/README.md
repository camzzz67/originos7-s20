# CarrierConfig for French operators

`CarrierConfig` overlay (RRO) for Orange, SFR, Bouygues Telecom and Free Mobile.

**What it does**: makes VoLTE *available* for these operators and turns off Wi-Fi calling. It creates no IMS stack. Without an IMS stack bound to the framework, these values change nothing visible. See [docs/NETWORK.md](../../../docs/NETWORK.md), section 4.2.

## Contents

| File | Role |
|---|---|
| `Android.bp` | module `runtime_resource_overlay` |
| `AndroidManifest.xml` | target `com.android.carrierconfig`, static |
| `res/xml/vendor.xml` | values per MCC/MNC |
| `res/values/strings.xml` | label |

## Values and reasons

| Key | Value | Reason |
|---|---|---|
| `carrier_volte_available_bool` | `true` | all four operators offer VoLTE |
| `carrier_wfc_ims_available_bool` | `false` | this port has no ePDG stack; `true` would show a setting that fails |
| `carrier_vt_available_bool` | `false` | video calls need the same IMS stack |
| `show_4g_for_lte_data_icon_bool` | `true` | expected display in France |

Deliberately not written:

- `carrier_volte_provisioning_required_bool`: depends on the plan and line, not the network. Read it from a stock phone on the same operator.
- `volte_replacement_rat_int`: the AOSP default is suitable.
- MMS keys: they depend on the APN; see `../apns/`.
- Emergency-call keys: the exact prefix of recent keys is not verified; an invented key is ignored silently.

## Build and preinstall

```sh
# in an Android build tree that accepts this module
m CarrierConfigFranceOverlay
```

Then copy the APK to `product/overlay/` of the extracted tree. The overlay targets a system package: **it must be signed with the platform key** of the vivo system, or it is ignored. The `platform` certificate in `Android.bp` works only if the tree holds that key.

## Check the target package name first

The vivo framework may rename the carrier configuration package. On the device:

```sh
adb shell pm list packages | grep -i carrierconfig
adb shell dumpsys carrier_config | head -40
```

If the package is not `com.android.carrierconfig`, change `android:targetPackage` in `AndroidManifest.xml`. Otherwise the overlay applies to nothing.

## Check that the overlay is read

```sh
adb shell dumpsys carrier_config | grep -i -E 'volte|wfc|mcc|mnc'
```

The displayed value must match the XML. If it does not, the overlay is not signed correctly or is in the wrong folder.

## Limit

These values come from AOSP and public commercial terms of the operators. None was compared with a `CarrierConfig` dump from a stock S20 with a French SIM. They are a starting point, not a verified setting.
