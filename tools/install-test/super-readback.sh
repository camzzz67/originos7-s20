#!/bin/sh
# super-readback.sh - prove the super read-back of assets/install-logical.sh,
# without a phone.
#
# The block is not copied: it is cut out of the shipped script and run against
# files. Four targets are tried:
#   - a target that holds the image from offset 0 (the write of the installer)
#     and old bytes after it: the read-back must pass, and must ignore the old
#     bytes after the image;
#   - a target that got a short write (one MiB missing at the end): the
#     read-back must refuse with 46;
#   - a target with one wrong byte in the middle: 46;
#   - a target of the size of the image, no tail: passes.
# Then the expression this change replaces is run on the same files, and, when
# busybox is here, on a stream that returns short reads (a pipe). `dd` with a
# count and 1 MiB blocks stops after `count` short reads, so the old expression
# hashes a shorter range; `head -c` keeps reading until it has the full size.
#
# Usage: sh tools/install-test/super-readback.sh
# Exit: 0 every case matches, 1 a case failed, 2 the bench cannot run.
set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO=$(CDPATH= cd -- "$HERE/../.." && pwd)
SCRIPT=$REPO/assets/install-logical.sh

die_bench() { printf 'super-readback.sh: %s\n' "$*" >&2; exit 2; }
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf 'PASS  %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$*"; }

[ -f "$SCRIPT" ] || die_bench "no installer at $SCRIPT"
for t in awk head sha256sum cut tr dd cat mktemp; do
  command -v "$t" >/dev/null 2>&1 || die_bench "$t not found in PATH"
done

WORK=$(mktemp -d "${TMPDIR:-/tmp}/super-readback.XXXXXX") || die_bench "mktemp failed"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM

# The read-back, cut out of the shipped script between two unique lines.
awk '/^  # Read-back\. One reader/,/^  say "read back ok: super/' "$SCRIPT" > "$WORK/readback.sh"
[ -s "$WORK/readback.sh" ] || die_bench "cannot find the read-back block in $SCRIPT"
grep -q 'die 46' "$WORK/readback.sh" || die_bench "the cut block has no die 46"
printf 'block under test (%s lines):\n' "$(wc -l < "$WORK/readback.sh" | tr -d ' ')"
sed 's/^/  | /' "$WORK/readback.sh"

# The expression this change replaces, kept here as the witness of the defect.
# $1 source, $2 size in bytes, $3 way to read the source (if= for a file, cat
# for a pipe: a pipe returns short reads).
old_readback() {
  _real=$1
  _ssz=$2
  _how=${3:-file}
  _blocks=$(( (_ssz + 1048575) / 1048576 ))
  if [ "$_how" = pipe ]; then
    cat "$_real" 2>/dev/null | dd bs=1048576 count="$_blocks" 2>/dev/null \
      | head -c "$_ssz" | sha256sum | cut -d' ' -f1
  else
    dd if="$_real" bs=1048576 count="$_blocks" 2>/dev/null \
      | head -c "$_ssz" | sha256sum | cut -d' ' -f1
  fi
}

# Run the shipped block. $1 target, $2 size in bytes, $3 expected sha256.
run_readback() {
  (
    REAL=$1
    SSZ=$2
    WANT=$3
    say() { printf '  %s\n' "$*"; }
    die() { printf '  %s\n' "$2"; exit "$1"; }
    . "$WORK/readback.sh"
  ) > "$WORK/out.log" 2>&1
  RC=$?
}

# ---------------------------------------------------------------- the files
# 3 MiB + 300 KiB: not a whole number of MiB, so the cut at SSZ is not the cut
# at a block boundary.
SZ=$(( 3 * 1048576 + 307200 ))
PARTSZ=$(( SZ + 1048576 ))
head -c "$SZ" /dev/urandom > "$WORK/super.img"
WANT=$(sha256sum "$WORK/super.img" | cut -d' ' -f1)
printf 'image %s bytes, sha256 %s\n' "$SZ" "$WANT"
printf 'partition %s bytes (image + 1 MiB)\n' "$PARTSZ"

fill() { head -c "$2" /dev/zero | tr '\0' "$3" > "$1"; }

write_image() { # target image
  dd if="$2" of="$1" bs=4096 conv=notrunc 2>/dev/null
}

# ------------------------------------------------------------- case by case
printf '\n-- case 1: the image written at offset 0, old bytes after it\n'
fill "$WORK/t1" "$PARTSZ" O
write_image "$WORK/t1" "$WORK/super.img"
printf 'ZZZZ' | dd of="$WORK/t1" bs=1 seek="$SZ" conv=notrunc 2>/dev/null
run_readback "$WORK/t1" "$SZ" "$WANT"
[ "$RC" = 0 ] && ok "case 1: exit 0" || { bad "case 1: exit $RC, want 0"; sed 's/^/  | /' "$WORK/out.log"; }
if [ "$(head -c "$SZ" "$WORK/t1" | sha256sum | cut -d' ' -f1)" = "$WANT" ]; then
  ok "case 1: the target holds the image byte for byte"
else
  bad "case 1: the target does not hold the image"
fi
grep -q 'read back ok: super' "$WORK/out.log" && ok "case 1: the log says the read-back is ok" \
  || bad "case 1: the log has no success line"

printf '\n-- case 2: the write stopped one MiB before the end (short write)\n'
fill "$WORK/t2" "$PARTSZ" O
head -c $(( SZ - 1048576 )) "$WORK/super.img" \
  | dd of="$WORK/t2" bs=4096 conv=notrunc 2>/dev/null
run_readback "$WORK/t2" "$SZ" "$WANT"
[ "$RC" = 46 ] && ok "case 2: exit 46" || { bad "case 2: exit $RC, want 46"; sed 's/^/  | /' "$WORK/out.log"; }
grep -q 'REFUSED\|read back .*want' "$WORK/out.log" && ok "case 2: the log shows got and want" \
  || bad "case 2: the log does not show the mismatch"

printf '\n-- case 3: one wrong byte in the middle of the image\n'
fill "$WORK/t3" "$PARTSZ" O
write_image "$WORK/t3" "$WORK/super.img"
printf 'X' | dd of="$WORK/t3" bs=1 seek=$(( SZ / 2 )) conv=notrunc 2>/dev/null
run_readback "$WORK/t3" "$SZ" "$WANT"
[ "$RC" = 46 ] && ok "case 3: exit 46" || bad "case 3: exit $RC, want 46"

printf '\n-- case 4: a target of the size of the image, no tail\n'
fill "$WORK/t4" "$SZ" O
write_image "$WORK/t4" "$WORK/super.img"
run_readback "$WORK/t4" "$SZ" "$WANT"
[ "$RC" = 0 ] && ok "case 4: exit 0" || bad "case 4: exit $RC, want 0"

printf '\n-- case 5: the old expression on a target that got a short write\n'
fill "$WORK/t5" "$PARTSZ" O
head -c $(( SZ - 1048576 )) "$WORK/super.img" \
  | dd of="$WORK/t5" bs=4096 conv=notrunc 2>/dev/null
OLD_T5=$(old_readback "$WORK/t5" "$SZ" file)
[ "$OLD_T5" = "$WANT" ] && bad "case 5: the old expression accepts a short write" \
  || ok "case 5: the old expression refuses a short write, as the new one does"

printf '\n-- case 6: a stream that returns short reads (a pipe)\n'
BB=$(command -v busybox 2>/dev/null || true)
if [ -z "$BB" ]; then
  printf 'NOTE  busybox is not here: the short-read case is not run.\n'
else
  mkdir -p "$WORK/bb"
  ln -sf "$BB" "$WORK/bb/dd"
  ln -sf "$BB" "$WORK/bb/head"
  fill "$WORK/t6" "$PARTSZ" O
  write_image "$WORK/t6" "$WORK/super.img"
  OLD_PIPE=$(PATH="$WORK/bb:$PATH" old_readback "$WORK/t6" "$SZ" pipe)
  if [ "$OLD_PIPE" = "$WANT" ]; then
    bad "case 6: the old expression still matches through a pipe: this case cannot show the defect"
  else
    ok "case 6: the old expression loses bytes through a pipe (got $OLD_PIPE, want $WANT)"
  fi
  NEW_PIPE=$(cat "$WORK/t6" | PATH="$WORK/bb:$PATH" head -c "$SZ" | sha256sum | cut -d' ' -f1)
  [ "$NEW_PIPE" = "$WANT" ] && ok "case 6: the new reader keeps the exact range through a pipe" \
    || bad "case 6: the new reader loses bytes through a pipe (got $NEW_PIPE)"
fi

# ------------------------------------------------------------------ verdict
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
