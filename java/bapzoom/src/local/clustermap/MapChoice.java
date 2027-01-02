package local.clustermap;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.RandomAccessFile;

/**
 * mib-cluster-map, Audi A3 8V P5153 only: which map the cockpit shows, chosen
 * apart for Android Auto and for CarPlay on the settings page (MMI settings >
 * Add-on settings > Cluster map).
 *
 * The page makes or removes AA_CAR ("Android Auto: car's map") and CP_CAR
 * ("CarPlay: car's map"). Twice a second this looks which of the two is
 * connected (CarPlay's cockpit supervisor is running, else Android Auto).
 *
 * Android Auto: the phone's stream goes on and only the cockpit window is
 * swapped, with the player's own dmdt lines from /tmp/stream-player.log
 * ("restore" for the car's map, "show" for the phone's). Stopping the stream
 * (/tmp/clustermap.off) and starting it again in one connection left the phone
 * sending 3 frames a second (car log 2027-01-02: 1091 frames in 38 s, then 288
 * in 85 s); this way nothing is renegotiated. A new player switches the window
 * to the phone's map again, so it is hidden again at once when Car is chosen.
 *
 * CarPlay: /tmp/clustermap.off as before (carplay_cluster.sh); a file made by
 * the green menu is left alone. The two choices are kept on flash (the page
 * remounts it), so they hold over a restart.
 *
 * Runs only where the installer left ARMED. Java 1.2 library and language only.
 */
public final class MapChoice implements Runnable {
    static String armed = "/mnt/app/eso/hmi/lsd/.a3_map_choice";
    static String off = "/tmp/clustermap.off";
    static String aaCar = "/mnt/app/eso/lib/gal_dualscreen/a3_car_map_aa";
    static String cpCar = "/mnt/app/eso/lib/gal_dualscreen/a3_car_map_cp";
    static String carplay = "/tmp/carplay_cluster.pid";
    static String playerLog = "/tmp/stream-player.log";
    static final long EVERY = 500L;
    static final String DMDT = "LD_LIBRARY_PATH=/eso/lib:/lib:/usr/lib IPL_CONFIG_DIR=/etc/eso/production /eso/bin/apps/dmdt ";
    static final String[] ENV = new String[] {"PATH=/proc/boot:/bin:/usr/bin:/usr/sbin:/sbin"};

    /** Host tests: the commands go here instead of to a shell. */
    static StringBuffer ranForTest;

    private static boolean started;
    private static boolean ours;
    private static long logSeen;
    private static String tail = "";
    static String showCmd;
    static String restoreCmd;
    static boolean playerOn;
    static boolean hiddenByUs;
    private static String lastSeen = "";

    private MapChoice() {
    }

    public static synchronized void start() {
        if (started || !new File(armed).exists()) {
            return;
        }
        started = true;
        say("map choice: watching, Android Auto car's map file ", new File(aaCar).exists() ? "present" : "absent");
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

    /* One look: true when something was changed. */
    static synchronized boolean once() throws Exception {
        readPlayerLog();
        if (new File(carplay).exists()) {
            return carplayStep();
        }
        boolean changed = false;
        File f = new File(off);
        if (ours && f.exists()) {       // left from CarPlay: Android Auto does not use it
            f.delete();
            changed = true;
        }
        ours = false;
        boolean want = new File(aaCar).exists();
        String seen = new StringBuffer(want ? "car" : "phone").append(", player ").append(playerOn ? "on" : "off")
                .append(", window lines ").append(restoreCmd != null ? "known" : "not seen")
                .append(", hidden ").append(hiddenByUs ? "yes" : "no").toString();
        if (!seen.equals(lastSeen)) {
            lastSeen = seen;
            say("map choice: Android Auto wants ", seen);
        }
        if (want && playerOn && !hiddenByUs && restoreCmd != null) {
            dmdt(restoreCmd);
            hiddenByUs = true;
            say("map choice: car's map on the cockpit for ", "Android Auto");
            return true;
        }
        if (!want && hiddenByUs && playerOn && showCmd != null) {
            dmdt(showCmd);
            hiddenByUs = false;
            say("map choice: phone's map on the cockpit for ", "Android Auto");
            return true;
        }
        return changed;
    }

    private static boolean carplayStep() throws Exception {
        boolean want = new File(cpCar).exists();
        File f = new File(off);
        boolean is = f.exists();
        if (want && !is) {
            new FileOutputStream(f).close();
            ours = true;
            say("map choice: car's map on the cockpit for ", "CarPlay");
            return true;
        }
        if (!want && is && ours) {
            f.delete();
            ours = false;
            say("map choice: phone's map on the cockpit for ", "CarPlay");
            return true;
        }
        if (!is) {
            ours = false;
        }
        return false;
    }

    /* What the player did since the last look: its dmdt lines, window on or off. */
    static void readPlayerLog() throws Exception {
        File log = new File(playerLog);
        long len = log.length();
        if (len < logSeen) {
            logSeen = 0L;
            tail = "";
        }
        if (len == logSeen) {
            return;
        }
        long from = logSeen;
        if (len - from > 262144L) {
            from = len - 262144L;
            tail = "";
        }
        byte[] b = new byte[(int) (len - from)];
        RandomAccessFile raf = new RandomAccessFile(log, "r");
        try {
            raf.seek(from);
            raf.readFully(b);
        } finally {
            raf.close();
        }
        logSeen = len;
        String text = new StringBuffer(tail).append(new String(b, "ISO-8859-1")).toString();
        int start = 0;
        for (;;) {
            int nl = text.indexOf('\n', start);
            if (nl < 0) {
                break;
            }
            line(text.substring(start, nl));
            start = nl + 1;
        }
        tail = text.substring(start);
    }

    static void line(String s) {
        int at = s.indexOf("dmdt: layouts ");
        if (at >= 0) {
            String show = quoted(s, "show '");
            String restore = quoted(s, "restore '");
            if (show != null && restore != null && safe(show) && safe(restore)) {
                showCmd = show;
                restoreCmd = restore;
                say("map choice: player's window lines read", "");
            } else {
                say("map choice: player's window lines not taken: ", s);
            }
            return;
        }
        if (s.indexOf("dmdt: cluster switched to the player") >= 0) {
            playerOn = true;
            hiddenByUs = false;         // a new player shows the phone's map
        } else if (s.indexOf("dmdt: stock Kombi map restored") >= 0
                || s.indexOf("stream-player terminated") >= 0
                || s.indexOf("==== stream-player spawn") >= 0) {
            playerOn = false;
            hiddenByUs = false;
        }
    }

    private static String quoted(String s, String open) {
        int a = s.indexOf(open);
        if (a < 0) {
            return null;
        }
        a += open.length();
        int z = s.indexOf('\'', a);
        return z < 0 ? null : s.substring(a, z);
    }

    /* Only the player's own dmdt lines: dc commands, numbers, its env and redirections. */
    static boolean safe(String cmd) {
        if (!cmd.startsWith("dc ")) {
            return false;
        }
        for (int i = 0; i < cmd.length(); i++) {
            char c = cmd.charAt(i);
            boolean ok = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
                    || c == ' ' || c == '/' || c == '_' || c == '=' || c == ':' || c == ';' || c == '>'
                    || c == '.' || c == '-';
            if (!ok) {
                return false;
            }
        }
        return true;
    }

    private static void dmdt(String cmd) throws Exception {
        String full = new StringBuffer(DMDT).append(cmd).append(" >/dev/null 2>&1").toString();
        if (ranForTest != null) {
            ranForTest.append(full).append('\n');
            return;
        }
        Process p = Runtime.getRuntime().exec(new String[] {"/bin/sh", "-c", full}, ENV);
        drain(p.getInputStream());
        drain(p.getErrorStream());
        int code = p.waitFor();
        say("map choice: dmdt exit ", String.valueOf(code));
        try {
            p.getOutputStream().close();
        } catch (Throwable ignored) {
        }
    }

    private static void drain(InputStream in) {
        try {
            byte[] b = new byte[256];
            while (in.read(b) > 0) {
            }
            in.close();
        } catch (Throwable ignored) {
        }
    }

    private static void say(String what, String detail) {
        if (ranForTest != null) {
            return;
        }
        try {
            WheelZoom.note(what, detail);
        } catch (Throwable ignored) {
        }
    }

    /* True where the installer armed this (A3 8V P5153). */
    static boolean armedHere() {
        return new File(armed).exists();
    }

    /* True on P5153 while the car's own map is on the cockpit. */
    static boolean carMapShown() {
        return started && (hiddenByUs || new File(off).exists());
    }

    static void reset() {
        ours = false;
        logSeen = 0L;
        tail = "";
        showCmd = null;
        restoreCmd = null;
        playerOn = false;
        hiddenByUs = false;
        lastSeen = "";
    }
}
