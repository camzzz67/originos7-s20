# `hw/camera/prebuilt/` — ten camera HIDL libraries for the vendor image

The Samsung camera stack of the `x1s` vendor needs ten AOSP HIDL camera
libraries in `/vendor/lib64`. This folder holds the manifest, the provenance and
the recipe for the three libraries absent from every image held here.

| File | What it is |
|---|---|
| `REQUIRED` | the ten sonames, one per line |
| `SHA256SUMS` | pinned values: `<sha256>  <bytes>  <soname>` |
| `PROVENANCE.md` | source, size, hash, interface and licence of each file |
| `build-provider.sh` | AOSP recipe for `provider@2.4`, `@2.5`, `@2.6` |
| `vendor/lib64/` | destination of the three provider libraries after build |

## The seven device and common libraries

These are not stored here. The build extracts the vivo `PD2609` system to
`work/vivo/root/system`. `hw/camera/install-vendor.sh` reads the seven files
from `work/vivo/root/system/lib64`, checks each against `SHA256SUMS`, and
copies it into the vendor tree. In the default non-blocking mode, a missing
file or wrong hash makes the hook install nothing and exit 0. `CAMERA_STRICT=1`
makes it a refusal with a non-zero exit code.

## The three provider libraries

Build them on a PC with an AOSP tree:

```sh
bash hw/camera/prebuilt/build-provider.sh --aosp /path/to/aosp --out hw/camera/prebuilt
```

It writes `vendor/lib64/android.hardware.camera.provider@2.4.so`, `@2.5.so` and
`@2.6.so`, and prints the three lines to add to `SHA256SUMS`. Until those three
lines and files exist, the default hook installs no camera library and adds
`camera: not installed — provider pins missing` to the zip manifest. With
`CAMERA_STRICT=1`, it refuses the build.

## Build hook

`hw/camera/install-vendor.sh` runs after `ci/build15.sh` and before
`ci/build12.sh`:

1. Reads `REQUIRED` and `SHA256SUMS`.
2. Finds the ten sources: seven in the vivo tree, three in `vendor/lib64/`.
3. Checks size, SHA-256, ELF64 and AArch64.
4. If any of the ten is missing or non-conforming, installs nothing and exits
   0 by default (writes `out/camera-not-installed` for `ci/build12.sh`), or
   exits 11 with `CAMERA_STRICT=1`.
5. Extracts `out/vendor.img` and refuses a name that already exists in
   `vendor/lib64` or `vendor/lib64/hw`.
6. Copies the ten files, runs `tools/verify/check-camera-closure.sh`, and
   repacks the image with `mkfs.erofs`.
7. Refuses an image larger than the vendor partition (1 072 431 104 bytes).

## Check

```sh
bash tools/verify/check-camera-closure.sh --tree out/camera-vendor/tree \
    --system work/vivo/root/system
```

It runs `readelf -d` on the camera service and on each of the ten libraries,
resolves every `NEEDED` soname against the vendor tree and the system tree, and
fails when one is missing. `--check` is the read-only form used by
`tools/verify/all.sh`; it exits 2 while the three provider libraries are not
built, so the suite reports a missing input rather than a false pass. The build
hook `install-vendor.sh --check` exits 0 by default while the three are absent
(not installed), and exits 2 with `CAMERA_STRICT=1`.
