#!/bin/sh
# Green menu > ClusterMap > 8: as map_hide.sh, but the file is kept on the
# unit's flash beside the settings, so the car's own map stays on the cockpit
# after restarts too, until map_show.sh. Idea and first version by jpbp2012.
HERE=`dirname "$0"`
. "$HERE/lib_app_mount.sh"
# This fork's addition, for the Audi A3 8V on P5153 only; every other car keeps
# ClusterMap > 6 and 7 as they are.
TRAIN=${MAP_KEEP_TEST_TRAIN:-unknown}
if [ -z "${MAP_KEEP_TEST_TRAIN:-}" ]; then
    for f in /net/rcc/dev/shmem/version.txt /dev/shmem/version.txt; do
        if [ -r "$f" ]; then
            TRAIN=`grep "Current train" "$f" | sed 's/Current train = //' | sed -e 's|["'"'"']||g' | sed 's/\r//'`
            break
        fi
    done
fi
case "$TRAIN" in
    *_AU37x_P5153) ;;
    *) echo "Only on the Audi A3 8V with the P5153 firmware (this unit: $TRAIN). Nothing changed:"
       echo "use 6 (hide until a restart) and 7 (show)."
       exit 0 ;;
esac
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
