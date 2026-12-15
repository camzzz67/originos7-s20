#!/bin/sh
# Case for tools/verify/check-zip.sh: small ROM zips, one defect each.
# The images are fake and small; the paths and the checks are the real ones.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

# build DIR [flags...] -> ZIP and PIN set from the maker
build() {
    d=$1; shift
    mkdir -p "$T/$d"
    if ! out=$(python3 "$ROOT/tools/verify/fixtures/make-gate-zip.py" "$T/$d" "$@" 2>"$T/$d/make.err"); then
        cat "$T/$d/make.err"
        fx_bad "cannot build the fixture $d"
        return 1
    fi
    ZIP=$(printf '%s\n' "$out" | sed -n 1p)
    PIN=$(printf '%s\n' "$out" | sed -n 2p)
    [ -f "$ZIP" ] && [ -f "$PIN" ] || { fx_bad "the fixture $d is incomplete"; return 1; }
}

# gate LOGDIR NAME ZIP PIN -> FX_RC of check-zip.sh
gate() {
    fx_run "$1/$2.log" env BOOT_PIN_FILE="$4" \
        bash "$ROOT/tools/verify/check-zip.sh" "$3" "$1/work-$2"
}

# 1. a good zip passes
build good
gate "$T/good" good "$ZIP" "$PIN"
fx_rc "a good zip" 0 "$FX_RC"
fx_has "it says the zip is good" "$T/good/good.log" "ZIP: OK"
fx_has "it read the partition sizes" "$T/good/good.log" "under the 9437184000 of the partition"
fx_has "it found the mapping" "$T/good/good.log" "system.img holds 30.0.cil"
fx_has "it found the fstab rows" "$T/good/good.log" "the fstab mounts system vendor odm product system_ext vendor_dlkm"
fx_has "it found the VNDK APEX" "$T/good/good.log" "/apex/com.android.vndk.v30.apex"
fx_has "it checked the pin" "$T/good/good.log" "boot.img is the pinned one"
fx_has "it checked FLASH-INFO.txt" "$T/good/good.log" "FLASH-INFO.txt announces super"
fx_has "it read the super table" "$T/good/good.log" "super.img holds the six logical partitions: system vendor product system_ext odm vendor_dlkm"
fx_lacks "it reports no failure" "$T/good/good.log" "[FAIL]"

# 2. the defect of v3: no SELinux 30.0 mapping
build nomap --no-mapping
gate "$T/nomap" nomap "$ZIP" "$PIN"
fx_rc "a zip without the 30.0 mapping" 4 "$FX_RC"
fx_has "it names the mapping" "$T/nomap/nomap.log" "has no 30.0.cil"

# 3. a boot.img that is not the pinned one
build badboot --bad-boot
gate "$T/badboot" badboot "$ZIP" "$PIN"
fx_rc "a zip with another boot.img" 7 "$FX_RC"
fx_has "it names the pin" "$T/badboot/badboot.log" "the pin is"

# 4. FLASH-INFO.txt that does not tell the truth
build badinfo --bad-flash-info
gate "$T/badinfo" badinfo "$ZIP" "$PIN"
fx_rc "a zip with a wrong FLASH-INFO.txt" 8 "$FX_RC"
fx_has "it names the mismatch" "$T/badinfo/badinfo.log" "announces super"

# 5. a missing partition
build nodtbo --no-dtbo
gate "$T/nodtbo" nodtbo "$ZIP" "$PIN"
fx_rc "a zip without dtbo.img" 2 "$FX_RC"
fx_has "it names dtbo" "$T/nodtbo/nodtbo.log" "dtbo.img is not in the zip"

# 6. super.img without system_ext: the install would boot without it
build nosuperx --no-system-ext-super
gate "$T/nosuperx" nosuperx "$ZIP" "$PIN"
fx_rc "a zip whose super has no system_ext" 9 "$FX_RC"
fx_has "it names the missing partition" "$T/nosuperx/nosuperx.log" "system_ext is not in the table"

fx_end
