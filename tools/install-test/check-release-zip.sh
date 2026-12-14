#!/bin/sh
# check-release-zip.sh - static check of a published OriginOS7 zip.
#
# Reads the zip, runs nothing from it, writes nothing outside the zip.
#   sh check-release-zip.sh /path/to/OriginOS7-S20.zip
#
# Checks:
#   1. the five .img are present;
#   2. images.sha256 has exactly five lines, one per image, with a SHA256;
#   3. install-logical.sh is present and non-empty;
#   4. the updater-script extracts install-logical.sh, chmods it 0755 and runs
#      it with /sbin/sh;
#   5. the five images together are under 9 432 989 696 bytes.
#
# Exit: 0 every check passes, 1 a check fails, 2 the zip cannot be read.
set -u

LIMIT=9432989696
ZIP=${1:-}

if [ -z "$ZIP" ]; then
  printf 'usage: sh check-release-zip.sh /path/to/OriginOS7-S20.zip\n' >&2
  exit 2
fi
if [ ! -f "$ZIP" ]; then
  printf 'FAIL zip not found: %s\n' "$ZIP" >&2
  printf 'No full ROM zip is published on GitHub Releases yet. Check the\n' >&2
  printf 'download link in README.md before you use this tool.\n' >&2
  exit 2
fi

FAILS=0
ok() { printf 'ok    %s\n' "$*"; }
bad() { FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }

LIST=$(unzip -Z1 "$ZIP" 2>/dev/null) || {
  printf 'FAIL cannot read the zip: %s\n' "$ZIP" >&2
  exit 2
}
has() { printf '%s\n' "$LIST" | grep -qxF "$1"; }

printf 'zip: %s\n' "$ZIP"

# 1. the five images
for p in system system_ext product vendor odm; do
  if has "$p.img"; then
    ok "$p.img is in the zip"
  else
    bad "$p.img is missing"
  fi
done

# 2. images.sha256, five lines, one per image
if has images.sha256; then
  SHA=$(unzip -p "$ZIP" images.sha256 2>/dev/null)
  lines=$(printf '%s\n' "$SHA" | awk 'NF { n++ } END { print n + 0 }')
  if [ "$lines" = 5 ]; then
    ok "images.sha256 has five lines"
  else
    bad "images.sha256 has $lines lines, want 5"
  fi
  for p in system system_ext product vendor odm; do
    if printf '%s\n' "$SHA" | \
       awk -v f="$p.img" '$2 == f && $1 ~ /^[0-9a-f]+$/ && length($1) == 64 { found = 1 } END { exit !found }'; then
      ok "images.sha256 has a 64-hex fingerprint for $p.img"
    else
      bad "images.sha256 has no valid fingerprint for $p.img"
    fi
  done
else
  bad "images.sha256 is missing"
fi

# 3. the logical installer
if has install-logical.sh; then
  IL=$(unzip -p "$ZIP" install-logical.sh 2>/dev/null)
  if [ -n "$IL" ]; then
    ok "install-logical.sh is present and non-empty"
    case $IL in
      '#!/sbin/sh'*) ok "install-logical.sh starts with #!/sbin/sh" ;;
      *) bad "install-logical.sh does not start with #!/sbin/sh" ;;
    esac
  else
    bad "install-logical.sh is empty"
  fi
else
  bad "install-logical.sh is missing"
fi

# 4. the edify call: extract, chmod, run
if has META-INF/com/google/android/updater-script; then
  US=$(unzip -p "$ZIP" META-INF/com/google/android/updater-script 2>/dev/null)
  if printf '%s\n' "$US" | \
     grep -q 'package_extract_file("install-logical.sh", "/tmp/install-logical.sh")'; then
    ok "the updater-script extracts install-logical.sh"
  else
    bad "the updater-script does not extract install-logical.sh"
  fi
  if printf '%s\n' "$US" | grep -q 'chmod.*0755.*/tmp/install-logical.sh'; then
    ok "the updater-script chmods install-logical.sh 0755"
  else
    bad "the updater-script does not chmod install-logical.sh"
  fi
  if printf '%s\n' "$US" | grep -q 'run_program("/sbin/sh", "/tmp/install-logical.sh")'; then
    ok "the updater-script runs install-logical.sh"
  else
    bad "the updater-script does not run install-logical.sh"
  fi
else
  bad "META-INF/com/google/android/updater-script is missing"
fi

# 5. the size budget
total=0
for p in system system_ext product vendor odm; do
  sz=$(unzip -l "$ZIP" 2>/dev/null | awk -v f="$p.img" '$4 == f { print $1; exit }')
  case "$sz" in
    ''|*[!0-9]*) bad "no size for $p.img" ;;
    *) total=$((total + sz)) ;;
  esac
done
if [ "$total" -lt "$LIMIT" ]; then
  ok "the five images total $total bytes, under $LIMIT"
else
  bad "the five images total $total bytes, not under $LIMIT"
fi

printf '\n%s\n' "$([ "$FAILS" -eq 0 ] && echo 'all checks pass' || echo "$FAILS check(s) failed")"
[ "$FAILS" -eq 0 ] || exit 1
exit 0
