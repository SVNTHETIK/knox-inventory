import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;

import knox.java.KnoxTVSnow;
import se.krka.kahlua.converter.KahluaConverterManager;
import se.krka.kahlua.integration.expose.LuaJavaClassExposer;
import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import se.krka.kahlua.vm.*;
import zombie.core.textures.Texture;
import zombie.ui.UIElement;

/** A real Kahlua frame on B42. Compare every draw against the Lua fallback
 *  for the same initial seed, including across channel and scale changes. */
public class TVSnowTest extends UIElement {
    final double[] pixels = new double[8 * 420];
    int written;

    @Override public void DrawTextureScaledCol(Texture t, double x, double y, double w, double h,
                                               double r, double g, double b, double a) {
        if (t != null) throw new AssertionError("a texture was bound");
        pixels[written++] = x;
        pixels[written++] = y;
        pixels[written++] = w;
        pixels[written++] = h;
        pixels[written++] = r;
        pixels[written++] = g;
        pixels[written++] = b;
        pixels[written++] = a;
    }

    static class TestVM {
        final TVSnowTest ui = new TVSnowTest();
        final J2SEPlatform platform = new J2SEPlatform();
        final KahluaTable env = platform.newEnvironment();
        final KahluaThread thread = new KahluaThread(platform, env);
        final LuaClosure frame;
        TestVM(Path root, boolean fast) throws Exception {
            thread.debugOwnerThread = Thread.currentThread();
            KahluaConverterManager mgr = new KahluaConverterManager();
            zombie.Lua.KahluaNumberConverter.install(mgr);
            var expose = new LuaJavaClassExposer(mgr, platform, env);
            if (fast) {
                expose.exposeGlobalClassFunction(env, KnoxTVSnow.class, KnoxTVSnow.class.getDeclaredMethod(
                    "knoxTVSnow", UIElement.class, double.class, double.class, double.class, double.class,
                    double.class, double.class, double.class, double.class), "knoxTVSnow");
            }
            env.rawset("ui", ui);
            env.rawset("dot", (JavaFunction) (f, n) -> {
                if (fast) throw new AssertionError("Java path not used");
                ui.DrawTextureScaledCol(null, (double)f.get(1), (double)f.get(2), (double)f.get(3), (double)f.get(4),
                    (double)f.get(6), (double)f.get(7), (double)f.get(8), (double)f.get(5));
                return 0;
            });
            run(LuaCompiler.loadstring("""
                require = function() end
                clock = 1798625709384
                function getTimestampMs() return clock end
                KnoxTheme = {}
                ISPanel = {derive = function() return {} end}
                KnoxWindowDrag = {install = function() end}
                Events = setmetatable({}, {__index = function() return {Add = function() end} end})
                """, "stubs", env));
            run(LuaCompiler.loadstring(Files.readString(root.resolve("42/media/lua/client/Knox/KnoxTVWindow.lua")),
                    "KnoxTVWindow.lua", env));
            run(LuaCompiler.loadstring("win={javaObject=ui,drawRect=dot}", "window", env));
            frame = LuaCompiler.loadstring("""
                local cell, count, alpha, width, height = ...
                KnoxTheme.cell = cell
                KnoxTVWindow.drawSnow(win, 12, 27, width, height, count, alpha)
                """, "frame", env);
        }
        void run(LuaClosure func, Object... args) {
            Object[] result = thread.pcall(func, args);
            if (!Boolean.TRUE.equals(result[0])) {
                throw new AssertionError(Arrays.toString(result),
                    result.length > 3 && result[3] instanceof Throwable err ? err : null);
            }
        }
        void draw(int cell, int count) {
            ui.written = 0;
            run(frame, (double)cell, (double)count, count == 260 ? .30 : .55, (double)cell * 7, (double)cell * 5);
            if (ui.written != 8 * count) throw new AssertionError("wrong number of dots " + ui.written);
        }
    }

    public static void main(String[] args) throws Exception {
        Path root = Path.of(args[0]);
        TestVM slow = new TestVM(root, false);
        TestVM fast = new TestVM(root, true);
        int draws = 0;
        int[] sizes = {36, 48, 64, 72, 96, 120};
        for (int j = 0; j < 128; ++j) {
            int cell = sizes[j % sizes.length];
            int count = j % 2 == 0 ? 260 : 420;
            slow.draw(cell, count);
            fast.draw(cell, count);
            int k = Arrays.mismatch(slow.ui.pixels, fast.ui.pixels);
            if (k >= 0) throw new AssertionError("frame " + j + ", component " + k + ": " +
                    slow.ui.pixels[k] + " != " + fast.ui.pixels[k]);
            draws += count;
        }
        System.out.println("TV: " + draws + " identical rectangles, all passed");
        if (args.length > 1) {
            var bean = (com.sun.management.ThreadMXBean)java.lang.management.ManagementFactory.getThreadMXBean();
            for (TestVM vm : new TestVM[] {slow,fast}) {
                int n = 400;
                for (int i = 0; i < n; ++i) vm.draw(48,260);
                for (int j = 0; j < 7; ++j) {
                    long alloc = bean.getCurrentThreadAllocatedBytes();
                    long start = System.nanoTime();
                    for (int i = 0; i < n; ++i) vm.draw(48,260);
                    long delta = System.nanoTime() - start;
                    long bytes = bean.getCurrentThreadAllocatedBytes() - alloc;
                    System.out.printf("%s %.3f us, %d bytes/frame%n",
                        vm == fast ? "Java" : "Lua", delta / n / 1000., bytes / n);
                }
            }
        }
    }
}
