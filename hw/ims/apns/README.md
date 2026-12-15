# French operator APNs

`apns-conf.xml` is a fragment to merge into the vivo system file. It does not replace the existing file; it extends it so roaming APNs are kept.

**Written**: data APNs only (`type="default,supl"`). Values are published by the operators and used in most ROMs.

**Not written**: MMS APNs. MMS proxy and port depend on the plan and change. A wrong MMS APN sends an MMS to a dead proxy, and the failure is silent. The template is commented out in the file. Fill it with the operator settings, not with a guessed value.

## Check on the device

```sh
adb shell content query --uri content://telephony/carriers \
  --projection name:apn:mcc:mnc:type:numeric
```

Then:

```sh
adb shell dumpsys telephony.registry | grep -i -E 'apn|data'
adb logcat -b radio -d | grep -i apn
```

## Inject

```sh
# in the extracted tree, after a backup
cp out/product/etc/apns-conf.xml out/product/etc/apns-conf.xml.orig
python3 - <<'PY'
# naive merge: insert the <apn> entries before </apns>
PY
```

Or open both files and copy the eight `<apn>` lines one by one.
