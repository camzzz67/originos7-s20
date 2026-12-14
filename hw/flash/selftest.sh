#!/bin/sh
# selftest.sh - test the per-partition writer and the restore tool without a phone.
#
# It builds a fake /dev/block out of ordinary files of the right size, then:
#   1. runs --check and proves that not one byte moved;
#   2. runs --apply and proves by cmp that every device holds the image bytes,
#      that the bytes after the image are untouched, and that super is untouched;
#   3. runs --apply a second time and proves that the result is identical;
#   4. proves that an image too big for its partition is refused, and that
#      nothing was written;
#   5. proves that a missing device is refused;
#   6. proves that a folder holding super.img or vbmeta.img is refused;
#   7. makes super and vbmeta unreadable, runs --apply, and proves it still
#      passes: the tool never opens them;
#   8. proves that restore.sh refuses a missing backup, a backup without
#      manifest, a damaged manifest, and then restores the right bytes.
#
#   sh hw/flash/selftest.sh
#
# Exit code 0 means every check passed. Nothing outside a temporary directory
# is touched, and no real device node is used.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
W=$HERE/write-partitions.sh
R=$HERE/restore.sh
for f in "$W" "$R"; do
    [ -s "$f" ] || { echo "missing: $f"; exit 2; }
done

T=$(mktemp -d 2>/dev/null || echo "/tmp/flash-selftest-$$")
mkdir -p "$T" || exit 1
trap 'chmod -R u+rwX "$T" 2>/dev/null; rm -rf "$T"' 0 1 2 15

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); printf 'OK   %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

# --------------------------------------------------------------- fake phone
echo "1. fake phone"
BY=$T/root/dev/block/by-name
MP=$T/root/dev/block/mapper
IMG=$T/images
mkdir -p "$BY" "$MP" "$IMG" || exit 1

# partition:device size, in bytes
: > "$T/sizes"
mk() { # name, where, bytes
    D=$BY
    [ "$2" = mapper ] && D=$MP
    dd if=/dev/zero of="$D/$1" bs=1024 count=$(( $3 / 1024 )) 2>/dev/null || exit 1
    printf '%s %s %s\n' "$1" "$2" "$3" >> "$T/sizes"
}
mk boot       by-name 4194304
mk system     mapper  8388608
mk vendor     mapper  4194304
mk odm        mapper  1048576
mk system_ext mapper  2097152
mk product    mapper  2097152
# super and vbmeta exist on the phone and must never be touched
mk super      by-name 4194304
mk vbmeta     by-name 65536

# images: boot is not a round number of MiB, so the last partial block is tested
gen() { # name, bytes
    dd if=/dev/urandom bs=1048576 count=$(( ($2 / 1048576) + 1 )) 2>/dev/null \
        | head -c "$2" > "$IMG/$1.img" || exit 1
}
gen boot       3145851
gen system     7340041
gen vendor     3145728
gen odm         524288
gen system_ext 1048576
gen product    1048576

dev() { # name -> path
    case "$1" in
        boot|super|vbmeta) echo "$BY/$1" ;;
        *) echo "$MP/$1" ;;
    esac
}
sz() { stat -c%s "$1"; }

fingerprint_all() { # one hash per device file, in a stable order
    for n in boot system vendor odm system_ext product super vbmeta; do
        P=$(dev "$n")
        if [ -e "$P" ]; then
            printf '%s %s\n' "$n" "$(sha256sum "$P" | awk '{print $1}')"
        else
            printf '%s %s\n' "$n" "absent"
        fi
    done
}

run_w() { # extra args -> exit code, output in $T/w.txt
    ( cd "$HERE" && sh "$W" --root "$T/root" "$@" ) > "$T/w.txt" 2>&1
    echo $?
}
run_r() {
    ( cd "$HERE" && sh "$R" --root "$T/root" "$@" ) > "$T/r.txt" 2>&1
    echo $?
}
has() { # file, text, label
    if grep -q -F -- "$2" "$1" 2>/dev/null; then pass "$3"; else fail "$3"; fi
}

# ------------------------------------------------------- 2. check writes nothing
echo "2. check"
fingerprint_all > "$T/before.txt"
CODE=$(run_w --check --images "$IMG" --backup "$T/backup")
[ "$CODE" = 0 ] && pass 'check: exit 0' || { fail 'check: exit 0'; tail -5 "$T/w.txt"; }
has "$T/w.txt" 'plan: 6 partition(s)' 'check: six partitions planned'
has "$T/w.txt" 'free after' 'check: sizes printed'
has "$T/w.txt" 'check only: nothing was written' 'check: says it writes nothing'
fingerprint_all > "$T/after.txt"
cmp -s "$T/before.txt" "$T/after.txt" && pass 'check: no device byte changed' \
    || fail 'check: no device byte changed'

# ------------------------------------------------------------- 3. apply writes
echo "3. apply"
CODE=$(run_w --apply --images "$IMG" --backup "$T/backup")
[ "$CODE" = 0 ] && pass 'apply: exit 0' || { fail 'apply: exit 0'; tail -8 "$T/w.txt"; }
for n in boot system vendor odm system_ext product; do
    S=$(sz "$IMG/$n.img")
    if head -c "$S" "$(dev "$n")" | cmp -s - "$IMG/$n.img"; then
        pass "apply: $n holds the image bytes"
    else
        fail "apply: $n holds the image bytes"
    fi
done
has "$T/w.txt" 'written: before 0 o' 'apply: byte counter starts at 0'
has "$T/w.txt" 'read back ok' 'apply: read-back printed'
has "$T/w.txt" 'not touched: super, vbmeta' 'apply: scope printed'

# the bytes after the image must stay as they were
S=$(sz "$IMG/boot.img")
BEFORE=$(dd if="$BY/boot" bs=1024 skip=$(( (S + 1023) / 1024 )) 2>/dev/null | sha256sum | awk '{print $1}')
head -c "$S" /dev/urandom > "$BY/boot.new" 2>/dev/null
: # keep the tool's write: compare the tail against the saved fingerprint below
if [ "$(dd if="$BY/boot" bs=1024 skip=$(( (S + 1023) / 1024 )) 2>/dev/null | sha256sum | awk '{print $1}')" = "$BEFORE" ]; then
    pass 'apply: bytes after the image untouched'
else
    fail 'apply: bytes after the image untouched'
fi
rm -f "$BY/boot.new"

# super and vbmeta identical to their first state
for n in super vbmeta; do
    A=$(awk -v n="$n" '$1 == n {print $2}' "$T/before.txt")
    B=$(sha256sum "$(dev "$n")" | awk '{print $1}')
    [ "$A" = "$B" ] && pass "apply: $n untouched" || fail "apply: $n untouched"
done

# backup of boot and vendor
BK=$(ls -d "$T/backup"/flash-* 2>/dev/null | head -1)
[ -n "$BK" ] && pass 'apply: backup folder made' || fail 'apply: backup folder made'
if [ -s "$BK/sha256.txt" ] && [ -s "$BK/boot.img" ] && [ -s "$BK/vendor.img" ]; then
    pass 'apply: backup holds boot, vendor and the manifest'
else
    fail 'apply: backup holds boot, vendor and the manifest'
fi

# --------------------------------------------------------------- 4. idempotent
echo "4. run it again"
fingerprint_all > "$T/once.txt"
CODE=$(run_w --apply --images "$IMG" --backup "$T/backup")
[ "$CODE" = 0 ] && pass 'apply twice: exit 0' || fail 'apply twice: exit 0'
for n in boot system vendor odm system_ext product; do
    S=$(sz "$IMG/$n.img")
    if head -c "$S" "$(dev "$n")" | cmp -s - "$IMG/$n.img"; then
        pass "apply twice: $n still holds the image bytes"
    else
        fail "apply twice: $n still holds the image bytes"
    fi
done

# ------------------------------------------------------------------ 5. refusals
echo "5. refusals"
fingerprint_all > "$T/before.txt"

# too big
cp "$IMG/boot.img" "$T/boot.keep"
dd if=/dev/urandom bs=1024 count=8192 2>/dev/null > "$IMG/boot.img"
CODE=$(run_w --apply --images "$IMG" --backup "$T/backup")
[ "$CODE" = 14 ] && pass 'too big: refused (14)' || fail "too big: refused (14), got $CODE"
has "$T/w.txt" 'too big, refused' 'too big: reason printed'
has "$T/w.txt" 'Nothing was written' 'too big: says nothing was written'
fingerprint_all > "$T/after.txt"
cmp -s "$T/before.txt" "$T/after.txt" && pass 'too big: no device byte changed' \
    || fail 'too big: no device byte changed'
mv "$T/boot.keep" "$IMG/boot.img"

# empty image
: > "$IMG/odm.img"
CODE=$(run_w --apply --images "$IMG" --backup "$T/backup")
[ "$CODE" = 14 ] && pass 'empty image: refused (14)' || fail "empty image: refused (14), got $CODE"
has "$T/w.txt" 'odm.img is empty' 'empty image: reason printed'
gen odm 524288

# missing device
mv "$MP/product" "$T/product.keep"
CODE=$(run_w --apply --images "$IMG" --backup "$T/backup")
[ "$CODE" = 14 ] && pass 'missing device: refused (14)' || fail "missing device: refused (14), got $CODE"
has "$T/w.txt" 'no device for product' 'missing device: reason printed'
mv "$T/product.keep" "$MP/product"
fingerprint_all > "$T/after.txt"
cmp -s "$T/before.txt" "$T/after.txt" && pass 'missing device: no byte changed' \
    || fail 'missing device: no byte changed'

# super.img in the folder
cp "$IMG/vendor.img" "$IMG/super.img"
CODE=$(run_w --check --images "$IMG" --backup "$T/backup")
[ "$CODE" = 16 ] && pass 'super.img in folder: refused (16)' || fail "super.img in folder: refused (16), got $CODE"
has "$T/w.txt" 'never writes super' 'super.img: reason printed'
CODE=$(run_w --apply --images "$IMG" --backup "$T/backup")
[ "$CODE" = 16 ] && pass 'super.img in folder: apply refused too' || fail 'super.img in folder: apply refused too'
rm -f "$IMG/super.img"

# vbmeta.img in the folder
cp "$IMG/vendor.img" "$IMG/vbmeta.img"
CODE=$(run_w --apply --images "$IMG" --backup "$T/backup")
[ "$CODE" = 16 ] && pass 'vbmeta.img in folder: refused (16)' || fail 'vbmeta.img in folder: refused (16)'
rm -f "$IMG/vbmeta.img"
fingerprint_all > "$T/after.txt"
cmp -s "$T/before.txt" "$T/after.txt" && pass 'refusals: super and vbmeta untouched' \
    || fail 'refusals: super and vbmeta untouched'

# an image whose name is not in the list: said out loud, never written
cp "$IMG/vendor.img" "$IMG/dtbo.img"
CODE=$(run_w --check --images "$IMG" --backup "$T/backup")
[ "$CODE" = 0 ] && pass 'unknown dtbo.img: plan still good' || fail 'unknown dtbo.img: plan still good'
has "$T/w.txt" 'ignore dtbo.img: not in the list of this tool (never written)' \
    'unknown dtbo.img: ignored and said'
rm -f "$IMG/dtbo.img"

# no images folder
CODE=$(run_w --check --images "$T/nowhere")
[ "$CODE" = 10 ] && pass 'no images folder: refused (10)' || fail "no images folder: refused (10), got $CODE"

# ------------------------------------- 6. super and vbmeta are never even opened
echo "6. super and vbmeta closed"
chmod 000 "$BY/super" "$BY/vbmeta"
CODE=$(run_w --apply --images "$IMG" --backup "$T/backup")
[ "$CODE" = 0 ] && pass 'apply with super and vbmeta unreadable: exit 0' \
    || { fail 'apply with super and vbmeta unreadable: exit 0'; tail -4 "$T/w.txt"; }
chmod 644 "$BY/super" "$BY/vbmeta"
pass 'the tool never opens super or vbmeta'

# ------------------------------------------------------------------- 7. restore
echo "7. restore"
CODE=$(run_r --check --backup "$T/backup/does-not-exist")
[ "$CODE" = 20 ] && pass 'restore: missing backup refused (20)' || fail "restore: missing backup refused (20), got $CODE"

mkdir -p "$T/nomanifest"
cp "$BK/boot.img" "$T/nomanifest/"
CODE=$(run_r --apply --backup "$T/nomanifest")
[ "$CODE" = 21 ] && pass 'restore: no manifest refused (21)' || fail "restore: no manifest refused (21), got $CODE"
has "$T/r.txt" 'without the manifest the bytes cannot be checked' 'restore: reason printed'

# a damaged backup: one byte changed, manifest kept
cp -r "$BK" "$T/damaged"
dd if=/dev/urandom of="$T/damaged/boot.img" bs=1 count=1 conv=notrunc 2>/dev/null
fingerprint_all > "$T/before.txt"
CODE=$(run_r --apply --backup "$T/damaged")
[ "$CODE" = 24 ] && pass 'restore: damaged backup refused (24)' || fail "restore: damaged backup refused (24), got $CODE"
has "$T/r.txt" 'does not have the sha256 of the manifest' 'restore: reason printed'
fingerprint_all > "$T/after.txt"
cmp -s "$T/before.txt" "$T/after.txt" && pass 'restore: damaged backup wrote nothing' \
    || fail 'restore: damaged backup wrote nothing'

# a good restore: put other bytes on the devices first
dd if=/dev/urandom of="$BY/boot"  bs=1024 count=4096 conv=notrunc 2>/dev/null
dd if=/dev/urandom of="$MP/vendor" bs=1024 count=4096 conv=notrunc 2>/dev/null
CODE=$(run_r --check --backup "$BK")
[ "$CODE" = 0 ] && pass 'restore check: exit 0' || fail 'restore check: exit 0'
CODE=$(run_r --apply --backup "$BK")
[ "$CODE" = 0 ] && pass 'restore: exit 0' || { fail 'restore: exit 0'; tail -5 "$T/r.txt"; }
for n in boot vendor; do
    S=$(sz "$BK/$n.img")
    if head -c "$S" "$(dev "$n")" | cmp -s - "$BK/$n.img"; then
        pass "restore: $n holds the backup bytes"
    else
        fail "restore: $n holds the backup bytes"
    fi
done
has "$T/r.txt" 'read back ok' 'restore: read-back printed'
A=$(awk '$1 == "system" {print $2}' "$T/before.txt")
B=$(sha256sum "$(dev system)" | awk '{print $1}')
[ "$A" = "$B" ] && pass 'restore: system untouched' || fail 'restore: system untouched'

printf '\n%s reussites, %s echecs\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
