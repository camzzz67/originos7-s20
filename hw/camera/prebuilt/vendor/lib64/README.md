# `vendor/lib64/` — the three provider libraries

Put here the three files that `build-provider.sh` produces:

- `android.hardware.camera.provider@2.4.so`
- `android.hardware.camera.provider@2.5.so`
- `android.hardware.camera.provider@2.6.so`

They are not in this repository: no image we hold carries the 64-bit copies,
and the build of AOSP `hardware/interfaces/camera/provider` needs an AOSP tree.
`build-provider.sh` is the recipe. After it runs, add the three lines it prints
to `../SHA256SUMS`.

The seven device and common libraries are not stored here: the build reads them
from the vivo system tree it already extracts (`work/vivo/root/system/lib64`)
and checks them against `../SHA256SUMS`.
