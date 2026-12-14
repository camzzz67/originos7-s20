#!/usr/bin/env bash
# Stage 17: put the SELinux mapping the factory vendor needs into the system.
#
# The vendor of the x1s is an Android 11 vendor: it declares 30.0 in
# vendor/etc/selinux/plat_sepolicy_vers.txt. The init of the vivo system builds
# /system/etc/selinux/mapping/30.0.cil before it calls secilc, and the vivo
# system has no such file (its oldest mapping is 31.0). Without it init stops on
# "Unable to open SELinux policy" and no policy reaches the kernel.
#
# The two files are kept in hw/sepolicy/mapping/ (see README.md there): the real
# 30.0 mapping read from the y2s reference system image. This stage rebuilds
# 30.0.cil from 30.0.cil.b64, checks both sha256, and installs them into the
# system tree. The tree is the one ci/build9.sh packs, so the file lands in the
# packed image, not in a side directory.
#
# The tree comes out of the OTA as root: every write here goes through sudo.
# Hard stop: a different sha256, a missing source, or a file that does not read
# back at the packed path is an error. Nothing is invented and nothing is copied
# from another version.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; T="$W/vivo/root"
{ echo ""; echo "## 21b. SELinux mapping for the factory vendor"; echo ""; } >> "$R"

WANT_CIL=006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd
WANT_COMPAT=b4801a3a99cfa52c22f557eb4ee5814d49eb1a1e0a568933ca9e6910f0960b77

abort() {
  echo "- ECHEC: $*" >> "$R"
  echo "$*" > "$PWD/reports/abort.txt"
  echo "ERROR: $*"
  exit 1
}

# The tree ci/build9.sh packs: root/system, or root/system/system when nested.
S="$T/system"
[ -d "$S/system/priv-app" ] && S="$S/system"
[ -d "$S" ] || abort "no vivo system tree under $T"
DIR="$S/etc/selinux/mapping"
echo "- tree packed by build9: ${S#$W/}" >> "$R"
echo "- mapping path: ${DIR#$W/}" >> "$R"

SRC=$(mktemp -d)
trap 'rm -rf "$SRC"' EXIT
sh hw/sepolicy/mapping/unpack.sh "$SRC/30.0.cil" >> "$R" 2>&1 \
  || abort "hw/sepolicy/mapping/unpack.sh refused 30.0.cil (see reports/last-run.md)"
cp hw/sepolicy/mapping/30.0.compat.cil "$SRC/30.0.compat.cil" \
  || abort "30.0.compat.cil is missing from hw/sepolicy/mapping/"

got=$(sha256sum "$SRC/30.0.cil" | cut -d' ' -f1)
[ "$got" = "$WANT_CIL" ] || abort "30.0.cil has sha256 $got, want $WANT_CIL"
got=$(sha256sum "$SRC/30.0.compat.cil" | cut -d' ' -f1)
[ "$got" = "$WANT_COMPAT" ] || abort "30.0.compat.cil has sha256 $got, want $WANT_COMPAT"
echo "- source: 30.0.cil $WANT_CIL, 30.0.compat.cil $WANT_COMPAT" >> "$R"

# hw/sepolicy/install-mapping.sh resolves <tree>/system/etc/selinux/mapping when
# the tree holds a `system` directory. The vivo tree does hold one, but it is
# not the packed root: build9 packs $S. The script is run on $S, and the two
# files are then placed at $DIR, which is the path mkfs.erofs reads.
sudo sh hw/sepolicy/install-mapping.sh --apply --tree "$S" >> "$R" 2>&1 \
  || echo "- install-mapping.sh returned an error, the files are placed by hand" >> "$R"

STRAY="$S/system/etc/selinux/mapping"
for f in 30.0.cil 30.0.compat.cil; do
  if ! sudo test -f "$DIR/$f"; then
    sudo mkdir -p "$DIR" || abort "cannot create $DIR"
    sudo cp "$SRC/$f" "$DIR/$f" || abort "cannot write $DIR/$f"
    sudo chmod 0644 "$DIR/$f"
    echo "- placed by hand: ${DIR#$W/}/$f" >> "$R"
  fi
  # A copy one level too deep is not packed: remove it when it is ours.
  if sudo test -f "$STRAY/$f"; then
    other=$(sudo sha256sum "$STRAY/$f" | cut -d' ' -f1)
    ours=$(sha256sum "$SRC/$f" | cut -d' ' -f1)
    [ "$other" = "$ours" ] && sudo rm -f "$STRAY/$f" \
      && echo "- removed the extra copy ${STRAY#$W/}/$f" >> "$R"
  fi
done

for f in 30.0.cil 30.0.compat.cil; do
  sudo test -f "$DIR/$f" || abort "$f is not at ${DIR#$W/}, the path the packed system reads"
  got=$(sudo sha256sum "$DIR/$f" | cut -d' ' -f1)
  case "$f" in
    30.0.cil) want=$WANT_CIL ;;
    *) want=$WANT_COMPAT ;;
  esac
  [ "$got" = "$want" ] || abort "$f at ${DIR#$W/} has sha256 $got, want $want"
  echo "- in tree: ${DIR#$W/}/$f $(sudo stat -c%s "$DIR/$f") bytes, sha256 $got" >> "$R"
done

echo "MAPPING ${DIR#$W/} ok"
exit 0
