package local.clustermap;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.lang.reflect.Array;
import java.lang.reflect.Field;
import java.lang.reflect.Method;

/**
 * mib-cluster-map: Android Auto's turns in the Audi A3 8V (AU37x, BAP)
 * Virtual Cockpit's own turn tile: arrow, distance with its bar, and the
 * street to turn into, as the car's own navigation shows them.
 *
 * The gal hook writes the phone's turns to /tmp/clustermap-rgd.state
 * (GAL_NAV_RGD_STATE=1, src/nav_rgd.c). This class reads that file and hands
 * it to the navigation's CombiBAPListener, the stock class that sends route
 * guidance to the BAP cockpit (checked in the 60645336-byte lsd.jxe, P5089 /
 * P5153): setRgActive, setManeuverDescriptor, setDistanceToNextManeuver and
 * setTurnToInfo, the calls ClusterService makes for the car's own route. The
 * centre screen's navigation is not touched (no DSIResponseContainer, no HMI
 * model), and a route of the car's own navigation always wins: while one is
 * on, nothing is sent.
 *
 * Started by the A3 listener replacement (java/a3bootstrap). Stock classes
 * are reached by reflection only; Java 1.2 library only (no StringBuilder, no
 * class literals, no boxing). Every step goes to /tmp/clustermap-a3turns.log
 * (capped). touch /tmp/clustermap-a3turns-off stops it until the next boot.
 */
public final class A3Turns implements Runnable {
    static String root = "";
    private static final long POLL_MS = 400L;
    private static final long REFRESH_MS = 3000L;
    private static final long STALE_MS = 180000L;
    private static final long END_GRACE_MS = 1500L;
    private static final int LOG_MAX = 65536;

    private static Thread worker;

    /* What was last sent, so only changes go out (plus a refresh every 3 s). */
    boolean on;
    long offSince;
    long lastPush;
    int lastSeq = -1;
    int lastMain = -1;
    int lastDir = -1;
    int lastDist = -2;
    int lastBar = -2;
    int lastState = -1;
    /* The supplementary map views the unit offered the cockpit before our
     * route (-1: not changed). Car test 31.12: the tile showed the car's own
     * intersection-zoom map, not the cockpit's arrow; with none offered the
     * cockpit draws its own arrow. CLUSTERMAP_TURN_TILE=map keeps the map. */
    int savedSupp = -1;
    Boolean tileMap;

    /* DSINavigation.BAPMANEUVERSTATE_*: the cockpit draws the turn's arrow
     * only while the state is not NOTACTIVE (car test 29.12: distance shown,
     * tile empty). The car's navigation sends it from its engine; here it
     * follows the distance. */
    static final int MS_NOTACTIVE = 0, MS_FOLLOW = 1, MS_PREPARE = 2, MS_DISTANCE = 3, MS_NOW = 4;

    static int maneuverState(int distM) {
        if (distM < 0) return MS_FOLLOW;
        if (distM <= 30) return MS_NOW;
        if (distM <= ManeuverMapper.BAR_FULL_M) return MS_DISTANCE;
        if (distM <= 1000) return MS_PREPARE;
        return MS_FOLLOW;
    }
    String lastRoad = "";
    boolean nativeLogged;
    boolean noServiceLogged;

    public static synchronized void start() {
        if (worker != null) return;
        worker = new Thread(new A3Turns(), "ClusterMapA3Turns");
        worker.setDaemon(true);
        try {
            worker.setPriority(Thread.MIN_PRIORITY + 1);
        } catch (Throwable ignored) {
        }
        worker.start();
    }

    public void run() {
        log("started");
        while (true) {
            try {
                Thread.sleep(POLL_MS);
            } catch (InterruptedException e) {
                return;
            }
            if (new File(path("/tmp/clustermap-a3turns-off")).exists()) {
                try {
                    stop("turned off (/tmp/clustermap-a3turns-off)");
                } catch (Throwable ignored) {
                }
                log("stopped until the next boot");
                return;
            }
            try {
                step(System.currentTimeMillis());
            } catch (Throwable t) {
                log(sb("step failed: ").append(t).toString());
                try {
                    Thread.sleep(5000L);
                } catch (InterruptedException e) {
                    return;
                }
            }
        }
    }

    /** One poll; package-visible for tests/a3turns_logic_test.sh. */
    void step(long now) throws Exception {
        File f = new File(path("/tmp/clustermap-rgd.state"));
        String text = f.exists() ? read(f, 3072) : null;
        boolean whole = text != null && text.length() > 0 && text.charAt(text.length() - 1) == '\n'
                && intProp(text, "seq", -1) >= 0 && lastLineEnd(text) == intProp(text, "seq", -1);
        if (text != null && !whole) {
            return;                                 /* torn read: the next poll gets it */
        }
        boolean route = whole && intProp(text, "active", 0) == 1
                && now - f.lastModified() < STALE_MS;
        if (!route) {
            if (on) {
                if (offSince == 0L) offSince = now;
                if (text == null || now - offSince >= END_GRACE_MS) {
                    stop(text == null ? "the phone's turns stopped (no state file)" : "the phone's route ended");
                }
            }
            return;
        }
        offSince = 0L;

        Object cs = clusterService();
        Object bap = cs == null ? null : field(cs, "combiBAPListener");
        if (bap == null) {
            if (!noServiceLogged) {
                noServiceLogged = true;
                log("the navigation's cockpit listener is not there yet; waiting");
            }
            return;
        }
        noServiceLogged = false;
        if (nativeRoute(cs)) {
            if (!nativeLogged) {
                nativeLogged = true;
                log(on ? "the car's own route started: the phone's turns stop" : "the car's own route is on: the phone's turns wait");
            }
            on = false;
            lastSeq = -1;
            return;
        }
        nativeLogged = false;

        int seq = intProp(text, "seq", -1);
        int mType = intProp(text, "maneuver_type", -1);
        boolean anglePresent = intProp(text, "angle_present", 0) == 1;
        int angle = intProp(text, "turn_angle", 1000);
        int junction = intProp(text, "junction_type", -1);
        int side = intProp(text, "driving_side", -1);
        boolean distPresent = intProp(text, "dist_present", 0) == 1;
        int distM = intProp(text, "dist_m", 0);
        String road = strProp(text, "turn_road");

        int[] mapped = ManeuverMapper.map(mType, angle, junction, side, anglePresent);
        /* computeBargraph gives the A6 HUD's 0..200 (200 = full, far from
         * the turn); the BAP listener takes the navigation's 0..255 and
         * turns it into BAP's 0..100 itself. */
        int barM = ManeuverMapper.computeBargraph(mType, distM, distPresent);
        int bar = barM < 0 ? -1 : barM * 255 / ManeuverMapper.BAR_FULL_M;
        int dist = distPresent && distM >= 0 ? distM : -1;
        boolean starting = !on;
        int state = maneuverState(dist);
        boolean changed = starting || seq != lastSeq || mapped[0] != lastMain || mapped[1] != lastDir
                || dist != lastDist || bar != lastBar || !road.equals(lastRoad) || state != lastState;
        if (!changed && now - lastPush < REFRESH_MS) {
            return;
        }

        arrowTile(bap);
        boolean icon = starting || mapped[0] != lastMain || mapped[1] != lastDir || !road.equals(lastRoad);
        if (starting || intField(bap, "rgStatus", 1) == 0) {
            invoke(bap, "setRgActive", new Class[] {Boolean.TYPE}, new Object[] {new Boolean(true)});
        }
        sendManeuver(bap, mapped[0], mapped[1],
                SideStreets.calcSideStreetsBytes(mType, junction, side, new int[0], anglePresent ? angle : SideStreets.EXIT_ANGLE_MISSING));
        invoke(bap, "setDistanceToNextManeuver", new Class[] {Integer.TYPE, Boolean.TYPE, Integer.TYPE},
                new Object[] {new Integer(dist), new Boolean(bar >= 0), new Integer(bar >= 0 ? bar : 0)});
        sendStreet(bap, road);
        invoke(bap, "updateBapManeuverState", new Class[] {Integer.TYPE}, new Object[] {new Integer(state)});

        on = true;
        lastPush = now;
        lastSeq = seq;
        lastMain = mapped[0];
        lastDir = mapped[1];
        lastDist = dist;
        lastBar = bar;
        lastRoad = road;
        if (state != lastState && !icon) {
            log(sb("state ").append(state).append(" at ").append(dist).append(" m").toString());
        }
        lastState = state;
        if (icon) {
            log(sb(starting ? "route on: " : "turn: ").append("type ").append(mType).append(" angle ")
                    .append(anglePresent ? angle : 1000).append(" -> symbol ").append(mapped[0]).append('/')
                    .append(mapped[1]).append(", ").append(dist).append(" m, bar ").append(bar)
                    .append(", \"").append(road).append("\", state ").append(state).append(" (rgType ").append(intField(bap, "rgType", -9))
                    .append(", rgStatus ").append(intField(bap, "rgStatus", -9)).append(')').toString());
        }
    }

    /** The cockpit back to no route, unless the car's own navigation has one. */
    void stop(String why) throws Exception {
        if (!on) return;
        on = false;
        offSince = 0L;
        lastSeq = -1;
        Object cs = clusterService();
        Object bap = cs == null ? null : field(cs, "combiBAPListener");
        lastState = -1;
        if (bap != null && savedSupp >= 0) {
            invoke(bap, "setSupportedSupplementaryMapViews", new Class[] {Integer.TYPE}, new Object[] {new Integer(savedSupp)});
            log(sb("tile: supplementary map views back to ").append(savedSupp).toString());
        }
        savedSupp = -1;
        if (bap != null && !nativeRoute(cs)) {
            invoke(bap, "updateBapManeuverState", new Class[] {Integer.TYPE}, new Object[] {new Integer(MS_NOTACTIVE)});
            invoke(bap, "setRgActive", new Class[] {Boolean.TYPE}, new Object[] {new Boolean(false)});
        }
        log(sb("route off: ").append(why).toString());
    }

    /** The cockpit's own arrow in the tile: no supplementary map offered. */
    void arrowTile(Object bap) throws Exception {
        if (tileMap == null) {
            File c = new File(path("/mnt/app/eso/lib/gal_dualscreen/gal_dualscreen.conf"));
            String t = c.exists() ? read(c, 65536) : "";
            tileMap = new Boolean(t.indexOf("\nCLUSTERMAP_TURN_TILE=map") >= 0);
            log(tileMap.booleanValue() ? "tile: the car's map (CLUSTERMAP_TURN_TILE=map)" : "tile: the cockpit's arrow");
        }
        if (tileMap.booleanValue()) return;
        int supp = intField(bap, "supportedSupplementaryMapViews", -1);
        if (supp > 0) {
            if (savedSupp < 0) savedSupp = supp;
            invoke(bap, "setSupportedSupplementaryMapViews", new Class[] {Integer.TYPE}, new Object[] {new Integer(0)});
            log(sb("tile: supplementary map views ").append(supp).append(" -> 0 (the cockpit's arrow)").toString());
        }
    }

    private static void sendManeuver(Object bap, int main, int dir, byte[] sideStreets) throws Exception {
        Class c = Class.forName("org.dsi.ifc.navigation.BapManeuverDescriptor");
        Object d = c.getConstructor(new Class[] {Integer.TYPE, Integer.TYPE, Integer.TYPE, new byte[0].getClass()})
                .newInstance(new Object[] {new Integer(main), new Integer(dir), new Integer(0), sideStreets});
        Object arr = Array.newInstance(c, 1);
        Array.set(arr, 0, d);
        invoke(bap, "setManeuverDescriptor", new Class[] {arr.getClass()}, new Object[] {arr});
    }

    private static void sendStreet(Object bap, String road) throws Exception {
        Class c = Class.forName("org.dsi.ifc.navigation.BapTurnToInfo");
        Class s = "".getClass();
        Object t = c.getConstructor(new Class[] {s, s}).newInstance(new Object[] {road, ""});
        Object arr = Array.newInstance(c, 1);
        Array.set(arr, 0, t);
        invoke(bap, "setTurnToInfo", new Class[] {arr.getClass()}, new Object[] {arr});
    }

    /* The car's own route guidance, as the navigation keeps it. */
    private static boolean nativeRoute(Object cs) {
        try {
            Object env = field(cs, "env");
            Object box = env.getClass().getMethod("getContainer", new Class[0]).invoke(env, new Object[0]);
            Object r = box.getClass().getMethod("isRgActive", new Class[0]).invoke(box, new Object[0]);
            return ((Boolean) r).booleanValue();
        } catch (Throwable t) {
            return false;
        }
    }

    private static Object clusterService() {
        try {
            Object nav = Class.forName("de.audi.tghu.navi.app.Navigation")
                    .getMethod("getInstance", new Class[0]).invoke(null, new Object[0]);
            if (nav == null) return null;
            return nav.getClass().getMethod("getClusterService", new Class[0]).invoke(nav, new Object[0]);
        } catch (Throwable t) {
            return null;
        }
    }

    private static Method method(Class c, String name, Class[] types) throws Exception {
        for (Class k = c; k != null; k = k.getSuperclass()) {
            try {
                Method m = k.getDeclaredMethod(name, types);
                m.setAccessible(true);
                return m;
            } catch (NoSuchMethodException e) {
                /* try the superclass */
            }
        }
        throw new NoSuchMethodException(name);
    }

    private static void invoke(Object o, String name, Class[] types, Object[] args) throws Exception {
        method(o.getClass(), name, types).invoke(o, args);
    }

    private static Object field(Object o, String name) {
        for (Class k = o.getClass(); k != null; k = k.getSuperclass()) {
            try {
                Field f = k.getDeclaredField(name);
                f.setAccessible(true);
                return f.get(o);
            } catch (NoSuchFieldException e) {
                /* try the superclass */
            } catch (Throwable t) {
                return null;
            }
        }
        return null;
    }

    private static int intField(Object o, String name, int none) {
        Object v = field(o, name);
        return v instanceof Integer ? ((Integer) v).intValue() : none;
    }

    static String path(String p) {
        return sb(root).append(p).toString();
    }

    private static StringBuffer sb(String s) {
        return new StringBuffer(s);
    }

    private static String read(File f, int max) {
        FileInputStream in = null;
        try {
            in = new FileInputStream(f);
            byte[] b = new byte[max];
            int n = 0;
            int r;
            while (n < max && (r = in.read(b, n, max - n)) > 0) n += r;
            return new String(b, 0, n, "UTF-8");
        } catch (Throwable t) {
            return null;
        } finally {
            if (in != null) try { in.close(); } catch (Throwable ignored) { }
        }
    }

    static String strProp(String text, String key) {
        String prefix = sb(key).append('=').toString();
        int start = 0;
        int len = text.length();
        while (start < len) {
            int end = text.indexOf('\n', start);
            if (end < 0) end = len;
            if (text.startsWith(prefix, start)) {
                return text.substring(start + prefix.length(), end);
            }
            start = end + 1;
        }
        return "";
    }

    static int intProp(String text, String key, int none) {
        String s = strProp(text, key);
        if (s.length() == 0) return none;
        try {
            return Integer.parseInt(s.trim());
        } catch (Throwable t) {
            return none;
        }
    }

    /* end=<n> of the last line, or -2: the writer's mark of a whole file. */
    static int lastLineEnd(String text) {
        int stop = text.length() - 1;
        if (stop < 0 || text.charAt(stop) != '\n') return -2;
        int start = text.lastIndexOf('\n', stop - 1) + 1;
        if (!text.startsWith("end=", start)) return -2;
        try {
            return Integer.parseInt(text.substring(start + 4, stop));
        } catch (Throwable t) {
            return -2;
        }
    }

    static void log(String msg) {
        try {
            File f = new File(path("/tmp/clustermap-a3turns.log"));
            if (f.length() > LOG_MAX) f.delete();
            FileOutputStream out = new FileOutputStream(f.getPath(), true);
            StringBuffer line = new StringBuffer(msg.length() + 24);
            line.append(System.currentTimeMillis()).append(' ').append(msg).append('\n');
            out.write(line.toString().getBytes("UTF-8"));
            out.close();
        } catch (Throwable ignored) {
        }
    }
}
