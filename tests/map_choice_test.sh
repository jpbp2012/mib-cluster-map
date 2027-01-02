#!/bin/bash
# MapChoice (ClusterMapBapZoom.jar, A3 8V P5153): the settings page's Android Auto
# and CarPlay rows make /tmp/clustermap.off follow the phone that is connected,
# and a file the green menu made is left alone.
#   tests/map_choice_test.sh [ClusterMapBapZoom.jar]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JAR=${1:-"$ROOT/build/ClusterMapBapZoom.jar"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/s/local/clustermap" "$T/c" "$T/d"
cat > "$T/s/local/clustermap/Run.java" <<'J'
package local.clustermap;
import java.io.*;
public class Run {
    static int fails;
    static void check(boolean ok, String what) { System.out.println((ok ? "ok   " : "FAIL ") + what); if (!ok) fails++; }
    static void make(String p) throws Exception { new File(p).createNewFile(); }
    static void del(String p) { new File(p).delete(); }
    static void log(String p, String s) throws Exception { FileWriter w = new FileWriter(p, true); w.write(s); w.close(); }
    static String ran() { String r = MapChoice.ranForTest.toString(); MapChoice.ranForTest.setLength(0); return r; }
    public static void main(String[] a) throws Exception {
        String d = a[0];
        MapChoice.armed = d + "/armed"; MapChoice.off = d + "/off";
        MapChoice.aaCar = d + "/aa"; MapChoice.cpCar = d + "/cp"; MapChoice.carplay = d + "/cppid";
        MapChoice.playerLog = d + "/player.log";
        MapChoice.ranForTest = new StringBuffer();
        File off = new File(MapChoice.off);
        String L = MapChoice.playerLog;
        MapChoice.start();
        check(!MapChoice.armedHere(), "not armed");
        // Android Auto: the window is swapped, the stream goes on
        log(L, "==== stream-player spawn by gal pid=1 t_ms=1 ====\n");
        log(L, "[stream-player] dmdt: layouts 70:3:33/72:3:33: show 'dc 70 3 2>/dev/null; LD_LIBRARY_PATH=/eso/lib IPL_CONFIG_DIR=/etc/eso/production /eso/bin/apps/dmdt dc 72 3', restore 'dc 70 33 2>/dev/null; LD_LIBRARY_PATH=/eso/lib IPL_CONFIG_DIR=/etc/eso/production /eso/bin/apps/dmdt dc 72 33'\n");
        make(MapChoice.aaCar); MapChoice.once();
        check(ran().length() == 0, "car chosen, no player yet: nothing run");
        log(L, "[stream-player] dmdt: cluster switched to the player t=2 took=1ms\n");
        MapChoice.once(); String r = ran();
        check(r.indexOf("/eso/bin/apps/dmdt dc 70 33") >= 0 && r.indexOf("dc 72 33") >= 0, "player up, car chosen: restore lines run");
        check(!off.exists(), "Android Auto never uses the off file");
        MapChoice.once();
        check(ran().length() == 0, "once only");
        check(MapChoice.hiddenByUs, "roller: car's map shown (hidden by us)");
        del(MapChoice.aaCar); MapChoice.once(); r = ran();
        check(r.indexOf("dmdt dc 70 3 ") >= 0 && r.indexOf("dc 72 3 ") >= 0, "phone chosen: show lines run");
        make(MapChoice.aaCar); MapChoice.once(); ran();
        log(L, "[stream-player] dmdt: stock Kombi map restored t=3\n==== stream-player spawn by gal pid=2 t_ms=4 ====\n");
        log(L, "[stream-player] dmdt: cluster switched to the player t=5 took=1ms\n");
        MapChoice.once(); r = ran();
        check(r.indexOf("dc 70 33") >= 0, "new player while car chosen: hidden again");
        del(MapChoice.aaCar); MapChoice.once(); ran();
        log(L, "[stream-player] dmdt: layouts x: show 'dc 70 3; rm -rf /', restore 'dc 70 33'\n");
        check(MapChoice.showCmd.indexOf("rm") < 0, "a line with other commands is not taken");
        // CarPlay: the off file as before
        make(MapChoice.carplay); make(MapChoice.cpCar); MapChoice.once();
        check(off.exists(), "CarPlay, car's map: off file");
        del(MapChoice.cpCar); MapChoice.once();
        check(!off.exists(), "CarPlay, phone's map: off file gone");
        make(MapChoice.cpCar); MapChoice.once(); del(MapChoice.carplay); MapChoice.once();
        check(!off.exists(), "back to Android Auto: CarPlay's off file removed");
        MapChoice.reset(); make(MapChoice.carplay); make(MapChoice.off); del(MapChoice.cpCar); MapChoice.once(); MapChoice.once();
        check(off.exists(), "green menu's hide file is left alone");
        System.exit(fails == 0 ? 0 : 1);
    }
}
J
javac --release 8 -nowarn -cp "$JAR" -d "$T/c" "$T/s/local/clustermap/Run.java"
java -XX:+UnlockDiagnosticVMOptions -XX:-BytecodeVerificationRemote -XX:-BytecodeVerificationLocal \
    -cp "$JAR:$T/c" local.clustermap.Run "$T/d"
