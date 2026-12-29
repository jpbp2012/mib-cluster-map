#!/bin/sh
# CLUSTERMAP_VIEW_OFF=toggle (VCViewWatcher.toggleStep): a round of the VIEW
# button back to the starting view within 3 s switches maps; a slow press, a
# single press or a round over 3 s does not.
#   tests/vcview_toggle_test.sh
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d "${TMPDIR:-/tmp}/vcviewtoggle.XXXXXX")
trap 'rm -rf "$T"' 0 1 2 15
mkdir -p "$T/s/com/mhi2/vcview" "$T/c"
cat > "$T/s/com/mhi2/vcview/ToggleTest.java" <<'J'
package com.mhi2.vcview;
public class ToggleTest {
    static int fails;
    static void check(String name, boolean ok) {
        System.out.println((ok ? "ok   " : "FAIL ") + name);
        if (!ok) fails++;
    }
    /* Feeds the views at the times given; counts the rounds seen. */
    static int run(String[] views, long[] at) {
        VCViewWatcher.resetToggle();
        int n = 0;
        for (int i = 0; i < views.length; i++) {
            if (VCViewWatcher.toggleStep(views[i], at[i])) n++;
        }
        return n;
    }
    public static void main(String[] a) {
        check("two quick presses (Classic, Large, Classic) switch",
            run(new String[]{"classic", "large", "classic"}, new long[]{1000, 2000, 2800}) == 1);
        check("three quick presses with Sport switch",
            run(new String[]{"classic", "large", "sport", "classic"}, new long[]{1000, 2000, 2900, 4500}) == 1);
        check("one press does not",
            run(new String[]{"classic", "large", "large", "large"}, new long[]{1000, 2000, 3000, 9000}) == 0);
        check("back after more than 3 s does not",
            run(new String[]{"classic", "large", "classic"}, new long[]{1000, 2000, 5500}) == 0);
        check("unchanged readings in between do not matter",
            run(new String[]{"classic", "classic", "large", "large", "classic"}, new long[]{0, 500, 1000, 1500, 2500}) == 1);
        check("two rounds switch twice",
            run(new String[]{"classic", "large", "classic", "large", "classic"}, new long[]{0, 1000, 1500, 6000, 6500}) == 2);
        check("after a slow press a new round starts from that view",
            run(new String[]{"classic", "large", "sport", "large"}, new long[]{0, 1000, 5000, 5500}) == 1);
        check("presses spread over more than 3 s do not",
            run(new String[]{"classic", "large", "sport", "classic"}, new long[]{0, 1000, 3000, 4500}) == 0);
        if (fails > 0) { System.out.println("VCVIEW_TOGGLE_FAILED " + fails); System.exit(1); }
        System.out.println("VCVIEW_TOGGLE_OK");
    }
}
J
javac -nowarn -Xlint:none -encoding UTF-8 -d "$T/c" "$ROOT/java/vcviewswitch/src/com/mhi2/vcview/VCViewWatcher.java" \
    "$T/s/com/mhi2/vcview/ToggleTest.java" > "$T/javac.log" 2>&1 || { cat "$T/javac.log"; exit 1; }
rc=0
java -cp "$T/c" com.mhi2.vcview.ToggleTest > "$T/out" 2>&1 || rc=$?
grep -v "^Picked up" "$T/out"
exit $rc
