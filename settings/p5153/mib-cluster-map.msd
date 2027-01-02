# mib-settings definition for mib-cluster-map, Audi A3 8V P5153 only (this fork).
# Two rows: which map the cockpit shows with Android Auto, and with CarPlay. Each row makes
# or removes a file beside the map's settings (kept over a restart); MapChoice
# (ClusterMapBapZoom.jar) then shows the phone's or the car's map for the one connected.
# tools/add_settings_app.sh puts this page in settings/audi-p5153/ in place of the full one.

app mib-cluster-map
    title    "Cluster Options"
    version  "1.2.26-p5153"
    store    kv "/mnt/app/eso/lib/gal_dualscreen/gal_dualscreen.conf"
    remount  "/mnt/app"

switch A3_AA_MAP
    label    "Android Auto: map in the cockpit"
    store    flag "/mnt/app/eso/lib/gal_dualscreen/a3_car_map_aa"
    on       absent
    off      present
    names    "Phone" "Car"
    apply    live

switch A3_CP_MAP
    label    "CarPlay: map in the cockpit"
    store    flag "/mnt/app/eso/lib/gal_dualscreen/a3_car_map_cp"
    on       absent
    off      present
    names    "Phone" "Car"
    apply    live
