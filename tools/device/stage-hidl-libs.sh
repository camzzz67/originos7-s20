#!/usr/bin/env bash
# stage-hidl-libs.sh - verify the ColorOS HIDL/AIDL libraries and stage them in a
# system tree before mkfs.erofs.
#
# The manifest lists each library with its ABI, destination, byte size and
# SHA-256. Every source is checked before any file is copied: a missing file,
# a size mismatch, a digest mismatch or a differing file at the destination
# stops the run with exit status 1 and leaves the tree unchanged. A destination
# that already holds the expected bytes is reported UNCHANGED, so the script is
# idempotent.
#
# Usage:
#   bash tools/device/stage-hidl-libs.sh \
#     --tree work/vivo/root/system/system \
#     --source work/libs \
#     [--manifest assets/hidl-libs.manifest.tsv] \
#     [--report reports/hidl-libs-stage.txt] \
#     [--expect-rows 48]
#
# Source layout:
#   <source>/lib64/<name>   for abi=arm64, dest=/system/lib64
#   <source>/lib/<name>     for abi=arm,   dest=/system/lib
#
# Report: tab-separated status, name, abi, dest, size, sha256, detail, followed
# by a summary line. Status is OK (copied), UNCHANGED (already correct), FAIL or
# SKIP (not copied because another row failed validation).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TREE=""
SOURCE=""
MANIFEST="$ROOT/assets/hidl-libs.manifest.tsv"
REPORT=""
EXPECT_ROWS=48

usage() {
  cat <<'EOF'
Usage: bash tools/device/stage-hidl-libs.sh --tree DIR --source DIR [options]

  --tree DIR          Root of the unpacked system tree (the directory that
                      becomes /system; libraries go to DIR/lib64 and DIR/lib).
  --source DIR        Staging root with DIR/lib64/<name> and DIR/lib/<name>.
  --manifest FILE     Manifest TSV (default: assets/hidl-libs.manifest.tsv).
  --report FILE       Report path (default: reports/hidl-libs-stage.txt).
  --expect-rows N     Refuse any manifest other than N data rows (default: 48).
  -h, --help          Show this help.

The script validates every row and every source before copying anything.
Exit status: 0 when every row is OK or UNCHANGED, 1 on any failure, 2 on a
usage or missing-path error.
EOF
}

die_usage() {
  echo "stage-hidl-libs: $*" >&2
  exit 2
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --tree)
      [ "$#" -ge 2 ] || die_usage "--tree needs a directory"
      TREE=$2
      shift 2
      ;;
    --source)
      [ "$#" -ge 2 ] || die_usage "--source needs a directory"
      SOURCE=$2
      shift 2
      ;;
    --manifest)
      [ "$#" -ge 2 ] || die_usage "--manifest needs a file"
      MANIFEST=$2
      shift 2
      ;;
    --report)
      [ "$#" -ge 2 ] || die_usage "--report needs a file"
      REPORT=$2
      shift 2
      ;;
    --expect-rows)
      [ "$#" -ge 2 ] || die_usage "--expect-rows needs a number"
      EXPECT_ROWS=$2
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "stage-hidl-libs: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

[ -n "$TREE" ] || die_usage "--tree is required"
[ -n "$SOURCE" ] || die_usage "--source is required"
[ -d "$TREE" ] || die_usage "tree directory not found: $TREE"
[ -d "$SOURCE" ] || die_usage "source directory not found: $SOURCE"
[ -f "$MANIFEST" ] || die_usage "manifest not found: $MANIFEST"
[ -r "$MANIFEST" ] || die_usage "manifest not readable: $MANIFEST"
case "$EXPECT_ROWS" in
  ''|*[!0-9]*|0) die_usage "--expect-rows must be a positive integer: $EXPECT_ROWS" ;;
esac
if [ -z "$REPORT" ]; then
  REPORT="$PWD/reports/hidl-libs-stage.txt"
fi
REPORT_DIR=$(dirname "$REPORT")
if ! mkdir -p -- "$REPORT_DIR"; then
  echo "stage-hidl-libs: cannot create report directory: $REPORT_DIR" >&2
  exit 2
fi

TREE=${TREE%/}
SOURCE=${SOURCE%/}
[ -n "$TREE" ] || TREE=/
[ -n "$SOURCE" ] || SOURCE=/

declare -a R_NAMES=() R_ABIS=() R_DESTS=() R_SIZES=() R_SHAS=()
declare -a R_SRC=() R_DST=() R_STATUS=() R_DETAIL=()
declare -A SEEN=()

parse_errors=0
data_rows=0
lineno=0

# Parse and validate the whole manifest first, without touching the tree.
while IFS= read -r line || [ -n "$line" ]; do
  lineno=$((lineno + 1))
  case "$line" in
    ''|'#'*) continue ;;
  esac
  data_rows=$((data_rows + 1))

  # Split on tabs. IFS is whitespace, so a row with an empty field collapses
  # and fails the field-count check below instead of shifting columns.
  IFS=$'\t' read -r -a f <<< "$line"
  if [ "${#f[@]}" -ne 8 ]; then
    R_NAMES+=("-"); R_ABIS+=("-"); R_DESTS+=("-"); R_SIZES+=("-"); R_SHAS+=("-")
    R_SRC+=("-"); R_DST+=("-"); R_STATUS+=("FAIL")
    R_DETAIL+=("manifest line $lineno: expected 8 tab-separated fields, got ${#f[@]}")
    parse_errors=$((parse_errors + 1))
    continue
  fi

  name=${f[0]}
  abi=${f[1]}
  dest=${f[2]}
  size=${f[3]}
  sha=${f[4]}
  source_label=${f[5]}
  url=${f[6]}
  licence=${f[7]}

  err=""
  abi_dir=""
  want_dest=""
  if [ -z "$name" ] || [[ ! "$name" =~ ^[A-Za-z0-9._+@-]+$ ]] || [ "$name" = "." ] || [ "$name" = ".." ]; then
    err="invalid name"
  elif [ -n "${SEEN[$name]+x}" ]; then
    err="duplicate name"
  fi

  case "$abi" in
    arm64) abi_dir="lib64"; want_dest="/system/lib64" ;;
    arm)   abi_dir="lib";   want_dest="/system/lib" ;;
    *)     [ -n "$err" ] || err="invalid abi (expected arm64 or arm): $abi" ;;
  esac
  if [ -z "$err" ] && [ "$dest" != "$want_dest" ]; then
    err="dest does not match abi: $abi requires $want_dest, got $dest"
  fi
  if [ -z "$err" ] && [[ ! "$size" =~ ^[0-9]+$ ]]; then
    err="invalid size: $size"
  fi
  if [ -z "$err" ] && [[ ! "$sha" =~ ^[0-9a-f]{64}$ ]]; then
    err="invalid sha256 (expected 64 lowercase hex digits)"
  fi
  if [ -z "$err" ]; then
    case "$source_label" in
      "Samsung system"|"Samsung vendor"|"LineageOS 24 vendor"|"AOSP VNDK 30") ;;
      *) err="unknown source label: $source_label" ;;
    esac
  fi
  if [ -z "$err" ] && [[ ! "$url" =~ ^https:// ]]; then
    err="invalid url (expected https://): $url"
  fi
  if [ -z "$err" ] && [ -z "$licence" ]; then
    err="empty licence"
  fi

  if [ -n "$err" ]; then
    R_NAMES+=("${name:--}"); R_ABIS+=("${abi:--}"); R_DESTS+=("${dest:--}")
    R_SIZES+=("${size:--}"); R_SHAS+=("${sha:--}")
    R_SRC+=("-"); R_DST+=("-"); R_STATUS+=("FAIL")
    R_DETAIL+=("manifest line $lineno: $err")
    parse_errors=$((parse_errors + 1))
    continue
  fi

  SEEN[$name]=1
  R_NAMES+=("$name")
  R_ABIS+=("$abi")
  R_DESTS+=("$dest")
  R_SIZES+=("$size")
  R_SHAS+=("$sha")
  R_SRC+=("$SOURCE/$abi_dir/$name")
  R_DST+=("$TREE/${dest#/system/}/$name")
  R_STATUS+=("PENDING")
  R_DETAIL+=("")
done < "$MANIFEST"

# If the manifest itself is wrong, no file is checked or copied.
if [ "$parse_errors" -ne 0 ] || [ "$data_rows" -ne "$EXPECT_ROWS" ]; then
  for i in "${!R_STATUS[@]}"; do
    if [ "${R_STATUS[$i]}" = "PENDING" ]; then
      R_STATUS[$i]="SKIP"
      R_DETAIL[$i]="manifest validation failed (expected $EXPECT_ROWS rows, got $data_rows, $parse_errors error(s)); not checked"
    fi
  done
fi

preflight_failed=0
if [ "$parse_errors" -eq 0 ] && [ "$data_rows" -eq "$EXPECT_ROWS" ]; then
  # Check every source and every destination before the first copy.
  for i in "${!R_NAMES[@]}"; do
    name=${R_NAMES[$i]}
    size=${R_SIZES[$i]}
    sha=${R_SHAS[$i]}
    src=${R_SRC[$i]}
    dst=${R_DST[$i]}

    if [ ! -f "$src" ]; then
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="missing source file: $src"
      preflight_failed=$((preflight_failed + 1))
      continue
    fi
    if [ ! -r "$src" ]; then
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="source file not readable: $src"
      preflight_failed=$((preflight_failed + 1))
      continue
    fi

    actual_size=$(stat -c '%s' -- "$src" 2>/dev/null)
    actual_sha=$(sha256sum -- "$src" 2>/dev/null | awk '{print $1}')
    problem=""
    if [ "$actual_size" != "$size" ]; then
      problem="size mismatch: source ${actual_size:-unreadable}, manifest $size"
    fi
    if [ "$actual_sha" != "$sha" ]; then
      [ -z "$problem" ] || problem="$problem; "
      problem="${problem}sha256 mismatch: source ${actual_sha:-unreadable}, manifest $sha"
    fi
    if [ -n "$problem" ]; then
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="$problem"
      preflight_failed=$((preflight_failed + 1))
      continue
    fi

    if [ -L "$dst" ] || [ -d "$dst" ]; then
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="destination conflict: $dst is a symlink or directory"
      preflight_failed=$((preflight_failed + 1))
      continue
    elif [ -e "$dst" ]; then
      dst_size=$(stat -c '%s' -- "$dst" 2>/dev/null)
      dst_sha=$(sha256sum -- "$dst" 2>/dev/null | awk '{print $1}')
      if [ "$dst_size" = "$size" ] && [ "$dst_sha" = "$sha" ]; then
        R_STATUS[$i]="UNCHANGED"
        R_DETAIL[$i]="already present with expected size and sha256"
      else
        R_STATUS[$i]="FAIL"
        R_DETAIL[$i]="destination conflict: existing file differs (size ${dst_size:-?}, sha256 ${dst_sha:-?}); left untouched"
        preflight_failed=$((preflight_failed + 1))
      fi
    else
      R_STATUS[$i]="READY"
      R_DETAIL[$i]="preflight passed"
    fi
  done
fi

if [ "$preflight_failed" -gt 0 ]; then
  # Refuse all writes when any row failed. Rows ready to copy are marked SKIP.
  for i in "${!R_STATUS[@]}"; do
    if [ "${R_STATUS[$i]}" = "READY" ]; then
      R_STATUS[$i]="SKIP"
      R_DETAIL[$i]="preflight failed elsewhere; not copied"
    elif [ "${R_STATUS[$i]}" = "PENDING" ]; then
      R_STATUS[$i]="SKIP"
      R_DETAIL[$i]="not checked after preflight failure"
    fi
  done
fi

copy_failed=0
if [ "$preflight_failed" -eq 0 ] && [ "$parse_errors" -eq 0 ] && [ "$data_rows" -eq "$EXPECT_ROWS" ]; then
  for i in "${!R_NAMES[@]}"; do
    [ "${R_STATUS[$i]}" = "READY" ] || continue
    name=${R_NAMES[$i]}
    src=${R_SRC[$i]}
    dst=${R_DST[$i]}
    size=${R_SIZES[$i]}
    sha=${R_SHAS[$i]}
    dir=$(dirname "$dst")
    tmp="$dst.tmp.$$"

    if ! mkdir -p -- "$dir"; then
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="cannot create destination directory: $dir"
      copy_failed=$((copy_failed + 1))
      continue
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="destination appeared during copy; left untouched"
      copy_failed=$((copy_failed + 1))
      continue
    fi
    rm -f -- "$tmp"
    if ! cp -- "$src" "$tmp"; then
      rm -f -- "$tmp"
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="copy failed"
      copy_failed=$((copy_failed + 1))
      continue
    fi
    if ! chmod 0644 -- "$tmp"; then
      rm -f -- "$tmp"
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="chmod 0644 failed"
      copy_failed=$((copy_failed + 1))
      continue
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
      rm -f -- "$tmp"
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="destination appeared during copy; left untouched"
      copy_failed=$((copy_failed + 1))
      continue
    fi
    if ! mv -n -- "$tmp" "$dst"; then
      rm -f -- "$tmp"
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="cannot move file into place: $dst"
      copy_failed=$((copy_failed + 1))
      continue
    fi
    rm -f -- "$tmp"

    copied_size=$(stat -c '%s' -- "$dst" 2>/dev/null)
    copied_sha=$(sha256sum -- "$dst" 2>/dev/null | awk '{print $1}')
    if [ "$copied_size" = "$size" ] && [ "$copied_sha" = "$sha" ] && [ ! -L "$dst" ]; then
      R_STATUS[$i]="OK"
      R_DETAIL[$i]="copied from ${src#"$SOURCE"/}"
    else
      R_STATUS[$i]="FAIL"
      R_DETAIL[$i]="copy verification failed: stored size ${copied_size:-?}, sha256 ${copied_sha:-?}"
      rm -f -- "$dst"
      copy_failed=$((copy_failed + 1))
    fi
  done
fi

# Normalize any remaining non-terminal statuses before writing the report.
for i in "${!R_STATUS[@]}"; do
  case "${R_STATUS[$i]}" in
    OK|UNCHANGED|FAIL|SKIP) ;;
    *) R_STATUS[$i]="SKIP"; R_DETAIL[$i]="not processed" ;;
  esac
done

if [ "$parse_errors" -ne 0 ] || [ "$data_rows" -ne "$EXPECT_ROWS" ] || [ "$preflight_failed" -gt 0 ] || [ "$copy_failed" -gt 0 ]; then
  exit_code=1
else
  exit_code=0
fi

ok_count=0
unchanged_count=0
fail_count=0
skip_count=0
for st in "${R_STATUS[@]}"; do
  case "$st" in
    OK) ok_count=$((ok_count + 1)) ;;
    UNCHANGED) unchanged_count=$((unchanged_count + 1)) ;;
    FAIL) fail_count=$((fail_count + 1)) ;;
    SKIP) skip_count=$((skip_count + 1)) ;;
  esac
done

{
  echo "# stage-hidl-libs report"
  echo "# generated: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "# tree: $TREE"
  echo "# source: $SOURCE"
  echo "# manifest: $MANIFEST"
  echo "# expected_rows: $EXPECT_ROWS"
  printf 'STATUS\tNAME\tABI\tDEST\tSIZE\tSHA256\tDETAIL\n'
  for i in "${!R_NAMES[@]}"; do
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "${R_STATUS[$i]}" "${R_NAMES[$i]}" "${R_ABIS[$i]}" "${R_DESTS[$i]}" \
      "${R_SIZES[$i]}" "${R_SHAS[$i]}" "${R_DETAIL[$i]}"
  done
  echo "# summary: rows=${#R_NAMES[@]} ok=$ok_count unchanged=$unchanged_count failed=$fail_count skipped=$skip_count expected_rows=$EXPECT_ROWS exit=$exit_code"
} > "$REPORT"

if [ "$exit_code" -ne 0 ]; then
  echo "stage-hidl-libs: FAILED rows=${#R_NAMES[@]} ok=$ok_count unchanged=$unchanged_count failed=$fail_count skipped=$skip_count report=$REPORT" >&2
else
  echo "stage-hidl-libs: OK rows=${#R_NAMES[@]} ok=$ok_count unchanged=$unchanged_count failed=$fail_count skipped=$skip_count report=$REPORT"
fi
exit "$exit_code"
