
### 20.2 The fragment, rule by rule

The file is `hw/camera/sepolicy/camera-aidl.cil`. Nothing reads it; it is a text
file with CIL rules, written in the form of `hw/sepolicy/mapping/30.0.compat.cil`.
The path `docs/selinux/port-minimal.cil` named in the request does not exist in
this repository.

| # | Rule | Why it is needed | Evidence |
|---|---|---|---|
| 1 | `(allow hal_camera_default hal_camera_service_202604 (service_manager (add find)))` | lets the provider publish `internal/0` with servicemanager | absent from vendor CIL; `add_service()` expands to this |
| 2 | `(allow cameraserver_202604 hal_camera_service_202604 (service_manager (find)))` | lets `cameraserver` find the provider by name | AOSP `hal_client_domain(cameraserver, hal_camera)` |
| 3 | `(allow cameraserver_202604 hal_camera_default (binder (call transfer)))` | the actual AIDL calls | same macro |
| 4 | `(allow cameraserver_202604 hal_camera_default (fd (use)))` | shared memory and fence handles between the two | same macro, `hal_camera_server` |
| 5 | `(allow cameraserver_202604 hal_camera_default (process (signal)))` | the framework can signal a stuck HAL | `hal_camera_server(cameraserver)` |
| 6 | `(allow hal_camera_default video_device_202604 (dir (search)))` | walk `/dev` for the sensor nodes | `/dev/video*` is `video_device` |
| 7 | `(allow hal_camera_default video_device_202604 (chr_file (ioctl read write getattr lock append map open watch watch_reads)))` | V4L2 ioctls on the sensor nodes | same |

Four more rules are written but **commented out**, because the vendor policy
already grants the neighbouring permissions and these four depend on what the
binary really opens: `ion_device_202604` (Samsung ION),
`dmabuf_system_heap_device_202604`, `hal_graphics_allocator_service_202604`
(AIDL allocator lookup), `camera_device_202604` (`/dev/caminfo`).

Three checks before trusting it:

```sh
# 1. the label of the sensor nodes on the vivo system
adb shell 'ls -Z /dev/video*'
# 2. the label of the provider binary, from the vendor image
fsck.erofs --extract=root vendor.img && \
  grep camera root/etc/selinux/vendor_file_contexts | grep -i exec
# 3. compile the whole policy with the fragment, never with the fragment alone
#    (secilc needs the platform policy as well as the vendor one)
secilc -o /dev/null plat_sepolicy.cil vendor_sepolicy.cil camera-aidl.cil
```

Check 3 cannot run here: the repository holds no vivo platform policy and no
`secilc`. The fragment is therefore **not compiled**, and a CIL syntax error
stops the boot. Run it on the build host before it goes into an image.
