
### 21.4 The compile check: what passed, what could not

**The fragment itself compiles.** `secilc` 3.4 (Debian package, libsepol 3.4)
accepts the fragment when it is compiled with a stub policy that declares the
same classes and types, and writes a 1 598-byte binary policy. So every
statement of `camera-aidl.cil` is valid CIL, every permission name exists, and
no rule is malformed.

**The whole police cannot be compiled here, for two exact reasons:**

1. The Android 17 vendor policy uses a permission kind that libsepol 3.4 does
   not know. `secilc vendor_sepolicy.cil plat_pub_versioned.cil` stops at
   `vendor_sepolicy.cil:2980` with:

   ```
   Unknown permissionx kind, nlmsg. Must be "ioctl"
   Bad allowx rule ... from system/sepolicy/vendor/ot_rcp.te:22
   ```

   A `secilc` built from the Android tree, or a libsepol recent enough to know
   `nlmsg`, is needed. Neither is present in this container.
2. A merge check also needs the platform policy (`plat_sepolicy.cil`), the
   `system_ext` and `product` CILs, and the `mapping/` files of the same build.
   The repository holds none of them: they live in the vivo `system.img`, which
   is not in the repository (`docs/SEPOLICY.md` section 8).

So the check is honest but partial: the fragment is valid CIL, and it is not
proven loadable with the vendor policy. On the build host, with the Android
`secilc` and the platform CIL, step 5 of the script does exactly that merge and
refuses the build on the first error.

### 21.5 The loop after the first boot

1. `dumpsys media.camera` and `logcat -d -b all | grep avc`. Write down the
   exact refusal: source domain, target type, class, permission.
2. Copy the fragment, add the one rule the refusal names:
   `cp hw/camera/sepolicy/camera-aidl.cil hw/camera/sepolicy/try2.cil`.
3. `bash hw/vendor/rebuild-vendor.sh --cil hw/camera/sepolicy/try2.cil`.
4. Flash `out/OriginOS7-vendor-x1s.zip` from TWRP. It writes `vendor` only, it
   checks the sha256 first and rereads the partition after.
5. Reboot, run step 1 again. A wrong rule cannot brick anything: roll back with
   `OriginOS7-base-x1s.zip`, or rebuild without the fragment.

Timing on a normal machine: 1 to 5 minutes for the policy step, under a minute
for `mkfs.erofs` on a 1 GiB tree, about a minute for the zip and its checks, 1
to 3 minutes to flash 1 GiB. Fifteen minutes per try, and no 9 GiB super image.

### 21.6 What this section does not prove

- No real base image was rebuilt: the 1 GiB `vendor.img` is not in the
  repository. The script was tested on small images of both filesystems.
- No phone was involved. The installer's write and read-back path is checked by
  reading its code, not by running it on a partition.
- The policy merge is not verified, for the two reasons of 21.4.
- Nothing is applied by default: the script runs only when someone calls it.
