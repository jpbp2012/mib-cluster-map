#!/bin/bash
# ClusterMapA3Turns.jar against stand-ins of the A3 navigation's cockpit
# classes (the 60645336-byte lsd.jxe's names and signatures: Navigation,
# ClusterService.env / combiBAPListener, DSIResponseContainer.isRgActive,
# CombiBAPListener's package-private setters):
#  1. A phone route switches the cockpit's route guidance on once and sends
#     the arrow, distance with bar, and street; nothing again until it changes.
#  2. A route of the car's own navigation wins: nothing sent, nothing cleared.
#  3. The route's end (after the grace) and a missing file switch it off.
#  4. A torn file is skipped.
#   tests/a3turns_logic_test.sh [ClusterMapA3Turns.jar]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JAR=${1:-"$ROOT/build/ClusterMapA3Turns.jar"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/s/org/dsi/ifc/navigation" "$T/s/de/audi/tghu/navi/app/cluster" "$T/s/de/audi/tghu/navi/app/command" \
         "$T/s/local/clustermap" "$T/c" "$T/r/tmp"
cat > "$T/s/org/dsi/ifc/navigation/BapManeuverDescriptor.java" <<'J'
package org.dsi.ifc.navigation;
public class BapManeuverDescriptor {
    public int mainElement, direction, zLevelGuidance; public byte[] sideStreets;
    public BapManeuverDescriptor(int a, int b, int c, byte[] d) { mainElement = a; direction = b; zLevelGuidance = c; sideStreets = d; }
}
J
cat > "$T/s/org/dsi/ifc/navigation/BapTurnToInfo.java" <<'J'
package org.dsi.ifc.navigation;
public class BapTurnToInfo {
    public String turnToInfo, signPost;
    public BapTurnToInfo(String a, String b) { turnToInfo = a; signPost = b; }
}
J
cat > "$T/s/de/audi/tghu/navi/app/command/DSIResponseContainer.java" <<'J'
package de.audi.tghu.navi.app.command;
public class DSIResponseContainer { public static boolean rg; public synchronized boolean isRgActive() { return rg; } }
J
cat > "$T/s/de/audi/tghu/navi/app/NavigationEnv.java" <<'J'
package de.audi.tghu.navi.app;
public class NavigationEnv {
    de.audi.tghu.navi.app.command.DSIResponseContainer c = new de.audi.tghu.navi.app.command.DSIResponseContainer();
    public de.audi.tghu.navi.app.command.DSIResponseContainer getContainer() { return c; }
}
J
cat > "$T/s/de/audi/tghu/navi/app/cluster/CombiBAPListener.java" <<'J'
package de.audi.tghu.navi.app.cluster;
import org.dsi.ifc.navigation.*;
public class CombiBAPListener {
    public static java.util.List<String> calls = new java.util.ArrayList<String>();
    private int rgStatus; private int rgType = 0;
    synchronized void setRgActive(boolean b) { rgStatus = b ? 1 : 0; calls.add("rg " + b); }
    void setManeuverDescriptor(BapManeuverDescriptor[] d) { calls.add("arrow " + d[0].mainElement + "/" + d[0].direction + " side " + d[0].sideStreets.length); }
    public void setManeuverDescriptor(BapManeuverDescriptor[] d, int n) { calls.add("WRONG overload"); }
    void setDistanceToNextManeuver(int d, boolean show, int bar) { calls.add("dist " + d + " " + show + " " + bar); }
    void setTurnToInfo(BapTurnToInfo[] t) { calls.add("street " + t[0].turnToInfo); }
    void updateBapManeuverState(int s) { calls.add("state " + s); }
    int supportedSupplementaryMapViews = 1; public static int supp = 1;
    public void setSupportedSupplementaryMapViews(int v) { supportedSupplementaryMapViews = v; supp = v; }
}
J
cat > "$T/s/de/audi/tghu/navi/app/cluster/ClusterService.java" <<'J'
package de.audi.tghu.navi.app.cluster;
public class ClusterService {
    private de.audi.tghu.navi.app.NavigationEnv env = new de.audi.tghu.navi.app.NavigationEnv();
    private CombiBAPListener combiBAPListener = new CombiBAPListener();
}
J
cat > "$T/s/de/audi/tghu/navi/app/Navigation.java" <<'J'
package de.audi.tghu.navi.app;
public class Navigation {
    static Navigation instance = new Navigation();
    de.audi.tghu.navi.app.cluster.ClusterService cs = new de.audi.tghu.navi.app.cluster.ClusterService();
    public static Navigation getInstance() { return instance; }
    public de.audi.tghu.navi.app.cluster.ClusterService getClusterService() { return cs; }
}
J
cat > "$T/s/local/clustermap/Run.java" <<'J'
package local.clustermap;
import java.io.*;
import java.util.*;
import de.audi.tghu.navi.app.cluster.CombiBAPListener;
import de.audi.tghu.navi.app.command.DSIResponseContainer;
public class Run {
    static File state;
    static void write(String s) throws Exception { FileOutputStream o = new FileOutputStream(state); o.write(s.getBytes("UTF-8")); o.close(); }
    static String route(int seq, int mt, int angle, int dist, String road) {
        return "seq=" + seq + "\nwriter=android_auto\nactive=1\nroute_state=1\nmaneuver_type=" + mt + "\nturn_angle=" + angle
            + "\nangle_present=1\njunction_type=-1\ndriving_side=0\ndist_m=" + dist + "\ndist_present=1\nturn_road=" + road + "\nend=" + seq + "\n";
    }
    static List<String> c = CombiBAPListener.calls;
    static void check(boolean ok, String what) { if (!ok) { System.out.println("FAIL  " + what + " " + c); System.exit(1); } System.out.println("ok    " + what); }
    public static void main(String[] a) throws Exception {
        A3Turns.root = a[0];
        state = new File(a[0] + "/tmp/clustermap-rgd.state");
        A3Turns t = new A3Turns();
        long now = System.currentTimeMillis();
        t.step(now);
        check(c.isEmpty(), "no file, nothing sent");
        write(route(1, 2, 90, 150, "Rua Augusta"));
        t.step(now += 400);
        check(c.size() == 5 && c.get(0).equals("rg true") && c.get(1).startsWith("arrow 13/192")
              && c.get(2).equals("dist 150 true 191") && c.get(3).equals("street Rua Augusta") && c.get(4).equals("state 3"),
              "a right turn in 150 m: route on, arrow, distance with bar, street, state distance (the arrow shows)");
        check(CombiBAPListener.supp == 0, "no supplementary map offered: the cockpit's own arrow in the tile");
        c.clear(); t.step(now += 400);
        check(c.isEmpty(), "unchanged: nothing again");
        write(route(2, 2, 90, 400, "Rua Augusta"));
        c.clear(); t.step(now += 400);
        check(c.size() == 4 && c.get(1).equals("dist 400 false 0") && c.get(3).equals("state 2"), "400 m away: distance, no bar, state prepare, no second route on");
        write(route(3, 2, 90, 20, "Rua Augusta"));
        c.clear(); t.step(now += 400);
        check(c.size() == 4 && c.get(3).equals("state 4"), "20 m: state now");
        write(route(4, 2, 90, 1500, "Rua Augusta"));
        c.clear(); t.step(now += 400);
        check(c.size() == 4 && c.get(3).equals("state 1"), "1.5 km: state follow");
        c.clear(); t.step(now += 3100);
        check(c.size() == 4, "refreshed after 3 s");
        write("seq=13\nactive=1\nmaneuver_type=1\n");
        c.clear(); t.step(now += 400);
        check(c.isEmpty(), "torn file skipped");
        write("seq=14\nwriter=android_auto\nactive=0\nroute_state=0\nend=14\n");
        c.clear(); t.step(now += 400);
        check(c.isEmpty(), "route end waits for the grace");
        t.step(now += 1600);
        check(c.size() == 2 && c.get(0).equals("state 0") && c.get(1).equals("rg false"), "route end: state not active, route off");
        check(CombiBAPListener.supp == 1, "route end: the unit's supplementary map views back");
        DSIResponseContainer.rg = true;
        write(route(5, 1, -90, 80, "Avenida"));
        c.clear(); t.step(now += 400);
        check(c.isEmpty(), "the car's own route is on: nothing sent");
        DSIResponseContainer.rg = false;
        t.step(now += 400);
        check(c.size() == 5 && c.get(0).equals("rg true") && c.get(1).startsWith("arrow 13/64") && c.get(4).equals("state 3"), "left turn once the car's route is gone");
        state.delete();
        c.clear(); t.step(now += 400);
        check(c.size() == 2 && c.get(1).equals("rg false") && CombiBAPListener.supp == 1, "file gone: route off at once, map views back");
        File log = new File(a[0] + "/tmp/clustermap-a3turns.log");
        check(log.length() > 0, "log written");
        System.out.println("a3turns_logic_test: ok");
    }
}
J
javac --release 8 -nowarn -d "$T/c" -cp "$JAR" $(find "$T/s" -name '*.java') 2>&1 | grep -v 'Picked up' || true
java -cp "$T/c:$JAR" local.clustermap.Run "$T/r" 2>&1 | grep -v 'Picked up'
