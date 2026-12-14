
### 20.4 What to rebuild for each fix

| Fix | Partition | Route | Time per try |
|---|---|---|---|
| the CIL fragment | `vendor` only | add the lines to `vendor_sepolicy.cil` with `secilc` at hand, rebuild `vendor.img`, build `OriginOS7-vendor-x1s.zip`, flash that zip | about 15 minutes end to end |
| a higher AIDL device version | `vendor` only | build the Samsung AIDL provider with a newer `ICameraDevice` version, same image route | hours for the build, then 15 minutes per try |
| nothing on the system | none | the system side needs no change either way | - |

The 15 minutes break down like this: policy edit and `secilc` check, 1 to 5
minutes; `mkfs.erofs` of the vendor tree, under a minute; vendor zip and
`tools/audit/audit-zip.sh --deep`, about 1 minute; flash of the vendor partition
in TWRP, 1 to 3 minutes for 1 GiB; reboot and `dumpsys media.camera`, 2 to 3
minutes.

`super` is not involved: `hw/vendor/build-vendor-zip.sh` writes the vendor
partition only, and `hw/vendor/README.md` says so in its first paragraph. No
`system`, no `product`, no `boot`, no `vbmeta`.

### 20.5 The order to follow after the first boot

1. `dumpsys media.camera` first. If it lists a camera, no fix is needed and this
   section stays a document.
2. If the log shows `Error while registering camera provider service`, the
   registration rule (number 1) is the one to try: it is the only rule that can
   stop the service before any camera exists.
3. If the service registers but `avc: denied` names `video_device`, apply rules
   6 and 7.
4. If the denial comes from `cameraserver` against the camera domain, apply 2 to
   5.
5. Add one block at a time, and keep the previous image. A policy that does not
   compile stops the boot, so the check with `secilc` is not optional.

### 20.6 Limits of this section

- The vivo platform policy was not read, so no line here claims that vivo
  already grants or denies these permissions. The fragment is the full set the
  AIDL path needs, measured missing on the vendor side.
- The fragment was not compiled. `secilc` is not present and the platform policy
  is not in the repository.
- The AIDL answer is read in AOSP source, not in the vivo binary. The patched
  `cameraserver` can still differ.
- Nothing was flashed, and no image was rebuilt for this section.
