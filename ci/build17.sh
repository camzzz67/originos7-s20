#!/usr/bin/env bash
# Stage 17: find out why preflight Z08 fails.
#
# Z08 says the bytes in super.img are not the bytes images.sha256 lists, for
# system, system_ext, product and odm; vendor matches. The manifest is written
# from the files, so either the files changed after the hash, or lpmake pads a
# partition inside its declared size.
#
# lpmake places partitions in the order of the command line, each start on a
# 1 MiB boundary, the first one at 1 MiB. This stage reads each partition at
# that offset twice: the file size, then the declared size. Whichever hash
# matches the manifest tells the cause. It writes nothing but the report.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"
{ echo ""; echo "## 23. Z08 diagnosis"; echo ""; } >> "$R"
S="$O/super.img"
[ -s "$S" ] || { echo "- no super.img" >> "$R"; exit 1; }

sz() { [ -f "$1" ] && echo $(( ($(stat -c%s "$1") + 4095) / 4096 * 4096 )) || echo 0; }
fz() { [ -f "$1" ] && stat -c%s "$1" || echo 0; }

POS=$((1024 * 1024))
for p in system system_ext product vendor odm; do
  f="$O/$p.img"
  [ -s "$f" ] || continue
  fs=$(fz "$f"); ds=$(sz "$f")
  hf=$(sha256sum "$f" | cut -d' ' -f1)
  start=$POS
  h1=$(dd if="$S" bs=1M iflag=skip_bytes,count_bytes skip=$start count=$fs status=none 2>/dev/null | sha256sum | cut -d' ' -f1)
  h2=$(dd if="$S" bs=1M iflag=skip_bytes,count_bytes skip=$start count=$ds status=none 2>/dev/null | sha256sum | cut -d' ' -f1)
  echo "- $p: start $start, file $fs, declared $ds" >> "$R"
  echo "  file       $hf" >> "$R"
  echo "  image@file $h1 $([ "$h1" = "$hf" ] && echo MATCH || echo differ)" >> "$R"
  echo "  image@decl $h2 $([ "$h2" = "$hf" ] && echo MATCH || echo differ)" >> "$R"
  echo "  DIAG $p file=$hf imagefile=$h1"
  POS=$(( (start + ds + 1048575) / 1048576 * 1048576 ))
done
echo "- date: $(date -Iseconds)" >> "$R"
exit 0
