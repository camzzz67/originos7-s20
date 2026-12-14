#!/usr/bin/env bash
# selftest.sh - run the Magisk and KernelSU image tools on a FAKE boot image.
#
# The fake image has a correct AOSP boot header (v2, page 2048) and dummy
# kernel/ramdisk bytes in valid gzip + newc cpio containers. This proves the
# tools read the header, patch the ramdisk, verify the result and revert byte
# for byte. It does NOT prove that a phone boots: there is no kernel and no
# Android init in the image.
#
# It uses the official Magisk APK (v31.1, SHA256 pinned in magisk-image.sh).
# Without network and without a cached APK, the patch tests are skipped and the
# run says so.
#
# It also runs check, apply and revert on the REAL x1s boot.img when that file
# is in the cache (hw/magisk/cache/boot-real-x1s.img, or REAL_IMAGE=FILE).
# Absent file: the case is skipped and printed as SKIP. Different SHA256: the
# case fails, it never passes on another image.
#
# Usage: bash hw/magisk/selftest.sh [--magisk-apk FILE]

set -uo pipefail
export LC_ALL=C

HERE=$(cd "$(dirname "$0")" && pwd)
APK="$HERE/cache/Magisk-v31.1.apk"
[ "${1:-}" = "--magisk-apk" ] && APK=$2

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
PASS=0
FAIL=0
SKIP=0
RC=0

ok()   { PASS=$((PASS + 1)); printf 'PASS  %s\n' "$1"; }
bad()  {
    FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$1"
    [ -n "${2:-}" ] && printf '      %s\n' "$2"
    [ -s "$W/last.log" ] && cp "$W/last.log" /tmp/originos7-selftest-last.log
    return 0
}
skip() { SKIP=$((SKIP + 1)); printf 'SKIP  %s\n' "$1"; }

run() {  # run a command, store its status in RC
    set +e
    "$@" > "$W/last.log" 2>&1
    RC=$?
    return 0
}

expect_rc() {  # $1 label, $2 wanted rc
    if [ "$RC" = "$2" ]; then ok "$1 (exit $RC)"; else bad "$1" "wanted exit $2, got $RC. Log: $W/last.log"; fi
}

expect_text() {  # $1 label, $2 pattern
    if grep -q -- "$2" "$W/last.log"; then ok "$1"; else bad "$1" "text not found: $2"; fi
}

mkboot() {  # $1 out, then builder args
    local out=$1
    shift
    python3 "$HERE/make-test-bootimg.py" --out "$out" "$@" > /dev/null
}

kv() { awk -v k="$1" 'index($0,k"=")==1 {sub(/^[^=]*=/,""); print; exit}' "$2"; }

echo "=== fixtures ==="
mkboot "$W/boot-v2.img" --version 2 --page 2048 --kernel 4.19.113
mkboot "$W/boot-v2-4k.img" --version 2 --page 4096 --kernel 4.19.113
mkboot "$W/boot-badmagic.img" --version 2 --broken magic
mkboot "$W/boot-noramdisk.img" --version 2 --broken ramdisk
mkboot "$W/boot-truncated.img" --version 2 --broken truncated
mkboot "$W/boot-5.10.img" --version 2 --kernel 5.10.100
mkboot "$W/boot-gki.img" --version 3 --kernel 5.10.100
ls -l "$W"/*.img | awk '{print "  " $5 " " $9}'

SHA=$(sha256sum "$W/boot-v2.img" | awk '{print $1}')

echo ""
echo "=== header reader ==="
run python3 "$HERE/bootimg.py" verify "$W/boot-v2.img"
expect_rc "bootimg verify accepts a v2 4.19 image" 0
run python3 "$HERE/bootimg.py" verify "$W/boot-v2.img" --json
expect_text "verify reports kernel 4.19.113" '"kernel_version": "4.19.113"'
run python3 "$HERE/bootimg.py" verify "$W/boot-badmagic.img"
expect_rc "bootimg verify refuses a bad magic" 5
run python3 "$HERE/bootimg.py" verify "$W/boot-noramdisk.img"
expect_rc "bootimg verify refuses an image with no ramdisk" 5
run python3 "$HERE/bootimg.py" verify "$W/boot-truncated.img"
expect_rc "bootimg verify refuses a truncated image" 5
run python3 "$HERE/bootimg.py" verify "$W/boot-gki.img" --allow-header 0,1,2,3
expect_text "verify reads a v3 GKI image as GKI" "gki=yes"

echo ""
echo "=== Magisk tool: refusals (no APK needed) ==="
run bash "$HERE/magisk-image.sh" --check --boot "$W/boot-badmagic.img" --expect-sha256 "$SHA" --no-download
expect_rc "bad magic refused" 5
run bash "$HERE/magisk-image.sh" --check --boot "$W/boot-noramdisk.img" --expect-sha256 "$(sha256sum "$W/boot-noramdisk.img" | awk '{print $1}')" --no-download
expect_rc "no ramdisk refused" 5
run bash "$HERE/magisk-image.sh" --check --boot "$W/boot-truncated.img" --expect-sha256 "$(sha256sum "$W/boot-truncated.img" | awk '{print $1}')" --no-download
expect_rc "truncated image refused" 5
run bash "$HERE/magisk-image.sh" --check --boot "$W/boot-5.10.img" --expect-sha256 "$(sha256sum "$W/boot-5.10.img" | awk '{print $1}')" --no-download
expect_rc "5.10 kernel refused (expected 4.19)" 5
run bash "$HERE/magisk-image.sh" --check --boot "$W/boot-gki.img" --expect-sha256 "$(sha256sum "$W/boot-gki.img" | awk '{print $1}')" --no-download
expect_rc "GKI v3 layout refused (x1s uses boot v0-v2)" 5
run bash "$HERE/magisk-image.sh" --check --boot "$W/boot-v2.img" --expect-sha256 0000000000000000000000000000000000000000000000000000000000000000 --no-download
expect_rc "wrong input hash refused" 3
if [ -e "$W/out/boot-magisk-v31.1.img" ]; then bad "refusals wrote no image"; else ok "refusals wrote no image"; fi

echo ""
echo "=== Magisk tool: patch on the fake image ==="
if [ ! -s "$APK" ]; then
    run bash "$HERE/magisk-image.sh" --check --boot "$W/boot-v2.img" --expect-sha256 "$SHA" --magisk-apk "$APK"
fi
if [ -s "$APK" ]; then
    run bash "$HERE/magisk-image.sh" --check --boot "$W/boot-v2.img" --expect-sha256 "$SHA" --magisk-apk "$APK"
    expect_rc "--check accepts the fake image" 0
    expect_text "--check says nothing was written" "Nothing was written"
    [ -e "$W/out/boot-magisk-v31.1.img" ] && bad "--check wrote no image" || ok "--check wrote no image"

    run bash "$HERE/magisk-image.sh" --apply --boot "$W/boot-v2.img" --expect-sha256 "$SHA" \
        --out "$W/out" --magisk-apk "$APK"
    expect_rc "--apply produces a rooted image" 0
    OUTIMG="$W/out/boot-magisk-v31.1.img"
    for f in "$OUTIMG" "$OUTIMG.sha256" "$OUTIMG.manifest" "$W/out/boot-stock.img" "$W/out/boot-stock.img.sha256"; do
        [ -s "$f" ] && ok "file written: $(basename "$f")" || bad "file missing: $f"
    done
    if ( cd "$W/out" && sha256sum -c boot-magisk-v31.1.img.sha256 > /dev/null 2>&1 ); then
        ok "the .sha256 file matches the image"
    else
        bad "the .sha256 file does not match the image"
    fi
    [ "$(sha256sum "$W/out/boot-stock.img" | awk '{print $1}')" = "$SHA" ] \
        && ok "the stock copy is byte-identical to the input" || bad "the stock copy differs from the input"
    [ "$(kv output_sha256 "$OUTIMG.manifest")" = "$(sha256sum "$OUTIMG" | awk '{print $1}')" ] \
        && ok "the manifest records the real output hash" || bad "the manifest output hash is wrong"
    [ "$(kv input_sha256 "$OUTIMG.manifest")" = "$SHA" ] \
        && ok "the manifest records the input hash" || bad "the manifest input hash is wrong"
    run python3 "$HERE/bootimg.py" verify "$OUTIMG" --expect-kernel 4.19
    expect_rc "the rooted image keeps a valid x1s header" 0
    [ "$(kv header_version "$W/last.log")" = 2 ] && ok "the rooted image keeps header v2" || bad "header version changed"
    [ "$(kv kernel_size "$W/last.log")" = "$(python3 "$HERE/bootimg.py" info "$W/boot-v2.img" | awk -F= '$1=="kernel_size"{print $2}')" ] \
        && ok "the rooted image keeps the kernel size" || bad "kernel size changed"

    run bash "$HERE/magisk-image.sh" --check --image "$OUTIMG" --magisk-apk "$APK"
    expect_rc "--check accepts the rooted image and its manifest" 0
    expect_text "--check finds the Magisk markers" "init is magiskinit"

    run bash "$HERE/magisk-image.sh" --revert --image "$OUTIMG" --out "$W/revert"
    expect_rc "--revert accepts the pair" 0
    if cmp -s "$W/revert/boot-stock.img" "$W/boot-v2.img"; then ok "--revert restores a byte-identical image"; else bad "--revert output differs"; fi

    cp "$OUTIMG" "$W/tampered.img"
    cp "$OUTIMG.manifest" "$W/tampered.img.manifest"
    cp "$W/out/boot-stock.img" "$W/boot-stock.img"
    printf 'X' | dd of="$W/tampered.img" bs=1 seek=200 conv=notrunc status=none
    run bash "$HERE/magisk-image.sh" --revert --image "$W/tampered.img" --out "$W/tampered-out"
    expect_rc "a tampered rooted image is refused on revert" 7
    [ -e "$W/tampered-out/boot-stock.img" ] && bad "the tampered revert wrote a file" || ok "the tampered revert wrote nothing"

    run bash "$HERE/magisk-image.sh" --apply --boot "$W/boot-v2-4k.img" \
        --expect-sha256 "$(sha256sum "$W/boot-v2-4k.img" | awk '{print $1}')" \
        --out "$W/out4k" --magisk-apk "$APK"
    expect_rc "--apply works on a 4096-byte page image" 0
else
    skip "Magisk patch tests: no APK at $APK and the download did not run"
fi

echo ""
echo "=== relative paths (the patch runs after a cd) ==="
if [ -s "$APK" ]; then
    OLD=$PWD
    cd "$W"
    run bash "$HERE/magisk-image.sh" --check --boot boot-v2.img --expect-sha256 "$SHA" --magisk-apk "$APK"
    cd "$OLD"
    expect_rc "--check accepts a relative --boot path" 0
    OLD=$PWD
    cd "$W"
    run bash "$HERE/magisk-image.sh" --apply --boot boot-v2.img --expect-sha256 "$SHA" \
        --out relout --magisk-apk "$APK"
    cd "$OLD"
    expect_rc "--apply patches with a relative --boot path" 0
    OLD=$PWD
    cd "$W/out"
    run bash "$HERE/magisk-image.sh" --check --image boot-magisk-v31.1.img --magisk-apk "$APK"
    cd "$OLD"
    expect_rc "--check accepts a relative --image path" 0
else
    skip "relative path tests: no APK"
fi

echo ""
echo "=== real x1s boot image (from the base release, in the cache) ==="
# The real image is not in the repository. Put the boot.img of the base zip at
# hw/magisk/cache/boot-real-x1s.img (or pass REAL_IMAGE=FILE) to run this case.
# Absent image: the case is skipped. Wrong hash: it fails, it never passes on a
# different file.
REALIMG=${REAL_IMAGE:-$HERE/cache/boot-real-x1s.img}
REAL_SHA=df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243
if [ ! -s "$REALIMG" ]; then
    skip "real x1s image absent: put boot.img at hw/magisk/cache/boot-real-x1s.img to run check, apply and revert on it"
else
    GOTSHA=$(sha256sum "$REALIMG" | awk '{print $1}')
    if [ "$GOTSHA" != "$REAL_SHA" ]; then
        bad "the cached real image is not the x1s boot.img" "got $GOTSHA, wanted $REAL_SHA. Nothing was done with it."
    else
        ok "the cached real image has the expected SHA256"
        cp "$REALIMG" "$W/boot-real.img"
        run python3 "$HERE/bootimg.py" verify "$W/boot-real.img"
        expect_rc "bootimg verify accepts the real x1s image" 0
        [ "$(kv header_version "$W/last.log")" = 2 ] \
            && ok "the real image is boot header v2" || bad "the real image header is not v2"
        [ "$(kv page_size "$W/last.log")" = 2048 ] \
            && ok "the real image page size is 2048" || bad "the real image page size is not 2048"
        REAL_KSZ=$(kv kernel_size "$W/last.log")
        [ "$(kv kernel_major_minor "$W/last.log")" = 4.19 ] \
            && ok "the kernel version 4.19 is read from the raw ARM64 kernel" \
            || bad "the kernel version was not read from the raw kernel"
        [ "$REAL_KSZ" = 43888656 ] \
            && ok "the real kernel size is $REAL_KSZ bytes" || bad "unexpected real kernel size: $REAL_KSZ"
        if [ -s "$APK" ]; then
            run bash "$HERE/magisk-image.sh" --check --boot "$W/boot-real.img" --magisk-apk "$APK"
            expect_rc "--check accepts the real x1s image" 0
            run bash "$HERE/magisk-image.sh" --apply --boot "$W/boot-real.img" \
                --out "$W/out-real" --magisk-apk "$APK"
            expect_rc "--apply patches the real x1s image" 0
            expect_text "--apply leaves the real kernel unchanged" "kernel  : unchanged"
            REALOUT="$W/out-real/boot-magisk-v31.1.img"
            [ -s "$REALOUT" ] && ok "the real rooted image was written" || bad "no real rooted image"
            [ "$(kv kernel_size "$REALOUT.manifest")" = "$REAL_KSZ" ] \
                && ok "the real manifest keeps the kernel size" || bad "the real kernel size changed"
            run bash "$HERE/magisk-image.sh" --check --image "$REALOUT" --magisk-apk "$APK"
            expect_rc "--check accepts the real rooted image and its manifest" 0
            expect_text "--check finds magiskinit in the real ramdisk" "init is magiskinit"
            run bash "$HERE/magisk-image.sh" --revert --image "$REALOUT" --out "$W/revert-real"
            expect_rc "--revert accepts the real pair" 0
            if cmp -s "$W/revert-real/boot-stock.img" "$W/boot-real.img"; then
                ok "--revert restores the real image byte for byte"
            else
                bad "--revert output differs from the real image"
            fi
        else
            skip "real image patch tests: no APK"
        fi
    fi
fi

echo ""
echo "=== KernelSU tool ==="
run bash "$HERE/kernelsu-image.sh" --check --boot "$W/boot-v2.img"
expect_rc "KernelSU check says no on the 4.19 boot image" 5
expect_text "KernelSU check names the GKI requirement" "GKI"
expect_text "KernelSU check names the 4.19 kernel" "4.19.113"
run bash "$HERE/kernelsu-image.sh" --apply --boot "$W/boot-v2.img"
expect_rc "KernelSU apply refuses" 5
expect_text "KernelSU apply says nothing was written" "no file was written"
run bash "$HERE/kernelsu-image.sh" --check --boot "$W/boot-gki.img"
expect_rc "KernelSU check says yes on a GKI 5.10 image" 0
run bash "$HERE/kernelsu-image.sh" --apply --boot "$W/boot-gki.img"
expect_rc "KernelSU apply still refuses: no GKI patcher here" 5
if [ -s "$APK" ]; then
    run bash "$HERE/kernelsu-image.sh" --revert --image "$OUTIMG" --out "$W/ksu-revert"
    expect_rc "KernelSU revert restores the stock image" 0
    if cmp -s "$W/ksu-revert/boot-stock.img" "$W/boot-v2.img"; then
        ok "KernelSU revert output is byte-identical"
    else
        bad "KernelSU revert output differs"
    fi
fi

echo ""
echo "=== result ==="
printf '%d passed, %d failed, %d skipped\n' "$PASS" "$FAIL" "$SKIP"
echo "The fake image has a real header and dummy content."
echo "The real case only proves the container and the patch, never the boot."
echo "A pass does NOT prove that a real S20 boots with the patched image."
[ "$FAIL" = 0 ] || exit 1
exit 0
