#!/bin/sh
# verify-release.sh - verify one release archive, GoFile link or local image
# that carries a super.img, without writing the whole archive to disk.
#
# Usage:
#   sh tools/audit/verify-release.sh SOURCE --size BYTES --sha256 HEX \
#       [--manifest FILE] [--min-free BYTES]
#
# SOURCE is one of:
#   - a local zip, tar or raw super.img
#   - an http(s) link to a zip, tar or raw image (HTTP Range is required for zip)
#   - a GoFile link (https://gofile.io/d/ID), resolved to its direct link
#
# The verifier streams super.img, verifies its size and SHA-256, carves only
# the system and vendor partition images from the liblp table, extracts only
# the files needed with fsck.erofs, and runs tools/audit/hidl-closure.sh on
# them.  The temporary directory is always removed, on PASS and on FAIL.
#
# Checks:
#   1. super.img stream: exact size, exact SHA-256, raw liblp image.
#   2. 48 HIDL/AIDL libraries required by vendor (manifest destinations in
#      system, fallback vendor/lib*): size and SHA-256 against
#      assets/hidl-libs.manifest.tsv.
#   3. vendor/bin and vendor/lib* binaries; runtime libc.so, libdl.so and
#      libm.so (arm64 and arm) from system.
#   4. hidl-closure.sh: 48/48 libraries, 24/24 vendor executables with every
#      NEEDED resolved, sk_dup requester/provider/export status.
#   5. vendor/etc/selinux/vendor_sepolicy.cil: 60 typepermissive statements
#      and the 60 declared domains.
#   6. vendor/etc/vintf: manifest.xml, compatibility_matrix.xml and
#      manifest/deviceManifest.xml present and valid (all XML files parsed).
#
# --min-free defaults to 12 GiB of free space kept during the run.  Use 0 only
# on a small synthetic bench, never for a real release.
#
# Exit code: 0 PASS, 1 FAIL, 2 bad usage, missing tool or unreadable input.

set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." 2>/dev/null && pwd) || {
    echo "verify-release: cannot locate repository root" >&2
    exit 2
}

TMP=""
cleanup() {
    if [ -n "$TMP" ] && [ -d "$TMP" ]; then rm -rf "$TMP"; fi
}
trap cleanup EXIT HUP INT TERM

TMP=$(mktemp -d "${TMPDIR:-/tmp}/verify-release.XXXXXX") || {
    echo "verify-release: cannot create a temporary directory" >&2
    exit 2
}

python3 "$ROOT/tools/audit/verify-release.py" \
    --root "$ROOT" --work "$TMP/work" "$@"
RC=$?
exit "$RC"
