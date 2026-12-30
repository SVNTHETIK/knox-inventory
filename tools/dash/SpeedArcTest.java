import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;

import knox.java.KnoxSpeedArc;
import se.krka.kahlua.converter.KahluaConverterManager;
import se.krka.kahlua.integration.expose.LuaJavaClassExposer;
import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import se.krka.kahlua.vm.*;
import zombie.core.textures.Texture;
import zombie.ui.UIElement;

/** Author, 2026-12-30. Compare every speedometer bar as sent to B42, even
 *  for odd scales, moving panels, partial opacity and the needle's overshoot. */
public class SpeedArcTest extends UIElement {
    static final Texture BAR = new Texture();
    final double[] draws = new double[12 * 90];
    int written;
    Double x, y;
    @Override public Double getAbsoluteX() { return x; }
    @Override public Double getAbsoluteY() { return y; }
    @Override public void DrawTexture(Texture t, double x1, double y1, double x2, double y2,
            double x3, double y3, double x4, double y4, double r, double g, double b, double a) {
        if (t != BAR) throw new AssertionError("texture");
        draws[written++] = x1; draws[written++] = y1;
        draws[written++] = x2; draws[written++] = y2;
        draws[written++] = x3; draws[written++] = y3;
        draws[written++] = x4; draws[written++] = y4;
        draws[written++] = r; draws[written++] = g;
        draws[written++] = b; draws[written++] = a;
    }

    static class VM {
        final SpeedArcTest ui = new SpeedArcTest();
        final J2SEPlatform platform = new J2SEPlatform();
        final KahluaTable env = platform.newEnvironment();
        final KahluaThread thread = new KahluaThread(platform, env);
        final LuaClosure frame;

        VM(Path root, boolean fast) throws Exception {
            thread.debugOwnerThread = Thread.currentThread();
            KahluaConverterManager mgr = new KahluaConverterManager();
            zombie.Lua.KahluaNumberConverter.install(mgr);
            var expose = new LuaJavaClassExposer(mgr, platform, env);
            if (fast) {
                var method = Arrays.stream(KnoxSpeedArc.class.getDeclaredMethods())
                    .filter(m -> m.getName().equals("knoxSpeedArc")).findFirst().orElseThrow();
                expose.exposeGlobalClassFunction(env, KnoxSpeedArc.class, method, "knoxSpeedArc");
                env.rawset("ui", ui);
            }
            env.rawset("texture", BAR);
            env.rawset("draw", (JavaFunction) (f, n) -> {
                if (fast || f.get(1) != BAR) throw new AssertionError("unexpected draw");
                for (int i = 2; i < 14; i++) ui.draws[ui.written++] = (double)f.get(i);
                return 0;
            });
            run(LuaCompiler.loadstring("""
                require = function() end
                ISPanel = {derive=function() return {} end}
                ISVehicleDashboard = {knoxHooked=true}
                function getTexture(path) assert(path=="media/ui/knoxdash/bar.png"); return texture end
                panel = {javaObject=ui or {DrawTexture=draw},
                    getAbsoluteX=function() return ax end, getAbsoluteY=function() return ay end}
                color = {r=0.73, g=0.82, b=0.146}
                """, "stubs", env));
            run(LuaCompiler.loadstring(Files.readString(root.resolve("42/media/lua/client/Knox/KnoxDashboard.lua")),
                "KnoxDashboard.lua", env));
            frame = LuaCompiler.loadstring("""
                local s, sp, a = ...
                KnoxDashboard.speedArc(panel, 153.75*s, 75.1*s, 55.8*s, sp, math.max(2, 2.2*s), color, a)
                """, "frame", env);
        }
        void run(LuaClosure func, Object... args) {
            Object[] result = thread.pcall(func, args);
            if (!Boolean.TRUE.equals(result[0])) throw new AssertionError(Arrays.toString(result),
                    result.length > 3 && result[3] instanceof Throwable err ? err : null);
        }
        void draw(int i, double scale, double speed, double alpha) {
            env.rawset("ax", ui.x = (i - 128) * .75);
            env.rawset("ay", ui.y = 856.95 - i * .375);
            ui.written = 0;
            run(frame, scale, speed, alpha);
        }
    }

    public static void main(String[] args) throws Exception {
        VM lua = new VM(Path.of(args[0]), false), fast = new VM(Path.of(args[0]), true);
        double[] scales = {.42, .6, .9, 1, 1.33333, 2.5};
        int bars = 0;
        for (int i = 0; i <= 260; ++i) {
            double scale = scales[i % scales.length], speed = i / 250., a = i % 23 == 0 ? .003 : i / 267.;
            lua.draw(i, scale, speed, a);
            fast.draw(i, scale, speed, a);
            int n = lua.ui.written;
            if (n != fast.ui.written || (i > 0 && a > .003 && n == 0)) throw new AssertionError("count " + i);
            int k = Arrays.mismatch(lua.ui.draws, 0, n, fast.ui.draws, 0, n);
            if (k >= 0) throw new AssertionError("frame " + i + " component " + k +
                    " " + lua.ui.draws[k] + " != " + fast.ui.draws[k]);
            bars += n / 12;
        }
        System.out.println("Speedometer: " + bars + " identical bars, all passed");
        if (args.length > 1) {
            var bean = (com.sun.management.ThreadMXBean)java.lang.management.ManagementFactory.getThreadMXBean();
            for (VM vm : new VM[]{lua,fast}) {
                int n = 400;
                for (int i = 0; i < n; ++i) vm.draw(7, 1, 1, .9);
                for (int j = 0; j < 7; ++j) {
                    long bytes = bean.getCurrentThreadAllocatedBytes(), start = System.nanoTime();
                    for (int i = 0; i < n; ++i) vm.draw(7, 1, 1, .9);
                    long elapsed = System.nanoTime() - start;
                    bytes = bean.getCurrentThreadAllocatedBytes() - bytes;
                    System.out.printf("%s %.3f us, %d bytes/frame%n",
                        vm == lua ? "Lua" : "Java", elapsed / n / 1000., bytes / n);
                }
            }
        }
    }
}
