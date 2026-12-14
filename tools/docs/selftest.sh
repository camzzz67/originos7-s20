#!/usr/bin/env bash
# selftest.sh - the document control of this repository.
#
# tools/verify/all.sh runs every file named selftest.sh, so this file puts
# check-sizes.sh and check-route.sh in the automatic suite: no phone, no
# network, no build.
#
# It fails when a document gives a flash route other than the one the
# installers take, when an install guide loses the sentence with the order, and
# when the two sizes of super (partition and image) disagree with the build.
#
#   bash tools/docs/selftest.sh

set -u

HERE=$(cd "$(dirname "$0")" && pwd) || exit 2
git rev-parse --git-dir >/dev/null 2>&1 \
  || { echo "selftest.sh: not a git repository, check-sizes.sh needs one" >&2; exit 2; }
bash "$HERE/check-sizes.sh" || exit 1
bash "$HERE/check-third-party.sh" || exit 1
exec bash "$HERE/check-route.sh"
