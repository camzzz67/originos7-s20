#!/bin/sh
# 02-vendor-permissive.sh - permissive at first boot, on the vendor policy only.
#
# SELinux has two separate things: the policy and the mode. A policy that does
# not compile stops the boot in every mode; a policy that compiles but denies
# what a service needs gives a chain of refusals, and that is what this tool
# covers. It adds `typepermissive` statements for vendor domains only, inside
# vendor_sepolicy.cil, and nothing else. The platform stays enforcing.
#
# The statements take effect because init compiles this CIL at boot whenever the
# vendor precompiled policy does not match the system digests - which is the
# case with the vivo system. See docs/SEPOLICY.md section 3.
#
#   sh hw/sepolicy/02-vendor-permissive.sh --tree DIR              read only
#   sh hw/sepolicy/02-vendor-permissive.sh --tree DIR --apply      edit the CIL
#   sh hw/sepolicy/02-vendor-permissive.sh --tree DIR --revert     put it back
#
#   sh hw/sepolicy/02-vendor-permissive.sh --img vendor.img --apply
#   sh hw/sepolicy/02-vendor-permissive.sh --img vendor.img --revert
#
# --img extracts the image, edits the CIL, and rebuilds it with mkfs.erofs.
# The original image is kept as vendor.img.orig: --revert copies it back and
# checks its sha256, so the return path is byte for byte.
#
# Domains:
#   default          every domain the vendor CIL itself declares. No name is
#                    invented, so the compile cannot fail on an unknown type.
#   --domain NAME    add one name. It must be declared in the CIL you give, or
#                    in a --cil-dir file, or the run is refused: an unknown type
#                    in a typepermissive statement fails the whole compile.
#   --domain-preset hal
#                    the AOSP hardware domains (hal_audio_default, ...). These
#                    types come from the platform policy, not from the vendor
#                    text, so they cannot be checked here. Use with --allow-unknown
#                    and read the warning.
#
# Risk, in one sentence: while a domain runs permissive every refusal becomes an
# allowed access with no blocking trace, so a service can read or write what it
# should not, and a fault can simply move further down the boot.
#
# Exit: 0 done, 1 usage or file error, 2 verification failed, 3 refused by a check.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
ROOT=$(cd "$HERE/../.." && pwd)

TREE=""
IMG=""
ACTION=check
DOMAINS="auto"
CILDIR=""
ALLOW_UNKNOWN=0
MAXSIZE=1072431104
MARK="; --- OriginOS7 first-boot permissive (hw/sepolicy/02-vendor-permissive.sh)"

add_domain() { DOMAINS="$DOMAINS $1"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --tree) TREE=${2:-}; shift 2 ;;
    --img) IMG=${2:-}; shift 2 ;;
    --apply) ACTION=apply; shift ;;
    --revert) ACTION=revert; shift ;;
    --check) ACTION=check; shift ;;
    --domain) add_domain "${2:-}"; shift 2 ;;
    --domain-preset)
      case "${2:-}" in
        hal) add_domain "hal_audio_default hal_camera_default hal_sensors_default hal_vibrator_default hal_light_default hal_power_default hal_usb_default hal_thermal_default hal_graphics_composer_default hal_graphics_allocator_default hal_gatekeeper_default hal_keymaster_default hal_health_default hal_bluetooth_default hal_wifi_default hal_drm_default hal_dumpstate_default hal_memtrack_default"; shift 2 ;;
        *) echo "unknown preset: ${2:-}" >&2; exit 1 ;;
      esac ;;
    --cil-dir) CILDIR=${2:-}; shift 2 ;;
    --allow-unknown) ALLOW_UNKNOWN=1; shift ;;
    --max-size) MAXSIZE=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
done

warn() { printf 'WARN  %s\n' "$*"; }
ok()   { printf 'OK    %s\n' "$*"; }
die()  { printf 'ERROR %s\n' "$*" >&2; exit 1; }
fail() { printf 'FAIL  %s\n' "$*" >&2; exit 2; }
sha() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }
size() { stat -c%s "$1" 2>/dev/null || echo 0; }

[ -n "$TREE" ] || [ -n "$IMG" ] || die "give --tree DIR or --img FILE (see --help)"

WORK=""
case "$ACTION" in
  apply|revert)
    if [ -n "$IMG" ]; then
      [ -f "$IMG" ] || die "no image: $IMG"
      command -v mkfs.erofs >/dev/null 2>&1 || {
        printf 'ERROR mkfs.erofs is missing (package erofs-utils).\n' >&2
        printf '      Either install it, or use --tree on an extracted tree and\n' >&2
        printf '      rebuild the image yourself:\n' >&2
        printf '        mkfs.erofs -zlz4hc,12 --mount-point=/vendor \\\n' >&2
        printf '            --file-contexts=TREE/etc/selinux/vendor_file_contexts OUT TREE\n' >&2
        exit 2
      }
      command -v fsck.erofs >/dev/null 2>&1 || die "fsck.erofs is missing (erofs-utils)"
    fi ;;
esac

echo "=============================================================="
echo " vendor policy - first boot permissive, vendor side only"
echo "=============================================================="

if [ -n "$IMG" ]; then
  ORIG=$IMG.orig
  WORK=$ROOT/work/x/vendorperm
  if [ "$ACTION" = apply ]; then
    [ -f "$ORIG" ] || cp "$IMG" "$ORIG" || die "cannot keep a copy of the image"
    if [ -d "$WORK" ]; then rm -rf "$WORK"; fi
    mkdir -p "$WORK" || exit 1
    fsck.erofs --extract="$WORK" "$ORIG" >/dev/null 2>&1 || die "cannot extract $ORIG"
  elif [ "$ACTION" = revert ]; then
    [ -f "$ORIG" ] || die "no $ORIG: there is nothing to revert to"
  fi
  TREE=$WORK
elif [ "$ACTION" = revert ]; then
  TREE=$TREE
fi

SEL=$TREE/etc/selinux
CIL=$SEL/vendor_sepolicy.cil
FCTX=$SEL/vendor_file_contexts
[ -f "$CIL" ] || die "no vendor_sepolicy.cil in $SEL"

# A tree made by tools/verify carries FIXTURE-MARKER. Only --check, run by the
# verification, may read it: a real run must never edit a fake tree.
if [ -e "$TREE/FIXTURE-MARKER" ]; then
  if [ "${ORIGINOS_FIXTURE:-0}" != "1" ] || [ "$ACTION" != "check" ]; then
    die "refus: $TREE is a verification fixture (FIXTURE-MARKER)"
  fi
fi

print_state() {
  if grep -q -F "$MARK" "$CIL" 2>/dev/null; then
    echo "state        : PERMISSIVE block present"
    grep -c '^(typepermissive ' "$CIL" | sed 's/^/statements   : /'
    grep '^(typepermissive ' "$CIL" | sed 's/^(typepermissive \(.*\))$/               \1/'
  else
    echo "state        : no permissive block (vendor policy enforcing)"
  fi
  echo "cil sha256   : $(sha "$CIL")"
  [ -f "$IMG" ] && echo "image sha256 : $(sha "$IMG")"
}

echo
echo "--- 0. source"
echo "cil          : $CIL"
echo "cil bytes    : $(size "$CIL")"
print_state

echo
echo "--- 1. domains"
DOMS=""
case "$DOMAINS" in
  auto*) DOMS="" ;;
esac
# domains declared by the vendor CIL itself
DECL=$(sed -n 's/^(type \([A-Za-z0-9_.]*\))$/\1/p' "$CIL")
VENDOM=$(sed -n 's/^(typeattributeset domain (\([A-Za-z0-9_.]*\)))$/\1/p' "$CIL")
for t in $DECL; do
  for d in $VENDOM; do
    if [ "$t" = "$d" ]; then DOMS="$DOMS $t"; fi
  done
done

for x in $DOMAINS; do
  case "$x" in
    auto) continue ;;
    *) DOMS="$DOMS $x" ;;
  esac
done

if [ -z "$(echo "$DOMS" | tr -d ' ')" ]; then
  warn "no domain found. The vendor CIL declares no domain of its own: pass --domain NAME"
  warn "for the types the platform policy owns (hal_audio_default, ...)."
fi

echo "domains to mark permissive:"
for d in $DOMS; do echo "  $d"; done

echo
echo "--- 2. name check (an unknown type fails the whole compile)"
UNKNOWN=0
for d in $DOMS; do
  found=""
  grep -q -F "($d)" "$CIL" && found="vendor cil"
  if [ -z "$found" ] && [ -n "$CILDIR" ] && [ -d "$CILDIR" ]; then
    for f in "$CILDIR"/*.cil; do
      [ -f "$f" ] || continue
      if grep -q -E "\(type(alias)? $d( |\))" "$f"; then found=$(basename "$f"); break; fi
    done
  fi
  if [ -z "$found" ]; then
    warn "$d is not declared in the CIL text given here"
    UNKNOWN=$((UNKNOWN + 1))
  else
    ok "$d found in $found"
  fi
done
if [ "$UNKNOWN" -gt 0 ] && [ "$ALLOW_UNKNOWN" = 0 ]; then
  printf 'REFUSED %s name(s) unverified. Give --cil-dir with the platform CIL files,\n' "$UNKNOWN" >&2
  printf '        or --allow-unknown after reading the risk in docs/SEPOLICY.md.\n' >&2
  exit 3
fi

case "$ACTION" in
  check)
    echo
    echo "--- 3. nothing written (--check)"
    printf 'Would append to %s:\n' "$CIL"
    for d in $DOMS; do echo "  (typepermissive $d)"; done
    exit 0
    ;;
  revert)
    echo
    echo "--- 3. revert"
    if [ -n "$IMG" ]; then
      SHA_ORIG=$(sha "$IMG.orig")
      [ -f "$IMG.orig" ] || die "no $IMG.orig"
      cp "$IMG.orig" "$IMG" || die "cannot copy the original image back"
      SHA_NOW=$(sha "$IMG")
      [ "$SHA_ORIG" = "$SHA_NOW" ] || fail "restored image sha256 differs: $SHA_NOW != $SHA_ORIG"
      ok "image restored, sha256 $SHA_NOW"
    else
      BAK=$CIL.orig
      [ -f "$BAK" ] || die "no $BAK: nothing to revert to"
      SHA_BAK=$(sha "$BAK")
      cp "$BAK" "$CIL" || die "cannot restore the CIL"
      SHA_NOW=$(sha "$CIL")
      [ "$SHA_BAK" = "$SHA_NOW" ] || fail "restored CIL sha256 differs"
      ok "CIL restored, sha256 $SHA_NOW"
    fi
    echo "The vendor policy is enforcing again. Nothing else changed."
    exit 0
    ;;
esac

# --- apply ----------------------------------------------------------------
echo
echo "--- 3. apply"
if grep -q -F "$MARK" "$CIL"; then
  die "the permissive block is already there. Use --revert first."
fi
cp "$CIL" "$CIL.orig" || die "cannot keep a copy of the CIL"
SHA_BEFORE=$(sha "$CIL")
{
  printf '\n%s\n' "$MARK"
  printf '; A domain marked permissive logs the denial and continues. The platform\n'
  printf '; side stays enforcing. Remove this block to go back: see --revert.\n'
  printf '; Added %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for d in $DOMS; do printf '(typepermissive %s)\n' "$d"; done
} >> "$CIL" || die "cannot append to the CIL"

# read back: block present, one statement per domain, no empty argument
N=$(grep -c '^(typepermissive ' "$CIL")
WANT=$(echo "$DOMS" | wc -w)
[ "$N" -eq "$WANT" ] || fail "wrote $N statements, expected $WANT"
for d in $DOMS; do
  grep -q -F "(typepermissive $d)" "$CIL" || fail "statement for $d is absent after writing"
done
ok "block written, $N statement(s), CIL now $(size "$CIL") bytes"

if [ -z "$IMG" ]; then
  echo
  echo "--- 4. next step (tree mode)"
  echo "Rebuild the image yourself, then verify:"
  echo "  mkfs.erofs -zlz4hc,12 --mount-point=/vendor \\"
  echo "      --file-contexts=$FCTX NEW vendor.img $TREE"
  echo "Return path: put the original CIL back with --revert, or keep the old image."
  exit 0
fi

echo
echo "--- 4. rebuild the image"
uuid=$(python3 - "$IMG.orig" <<'EOF' 2>/dev/null || true
import struct, sys
d = open(sys.argv[1], 'rb').read(4096)
u = d[1024 + 48:1024 + 64]
print("%s-%s-%s-%s-%s" % (u[0:4].hex(), u[4:6].hex(), u[6:8].hex(), u[8:10].hex(), u[10:16].hex()))
EOF
)
NEW=$IMG.new
rm -f "$NEW"
mkfs.erofs -zlz4hc,12 --mount-point=/vendor \
  --file-contexts="$FCTX" \
  ${uuid:+--uuid=$uuid} \
  "$NEW" "$TREE" > "$WORK.mkfs.log" 2>&1 || {
    printf 'FAIL  mkfs.erofs failed:\n' >&2
    sed -n '1,10p' "$WORK.mkfs.log" >&2
    exit 2
  }
[ -f "$NEW" ] || fail "mkfs.erofs wrote no image"
NS=$(size "$NEW")
echo "new image    : $NS bytes"
[ "$NS" -le "$MAXSIZE" ] || fail "new image is $NS bytes, above the $MAXSIZE limit of the vendor partition"
ok "size fits the partition"

echo
echo "--- 5. verify the rebuilt image"
V=$WORK.verify
rm -rf "$V"; mkdir -p "$V" || exit 1
fsck.erofs --extract="$V" "$NEW" >/dev/null 2>&1 || fail "fsck.erofs cannot read the new image"
grep -q -F "$MARK" "$V/etc/selinux/vendor_sepolicy.cil" || fail "the block is not in the rebuilt image"
ok "the block is in the rebuilt image"
cmp -s "$V/etc/selinux/vendor_sepolicy.cil" "$CIL" || fail "the CIL in the new image differs from the edited one"
ok "the CIL read back is identical"
A=$(find "$TREE" -type f | wc -l); B=$(find "$V" -type f | wc -l)
[ "$A" -eq "$B" ] || fail "file count changed: $A -> $B"
ok "file count unchanged ($A)"
rm -rf "$V"

mv "$NEW" "$IMG" || fail "cannot move the new image into place"
echo
ok "written: $IMG  ($(size "$IMG") bytes, sha256 $(sha "$IMG"))"
echo "original kept: $IMG.orig"
echo
echo "Next: flash it, boot, then run 03-collect-denials.sh."
echo "When the rules are written, go back to enforcing with:"
echo "  sh hw/sepolicy/02-vendor-permissive.sh --img $IMG --revert"
exit 0
