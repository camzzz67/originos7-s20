
## 20. The two camera fixes, prepared and not applied

Section 19 left four unknowns. Two of them can be prepared from files, and this
section does exactly that: one CIL fragment for the SELinux path, one answer on
the AIDL version question. **Nothing here is active.** No script reads the
fragment, no image was rebuilt, nothing was flashed.

### 20.1 SELinux: what is measured, what is missing

Three sources were read, and they are not the same kind of evidence:

| Source | State | What it gives |
|---|---|---|
| `vendor/etc/selinux/vendor_sepolicy.cil` | read in full (423 637 B) | the rules the vendor policy already carries, per domain |
| `vendor/etc/selinux/vendor_file_contexts` | read | the label of the provider binary and of the devices |
| the vivo platform policy | **not read** | it lives in the vivo `system.img`, which this repository does not hold (docs/SEPOLICY.md section 8) |

So the fragment is built on the vendor inventory, on the labels, and on the AOSP
baseline that a vivo policy is derived from. It does **not** claim to know what
the vivo policy already grants. That is the first thing to learn on the phone.

What the vendor policy already grants to `hal_camera_default`, measured:

| Target | Permission |
|---|---|
| `gpu_device_202604` (gralloc device) | chr_file read, write, ioctl, map |
| `hal_graphics_allocator` | memfd read, write, map |
| `hal_graphics_mapper_hwservice_202604` | hwservice_manager find |
| `servicemanager_202604`, `vndservicemanager_202604` | binder call, transfer |
| `sysfs_camera`, `sysfs_camera_writable` | dir search, file read and write |
| `vendor_camera_prop` | file read, property set |

What is **absent** from the same file, and therefore in the fragment:

1. `service_manager add` on `hal_camera_service_202604`. Without it the provider
   cannot publish `internal/0`. The binary even says so in its own string:
   "Error while registering camera provider service".
2. every `cameraserver` to camera rule: no `binder call`, no `service_manager
   find`, no `process signal` from `cameraserver_202604` to the camera domain.
3. every `/dev/video*` rule: `video_device_202604` is granted to
   `hal_evs_default`, `mediacodec` and the composer, never to the camera domain.
