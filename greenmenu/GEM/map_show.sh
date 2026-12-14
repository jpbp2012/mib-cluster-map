#!/bin/sh
# Green menu: hide/show the phone's map at once (scripts/map_visibility.sh).
. "`dirname "$0"`/common.sh"
sh "$PKG/scripts/map_visibility.sh" show
exit 0
