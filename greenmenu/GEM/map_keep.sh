#!/bin/sh
# Green menu: hide the phone's map now and after restarts (scripts/map_keep.sh).
. "`dirname "$0"`/common.sh"
sh "$PKG/scripts/map_keep.sh"
exit 0
