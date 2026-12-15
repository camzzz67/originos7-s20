# `vendor/lib64/` — the three provider libraries

Place here the three files produced by `build-provider.sh`:

- `android.hardware.camera.provider@2.4.so`
- `android.hardware.camera.provider@2.5.so`
- `android.hardware.camera.provider@2.6.so`

They are not in this repository: no image held here carries the 64-bit copies,
and building AOSP `hardware/interfaces/camera/provider` requires an AOSP tree.
`build-provider.sh` is the recipe. After it runs, add the three lines it prints
to `../SHA256SUMS`.

The seven device and common libraries are not stored here either. The build
reads them from the extracted vivo system tree
(`work/vivo/root/system/lib64`) and checks them against `../SHA256SUMS`.
