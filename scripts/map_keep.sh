#!/bin/sh
# Green menu > ClusterMap > 8: as map_hide.sh, but the file is kept on the
# unit's flash beside the settings, so the car's own map stays on the cockpit
# after restarts too, until map_show.sh. Idea and first version by jpbp2012.
HERE=`dirname "$0"`
. "$HERE/lib_app_mount.sh"
KEEP=${MAP_KEEP_TEST_FILE:-$PRELOAD_WRITE_DIR/clustermap.off}
OFF=${MAP_HIDE_TEST_FILE:-/tmp/clustermap.off}
if [ -z "${MAP_KEEP_TEST_FILE:-}" ]; then
    if [ ! -d "$PRELOAD_WRITE_DIR" ]; then
        echo "The cluster map is not installed. Nothing changed."
        exit 0
    fi
    if ! mount -uw "$APP_MOUNT" 2>/dev/null; then
        echo "Could not make $APP_MOUNT writable. Nothing changed."
        exit 0
    fi
    APP_WRITABLE=1
    trap app_mount_finish 0 1 2 15
fi
if ( : > "$KEEP" ) 2>/dev/null; then
    : > "$OFF" 2>/dev/null
    sync
    echo "The phone's map goes in a few seconds and the car's own map takes the cockpit."
    echo "It stays away, also after restarts, until you choose Show the phone's map again."
else
    echo "Could not write $KEEP. Nothing changed."
fi
exit 0
