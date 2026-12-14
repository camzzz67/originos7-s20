#!/usr/bin/env bash
# guard-no-delete.sh - fail when the repository holds a rule that deletes a
# published release.
#
# Why: on 2026-12-12 the Publish step of `.github/workflows/build.yml` ran
# `gh release delete v0.1.0-pre --yes || true` and then `gh release create ...`.
# The create failed, the delete had already run, and the only link with the ROM
# became a 404. A published release must never be deleted by a rebuild.
#
# This script reads the workflows and the scripts and stops on a destructive
# release command. It reads files only.
#
# Usage:
#   tools/release/guard-no-delete.sh            (repository root is the parent)
#   tools/release/guard-no-delete.sh --root DIR
#
# Exit code: 0 nothing destructive, 1 a destructive rule is present.

set -uo pipefail

ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "guard-no-delete.sh: unexpected argument: $1"; exit 2 ;;
  esac
done
[ -d "$ROOT" ] || { echo "guard-no-delete.sh: no such directory: $ROOT"; exit 2; }

# Comments are allowed to mention the rule: the header of this script does.
# Only a line that is not a comment counts.
PATTERN='gh[[:space:]]+release[[:space:]]+delete|gh[[:space:]]+release[[:space:]]+edit.*--cleanup-tag|gh[[:space:]]+api.*-X[[:space:]]*DELETE.*/releases'

HITS=$(grep -rnE --include='*.yml' --include='*.yaml' --include='*.sh' -- "$PATTERN" \
        "$ROOT/.github/workflows" "$ROOT/tools" "$ROOT/ci" 2>/dev/null \
       | grep -vE ':[0-9]+:[[:space:]]*#' \
       | grep -v 'guard-no-delete.sh' || true)

# -X DELETE on a release needs the URL on the same command: checked apart, so a
# long line split with a backslash is still caught.
HITS="$HITS"$'\n'"$(grep -rnE --include='*.yml' --include='*.yaml' --include='*.sh' \
        -- '-X[[:space:]]*DELETE|--method[[:space:]]*DELETE' \
        "$ROOT/.github/workflows" "$ROOT/tools" "$ROOT/ci" 2>/dev/null \
       | grep -i 'releases' | grep -v 'guard-no-delete.sh' || true)"

HITS=$(printf '%s\n' "$HITS" | grep -v '^$' | sort -u)

if [ -n "$HITS" ]; then
  echo "guard-no-delete.sh: a rule deletes a published release:"
  printf '%s\n' "$HITS" | sed 's/^/  /'
  echo
  echo "A published release is a download link people already have."
  echo "A rebuild must publish a NEW tag, and must never delete or replace one."
  echo "See docs/DOWNLOAD.md, 'Si un lien meurt'."
  exit 1
fi

echo "guard-no-delete.sh: OK - no workflow or script deletes a release"
exit 0
