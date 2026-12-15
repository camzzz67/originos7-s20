#!/bin/sh
# Case for tools/verify/check-super.sh: small super images, one defect each.
# They are built by tools/verify/fixtures/make-super.py, which writes the liblp
# structures by hand; docs/BOOT-CERTAINTY.md section 11 says how they were
# checked against the real AOSP tools.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

build() { # name [flags...] -> IMG
    n=$1; shift
    mkdir -p "$T/$n"
    IMG="$T/$n/super.img"
    if ! python3 "$ROOT/tools/verify/fixtures/make-super.py" "$IMG" "$@" >"$T/$n/make.log" 2>&1; then
        cat "$T/$n/make.log"
        fx_bad "cannot build the fixture $n"
        return 1
    fi
    [ -s "$IMG" ] || { fx_bad "the fixture $n is empty"; return 1; }
}

run() { # name -> FX_RC of check-super.sh on $IMG
    fx_run "$T/$1/run.log" bash "$ROOT/tools/verify/check-super.sh" "$IMG"
}

# 1. a good table passes and names the six partitions
build good
run good
fx_rc "a good super.img" 0 "$FX_RC"
fx_has "it reads the metadata version" "$T/good/run.log" "metadata   version 10.0"
fx_has "it lists the six partitions" "$T/good/run.log" "TABLE OK: system, vendor, product, system_ext, odm, vendor_dlkm"
fx_has "it says the image can be mounted" "$T/good/run.log" "SUPER: OK"
fx_lacks "it reports no problem" "$T/good/run.log" "PROBLEM:"

# 2. a table without system_ext is refused
build nosysx --no-system-ext
run nosysx
fx_rc "a table without system_ext" 3 "$FX_RC"
fx_has "it names the missing partition" "$T/nosysx/run.log" "PROBLEM: system_ext is not in the table"

# 3. two partitions on the same sectors are refused
build overlap --overlap
run overlap
fx_rc "a table with an overlap" 4 "$FX_RC"
fx_has "it names the overlap" "$T/overlap/run.log" "overlap at sectors"

# 4. a damaged header checksum is refused
build broken --break-metadata
run broken
fx_rc "a table with a broken header" 2 "$FX_RC"
fx_has "it says the metadata cannot be read" "$T/broken/run.log" "no metadata copy can be read"

# 5. a sparse image is read through its chunk map
build sparse --sparse
run sparse
fx_rc "a sparse super.img" 0 "$FX_RC"
fx_has "it says the image is sparse" "$T/sparse/run.log" "present in sparse"

# 6. a sparse format this reader does not know is refused, not guessed
mkdir -p "$T/odd"
python3 - "$T/odd/super.img" <<'EOF'
import struct, sys
# sparse magic, major 2 (this reader knows major 1 only), file header 28,
# chunk header 12, block 4096, one block, one chunk, no checksum
head = struct.pack('<IHHHHIIII', 0xed26ff3a, 2, 0, 28, 12, 4096, 1, 1, 0)
open(sys.argv[1], 'wb').write(head + bytes(4096))
EOF
head -c 4096 /dev/zero >> "$T/odd/super.img"
IMG=$T/odd/super.img
fx_run "$T/odd/run.log" bash "$ROOT/tools/verify/check-super.sh" "$IMG"
fx_rc "an unknown sparse version" 5 "$FX_RC"
fx_has "it says the format is not supported" "$T/odd/run.log" "sparse version"

# 7. no argument is a usage error, not a crash
fx_run "$T/usage.log" bash "$ROOT/tools/verify/check-super.sh"
fx_rc "no argument" 1 "$FX_RC"

fx_end
