package local.clustermap;

import de.audi.atip.interapp.combi.bap.navi.CombiBAPServiceNaviListener;
import de.audi.atip.interapp.combi.bap.navi.data.CombiBAPNaviDestination;

/**
 * mib-cluster-map: the steering-wheel roller zooms the CarPlay map on the
 * Audi and Porsche cockpits that talk to the head unit over BAP (A3, A4, A5,
 * Q2, Q5, Q7, TT, R8, Panamera, Cayenne and others).
 *
 * The cockpit sends each roller step to the head unit, whose cockpit module
 * hands it to the navigation as CombiBAPServiceNaviListener.setMapScale(steps).
 * Found by aberbic (A4 B9) and Su, xmjava (Q7 K0730, driven), who patch the
 * navigation's own class. This replaces no stock class: the listener is an
 * OSGi service, and the cockpit module takes the one registered last. So this
 * registers itself as that service once the navigation's is there, passes
 * every call on to it unchanged, and hands each step to WheelZoom as well,
 * which sends it on only while the CarPlay map is on the cockpit.
 *
 * The car's own map gets the step too, as in Su's version: its answer is what
 * tells the cockpit that the step was taken.
 *
 * Started by ClusterMapStart.jar. Unit's J9: Java 1.2 library and language.
 */
public final class BapZoom implements CombiBAPServiceNaviListener, Runnable {
    private static final String LISTENER = "de.audi.atip.interapp.combi.bap.navi.CombiBAPServiceNaviListener";
    private static final String COCKPIT = "de.audi.atip.interapp.combi.bap.navi.CombiBAPServiceNavi";
    private static final long EVERY = 3000L;
    private static final int TRIES = 200;           // ten minutes
    private static final Class[] NONE = new Class[0];
    private static boolean started;

    private CombiBAPServiceNaviListener stock;

    private BapZoom() {
    }

    public static synchronized void start() {
        if (started) {
            return;
        }
        started = true;
        try {
            MapChoice.start();          // A3 8V P5153: the page's map choice
        } catch (Throwable ignored) {
        }
        Thread t = new Thread(new BapZoom(), "ClusterMapBapZoom");
        t.setDaemon(true);
        t.start();
    }

    /* Waits for both sides, then takes the place in front of the navigation's listener. */
    public void run() {
        String last = "";
        for (int i = 0; i < TRIES; i++) {
            try {
                Thread.sleep(EVERY);
                Object bc = bundleContext();
                Object l = bc == null ? null : service(bc, LISTENER);
                if (l instanceof CombiBAPServiceNaviListener && service(bc, COCKPIT) != null) {
                    // One more pause: the cockpit module has then taken the stock one.
                    Thread.sleep(EVERY);
                    stock = (CombiBAPServiceNaviListener) l;
                    Class.forName("org.osgi.framework.BundleContext").getMethod("registerService", new Class[] {
                            Class.forName("java.lang.String"), Class.forName("java.lang.Object"),
                            Class.forName("java.util.Dictionary")}).invoke(bc, new Object[] {LISTENER, this, null});
                    WheelZoom.note("cockpit roller: in front of ", l.getClass().getName());
                    return;
                }
            } catch (InterruptedException e) {
                return;
            } catch (Throwable t) {
                String now = String.valueOf(t);
                if (!now.equals(last)) {
                    last = now;
                    WheelZoom.note("cockpit roller: ", now);
                }
            }
        }
        WheelZoom.note("cockpit roller: ", "the navigation's listener never came, stock zoom only");
    }

    private static Object bundleContext() throws Exception {
        Object fw;
        try {
            fw = Class.forName("de.esolutions.hmi.widgets.audi.base.AbstractWidget").getField("framework").get(null);
        } catch (ClassNotFoundException older) {
            fw = Class.forName("de.audi.tghu.navi.app.Navigation").getMethod("getFramework", NONE)
                    .invoke(null, new Object[0]);
        }
        return fw == null ? null : Class.forName("de.audi.atip.base.IFrameworkAccess")
                .getMethod("getBundleCxt", NONE).invoke(fw, new Object[0]);
    }

    private static Object service(Object bc, String name) throws Exception {
        Class c = Class.forName("org.osgi.framework.BundleContext");
        Object ref = c.getMethod("getServiceReference", new Class[] {Class.forName("java.lang.String")})
                .invoke(bc, new Object[] {name});
        return ref == null ? null : c.getMethod("getService",
                new Class[] {Class.forName("org.osgi.framework.ServiceReference")}).invoke(bc, new Object[] {ref});
    }

    // ------------------------------------------------------------ the one call this is for

    public void setMapScale(int steps) {
        try {
            // A3 8V P5153: while the car's own map is on the cockpit the step is its alone
            if (!MapChoice.carMapShown()) {
                WheelZoom.forward(steps);
            }
        } catch (Throwable t) {
            // the car's own zoom goes on
        }
        stock.setMapScale(steps);
    }

    // ------------------------------------------------------------ passed on unchanged

    public void startRouteGuidanceToHomeAddress() { stock.startRouteGuidanceToHomeAddress(); }
    public void startRouteGuidance(CombiBAPNaviDestination d) { stock.startRouteGuidance(d); }
    public void stopRouteGuidance() { stock.stopRouteGuidance(); }
    public void repeatLastNavAnnouncement() { stock.repeatLastNavAnnouncement(); }
    public void setVoiceGuidanceState(int a) { stock.setVoiceGuidanceState(a); }
    public void setActiveRGType(int a) { stock.setActiveRGType(a); }
    public void setMapColor(int a) { stock.setMapColor(a); }
    public void setMapType(int a, int b) { stock.setMapType(a, b); }
    public void setMapView(int a, int b) { stock.setMapView(a, b); }
    public void mapViewChanged(boolean a) { stock.mapViewChanged(a); }
    public void setMapVisibility(boolean a, boolean b) { stock.setMapVisibility(a, b); }
    public void setMapOrientation(int a) { stock.setMapOrientation(a); }
    public void setMapScaleSetting(int a) { stock.setMapScaleSetting(a); }
    public void startPOISearch(int a, int b) { stock.startPOISearch(a, b); }
    public void setMapPresentation(boolean a, boolean b, boolean c) { stock.setMapPresentation(a, b, c); }
    public void resetSupportedMapViews() { stock.resetSupportedMapViews(); }
    public void updateLockingState(boolean a) { stock.updateLockingState(a); }
}
