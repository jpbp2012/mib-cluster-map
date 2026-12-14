#!/bin/sh
# Hide or show the phone's map on the cockpit at once, without a reboot and
# without changing any setting (src/fc_yield.h, carplay/carplay_cluster.sh).
#
#   map_visibility.sh hide   hidden until "show" or the next reboot (RAM file)
#   map_visibility.sh keep   hidden across reboots until "show" (flash file)
#   map_visibility.sh show   both files removed: the map is back in a second
#   map_visibility.sh status what is set now
#
# The stock Audi/VW map takes the cockpit while hidden. Android Auto and
# CarPlay keep running on the centre screen. GAL_DUALSCREEN_ENABLE=0 (green
# menu "Cluster map OFF") is the other, stronger switch: it unloads the hook
# at the next reboot; this one only hides the picture.
HERE=`dirname "$0"`
. "$HERE/lib_app_mount.sh"
OFF_RAM=/tmp/clustermap.off
OFF_KEEP="$PRELOAD_WRITE_DIR/clustermap.off"

if [ ! -r "$PRELOAD_WRITE_DIR/gal_dualscreen.conf" ]; then
    echo "The cluster map is not installed: install it first."
    exit 1
fi

say_status()
{
    if [ -f "$OFF_KEEP" ]; then
        echo "Phone map on the cockpit: HIDDEN, also after a reboot."
    elif [ -f "$OFF_RAM" ]; then
        echo "Phone map on the cockpit: HIDDEN until the next reboot."
    else
        echo "Phone map on the cockpit: SHOWN."
    fi
    if grep -q '^[ 	]*GAL_DUALSCREEN_ENABLE[ 	]*=[ 	]*0' "$PRELOAD_WRITE_DIR/gal_dualscreen.conf" 2>/dev/null; then
        echo "Note: Cluster map OFF (GAL_DUALSCREEN_ENABLE=0) is set too: the map stays off until"
        echo "      ClusterMapOptions > Cluster map ON and a reboot."
    fi
}

case "${1:-}" in
    hide)
        : > "$OFF_RAM" || { echo "Could not write $OFF_RAM. Nothing changed."; exit 1; }
        echo "Hidden within a second, until the next reboot."
        ;;
    keep)
        mount -uw "$APP_MOUNT" 2>/dev/null || { echo "Cannot remount $APP_MOUNT read-write. Nothing changed."; exit 1; }
        APP_WRITABLE=1
        trap app_mount_finish 0 1 2 15
        : > "$OFF_KEEP" || { echo "Could not write $OFF_KEEP. Nothing changed."; exit 1; }
        sync
        : > "$OFF_RAM" 2>/dev/null
        echo "Hidden within a second, and after every reboot until Show the map."
        ;;
    show)
        rm -f "$OFF_RAM"
        if [ -f "$OFF_KEEP" ]; then
            mount -uw "$APP_MOUNT" 2>/dev/null || { echo "Cannot remount $APP_MOUNT read-write: the map stays hidden after reboots."; exit 1; }
            APP_WRITABLE=1
            trap app_mount_finish 0 1 2 15
            rm -f "$OFF_KEEP"
            sync
        fi
        echo "Shown again within a few seconds."
        ;;
    status) ;;
    *) echo "usage: $0 hide|keep|show|status" >&2; exit 2 ;;
esac
say_status
exit 0
