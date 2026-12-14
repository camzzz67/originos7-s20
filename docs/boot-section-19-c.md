
The fragment is 311 bytes, sha256
`893494c6ce8266be07671eb7303e696ad736c87f52e33d8a2724dc5131d6ee3c`:

```xml
<manifest version="9.0" type="device">
    <hal format="aidl">
        <name>android.hardware.camera.provider</name>
        <fqname>ICameraProvider/internal/0</fqname>
    </hal>
</manifest>
```

The init script starts it as `vendor.camera.provider`, `class hal`, `user
cameraserver`, `group audio camera input drmrpc usb`, `capabilities SYS_NICE`,
with `interface aidl
android.hardware.camera.provider.ICameraProvider/internal/0`.

Two absences matter as much as the files:

1. **There is no HIDL camera provider.** No
   `bin/hw/android.hardware.camera.provider@2.4-service` and no `@2.5` at all;
   the single camera binary is the AIDL one named above. The vendor tree does
   not ship `vendor.samsung.hardware.camera.provider@4.0` either.
2. **The camera entry is in the fragment only.** `etc/vintf/manifest.xml`
   (2 624 B) holds 0 camera entries, and `etc/vintf/compatibility_matrix.xml`
   (2 343 B) asks nothing about the camera. So the vendor asks the system for
   nothing on this topic; only the system asks the vendor.

Against section 19.1, the pair matches on paper: the system wants AIDL
`ICameraProvider` version 1 to 3 at an instance shaped `<name>/<id>`; the vendor
serves AIDL `ICameraProvider` version 1 at `internal/0`. The instance matches
the regex and version 1 is inside 1 to 3. This is the opposite of what
`docs/CAMERA.md` said before this measurement ("the vendor declares HIDL 2.6"):
the HIDL 2.6 entry is not in this vendor at all.

To reproduce, from a checkout:

```sh
curl -L -o lineage.zip \
  https://mirrorbits.lineageos.org/full/x1s/20261211/lineage-24.0-20261211-nightly-x1s-signed.zip
sha256sum lineage.zip          # e2ad35f2…465480
unzip -o lineage.zip vendor.new.dat.br vendor.transfer.list
python3 -c 'import brotli,sys; open("vendor.new.dat","wb").write(brotli.decompress(open("vendor.new.dat.br","rb").read()))'
python3 third_party/sdat2img/sdat2img.py vendor.transfer.list vendor.new.dat vendor.img
sha256sum vendor.img           # 6c2103a1…95246a
fsck.erofs --extract=root vendor.img
ls -l root/bin/hw root/etc/init root/etc/vintf/manifest | grep -i camera
```
