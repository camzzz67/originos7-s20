#!/bin/sh
# Case for tools/verify/check-camera-closure.sh: fake ELF64/AArch64 trees.
# The ELF files have no code, no sections and no symbols; the gate reads the
# ELF header and the dynamic section, and that is what this case drives.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

MK="$ROOT/tools/verify/fixtures/make-fake-elf.py"
fx_marker "$T/system" >/dev/null
fx_marker "$T/vendor" >/dev/null
mkdir -p "$T/system/lib64" "$T/vendor/lib64" "$T/vendor/bin/hw"

mk() { python3 "$MK" "$@"; }

# Platform libraries the seven and the three depend on.
for n in libc.so libm.so libdl.so; do
    mk "$T/system/lib64/$n" "$n"
done
for n in libhidlbase.so libhidltransport.so libhwbinder.so libbase.so; do
    mk "$T/system/lib64/$n" "$n" libc.so
done

# The seven device and common libraries, in the system tree (check mode) and
# in the vendor tree (tree mode).
for s in common@1.0 device@1.0 device@3.2 device@3.3 device@3.4 device@3.5 device@3.6; do
    n="android.hardware.camera.$s.so"
    if [ "$s" = "common@1.0" ]; then
        need="libc.so libm.so libdl.so"
    else
        need="libc.so libm.so libdl.so libhidlbase.so libhidltransport.so libhwbinder.so android.hardware.camera.common@1.0.so"
    fi
    # shellcheck disable=SC2086
    mk "$T/system/lib64/$n" "$n" $need
    # shellcheck disable=SC2086
    mk "$T/vendor/lib64/$n" "$n" $need
done

# The three provider libraries, in the vendor tree and in a fake prebuilt
# folder for the --check form.
for v in 2.4 2.5 2.6; do
    n="android.hardware.camera.provider@$v.so"
    need="libc.so libhidlbase.so libhidltransport.so libhwbinder.so android.hardware.camera.common@1.0.so android.hardware.camera.device@1.0.so android.hardware.camera.device@3.2.so android.hardware.camera.device@3.3.so android.hardware.camera.device@3.4.so android.hardware.camera.device@3.5.so android.hardware.camera.device@3.6.so"
    # shellcheck disable=SC2086
    mk "$T/vendor/lib64/$n" "$n" $need
    mkdir -p "$T/prebuilt/vendor/lib64"
    # shellcheck disable=SC2086
    mk "$T/prebuilt/vendor/lib64/$n" "$n" $need
done
cp "$ROOT/hw/camera/prebuilt/REQUIRED" "$T/prebuilt/REQUIRED"

# The camera service, ELF64, needing the three provider libraries.
mk "$T/vendor/bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64" \
    vendor.samsung.hardware.camera.provider@4.0-service_64 \
    libc.so libhidlbase.so libhidltransport.so \
    android.hardware.camera.provider@2.4.so \
    android.hardware.camera.provider@2.5.so \
    android.hardware.camera.provider@2.6.so

gate() { # logfile args...
    log=$1
    shift
    fx_run "$T/$log.log" env ORIGINOS_FIXTURE=1 \
        bash "$ROOT/tools/verify/check-camera-closure.sh" "$@"
}

# 1. --check on the ten sources: closed.
gate check-good --check --system "$T/system" --prebuilt "$T/prebuilt"
fx_rc "a complete set of ten sources" 0 "$FX_RC"
fx_has "the check says PASS" "$T/check-good.log" "CAMERA-CLOSURE: PASS"
fx_lacks "no failure line" "$T/check-good.log" "FAIL"

# 2. --check with the three provider libraries missing: exit 2, missing input.
rm "$T/prebuilt/vendor/lib64/"android.hardware.camera.provider@2.4.so \
   "$T/prebuilt/vendor/lib64/"android.hardware.camera.provider@2.5.so \
   "$T/prebuilt/vendor/lib64/"android.hardware.camera.provider@2.6.so
gate check-missing --check --system "$T/system" --prebuilt "$T/prebuilt"
fx_rc "three provider libraries not built" 2 "$FX_RC"
fx_has "it names the missing provider" "$T/check-missing.log" "MISSING android.hardware.camera.provider@2.6.so"
fx_has "it counts three provider libraries" "$T/check-missing.log" "MISSING 3 provider libraries"

# 3. Tree mode on a complete vendor tree: closed.
gate tree-good --tree "$T/vendor" --system "$T/system" --prebuilt "$T/prebuilt"
fx_rc "a complete vendor tree" 0 "$FX_RC"
fx_has "the tree is closed" "$T/tree-good.log" "CAMERA-CLOSURE: PASS"
fx_has "it read the service and ten libraries" "$T/tree-good.log" "files 11"

# 4. Tree mode with a NEEDED soname absent from both trees: exit 1.
cp -a "$T/system" "$T/badsystem"
rm "$T/badsystem/lib64/libm.so"
gate tree-bad --tree "$T/vendor" --system "$T/badsystem" --prebuilt "$T/prebuilt"
fx_rc "a tree with libm.so removed" 1 "$FX_RC"
fx_has "it names the missing soname" "$T/tree-bad.log" "NEEDED libm.so is not in the vendor tree or the system tree"
fx_has "it says FAIL" "$T/tree-bad.log" "CAMERA-CLOSURE: FAIL"

fx_end
