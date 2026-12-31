#!/bin/bash
# MapToggle (ClusterMapBapZoom.jar, A3 8V P5153): a quick roller turn swaps
# /tmp/clustermap.off, slow steps and changes of direction do not.
#   tests/map_toggle_test.sh [ClusterMapBapZoom.jar]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JAR=${1:-"$ROOT/build/ClusterMapBapZoom.jar"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/s/local/clustermap" "$T/c"
cat > "$T/s/local/clustermap/Run.java" <<'J'
package local.clustermap;
import java.io.File;
public class Run {
    static int fails;
    static void check(boolean ok, String what) { System.out.println((ok ? "ok   " : "FAIL ") + what); if (!ok) fails++; }
    public static void main(String[] a) throws Exception {
        String dir = a[0];
        MapToggle.armed = dir + "/armed"; MapToggle.off = dir + "/off";
        File off = new File(MapToggle.off);
        // gesture alone
        MapToggle.reset();
        check(!MapToggle.gesture(1, 1000) && !MapToggle.gesture(1, 1300) && !MapToggle.gesture(1, 1600), "3 quick steps: nothing");
        check(MapToggle.gesture(1, 1900), "4th quick step: swap");
        check(!MapToggle.gesture(1, 2000) && !MapToggle.gesture(1, 2100) && !MapToggle.gesture(1, 2200) && !MapToggle.gesture(1, 2300), "rest of the turn: no second swap");
        MapToggle.reset();
        boolean any = false;
        for (int i = 0; i < 10; i++) any |= MapToggle.gesture(1, 10000 + i * 600L);
        check(!any, "slow steps (0.6 s apart): never");
        MapToggle.reset();
        check(!MapToggle.gesture(1, 0) && !MapToggle.gesture(1, 100) && !MapToggle.gesture(-1, 200) && !MapToggle.gesture(-1, 300) && !MapToggle.gesture(-1, 400), "direction change restarts the count");
        check(MapToggle.gesture(-1, 500), "4 the other way: swap");
        MapToggle.reset();
        check(MapToggle.gesture(4, 0), "one call of 4 steps: swap");
        MapToggle.reset();
        check(!MapToggle.gesture(0, 0) && !MapToggle.gesture(0, 1), "0 steps: nothing");
        // files: not armed
        MapToggle.reset();
        for (int i = 0; i < 4; i++) MapToggle.step(1);
        check(!off.exists(), "not armed: the off file is never made");
        // armed
        new File(MapToggle.armed).createNewFile();
        MapToggle.reset();
        for (int i = 0; i < 4; i++) MapToggle.step(1);
        check(off.exists(), "armed: quick turn hides the phone's map");
        Thread.sleep(2100);
        for (int i = 0; i < 4; i++) MapToggle.step(-1);
        check(!off.exists(), "armed: next quick turn shows it again");
        System.exit(fails == 0 ? 0 : 1);
    }
}
J
javac --release 8 -nowarn -cp "$JAR" -d "$T/c" "$T/s/local/clustermap/Run.java"
mkdir -p "$T/d"
java -XX:+UnlockDiagnosticVMOptions -XX:-BytecodeVerificationRemote -XX:-BytecodeVerificationLocal \
    -cp "$JAR:$T/c" local.clustermap.Run "$T/d" 2>&1 | grep -v "^OpenJDK.*warning"
