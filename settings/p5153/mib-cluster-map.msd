# mib-settings definition for mib-cluster-map, Audi A3 8V P5153 only (this fork).
# Two rows: which map the cockpit shows with Android Auto, and with CarPlay. Each row makes
# or removes a file in RAM; MapChoice (ClusterMapBapZoom.jar) then shows or hides the phone's
# map for the one that is connected, within a second. A restart shows the phone's map again.
# tools/add_settings_app.sh puts this page in settings/audi-p5153/ in place of the full one.

app mib-cluster-map
    title    "Cluster map"
    version  "1.2.26-p5153"
    store    kv "/mnt/app/eso/lib/gal_dualscreen/gal_dualscreen.conf"
    remount  "/mnt/app"

switch A3_AA_MAP
    label    "Android Auto: map in the cockpit"
    store    flag "/tmp/clustermap.car.aa"
    on       absent
    off      present
    names    "Phone" "Car"
    apply    live

switch A3_CP_MAP
    label    "CarPlay: map in the cockpit"
    store    flag "/tmp/clustermap.car.cp"
    on       absent
    off      present
    names    "Phone" "Car"
    apply    live
