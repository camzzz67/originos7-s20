# USB and ADB

Full analysis: [docs/CORE.md §4](../../../docs/CORE.md).

## Stack

| Item | Value |
|---|---|
| Controller | DWC3, UDC `10e00000.dwc3` |
| Gadget root | `/config/usb_gadget/g1` |
| Functions | `mtp.gs0`, `ptp.gs1`, `ffs.adb`, `rndis.gs4` |
| Vendor HAL | `android.hardware.usb@1.3-service.samsung` (HIDL, probable) |
| Android 17 HAL | `android.hardware.usb.IUsb/default` (AIDL v3) |
| Gadget HAL | `android.hardware.usb.gadget-service.samsung` (LineageOS side) |

**adb does not need the USB HAL.** It needs `adbd`, the `ffs.adb` function, and
`sys.usb.config` containing `adb`. This is why logs are still reachable when
MTP is dead.

**MTP needs the HAL**, because `UsbDeviceManager` asks it to change functions.
Without a matching HAL, the phone stays on charging only.

## Modes

| Mode | `sys.usb.config` | Needs |
|---|---|---|
| Charging | `none` | nothing |
| File transfer | `mtp` | USB HAL, `com.android.mtp` |
| Photo transfer | `ptp` | USB HAL |
| Debugging | `adb` | adbd, `ffs.adb` |
| Both | `mtp,adb` | both |
| USB tethering | `rndis` | USB HAL, network driver on the PC |

## Properties

| Key | Debug | Daily | Notes |
|---|---|---|---|
| `ro.debuggable` | `1` | `0` | build-time only |
| `ro.adb.secure` | `0` | `1` | build-time only |
| `persist.sys.usb.config` | `mtp,adb` | `mtp` | can change at runtime |

Ready-to-use files: `../props/20-usb-debug.prop` and
`../props/30-usb-release.prop`.

Runtime change, no rebuild:

```sh
adb shell su -c 'setprop persist.sys.usb.config mtp,adb'
```

Unplug and replug the cable.

## Checks

```sh
adb shell getprop | grep -E 'sys.usb|ro.adb.secure|ro.debuggable'
adb shell ls /config/usb_gadget/g1
adb shell cat /config/usb_gadget/g1/UDC
adb shell ls /config/usb_gadget/g1/functions
adb shell dumpsys usb | head -60
```

A UDC value of `none` means the gadget is not bound: no USB data at all, only
charging. A missing function means the init script did not create it.

## Honest limits

- MTP and USB tethering may not work if the vendor HAL is HIDL 1.3 and the
  framework only speaks AIDL v3. That is a VINTF and vendor gap.
- USB OTG depends on the controller and the kernel, not on this folder. Test it
  with a real key.
- The vivo USB menu can list modes this vendor does not implement. No property
  removes an entry from that menu.
