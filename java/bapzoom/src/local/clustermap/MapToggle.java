package local.clustermap;

import java.io.File;
import java.io.FileOutputStream;

/**
 * mib-cluster-map, Audi A3 8V P5153 only: a quick turn of the steering-wheel
 * roller swaps the cockpit between the phone's map and the car's own map.
 *
 * Four roller steps or more the same way within 1.5 s create or remove
 * /tmp/clustermap.off, the same file as green menu > ClusterMap > 6 / 7 and
 * the settings page's Show/Hide row: the hook (src/fc_yield.h) then takes the
 * phone's map off the cockpit or puts it back, and Android Auto and CarPlay go
 * on on the centre screen. The file is in RAM, so a restart shows the map again.
 * Slow steps change nothing here and keep zooming the car's own map, which gets
 * every step anyway (BapZoom).
 *
 * Armed only where the installer left ARMED (on P5153 with
 * CLUSTERMAP_WHEEL_MAP_TOGGLE not 0). Java 1.2 library and language only.
 */
public final class MapToggle {
    static String armed = "/mnt/app/eso/hmi/lsd/.wheel_map_toggle";
    static String off = "/tmp/clustermap.off";
    static final int STEPS = 4;
    static final long WINDOW_MS = 1500L;
    static final long QUIET_MS = 2000L;

    private static int armedState = -1;
    private static int dir;
    private static int count;
    private static long first;
    private static long last = -QUIET_MS - 1;

    private MapToggle() {
    }

    /* One roller call from the cockpit; never throws. */
    public static void step(int steps) {
        try {
            if (armedState < 0) {
                armedState = new File(armed).exists() ? 1 : 0;
            }
            if (armedState == 1 && gesture(steps, System.currentTimeMillis())) {
                toggle();
            }
        } catch (Throwable t) {
            // the roller goes on zooming the car's map
        }
    }

    /* The decision alone: true when this step completes a quick turn. */
    static synchronized boolean gesture(int steps, long now) {
        if (steps == 0) {
            return false;
        }
        if (now - last < QUIET_MS) {
            return false;               // the rest of the turn that just swapped
        }
        int d = steps > 0 ? 1 : -1;
        int n = steps > 0 ? steps : -steps;
        if (d != dir || now - first > WINDOW_MS) {
            dir = d;
            count = 0;
            first = now;
        }
        count += n;
        if (count >= STEPS) {
            count = 0;
            dir = 0;
            last = now;
            return true;
        }
        return false;
    }

    static void reset() {
        armedState = -1;
        dir = 0;
        count = 0;
        first = 0;
        last = -QUIET_MS - 1;
    }

    private static void toggle() throws Exception {
        File f = new File(off);
        if (f.exists()) {
            f.delete();
            WheelZoom.note("roller: quick turn, ", "phone's map back on the cockpit");
        } else {
            new FileOutputStream(f).close();
            WheelZoom.note("roller: quick turn, ", "car's own map on the cockpit");
        }
    }
}
