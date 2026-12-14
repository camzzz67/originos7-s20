#!/usr/bin/env bash
# selftest.sh - the document control of this repository.
#
# tools/verify/all.sh runs every file named selftest.sh, so this file puts
# check-route.sh in the automatic suite: no phone, no network, no build.
#
# It fails when a document gives a flash route other than the one the
# installers take, and when an install guide loses the sentence with the order.
#
#   bash tools/docs/selftest.sh

set -u

HERE=$(cd "$(dirname "$0")" && pwd) || exit 2
exec bash "$HERE/check-route.sh"
