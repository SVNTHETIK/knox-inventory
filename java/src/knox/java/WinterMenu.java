package knox.java;

import org.lwjglx.opengl.Display;

/**
 * One owner per room, from menu creation until release. Only the render
 * thread touches its GL objects. The main thread only queues immutable
 * preferences, a complete pose and one-shot counters (author, 16 Dec 2026).
 */
final class WinterMenu {
    // Render-thread lease. A discarded SpriteRenderer state can send its
    // postRender cleanup after the first frame of the replacement menu.
    // Keep one owner for NGX interop textures during that interval.
    private static WinterMenu owner;
    final KnoxBarFrame frame;
    final WinterPresent show = new WinterPresent();
    private final WinterState game = new WinterState();
    Neural pipe;
    Watch watch; // UI thread only
    WatchArms arms;
    private WatchGL wrist;
    volatile boolean watchFailed;
    private WinterOptions applied;
    private boolean preparingLight;
    private boolean wasHigh, lit, awake, wasAnimated;
    private int gust;
    private long previous;
    private double elapsed;
    private float time;
    volatile boolean stopped;
    private volatile int aa, factor = 1, capacity, minute, snowfall, air, weather, surge;
    private volatile int width, height, samples, device, stage, errors;
    // A repeat click retries only the failed level, even when the preference
    // itself did not change. The render thread owns both device sessions.
    private volatile int retryAA, retryFG;
    private int seenAA, seenFG;

    void retry(int part) {
        if (part == 1 && (errors & 1) != 0) retryAA++;
        if (part == 2 && (errors & 2) != 0) retryFG++;
    }
    volatile long baseSwaps, extraSwaps, skipped;
    private volatile long rendered, generated, reconstructed;
    private volatile int actorParts, actorMotion;
    private boolean inside, released;

    // 21 Dec, author. The stock Bink movie is fully behind an opaque
    // winter frame. Only a successful full-size presentation can grant the
    // next skip. Never reuse that grant across resize, tab, stall or release.
    private volatile long coveredAt;
    private int coverW, coverH;
    private boolean fullFrame;
    private boolean videoTicket;
    private long videoSkipped;

    void queueCover(boolean swipe) {
        videoTicket = !swipe;
    }

    boolean coversVideo() {
        if (!videoTicket) return false;
        videoTicket = false;
        long at = coveredAt;
        if (at == 0 || System.nanoTime() - at > 180_000_000L || stage != 2 || stopped
                || frame.failure() != null || !KnoxMenu.knoxMenuInMenu()
                || coverW != Display.getFramebufferWidth() || coverH != Display.getFramebufferHeight()) return false;
        videoSkipped++;
        return true;
    }

    WinterMenu(KnoxBarFrame frame) {
        this.frame = frame;
        if (!frame.classic) {
            frame.actorLighting = new WinterLight();
            frame.actorMotion = new WinterMotion();
        }
        stage = frame.classic ? 3 : 0;
    }

    // Read only while the settings page is open or from a DEV check.
    double read(int key) {
        return switch (key) {
            case 0 -> stage;
            case 1 -> aa;
            case 2 -> factor;
            case 3 -> capacity;
            case 4 -> minute;
            case 5 -> snowfall;
            case 6 -> air;
            case 7 -> weather;
            case 8 -> surge;
            case 9 -> width;
            case 10 -> height;
            case 11 -> samples;
            case 12 -> device;
            case 13 -> rendered;
            case 14 -> reconstructed;
            case 15 -> generated;
            case 16 -> baseSwaps;
            case 17 -> extraSwaps;
            case 18 -> actorParts;
            case 19 -> actorMotion;
            case 24 -> WinterStandby.hits;
            case 25 -> skipped;
            case 26 -> 0; // reserved
            case 27 -> errors;
            case 28 -> videoSkipped;
            default -> -1;
        };
    }

    private void update() {
        minute = frame.dayV.minute();
        BarWind breeze = frame.windVI;
        snowfall = breeze.auto() && applied.light == 67108863 ? breeze.snowNow() : frame.dayV.snow();
        air = breeze.auto() ? breeze.airNow() : breeze.wind();
        weather = breeze.selection(frame.dayV);
        surge = breeze.inGust();
        aa = pipe.activeAA();
        errors = pipe.errors();
        factor = pipe.activeFactor();
        capacity = pipe.maximumFactor();
        width = pipe.rasterWidth();
        height = pipe.rasterHeight();
        samples = pipe.samples();
        device = (pipe.upscalerAvailable() ? 1 : 0) | (pipe.generationAvailable() ? 2 : 0);
        rendered = pipe.sceneFrames;
        reconstructed = pipe.reconstructions;
        generated = pipe.interpolated;
        actorParts = frame.actorMotion.captured;
        actorMotion = frame.actorMotion.rendered;
        stage = preparingLight || pipe.preparing() ? 1 : 2;
    }

    boolean begin(WinterOptions options, boolean high, boolean walking, boolean animated, boolean lights,
                  int request, long now, boolean swipe, WatchPose pose) {
        WinterPresent.withdraw(this);
        if (swipe) coveredAt = 0;
        if (stopped || released || frame.failure() != null || KnoxBarLua.glTooOld() ||
                !KnoxMenu.knoxMenuInMenu()) return false;
        // A minimized window can still report its last full viewport. Keep
        // all allocations, pause the clock and do not run the pipeline.
        if (Display.getFramebufferWidth() < 2 || Display.getFramebufferHeight() < 2) {
            if (previous != 0 && pipe != null) pipe.invalidate();
            previous = 0;
            return false;
        }
        try {
            if (owner != null && owner != this) {
                if (!owner.stopped) return false;
                owner.rest(true, false);
            }
            owner = this;
            game.push(17);
            inside = true;
            int w = game.viewport[2], h = game.viewport[3];
            if (w < 2 || h < 2) {
                cancel();
                return false;
            }
            fullFrame = !swipe && game.target == 0 && game.viewport[0] == 0 && game.viewport[1] == 0
                    && w == Display.getFramebufferWidth() && h == Display.getFramebufferHeight();
            if (!fullFrame) coveredAt = 0;
            boolean active = Display.isActive();
            if (animated && previous != 0 && wasAnimated) {
                elapsed += Math.max(0, Math.min(.1, (now - previous) * 1.e-9));
            }
            time = (float) (12. + elapsed);
            frame.quality(high);
            frame.walking(walking);
            if (previous == 0 || lit != lights) frame.garland(lights, previous == 0);
            // 21 Dec 2026, author. Keep the last complete scene while a
            // newly selected lighting study links. The first entry already
            // has the playable base room, including buttons and characters.
            preparingLight = !frame.classic && !frame.winterReady(options);
            if (preparingLight) options = applied;
            if (pose.input != null) frame.dayV.hour(pose.hour);
            if (!frame.classic && options != null) {
                if (pipe == null) pipe = WinterStandby.resume();
                if (pipe == null) pipe = new Neural(Display.getWindow(), true, true);
                pipe.waitForOwner = WinterStandby.opening();
                if (applied != options || high != wasHigh) {
                    options.apply(applied, frame, pipe, high, high != wasHigh);
                    applied = options;
                    wasHigh = high;
                }
                if (seenAA != retryAA) {
                    seenAA = retryAA;
                    if (high && (pipe.errors() & 1) != 0) pipe.requestAA(applied.aa);
                }
                if (seenFG != retryFG) {
                    seenFG = retryFG;
                    if (high && (pipe.errors() & 2) != 0) pipe.requestFG(applied.factor);
                }
                if (request != gust) {
                    frame.windVI.gust();
                    gust = request;
                }
                if (lit != lights || awake != active || animated != wasAnimated ||
                    now - previous > 175_000_000L) pipe.invalidate();
                pipe.begin(frame, w, h, active && !swipe && game.target == 0);
            }
            previous = now;
            lit = lights;
            awake = active;
            wasAnimated = animated;
            frame.begin();
            if (!frame.begun()) {
                cancel();
                return false;
            }
            frame.prepareCamera(time);
            if (frame.actorMotion != null) frame.actorMotion.start(pipe);
            return true;
        } catch (Throwable t) {
            cancel();
            frame.fail(t);
            return false;
        }
    }

    private void prepareWatch(WatchPose pose) {
        frame.watch = null;
        // Discard the old 44-section strap retained across a DEV hot swap.
        if (wrist != null && (wrist.toDial == null || wrist.shellPaint == 0 || wrist.body.wallTop == 0
                || wrist.band.n == 44 * 11 * 6)) {
            wrist.close();
            wrist = null;
        }
        if (watchFailed || arms == null || (pose.phase <= 0 && frame.attach[12] == 0)) return;
        try {
            if (wrist == null) {
                wrist = new WatchGL(arms);
                wrist.init();
            }
            wrist.state = pose;
            frame.watch = wrist;
        } catch (RuntimeException | LinkageError error) {
            watchFailed = true;
            System.out.println("[Knox] K-92 unavailable: " + error);
            if (wrist != null) wrist.close();
            wrist = null;
        }
    }

    void finish(WatchPose pose) {
        if (!inside) return;
        if (stopped || !KnoxMenu.knoxMenuInMenu()) {
            cancel();
            return;
        }
        try {
            prepareWatch(pose);
            frame.end(time);
            if (pipe != null && frame.failure() == null) {
                pipe.finish(frame);
                update();
                if (game.target == 0 && !stopped) WinterPresent.offer(this);
                if (fullFrame && stage == 2 && !stopped && frame.failure() == null) {
                    coverW = game.viewport[2];
                    coverH = game.viewport[3];
                    coveredAt = System.nanoTime();
                } else coveredAt = 0;
            }
        } catch (Throwable t) {
            frame.fail(t);
        } finally {
            restore();
        }
    }

    private void restore() {
        inside = false;
        game.pop();
    }

    void cancel() {
        coveredAt = 0;
        if (inside) {
            try {
                frame.abandon();
                if (pipe != null) pipe.invalidate();
            } finally {
                restore();
            }
        }
        WinterPresent.withdraw(this);
        WinterPresent.discard(this);
    }

    void rest(boolean destroy, boolean tab) {
        if (released) return;
        if (owner == this) owner = null;
        cancel();
        previous = 0;
        if (destroy) released = true;
        if (KnoxBarLua.glTooOld()) return;
        game.push(17);
        try {
            show.release();
            frame.watch = null;
            if (wrist != null) {
                wrist.close();
                wrist = null;
            }
            if (frame.actorMotion != null) frame.actorMotion.close();
            if (pipe != null) {
                WinterStandby.park(pipe, tab && frame.failure() == null);
                pipe = null;
                applied = null;
                frame.neural = null;
            }
            stage = frame.classic ? 3 : 0;
        } finally {
            try {
                if (destroy) frame.release();
                else frame.rest();
            } finally {
                game.pop();
            }
        }
    }
}
