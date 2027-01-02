#!/bin/sh
# Put mib-settings' finished install folders on the card, as ClusterMap/settings/<kind>/.
#   tools/add_settings_app.sh <ClusterMap dir> <mib-settings build dir>
# The build dir is the one mib-settings' tools/package_vw.sh and package_audi.sh write (sd/, sd_audi/).
# Jars must be the ones in thirdparty/mib-settings/PINS, so a card never carries an unknown build.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
D=$1 B=$2
# the green menu, this page and the docs list the same things (rule 20)
python3 -I "$ROOT/tools/menu_docs_check.py" --page "$B/sd/MibSettings/apps/mib-cluster-map.msd" ||
    { echo "REJECTED: the green menu, the settings page and the docs differ"; exit 1; }
rm -rf "$D/settings"; mkdir -p "$D/settings"
for pair in vw:sd audi:sd_audi; do
    kind=${pair%%:*}; src=$B/${pair#*:}/MibSettings; to=$D/settings/$kind
    [ -f "$src/install.sh" ] || { echo "REJECTED: no $src"; exit 1; }
    mkdir -p "$to"
    # its own menu screen and update files stay out: this card has one menu and one update
    cp "$src"/*.jar "$src/install.sh" "$src/uninstall.sh" "$src/status.sh" "$src/mset.sh" "$src/TRAINS" "$to/"
    cp -R "$src/apps" "$to/apps"
    if [ -d "$src/icons" ]; then cp -R "$src/icons" "$to/icons"; fi
    for j in "$to"/*.jar; do
        n=$kind/$(basename "$j"); h=$(shasum -a 256 "$j" | cut -d' ' -f1)
        grep -qx "$h  $n" "$ROOT/thirdparty/mib-settings/PINS" || { echo "REJECTED: $n is not the pinned build ($h)"; exit 1; }
    done
done
# This fork: the Audi A3 8V P5153 gets a page of its own with two rows only (which map the
# cockpit shows with Android Auto and with CarPlay). Its jar is built for P5153 from
# mib2h-settings with settings/p5153/mib2h-settings-p5153.patch, pinned below.
to=$D/settings/audi-p5153
mkdir -p "$to/apps"
P5153_JAR=$ROOT/settings/p5153/MibSettings-p5153.jar
P5153_SHA=d6920119f6f8a6672c9c457f68927a1b757350804f20059b5fe3be4fd6271832
[ "$(shasum -a 256 "$P5153_JAR" | cut -d' ' -f1)" = "$P5153_SHA" ] || { echo "REJECTED: $P5153_JAR is not the pinned build"; exit 1; }
cp "$P5153_JAR" "$D/settings/audi/install.sh" "$D/settings/audi/uninstall.sh" \
    "$D/settings/audi/status.sh" "$D/settings/audi/mset.sh" "$to/"
cp "$ROOT/settings/p5153/TRAINS" "$to/TRAINS"
cp "$ROOT/settings/p5153/mib-cluster-map.msd" "$ROOT/settings/p5153/mib-cluster-map.idx" "$to/apps/"
if [ -d "$D/settings/audi/icons" ]; then cp -R "$D/settings/audi/icons" "$to/icons"; fi
cp "$ROOT/LICENSE" "$D/settings/LICENSE"
echo "Settings page added to the card (vw, audi)."
