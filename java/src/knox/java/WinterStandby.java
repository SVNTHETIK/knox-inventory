package knox.java;

import org.lwjglx.opengl.Display;

/**
 * 16 Dec 2026. A quick Tab round trip may reuse the expensive reconstruction
 * session, never the history, rendered images, poses, menu or game settings.
 * Render thread only. No timer thread. The actual GL owner disposes a late
 * native setup once it has returned, without blocking the UI on Future.get.
 */
final class WinterStandby {
    private static Neural parked;
    private static boolean retiring;
    private static long expires;
    private static final WinterState saved = new WinterState();
    static int hits;

    private WinterStandby() {}

    static void park(Neural pipe, boolean tab) {
        if (pipe == null) return;
        if (parked != null) {
            // With a pending retirement new sessions stay on native AA.
            pipe.close();
            return;
        }
        boolean late = pipe.opening();
        boolean warm = !late && tab && pipe.canResume() && KnoxMenu.knoxMenuInMenu();
        if (!late && !warm) {
            pipe.close();
            return;
        }
        if (warm) pipe.standby();
        parked = pipe;
        retiring = !warm;
        expires = System.nanoTime() + 120_000_000_000L;
    }

    static Neural resume() {
        if (parked == null) return null;
        if (retiring || parked.window != Display.getWindow() ||
                System.nanoTime() >= expires) {
            poll(true);
            return null;
        }
        Neural result = parked;
        parked = null;
        hits++;
        return result;
    }

    static boolean opening() {
        return parked != null && retiring;
    }

    static void poll(boolean force) {
        if (parked == null) return;
        if (!retiring && !force && System.nanoTime() < expires && KnoxMenu.knoxMenuInMenu()) return;
        retiring = true;
        if (parked.opening()) return;
        Neural last = parked;
        parked = null;
        saved.push(17);
        try {
            last.close();
        } catch (RuntimeException | LinkageError e) {
            System.out.println("[Knox] retiring winter driver: " + e);
        } finally {
            saved.pop();
        }
    }
}
