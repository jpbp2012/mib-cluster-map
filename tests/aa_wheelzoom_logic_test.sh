#!/bin/bash
# The roller's Android Auto zoom on the HMI side (WheelZoom.aaZoom, in
# ClusterMapBapZoom.jar and ClusterMapWheelZoom.jar), in a folder of its own
# (-Dclustermap.root): the level file the player reads (player/aa_zoom.h).
#  1. Without the installer's marker nothing is written.
#  2. Without the player's sign (no Android Auto picture) nothing is written.
#  3. Steps add up, kept between 0 and 40; "reverse" turns them round.
#  4. The map hidden (green menu, settings page): nothing is written.
#  5. forward() still leaves the step to the car's map (returns false).
#   tests/aa_wheelzoom_logic_test.sh [ClusterMapBapZoom.jar]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JAR=${1:-"$ROOT/build/ClusterMapBapZoom.jar"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/r/tmp" "$T/r/mnt/app/eso/lib/gal_dualscreen" "$T/c"
cat > "$T/Run.java" <<'J'
import java.io.*;
import java.lang.reflect.*;

public class Run {
    static String r;
    static Method fwd;
    public static void main(String[] a) throws Exception {
        r = System.getProperty("clustermap.root");
        fwd = Class.forName("local.clustermap.WheelZoom").getMethod("forward", new Class[] {int.class});
        String on = r + "/mnt/app/eso/lib/gal_dualscreen/aa_wheel_zoom";
        String player = r + "/tmp/clustermap-aa.zoom.on";
        String level = r + "/tmp/clustermap-aa.zoom";

        step(2);
        check(!new File(level).exists(), "no marker: nothing written");
        write(on, "1\n");
        step(2);
        check(!new File(level).exists(), "no player: nothing written");
        write(player, "123\n");
        check(!step(2), "the car's map keeps the step");
        check(read(level) == 2, "two steps: level 2, got " + read(level));
        step(3);
        check(read(level) == 5, "three more: level 5");
        step(-9);
        check(read(level) == 0, "kept at 0");
        step(99);
        check(read(level) == 40, "kept at 40");
        write(on, "reverse\n");
        step(5);
        check(read(level) == 35, "reverse turns the step round");
        write(r + "/tmp/clustermap.off", "");
        step(-5);
        check(read(level) == 35, "map hidden: nothing written");
        new File(r + "/tmp/clustermap.off").delete();
        write(r + "/mnt/app/eso/lib/gal_dualscreen/clustermap.off", "");
        step(-5);
        check(read(level) == 35, "map hidden after reboots: nothing written");
        System.out.println("aa_wheelzoom_logic_test: ok");
    }
    static boolean step(int n) throws Exception {
        return ((Boolean) fwd.invoke(null, new Object[] {new Integer(n)})).booleanValue();
    }
    static void write(String p, String s) throws Exception {
        FileOutputStream o = new FileOutputStream(p); o.write(s.getBytes()); o.close();
    }
    static int read(String p) throws Exception {
        BufferedReader b = new BufferedReader(new FileReader(p));
        String l = b.readLine(); b.close();
        return Integer.parseInt(l.trim());
    }
    static void check(boolean ok, String what) {
        if (!ok) { System.out.println("FAIL  " + what); System.exit(1); }
    }
}
J
javac --release 8 -nowarn -d "$T/c" "$T/Run.java" 2>&1 | grep -v -i '^note\|warning' || true
java -Xverify:all -Dclustermap.root="$T/r" -cp "$T/c:$JAR" Run
