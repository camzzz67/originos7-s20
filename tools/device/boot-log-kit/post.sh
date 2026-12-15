#!/sbin/sh
# post.sh - capture the logs of the boot attempt after the phone returns.
#
# Usage: sh post.sh <run-id>
#
# Run it through setsid with its output redirected to a file:
#   setsid sh /sdcard/boot-log-kit/post.sh <run-id> </dev/null >.../post.log 2>&1 &
#
# The marker is runs/<run-id>/post.done.

set -u

KIT_DIR="${BOOT_LOG_KIT_DIR:-/sdcard/boot-log-kit}"
RUN_ID="${1:-}"
if [ -z "$RUN_ID" ]; then
    echo "post.sh: missing run id" >&2
    exit 2
fi

RUN_ROOT="$KIT_DIR/runs/$RUN_ID"
mkdir -p "$RUN_ROOT/post" || exit 1

now_utc() {
    date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || date '+%Y-%m-%dT%H:%M:%S'
}

echo "[post] start run=$RUN_ID date=$(now_utc)"
sh "$KIT_DIR/capture.sh" post "$RUN_ID"
rc=$?
echo "[post] capture.sh post finished status=$rc"

tmp="$RUN_ROOT/.post.done.tmp"
{
    echo "phase=post"
    echo "run_id=$RUN_ID"
    echo "date_utc=$(now_utc)"
    echo "status=$rc"
} > "$tmp" || exit 1
sync
mv "$tmp" "$RUN_ROOT/post.done" || exit 1
sync

echo "[post] post.done written"
exit "$rc"
