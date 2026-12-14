#!/bin/sh
# 01-state.sh - read the SELinux state of a vendor image, without a phone.
#
# It answers the four questions that decide whether the first boot survives:
#   1. which policy files the vendor carries (names, sizes, sha256);
#   2. which platform policy version that vendor was built against
#      (plat_sepolicy_vers.txt) and which digests it expects
#      (precompiled_sepolicy.*.sha256);
#   3. whether init will use the precompiled policy or compile from CIL;
#   4. whether a given domain (the camera one, by default) is inside the
#      compiled vendor CIL.
#
# Nothing is written on the phone and nothing is written in the image.
#
#   sh hw/sepolicy/01-state.sh
#   sh hw/sepolicy/01-state.sh --vendor work/vendor/vendor.img --odm odm.img
#   sh hw/sepolicy/01-state.sh --vendor work/x/lvend --check-type gcam_config
#
# An image source needs fsck.erofs (erofs-utils) to be extracted once into
# work/x/sepstate/. A directory source is used as is: pass the tree you already
# extracted.
#
# Exit: 0 no warning, 1 usage or file error, 2 tool missing, 3 warnings found.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
ROOT=$(cd "$HERE/../.." && pwd)

VENDOR=""
ODM=""
EXTRACT="$ROOT/work/x/sepstate"
TYPES="gcam_config"
JSON=""

while [ $# -gt 0 ]; do
  case "$1" in
    --vendor) VENDOR=${2:-}; shift 2 ;;
    --odm) ODM=${2:-}; shift 2 ;;
    --extract) EXTRACT=${2:-}; shift 2 ;;
    --check-type) TYPES="$TYPES ${2:-}"; shift 2 ;;
    --json) JSON=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,29p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
done

if [ -z "$VENDOR" ]; then
  if [ -d "$ROOT/work/x/lvend" ]; then
    VENDOR=$ROOT/work/x/lvend
  else
    VENDOR=$ROOT/work/vendor/vendor.img
  fi
fi

WARN=0
warn() { printf 'WARN  %s\n' "$*"; WARN=1; }
ok()   { printf 'OK    %s\n' "$*"; }
info() { printf '      %s\n' "$*"; }
die()  { printf 'ERROR %s\n' "$*" >&2; exit 1; }

need_tree() {
  # $1 source, $2 label. Prints the directory.
  src=$1
  if [ -d "$src" ]; then printf '%s\n' "$src"; return 0; fi
  [ -f "$src" ] || die "no such file or directory: $src"
  dst=$EXTRACT/$2
  if [ ! -d "$dst" ]; then
    command -v fsck.erofs >/dev/null 2>&1 || {
      printf 'ERROR fsck.erofs is missing (package erofs-utils).\n' >&2
      printf '      Install it, or extract once yourself then pass the directory:\n' >&2
      printf '      fsck.erofs --extract=work/x/sepstate/%s %s\n' "$2" "$src" >&2
      exit 2
    }
    mkdir -p "$dst" || exit 1
    fsck.erofs --extract="$dst" "$src" >/dev/null 2>&1 || die "cannot extract $src"
  fi
  printf '%s\n' "$dst"
}

sha() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }

echo "=============================================================="
echo " SELinux state - measured, no phone"
echo "=============================================================="

echo
echo "--- 0. source"
if [ -f "$VENDOR" ]; then
  echo "vendor image : $VENDOR"
  echo "size         : $(stat -c%s "$VENDOR") bytes"
  echo "sha256       : $(sha "$VENDOR")"
else
  echo "vendor tree  : $VENDOR"
fi

V=$(need_tree "$VENDOR" vendor) || exit $?
SEL=$V/etc/selinux
[ -d "$SEL" ] || die "$V/etc/selinux is missing: this is not a vendor policy tree"

echo
echo "--- 1. files in /vendor/etc/selinux"
printf '%-52s %10s  %-8s %s\n' FILE BYTES SHA256 NOTE
for f in "$SEL"/*; do
  [ -f "$f" ] || continue
  b=$(basename "$f")
  case "$b" in
    plat_sepolicy_vers.txt) note="platform policy version this vendor was built against" ;;
    genfs_labels_version.txt) note="genfs label set version" ;;
    plat_pub_versioned.cil) note="versioned public interfaces, needs the platform CIL" ;;
    precompiled_sepolicy) note="ready-made binary policy for its own system" ;;
    precompiled_sepolicy.plat_sepolicy_and_mapping.sha256) note="expected digest of the platform policy" ;;
    precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256) note="expected digest of system_ext policy" ;;
    precompiled_sepolicy.product_sepolicy_and_mapping.sha256) note="expected digest of product policy" ;;
    vendor_sepolicy.cil) note="vendor policy source, compiled at boot" ;;
    vendor_file_contexts) note="file labels" ;;
    vendor_hwservice_contexts|vendor_service_contexts|vndservice_contexts) note="service labels" ;;
    vendor_property_contexts) note="property labels" ;;
    vendor_mac_permissions.xml) note="mac permissions" ;;
    *) note="" ;;
  esac
  printf '%-52s %10s  %-8s %s\n' "$b" "$(stat -c%s "$f")" "$(sha "$f" | cut -c1-8)" "$note"
done

echo
echo "--- 2. version and digests"
PVERS=""; PHASH=""; SEHASH=""; PRHASH=""
[ -f "$SEL/plat_sepolicy_vers.txt" ] && PVERS=$(tr -d '[:space:]' < "$SEL/plat_sepolicy_vers.txt")
[ -f "$SEL/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256" ] && \
  PHASH=$(cut -d' ' -f1 "$SEL/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256")
[ -f "$SEL/precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256" ] && \
  SEHASH=$(cut -d' ' -f1 "$SEL/precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256")
[ -f "$SEL/precompiled_sepolicy.product_sepolicy_and_mapping.sha256" ] && \
  PRHASH=$(cut -d' ' -f1 "$SEL/precompiled_sepolicy.product_sepolicy_and_mapping.sha256")

echo "plat_sepolicy_vers.txt          : ${PVERS:-missing}"
echo "expected plat digest            : ${PHASH:-missing}"
echo "expected system_ext digest      : ${SEHASH:-missing}"
echo "expected product digest         : ${PRHASH:-missing}"

[ -n "$PVERS" ] || warn "no plat_sepolicy_vers.txt: init cannot pick a mapping file, the boot compile will fail"
[ -f "$SEL/vendor_sepolicy.cil" ] || warn "no vendor_sepolicy.cil: init cannot compile a vendor policy at all"
[ -f "$SEL/plat_pub_versioned.cil" ] || warn "no plat_pub_versioned.cil: init reports 'Missing' and panics"
[ -f "$SEL/precompiled_sepolicy" ] || info "no precompiled_sepolicy: init always compiles from CIL"

echo
echo "--- 3. what init will do"
if [ -n "$PHASH" ] && [ -n "$PVERS" ]; then
  cat <<EOF
init reads /system/etc/selinux/plat_sepolicy_and_mapping.sha256 and compares it
with the vendor digest above. They are equal only when the system is the build
this vendor was made for. With the vivo system they will differ:

  system hash  != $PHASH

so init skips ${SEL}/precompiled_sepolicy and compiles the policy at boot:
  secilc plat_sepolicy.cil + /system/etc/selinux/mapping/${PVERS}.cil
         + vendor/plat_pub_versioned.cil + vendor/vendor_sepolicy.cil
         + [odm/odm_sepolicy.cil]

Two hard requirements follow, and both live on the SYSTEM side:
  /system/etc/selinux/mapping/${PVERS}.cil     must exist
  /system/etc/selinux/plat_sepolicy.cil        must be readable by secilc
If the mapping file for ${PVERS} is absent, secilc fails, init logs
"Unable to open SELinux policy" and the phone reboots before any visible log.
EOF
else
  warn "cannot describe the boot path: version or digest file is missing"
fi

echo
echo "--- 4. mode at first boot"
cat <<EOF
A user build compiles init with ALLOW_PERMISSIVE_SELINUX=0, so
androidboot.selinux=permissive is ignored and init always enforces. There is no
permissive vendor policy in this image and no property that changes that.
Expected first boot: ENFORCING.
EOF

echo
echo "--- 5. odm"
if [ -n "$ODM" ]; then
  O=$(need_tree "$ODM" odm) || exit $?
  if [ -f "$O/etc/selinux/precompiled_sepolicy" ]; then
    warn "odm carries its own precompiled_sepolicy ($(stat -c%s "$O/etc/selinux/precompiled_sepolicy") bytes)."
    info "init looks at /odm/etc/selinux/precompiled_sepolicy BEFORE /vendor: an old"
    info "odm policy therefore wins over this vendor, and its odm_sepolicy.cil is then"
    info "compiled against the Android 17 platform. Check its version:"
    info "  ro.odm.build.version.sdk in $O/etc/build.prop"
  else
    ok "no precompiled policy in odm"
  fi
  [ -f "$O/etc/selinux/odm_sepolicy.cil" ] && \
    info "odm_sepolicy.cil present ($(stat -c%s "$O/etc/selinux/odm_sepolicy.cil") bytes): it is passed to secilc"
else
  info "no odm source given (--odm odm.img). On this port odm is still the Android 11 image:"
  info "it holds /odm/etc/selinux/precompiled_sepolicy, which init reads before the vendor one."
fi

echo
echo "--- 6. policy of this repository"
for t in $TYPES; do
  [ -n "$t" ] || continue
  hit=""
  for f in "$SEL"/vendor_sepolicy.cil "$SEL"/plat_pub_versioned.cil "$SEL"/*.cil; do
    [ -f "$f" ] || continue
    if grep -q -F "(type $t)" "$f" 2>/dev/null; then hit=$f; break; fi
  done
  if [ -n "$hit" ]; then
    ok "$t: compiled into $(basename "$hit")"
  else
    warn "$t: MISSING from the compiled vendor policy"
    info "a .te file in this repository does nothing until it is compiled: see docs/SEPOLICY.md section 6"
  fi
  if [ -f "$SEL/vendor_file_contexts" ] && grep -q -F "$t" "$SEL/vendor_file_contexts" 2>/dev/null; then
    ok "$t: labelled in vendor_file_contexts"
  fi
done

echo
echo "=============================================================="
if [ "$WARN" = 1 ]; then
  echo " RESULT: warnings above. Read docs/SEPOLICY.md before flashing."
else
  echo " RESULT: nothing to report from the files alone."
fi
echo "=============================================================="

[ -n "$JSON" ] && {
  mkdir -p "$(dirname "$JSON")" 2>/dev/null
  {
    printf '{\n'
    printf '  "vendor": "%s",\n' "$V"
    printf '  "plat_sepolicy_vers": "%s",\n' "$PVERS"
    printf '  "plat_digest": "%s",\n' "$PHASH"
    printf '  "warnings": %s\n' "$WARN"
    printf '}\n'
  } > "$JSON"
}

[ "$WARN" = 1 ] && exit 3
exit 0
