### 16.7 Extension: the vendor, and the health and radio answers

The reader now answers the three questions of 17.6 from the files. It reads the
vendor too: the `vendor` partition of the `super` table, or a standalone
`vendor.img` in the zip, whichever is present. `--no-vendor` skips it, and
`--keep` keeps the copies.

New rows in its tables:

| Row | Where | What it decides |
|---|---|---|
| `/system/framework/*health*.jar` | `system` | the HIDL health client of 17.3 is in the framework |
| `/vendor/bin/hw/android.hardware.health@2.1-service*` | `vendor` | the service binary of the vendor |
| `/vendor/etc/init/android.hardware.health@2.1-service-samsung.rc` | `vendor` | the unit that starts it |
| `/vendor/bin/hw/rild`, `/vendor/bin/rild` | `vendor` | the radio binary |
| `/vendor/lib64/libsec-ril.so` | `vendor` | the Samsung RIL library `rild` loads |

New verdict lines, one per question:

- `health, system side`: `the HIDL client is there, so the 17.3 fallback exists`
  or `no *health*.jar, so only an AIDL IHealth would be found`.
- `health, vendor side`: `service and .rc are there`, `PARTIAL` when only one
  half is present, or `no 2.1 service and no .rc` with the consequence of 17.3.
- `radio`: `rild and libsec-ril.so are there`, `rild is there but libsec-ril.so
  is ABSENT`, or `no rild`.

The selftest grew to thirty checks over five cases: a zip with a `super` of
three partitions holding a real EROFS `vendor`, a bare `super.img`, a zip with
a standalone `vendor.img` and no `vendor` partition, a file that is not a
liblp image, and a run with no tools on `PATH`. All thirty pass with
`erofs-utils` 1.7.1.

What it still does not know: whether the vivo framework really ships
`android.hardware.health-V2.0-java` (a row of its table answers it), and whether
the factory vendor's unit starts on this kernel (only the phone answers).

