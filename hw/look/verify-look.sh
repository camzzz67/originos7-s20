#!/usr/bin/env bash
# verify-look.sh - check the published files of the look pack.
#
# Usage:
#   cd hw/look && bash verify-look.sh           # verify SHA256SUMS
#   cd hw/look && bash verify-look.sh --update  # rewrite SHA256SUMS
#
# SHA256SUMS covers the scripts, the module, the wallpapers, the licences and
# this file. It does not cover work/ or out/ (generated), nor sources.tsv,
# which lists other people's files by their own hashes.
#
# What this proves: the files here are the ones that were hashed.
# What it does not prove: that a phone boots, or that a zip was flashed.

set -uo pipefail

cd "$(dirname "$0")" || exit 1
LIST=SHA256SUMS

collect() {
    find . -type f \
        ! -path './work/*' ! -path './out/*' \
        ! -name SHA256SUMS ! -name '*.pyc' ! -path '*/__pycache__/*' \
        | LC_ALL=C sort
}

if [ "${1:-}" = "--update" ]; then
    : > "$LIST"
    while IFS= read -r f; do
        sha256sum "$f" >> "$LIST"
    done < <(collect)
    echo "wrote $LIST with $(wc -l < "$LIST") files"
    exit 0
fi

[ -s "$LIST" ] || { echo "error: $LIST is missing; run with --update" >&2; exit 1; }
if sha256sum -c --quiet "$LIST"; then
    echo "RESULT: OK - $(wc -l < "$LIST") files match $LIST"
    exit 0
fi
echo "RESULT: FAIL - a file changed or is missing" >&2
exit 1
