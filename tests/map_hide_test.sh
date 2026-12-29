#!/bin/sh
# scripts/map_hide.sh, map_show.sh and map_keep.sh (green menu > ClusterMap >
# 6, 7 and 8), and
# that the hook, the CarPlay supervisor and the uninstall use the same file.
set -u
cd "$(dirname "$0")/.." || exit 1
SH=${1:-sh}
T=$(mktemp -d); F=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; F=1; fi; }
MAP_HIDE_TEST_FILE=$T/off; export MAP_HIDE_TEST_FILE
$SH scripts/map_show.sh > "$T/o"; ok "show with nothing hidden says so" 'grep -q "was not hidden" "$T/o"'
$SH scripts/map_hide.sh > "$T/o"; ok "hide makes the file" '[ -f "$T/off" ]'
$SH scripts/map_hide.sh > "$T/o"; ok "hide twice is harmless" '[ $? = 0 ] && [ -f "$T/off" ]'
$SH scripts/map_show.sh > "$T/o"; ok "show removes it" '[ ! -f "$T/off" ]'
MAP_HIDE_TEST_FILE=$T/none/off $SH scripts/map_hide.sh > "$T/o" 2>&1; ok "no place to write: said, exit 0" '[ $? = 0 ] && grep -q "Nothing changed" "$T/o"'
MAP_KEEP_TEST_FILE=$T/keep; export MAP_KEEP_TEST_FILE
MAP_KEEP_TEST_TRAIN=MHI2_ER_AU37x_P5089 $SH scripts/map_keep.sh > "$T/o"; ok "keep on another train: refused, nothing written" '[ ! -f "$T/keep" ] && [ ! -f "$T/off" ] && grep -q "Only on the Audi A3 8V" "$T/o"'
MAP_KEEP_TEST_TRAIN=MHI2_ER_AU37x_P5153; export MAP_KEEP_TEST_TRAIN
$SH scripts/map_keep.sh > "$T/o"; ok "keep makes both files" '[ -f "$T/keep" ] && [ -f "$T/off" ]'
rm -f "$T/off"
$SH scripts/map_show.sh > "$T/o"; ok "show after a restart removes the kept file" '[ ! -f "$T/keep" ] && grep -q "comes back" "$T/o"'
MAP_KEEP_TEST_FILE=$T/none/keep $SH scripts/map_keep.sh > "$T/o" 2>&1; ok "keep, no place to write: said, exit 0" '[ $? = 0 ] && grep -q "Nothing changed" "$T/o"'
unset MAP_KEEP_TEST_FILE MAP_KEEP_TEST_TRAIN
for x in src/fc_yield.h carplay/carplay_cluster.sh scripts/map_keep.sh scripts/map_show.sh; do
    ok "kept file in $x" 'grep -q "eso/lib/gal_dualscreen/clustermap\.off\|PRELOAD_WRITE_DIR/clustermap\.off" $x'
done
for x in src/fc_yield.h carplay/carplay_cluster.sh scripts/disable_hook.sh scripts/map_hide.sh scripts/map_show.sh; do
    ok "same file in $x" 'grep -q "/tmp/clustermap\.off" $x'
done
rm -f "$T"/off "$T"/keep "$T"/o; rmdir "$T"
[ $F = 0 ] && echo MAP_HIDE_OK
exit $F
