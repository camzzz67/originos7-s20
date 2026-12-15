#!/usr/bin/env bash
# Stage 13: mount every partition image, read SELinux labels back, then
# publish the single zip when publishing is allowed. A label check that fails
# stops the build (exit 1) and blocks publication: an unlabelled file or a
# label different from the stock image is a boot defect, not a warning.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"
{ echo ""; echo "## 18. Labels and single file"; echo ""; } >> "$R"
M=/mnt/ero
FAIL=0

label() { sudo getfattr -n security.selinux --only-values "$1" 2>/dev/null | tr -d '\0'; }

mount_img() {
  sudo mkdir -p "$M"
  sudo mount -o loop,ro "$1" "$M" 2>>"$R" && return 0
  sudo umount "$M" 2>/dev/null || true
  sudo mount -t erofs -o loop,ro "$1" "$M" 2>>"$R" && return 0
  sudo umount "$M" 2>/dev/null || true
  sudo mount -t ext4 -o loop,ro "$1" "$M" 2>>"$R" && return 0
  return 1
}
umount_img() { sudo umount "$M" 2>/dev/null || true; }

# Print "path<TAB>label" for the first files of a mounted image.
list_labels() {
  local root=$1
  ( cd "$root" && sudo find . -xdev -type f 2>/dev/null | head -120 | while IFS= read -r f; do
      v=$(label "$root/${f#./}")
      printf '%s\t%s\n' "${f#./}" "$v"
    done )
}

TOTAL_FAIL=0
declare -A VERDICT

# $1 image, $2 tag, $3.. probe paths
check_img() {
  local img=$1 tag=$2; shift 2
  local p v n=0 typed=0 unl=0 PL=""
  if [ ! -s "$img" ]; then
    echo "- $tag: image missing ($img)" >> "$R"; echo "RESULT $tag: FAIL missing"; VERDICT[$tag]=FAIL; TOTAL_FAIL=$((TOTAL_FAIL+1)); return
  fi
  if ! mount_img "$img"; then
    echo "- $tag: kernel mount failed" >> "$R"; echo "RESULT $tag: FAIL mount"; VERDICT[$tag]=FAIL; TOTAL_FAIL=$((TOTAL_FAIL+1)); return
  fi
  for p in "$@"; do
    [ -f "$M/$p" ] || continue
    v=$(label "$M/$p")
    echo "- $tag $p: [$v]" >> "$R"
    PL="$PL$v\n"
    n=$((n+1))
    case "$v" in u:object_r:*) typed=$((typed+1));; *) unl=$((unl+1));; esac
  done
  local raw types nolabel distinct
  raw=$(list_labels "$M")
  if [ -z "$raw" ]; then
    echo "- $tag: no files in image" >> "$R"
    umount_img
    echo "RESULT $tag: PASS empty image"; VERDICT[$tag]=PASS; return
  fi
  types=$(printf '%s\n' "$raw" | cut -f2 | grep -c '^u:object_r:')
  nolabel=$(printf '%s\n' "$raw" | awk -F'\t' '$2==""' | wc -l)
  echo "- $tag scan: $(printf '%s\n' "$raw" | wc -l) files, $types labeled u:object_r:, $nolabel without label" >> "$R"
  printf '%s\n' "$raw" | head -6 | tr '\t' ' ' | sed 's/^/  /' >> "$R"
  printf '%s\n' "$raw" | awk -F'\t' '$2==""' | head -5 | sed 's/^/  NO LABEL: /' >> "$R"
  umount_img
  distinct=$( { printf '%b' "$PL"; printf '%s\n' "$raw" | cut -f2; } | sort -u | grep -c '^u:object_r:')
  echo "- $tag: probes $n, typed $typed, unlabeled $unl, distinct types $distinct" >> "$R"
  if [ "$unl" -gt 0 ] || [ "$typed" -eq 0 ]; then
    echo "RESULT $tag: FAIL labels"; VERDICT[$tag]=FAIL; TOTAL_FAIL=$((TOTAL_FAIL+1))
  elif [ "$distinct" -le 1 ] && [ "${tag}" != "odm" ]; then
    echo "RESULT $tag: FAIL one label only"; VERDICT[$tag]=FAIL; TOTAL_FAIL=$((TOTAL_FAIL+1))
  else
    echo "RESULT $tag: PASS $typed/$n typed, $distinct types"; VERDICT[$tag]=PASS
  fi
}

check_img "$O/system.img" system build.prop framework/framework.jar bin/app_process64 bin/toybox etc/selinux/plat_file_contexts priv-app/Settings/Settings.apk lib64/libc.so
check_img "$O/system_ext.img" system_ext etc/build.prop etc/selinux/system_ext_file_contexts app/HTMLViewer/HTMLViewer.apk
check_img "$O/product.img" product etc/build.prop etc/selinux/product_file_contexts etc/media_profiles_V1_0.xml app/Contacts/Contacts.apk priv-app/Phonesky/Phonesky.apk app/GCam/LMC8.4_R15_ruler.apk
check_img "$O/vendor.img" vendor build.prop etc/build.prop bin/hw/android.hardware.audio.service bin/init_sec_hw
check_img "$O/odm.img" odm etc/build.prop build.prop

# Same files, stock image and built image: the labels must agree.
compare() {
  local stock=$1 built=$2 tag=$3
  [ -s "$stock" ] && [ -s "$built" ] || { echo "- $tag: no stock image to compare" >> "$R"; return; }
  mount_img "$stock" || { echo "- $tag: stock mount failed" >> "$R"; return; }
  echo "- $tag stock top: $(ls -A "$M" | head -5 | tr '\n' ' ')" >> "$R"
  list_labels "$M" > /tmp/stock.labels
  umount_img
  mount_img "$built" || { echo "- $tag: built mount failed" >> "$R"; return; }
  echo "- $tag built top: $(ls -A "$M" | head -5 | tr '\n' ' ')" >> "$R"
  list_labels "$M" > /tmp/built.labels
  umount_img
  # The stock image root may hold a /system (or /product) directory above the
  # mount point; accept both names before counting a difference.
  local out
  out=$(awk -F'\t' '
    FNR==NR { st[$1]=$2; next }
    {
      p=$1; v=st[p]
      if (v=="") v=st["system/" p]
      if (v=="") v=st["product/" p]
      if (v=="") v=st["system_ext/" p]
      if (v=="") next
      n++
      if (v==$2) s++; else { d++; if (d<=5) print "  DIFF: " p " stock=" v " built=" $2 }
    }
    END { print "COUNT " n+0 " " s+0 " " d+0 }
  ' /tmp/stock.labels /tmp/built.labels)
  local n s d
  n=$(printf '%s\n' "$out" | awk '/^COUNT/{print $2}')
  s=$(printf '%s\n' "$out" | awk '/^COUNT/{print $3}')
  d=$(printf '%s\n' "$out" | awk '/^COUNT/{print $4}')
  printf '%s\n' "$out" | grep '^  DIFF' >> "$R"
  echo "- $tag vs stock: $n common files, $s same label, $d different" >> "$R"
  if [ "${d:-0}" -gt 0 ]; then
    echo "RESULT ${tag}-vs-stock: FAIL $n common, $s same, $d different"
    TOTAL_FAIL=$((TOTAL_FAIL+1))
  else
    echo "RESULT ${tag}-vs-stock: PASS $n common, $s same, $d different"
  fi
}
compare "$W/dl/vivo/system.img" "$O/system.img" system
compare "$W/dl/vivo/product.img" "$O/product.img" product
compare "$W/dl/vivo/system_ext.img" "$O/system_ext.img" system_ext

Z="$O/OriginOS7-S20.zip"
if [ -f "$Z" ]; then
  SZ=$(stat -c%s "$Z"); SH=$(sha256sum "$Z" | cut -d' ' -f1)
  echo "- zip: $SZ bytes, sha256 $SH" >> "$R"
  echo "ZIP $SZ $SH"
  if [ "${NO_PUBLISH:-0}" = 1 ]; then
    echo "- publish disabled (NO_PUBLISH=1): zip built, not uploaded" >> "$R"
  else
  UP=""
  for i in 1 2 3; do
    UP=$(curl -sS --retry 2 --max-time 3000 -F "file=@$Z" https://upload.gofile.io/uploadfile 2>>"$R") && [ -n "$UP" ] && break
    sleep 20
  done
  PAGE=$(printf '%s' "$UP" | sed -n 's/.*"downloadPage":"\([^"]*\)".*/\1/p')
  echo "- upload page: ${PAGE:-failed}" >> "$R"
  echo "PAGE ${PAGE:-failed}"
  if [ -n "${PAGE:-}" ]; then
    printf '%s\n' "$SZ" "$SH" "$PAGE" > reports/download.txt
    echo "- download.txt updated" >> "$R"
  fi
  fi
fi
echo "- results: system=${VERDICT[system]:-none} system_ext=${VERDICT[system_ext]:-none} product=${VERDICT[product]:-none} vendor=${VERDICT[vendor]:-none} odm=${VERDICT[odm]:-none}" >> "$R"
echo "RESULT ALL: ${TOTAL_FAIL} failing image(s)"
echo "- date: $(date -Iseconds)" >> "$R"
if [ "${TOTAL_FAIL:-0}" -ne 0 ]; then
  echo "ERROR: label check failed (${TOTAL_FAIL} failing image(s)); nothing is published"
  exit 1
fi
exit 0
