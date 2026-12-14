#!/system/bin/sh
# Boot-time GCam settings staging for OriginOS 7 on the Galaxy S20 (x1s).
#
# Installed as /product/bin/gcam-first-boot.sh and started once by
# /product/etc/init/gcam-first-boot.rc after sys.boot_completed.
#
# It copies the settings file to /sdcard/LMC8.4/, where LMC8.4 looks for
# configs. It does NOT make GCam apply it: LMC8.4 has no auto-load, so the
# user still imports the file once. The point is that the file is already on
# the phone at the first launch, with no PC and no download.
#
# Rules:
#   - idempotent: a second run writes only when the file differs;
#   - never blocks the boot: every failure is logged and exits 0;
#   - no network, no download;
#   - /data/media/0 is used directly, because /sdcard is a FUSE view that a
#     root boot service may not see.
#
# Read after the first boot:
#   adb logcat -s GCamBoot
#   adb shell ls -l /sdcard/LMC8.4/

TAG=GCamBoot
SRC=/product/etc/gcam/LMC8.4_R15_S20.xml
DEST_DIR=/data/media/0/LMC8.4
DEST=$DEST_DIR/LMC8.4_R15_S20.xml
VERSION=LMC8.4_R15_S20

logit() {
    if command -v log >/dev/null 2>&1; then
        log -t "$TAG" -p i "$1" 2>/dev/null
    fi
    [ -d "$DEST_DIR" ] && echo "$(date '+%m-%d %H:%M:%S' 2>/dev/null) $1" \
        >>"$DEST_DIR/.gcam-first-boot.log" 2>/dev/null
}

warn() {
    if command -v log >/dev/null 2>&1; then
        log -t "$TAG" -p w "$1" 2>/dev/null
    fi
    [ -d "$DEST_DIR" ] && echo "$(date '+%m-%d %H:%M:%S' 2>/dev/null) WARN $1" \
        >>"$DEST_DIR/.gcam-first-boot.log" 2>/dev/null
}

# Wait for the property, in case init starts the service early.
i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ "$i" -lt 90 ]; do
    sleep 2
    i=$((i + 1))
done

if [ "$(getprop ro.product.device 2>/dev/null)" != "x1s" ]; then
    warn "device is '$(getprop ro.product.device 2>/dev/null)', not x1s; nothing done"
    exit 0
fi

[ -f "$SRC" ] || { warn "missing $SRC; nothing to stage"; exit 0; }

# The data partition and user 0 are up at boot_completed, but allow a short
# wait on a slow first boot.
i=0
while [ ! -d /data/media/0 ] && [ "$i" -lt 30 ]; do
    sleep 2
    i=$((i + 1))
done
[ -d /data/media/0 ] || { warn "/data/media/0 not ready; settings not staged"; exit 0; }

mkdir -p "$DEST_DIR" 2>/dev/null
[ -d "$DEST_DIR" ] || { warn "cannot create $DEST_DIR"; exit 0; }

if [ -f "$DEST" ] && cmp -s "$SRC" "$DEST"; then
    logit "settings already in place: $DEST"
else
    if cp -f "$SRC" "$DEST" 2>/dev/null; then
        logit "settings copied to $DEST"
    else
        warn "cannot copy $SRC to $DEST (SELinux or permissions)"
    fi
fi

# GCam reads through the FUSE view. The file must be readable by the app:
# media_rw ownership where possible, and mode 0644 either way.
chown media_rw:media_rw "$DEST" 2>/dev/null \
    || chown 1023:1023 "$DEST" 2>/dev/null \
    || warn "cannot set owner media_rw on $DEST"
chmod 0644 "$DEST" 2>/dev/null || warn "cannot set mode 0644 on $DEST"

if command -v sha256sum >/dev/null 2>&1; then
    A=$(sha256sum "$SRC" 2>/dev/null | cut -d' ' -f1)
    B=$(sha256sum "$DEST" 2>/dev/null | cut -d' ' -f1)
    if [ -n "$A" ] && [ "$A" = "$B" ]; then
        logit "sha256 matches: $A"
    else
        warn "sha256 differs after copy: $A vs $B"
    fi
fi

echo "$VERSION $(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" \
    >"$DEST_DIR/.gcam-config-installed" 2>/dev/null
chmod 0644 "$DEST_DIR/.gcam-config-installed" 2>/dev/null

logit "done; import the config once in GCam (no auto-load)"
exit 0
