package knox.java;

import me.zed_0xff.zombie_buddy.Patch;
import org.lwjglx.opengl.Display;
import zombie.input.Mouse;

/**
 * 16 Dec 2026. Ask the game's own scheduler for the viewer's interval
 * only during the limit check immediately preceding a bar frame. Neither
 * the saved cap, the options screen nor the in-game simulation is changed.
 * Never sleep or poll for input in the render callback.
 */
public final class WinterPace {
    private static volatile Thread owner;
    private static int requested, gate, effective;
    private static long last, expires, rawUntil, nextStep;
    private static int width, height, x, y;
    private static boolean uncapped, pzopt;
    private static int presses;
    private static volatile int keyboard;
    private static long checks;
    private static boolean idle;

    private WinterPace() {}

    static int limit(double quiet, boolean fg) {
        double f = Math.max(0, Math.min(1, (quiet - 8.) * .5));
        double gap = fg ? 1./45. : 1./60.;
        return (int) Math.round(1. / (.01 + (gap - .01)*f*f*(3.-2.*f)));
    }

    static void update(long now, boolean enable, boolean eco, boolean busy, boolean fg) {
        int w = Display.getFramebufferWidth(), h = Display.getFramebufferHeight();
        boolean focused = Display.isActive();
        boolean hidden = !focused || w < 2 || h < 2;
        if (!enable || (!hidden && now < rawUntil)) {
            requested = 0;
            last = 0;
            idle = false;
            return;
        }
        owner = Thread.currentThread();
        int mx = Mouse.getXA(), my = Mouse.getYA();
        int typed = keyboard;
        boolean quiet = eco && !busy && focused && w == width && h == height && x == mx && y == my &&
                presses == typed && Mouse.getWheelState() == 0 && !Mouse.isButtonDown(0) && !Mouse.isButtonDown(1);
        if (!quiet || last == 0 || now < last || now > expires) last = now;
        idle = quiet;
        width = w;
        height = h;
        x = mx;
        y = my;
        presses = typed;
        expires = now + 350_000_000L;
        requested = hidden ? 13 : quiet ? limit((now - last) * 1.e-9, fg) : 100;
    }

    static void clear() {
        owner = null;
        requested = effective = gate = 0;
        last = expires = rawUntil = nextStep = 0;
        idle = false;
    }

    static void raw(int seconds) {
        rawUntil = seconds > 0 ? System.nanoTime() + Math.min(1200, seconds) * 1_000_000_000L : 0;
    }

    static long read(int what) {
        return switch (what) {
            case 20 -> requested;
            case 21 -> requested == 0 ? 0 : effective;
            case 22 -> checks;
            case 23 -> idle ? (System.nanoTime() - last)/1_000_000 : 0;
            default -> -1;
        };
    }

    // Public entry points used by ZombieBuddy's inlined calls.
    public static void enter() {
        if (owner != Thread.currentThread()) return;
        pzopt = uncapped = false;
        gate = requested > 0 && System.nanoTime() < expires && KnoxMenu.knoxMenuInMenu() ? requested : 0;
    }

    public static void frame() {
        if (owner != Thread.currentThread()) return;
        // The stock scheduler polls continuously between frames. Remember
        // its cadence at the start of real work, never inside a draw call.
        if (gate > 0 && effective > 0) {
            long now = System.nanoTime(), period = 1_000_000_000L / effective;
            long late = now - nextStep;
            nextStep = (late >= 0 && late < 2_000_000L ? nextStep : now) + period;
        } else nextStep = 0;
        gate = 0;
    }

    public static void leave() {
        if (gate == 0 || owner != Thread.currentThread()) return;
        // Only a scheduler poll which did NOT do a frame reaches here.
        // Leave the last fraction of a millisecond to the game's clock,
        // respect any earlier game/pzopt wakeup, never loop or block GL.
        gate = 0;
        long remaining = nextStep - System.nanoTime() - 760_000L;
        if (remaining > 0 && effective > 0 && remaining < 1_000_000_000L / effective)
            java.util.concurrent.locks.LockSupport.parkNanos(Math.min(remaining, 2_000_000L));
    }

    public static void usePzopt() {
        if (gate != 0 && owner == Thread.currentThread()) pzopt = true;
    }

    public static boolean free(boolean value, boolean external) {
        if (gate == 0 || external != pzopt || owner != Thread.currentThread()) return value;
        uncapped = value;
        return false;
    }

    public static int fps(int value, boolean external) {
        if (gate == 0 || external != pzopt || owner != Thread.currentThread()) return value;
        effective = !uncapped && value > 0 ? Math.min(value, gate) : gate;
        checks++;
        return effective;
    }

    public static void input() {
        if (owner != null) keyboard++;
    }

    @Patch(className = "zombie.GameWindow", methodName = "mainThreadStep")
    public static class Schedule {
        @Patch.OnEnter public static void enter() { WinterPace.enter(); }
        @Patch.OnExit public static void exit() { WinterPace.leave(); }
    }

    @Patch(className = "zombie.GameWindow", methodName = "frameStep")
    public static class Run {
        @Patch.OnEnter public static void enter() { WinterPace.frame(); }
    }

    @Patch(className = "zombie.core.PerformanceSettings", methodName = "isFramerateUncapped")
    public static class Free {
        @Patch.OnExit public static void exit(@Patch.Return(readOnly=false) boolean cap) {
            cap = WinterPace.free(cap, false);
        }
    }

    @Patch(className = "zombie.core.PerformanceSettings", methodName = "getLockFPS")
    public static class Limit {
        @Patch.OnExit public static void exit(@Patch.Return(readOnly=false) int fps) {
            fps = WinterPace.fps(fps, false);
        }
    }

    // Optional pzopt builds move both reads out of PerformanceSettings.
    @Patch(className = "pzopt.FrameCap", methodName = "uncappedNow")
    public static class MenuFree {
        @Patch.OnEnter public static void enter() { WinterPace.usePzopt(); }
        @Patch.OnExit public static void exit(@Patch.Return(readOnly=false) boolean cap) {
            cap = WinterPace.free(cap, true);
        }
    }

    @Patch(className = "pzopt.FrameCap", methodName = "lockNow")
    public static class MenuLimit {
        @Patch.OnExit public static void exit(@Patch.Return(readOnly=false) int fps) {
            fps = WinterPace.fps(fps, true);
        }
    }

    @Patch(className = "org.lwjglx.input.Keyboard", methodName = "addKeyEvent")
    public static class Typing {
        @Patch.OnEnter public static void enter() { WinterPace.input(); }
    }
}
