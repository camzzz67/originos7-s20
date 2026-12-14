
### 19.3 Can the camera work?

**Verdict: unknown, and it is the honest word.** The standard path is the only
one with a chance, and on paper it is now a good chance: the one interface the
system's own matrix requires is the one the vendor serves. Four things stand
between that paper match and a working camera, and none of them can be measured
without the phone.

| Case | Verdict | Cost |
|---|---|---|
| Oui avec l'appli du système | no | the only system camera app is `VivoCamera` (540 MiB in the tree, about 370 MiB in the image against 336 MiB of headroom), and it needs the vivo HAL services, their vendor tags and vivo calibration files. Months of work, unknown result. |
| Oui seulement avec une appli Camera2 | **possible, not proven** | 0 byte: a Camera2 app is already shipped. One flash, one command. |
| Oui après correction | possible | vendor sepolicy rules for `cameraserver` to `hal_camera_default`, or a provider with a higher AIDL version. Hours per try, one flash per try. |
| Non | possible | no camera at all on the port. This is the function the owner uses most; a ROM without it is a test ROM, not a daily one. |

What is proven, and what is not:

- **Proven:** the matrix entry of the system (AIDL, 1 to 3, `ICameraProvider`,
  `<name>/<id>`); the AIDL provider, its instance `internal/0` and its version
  1 in the vendor; the sensor layer next to it (`camera.exynos990.so`,
  `libexynoscamera3.so` and its seven plugins); the HIDL camera provider is
  absent from this vendor.
- **Not proven:** whether the vivo `cameraserver` enumerates AIDL providers
  when its own provider is missing, because that binary is patched; whether a
  client built with the AIDL device client V4 accepts a server that implements
  V1; whether the vivo SELinux policy lets `cameraserver` join
  `hal_camera_default` (the policy is vivo's, the domain is the vendor's); and
  whether the kernel hands `/dev/video*` to the provider under this policy.

No promise is made here. The next section says which app to test with, and
section 19.5 says which command answers the question.
