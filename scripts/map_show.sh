#!/bin/sh
# Green menu > ClusterMap > 7 and the settings page: undoes map_hide.sh and
# map_keep.sh.
HERE=`dirname "$0"`
. "$HERE/lib_app_mount.sh"
OFF=${MAP_HIDE_TEST_FILE:-/tmp/clustermap.off}
KEEP=${MAP_KEEP_TEST_FILE:-$PRELOAD_WRITE_DIR/clustermap.off}
if [ ! -f "$OFF" ] && [ ! -f "$KEEP" ]; then
    echo "The phone's map was not hidden. Nothing changed."
    exit 0
fi
rm -f "$OFF"
if [ -f "$KEEP" ]; then
    if [ -z "${MAP_KEEP_TEST_FILE:-}" ]; then
        if mount -uw "$APP_MOUNT" 2>/dev/null; then
            APP_WRITABLE=1
            trap app_mount_finish 0 1 2 15
        fi
    fi
    rm -f "$KEEP"
    sync
fi
if [ -f "$OFF" ] || [ -f "$KEEP" ]; then
    echo "Could not remove the hide file. Restart the unit, then choose this again."
else
    echo "The phone's map comes back in a few seconds, if Android Auto or CarPlay is connected."
fi
exit 0
