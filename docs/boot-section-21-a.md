
## 21. A fast loop: one fragment, one vendor image, one small zip

Section 20 cost 15 minutes per try, by hand. This section makes that true with
a script: `hw/vendor/rebuild-vendor.sh`. It applies one CIL fragment, compiles
the policy, rebuilds `vendor.img` and packs a zip that writes `vendor` only. It
is not run by anything. No image was produced for this section.

### 21.1 How to run it

The base image is the one the base zip carries: `work/base/vendor.img`,
1 072 431 104 bytes, sha256
`1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2`, taken
from `hw/base/base-images.sha256`. The default fragment is
`hw/camera/sepolicy/camera-aidl.cil`.

```sh
# the normal call: fragment, compile check, image, zip
bash hw/vendor/rebuild-vendor.sh

# another fragment, another output folder
bash hw/vendor/rebuild-vendor.sh --cil hw/camera/sepolicy/my-next.cil --out out/try2

# replace an older zip on purpose
bash hw/vendor/rebuild-vendor.sh --force

# no secilc on this machine: build anyway, and read the warning
bash hw/vendor/rebuild-vendor.sh --no-compile-check
```

The script does seven things, in this order:

1. checks the base image against the manifest, sha256 and size;
2. extracts it: `debugfs` for ext4, `fsck.erofs` for EROFS, chosen by the
   magic bytes, not by the file name;
3. removes an earlier fragment block and appends the new one to
   `vendor/etc/selinux/vendor_sepolicy.cil`, then reads the result back;
4. runs `secilc` on the platform CIL and the patched vendor CIL, and stops on
   the first error;
5. rebuilds `vendor.img` with `mkfs.erofs -zlz4hc,12 --mount-point=/vendor
   --file-contexts=...`, the options of the build;
6. packs `OriginOS7-vendor-x1s.zip` from the same package pieces as
   `hw/vendor/build-vendor-zip.sh`: `update-binary`, `updater-script`,
   `check-vendor.sh` with the new size, `images.sha256`, `FLASH-INFO.txt`;
7. reads `vendor.img` back out of the zip and compares its sha256.

Output: `out/vendor-rebuild/vendor.img` and `out/OriginOS7-vendor-x1s.zip`.
Exit codes: 0 built; 2 bad usage; 3 a tool is missing; 10 base mismatch;
11 cannot extract; 12 no policy file; 13 bad fragment; 20 `secilc` missing;
21 the policy does not compile; 22 `mkfs.erofs` failed; 30 image too big;
40 zip already present; 41 packaging failed.
