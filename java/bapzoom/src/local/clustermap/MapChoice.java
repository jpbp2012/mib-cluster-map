package local.clustermap;

import java.io.File;
import java.io.FileOutputStream;

/**
 * mib-cluster-map, Audi A3 8V P5153 only: which map the cockpit shows, chosen
 * apart for Android Auto and for CarPlay on the settings page (MMI settings >
 * Add-on settings > Cluster map).
 *
 * The page makes or removes AA_CAR ("Android Auto: car's map") and CP_CAR
 * ("CarPlay: car's map"). Twice a second this looks which of the two is
 * connected (CarPlay's cockpit supervisor is running, else Android Auto) and
 * makes or removes /tmp/clustermap.off to match: the same file as green menu
 * > ClusterMap > 6 / 7, which the hook (src/fc_yield.h) and carplay_cluster.sh
 * obey. A file made by the green menu is left alone. All in RAM: a restart of
 * the unit shows the phone's map again.
 *
 * Runs only where the installer left ARMED. Java 1.2 library and language only.
 */
public final class MapChoice implements Runnable {
    static String armed = "/mnt/app/eso/hmi/lsd/.a3_map_choice";
    static String off = "/tmp/clustermap.off";
    static String aaCar = "/tmp/clustermap.car.aa";
    static String cpCar = "/tmp/clustermap.car.cp";
    static String carplay = "/tmp/carplay_cluster.pid";
    static final long EVERY = 500L;

    private static boolean started;
    private static boolean ours;

    private MapChoice() {
    }

    public static synchronized void start() {
        if (started || !new File(armed).exists()) {
            return;
        }
        started = true;
        Thread t = new Thread(new MapChoice(), "ClusterMapMapChoice");
        t.setDaemon(true);
        t.start();
    }

    public void run() {
        for (;;) {
            try {
                once();
                Thread.sleep(EVERY);
            } catch (InterruptedException e) {
                return;
            } catch (Throwable t) {
                // try again on the next round
            }
        }
    }

    /* One look: true when the off file was changed. */
    static synchronized boolean once() throws Exception {
        boolean cp = new File(carplay).exists();
        boolean want = new File(cp ? cpCar : aaCar).exists();
        File f = new File(off);
        boolean is = f.exists();
        if (want && !is) {
            new FileOutputStream(f).close();
            ours = true;
            WheelZoom.note("map choice: car's map on the cockpit for ", cp ? "CarPlay" : "Android Auto");
            return true;
        }
        if (!want && is && ours) {
            f.delete();
            ours = false;
            WheelZoom.note("map choice: phone's map on the cockpit for ", cp ? "CarPlay" : "Android Auto");
            return true;
        }
        if (!is) {
            ours = false;               // removed by someone else
        }
        return false;
    }

    /* True where the installer armed this (A3 8V P5153). */
    static boolean armedHere() {
        return new File(armed).exists();
    }

    /* True on P5153 while the off file hides the phone's map. */
    static boolean carMapShown() {
        return started && new File(off).exists();
    }

    static void reset() {
        ours = false;
    }
}
