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
import java.io.File;
public class Run {
    static int fails;
    static void check(boolean ok, String what) { System.out.println((ok ? "ok   " : "FAIL ") + what); if (!ok) fails++; }
    static void make(String p) throws Exception { new File(p).createNewFile(); }
    static void del(String p) { new File(p).delete(); }
    public static void main(String[] a) throws Exception {
        String d = a[0];
        MapChoice.armed = d + "/armed"; MapChoice.off = d + "/off";
        MapChoice.aaCar = d + "/aa"; MapChoice.cpCar = d + "/cp"; MapChoice.carplay = d + "/cppid";
        File off = new File(MapChoice.off);
        MapChoice.start();
        check(!MapChoice.carMapShown(), "not armed: not started");
        MapChoice.once();
        check(!off.exists(), "nothing chosen: phone's map");
        make(MapChoice.aaCar); MapChoice.once();
        check(off.exists(), "Android Auto, car's map: hidden");
        del(MapChoice.aaCar); MapChoice.once();
        check(!off.exists(), "Android Auto, phone's map again: shown");
        make(MapChoice.aaCar); make(MapChoice.carplay); MapChoice.once();
        check(!off.exists(), "CarPlay connected, its row says phone: shown");
        make(MapChoice.cpCar); MapChoice.once();
        check(off.exists(), "CarPlay, car's map: hidden");
        del(MapChoice.carplay); del(MapChoice.cpCar); MapChoice.once();
        check(off.exists(), "back to Android Auto, still car's map: hidden");
        del(MapChoice.aaCar); MapChoice.once();
        check(!off.exists(), "Android Auto phone: shown");
        MapChoice.reset(); make(MapChoice.off); MapChoice.once(); MapChoice.once();
        check(off.exists(), "green menu's hide file is left alone");
        System.exit(fails == 0 ? 0 : 1);
    }
}
J
javac --release 8 -nowarn -cp "$JAR" -d "$T/c" "$T/s/local/clustermap/Run.java"
java -XX:+UnlockDiagnosticVMOptions -XX:-BytecodeVerificationRemote -XX:-BytecodeVerificationLocal \
    -cp "$JAR:$T/c" local.clustermap.Run "$T/d"
