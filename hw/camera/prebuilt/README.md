# `hw/camera/prebuilt/` — the ten camera HIDL libraries of the vendor image

The Samsung camera stack of the `x1s` vendor needs ten AOSP HIDL camera
libraries in `/vendor/lib64`. This folder holds the manifest, the provenance and
the recipe for the three that are not in any image we hold.

| File | What it is |
|---|---|
| `REQUIRED` | the ten sonames, one per line |
| `SHA256SUMS` | the pins: `<sha256>  <bytes>  <soname>` |
| `PROVENANCE.md` | source, size, hash, interface and licence of each file |
| `build-provider.sh` | the AOSP recipe for `provider@2.4`, `@2.5`, `@2.6` |
| `vendor/lib64/` | where the three provider libraries go once built |

## The seven device and common libraries

They are not stored here. The build already extracts the vivo `PD2609` system
to `work/vivo/root/system`; `hw/camera/install-vendor.sh` reads the seven from
`work/vivo/root/system/lib64`, checks each one against `SHA256SUMS`, and copies
it into the vendor tree. A missing file or a wrong hash stops the build.

## The three provider libraries

Build them on a PC with an AOSP tree:

```sh
bash hw/camera/prebuilt/build-provider.sh --aosp /path/to/aosp --out hw/camera/prebuilt
```

It writes `vendor/lib64/android.hardware.camera.provider@2.4.so`, `@2.5.so` and
`@2.6.so` and prints the three lines to add to `SHA256SUMS`. The build refuses
to pack the vendor image until those three lines and the three files exist.

## The build hook

`hw/camera/install-vendor.sh` runs after `ci/build15.sh` and before
`ci/build12.sh`:

1. reads `REQUIRED` and `SHA256SUMS`;
2. finds the ten sources (seven in the vivo tree, three in `vendor/lib64/`);
3. checks size, SHA-256, ELF64 and AArch64;
4. extracts `out/vendor.img`, refuses a name that already exists in
   `vendor/lib64` or `vendor/lib64/hw`;
5. copies the ten files, runs `tools/verify/check-camera-closure.sh`, and
   repacks the image with `mkfs.erofs`;
6. refuses an image bigger than the vendor partition (1 072 431 104 bytes).

## The check

```sh
bash tools/verify/check-camera-closure.sh --tree out/camera-vendor/tree \
    --system work/vivo/root/system
```

It runs `readelf -d` on the camera service and on each of the ten libraries,
resolves every `NEEDED` soname against the vendor tree and the system tree, and
fails when one is missing. `--check` is the read-only form used by
`tools/verify/all.sh`; it exits 2 while the three provider libraries are not
built, so the suite reports a missing input, not a false pass.
