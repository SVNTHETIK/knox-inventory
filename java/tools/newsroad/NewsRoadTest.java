import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;

import knox.java.KnoxNewsRoad;
import se.krka.kahlua.converter.KahluaConverterManager;
import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import se.krka.kahlua.vm.*;
import zombie.Lua.LuaManager;
import zombie.core.textures.Texture;
import zombie.ui.UIElement;

/** Actual B42 Kahlua, UIElement and Lua bridge. Replace the three draws
 *  with a trace and compare every argument, including clipping and order. */
public class NewsRoadTest extends UIElement {
    private final double[] trace = new double[128 * 1024];
    private int pos;
    private final Texture bar = texture(4, 20), topo = texture(1024, 512), glow = texture(431, 213);
    private final J2SEPlatform platform = new J2SEPlatform();
    private final KahluaTable env = platform.newEnvironment();
    private final KahluaThread thread = new KahluaThread(platform, env);
    private final LuaClosure draw;

    private static Texture texture(int width, int height) {
        Texture t = new Texture();
        t.setWidth(width);
        t.setHeight(height);
        return t;
    }

    private void save(int kind, Texture t, double a, double b, double c, double d,
                      double e, double f, double g, double h, double i, double j, double k, double l) {
        trace[pos++] = kind;
        trace[pos++] = t == bar ? 1 : t == topo ? 2 : t == glow ? 3 : 0;
        trace[pos++] = a; trace[pos++] = b; trace[pos++] = c; trace[pos++] = d;
        trace[pos++] = e; trace[pos++] = f; trace[pos++] = g; trace[pos++] = h;
        trace[pos++] = i; trace[pos++] = j; trace[pos++] = k; trace[pos++] = l;
    }

    @Override public void DrawTextureScaledCol(Texture t, double x, double y, double w, double h,
                                               double r, double g, double b, double a) {
        save(1, t, x, y, w, h, r, g, b, a, 0, 0, 0, 0);
    }
    @Override public void DrawTexture(Texture t, double x, double y, double w, double h,
            double u, double v, double m, double n, double r, double g, double b, double a) {
        save(2, t, x, y, w, h, u, v, m, n, r, g, b, a);
    }
    @Override public void DrawSubTextureRGBA(Texture t, double x, double y, double w, double h,
            double u, double v, double m, double n, double r, double g, double b, double a) {
        save(3, t, x, y, w, h, u, v, m, n, r, g, b, a);
    }

    NewsRoadTest(Path root, boolean fast) throws Exception {
        thread.debugOwnerThread = Thread.currentThread();
        var manager = new KahluaConverterManager();
        zombie.Lua.KahluaNumberConverter.install(manager);
        var expose = new LuaManager.Exposer(manager, platform, env);
        for (Class<?> type : new Class<?>[] {UIElement.class, NewsRoadTest.class, Texture.class}) {
            expose.typeMap.put(type.getSimpleName(), type);
            expose.setExposed(type);
            expose.exposeLikeJava(type, env);
        }
        if (fast) {
            var method = Arrays.stream(KnoxNewsRoad.class.getMethods()).filter(m -> m.getName().equals("knoxNewsRoad"))
                .findFirst().orElseThrow();
            expose.exposeGlobalClassFunction(env, KnoxNewsRoad.class, method, "nativeRoad");
        }
        env.rawset("panel", this);
        env.rawset("bar", bar);
        env.rawset("topo", topo);
        env.rawset("glow", glow);
        run(LuaCompiler.loadstring("""
            if nativeRoad then
                function knoxNewsRoad(...)
                    assert(nativeRoad(...), "unexpected fallback")
                    return true
                end
            end
            require = function() end
            clock = 1798625709384
            local seed = 7
            function getTimestampMs() return clock end
            function ZombRandFloat(a,b)
                seed = seed * 16807 % 2147483647
                return a + (b-a) * seed / 2147483647
            end
            KnoxTheme = {}
            function KnoxTheme.mod(a,b) return a - math.floor(a/b) * b end
            function KnoxTheme.readyTex(path)
                if string.find(path,"bar.png",1,true) then if ready > 0 then return bar end return end
                if string.find(path,"glow.png",1,true) then if ready > 1 then return glow end return end
                if ready > 2 then return topo end
            end
            ui = {javaObject=panel, getAbsoluteX=function() return 13.75 end, getAbsoluteY=function() return -38.25 end}
            function ui:drawTextureScaled(t,x,y,w,h,a,r,g,b)
                panel:DrawTextureScaledColor(t,x,y,w,h,r,g,b,a)
            end
            function ui:drawRect(x,y,w,h,a,r,g,b)
                panel:DrawTextureScaledColor(nil,x,y,w,h,r,g,b,a)
            end
            function ui:drawRectBorder(x,y,w,h,a,r,g,b)
                self:drawRect(x,y,1,h,a,r,g,b)
                self:drawRect(x+1,y,w-2,1,a,r,g,b)
                self:drawRect(x+w-1,y,1,h,a,r,g,b)
                self:drawRect(x+1,y+h-1,w-2,1,a,r,g,b)
            end
            """, "stubs", env));
        run(LuaCompiler.loadstring(Files.readString(root.resolve("42/media/lua/client/Knox/KnoxNewsBack.lua")),
                "KnoxNewsBack.lua", env));
        draw = LuaCompiler.loadstring("""
            local cell, w, h, ms, textures, strips = ...
            KnoxTheme.cell, clock, ready = cell, clock+ms, textures
            local x, y = 41.5, 120.375
            KnoxNewsBack.draw(ui, "road", x+2,y+2,w-4,h-4)
            for i=1,strips do
                local sy = y+2+KnoxTheme.mod(i * 47 + clock, h-6)
                KnoxNewsBack.drawStrip(ui, "road", x,y,w,h,nil,0,sy,3,.77-i/130)
            end
            """, "frame", env);
    }

    private void run(LuaClosure func, Object... args) {
        Object[] result = thread.pcall(func, args);
        if (!Boolean.TRUE.equals(result[0])) throw new AssertionError(Arrays.toString(result),
            result[result.length - 1] instanceof Throwable t ? t : null);
    }

    private void frame(double cell, double w, double h, double ms, double ready, double strips) {
        pos = 0;
        run(draw, cell, w, h, ms, ready, strips);
    }

    public static void main(String[] args) throws Exception {
        Path root = Path.of(args[0]);
        NewsRoadTest slow = new NewsRoadTest(root, false);
        NewsRoadTest fast = new NewsRoadTest(root, true);
        int draws = 0;
        for (int i = 0; i < 256; ++i) {
            for (var vm : new NewsRoadTest[] {slow, fast}) {
                if (i < 16) vm.frame(48, 1100, 860, i == 7 ? -3600000 : 16, i % 4, 40);
                else if (i < 196) vm.frame(96, 266, 218, 50, 3, 5);
                else if (i < 236) vm.frame(35, 824, 604, 42, 3, 30);
                else vm.frame(71, 1786, 1253, 17, 3, 55);
            }
            int j = Arrays.mismatch(slow.trace, 0, slow.pos, fast.trace, 0, fast.pos);
            if (j >= 0 || slow.pos == 0) throw new AssertionError("frame " + i + " draws " + slow.pos / 14
                + "/" + fast.pos / 14 + " mismatch at draw " + j / 14 + " arg " + j % 14
                + " " + slow.trace[j] + " != " + fast.trace[j]);
            draws += slow.pos / 14;
        }
        System.out.println("road: 256 pass, 0 fail, " + draws + " identical draws");
        if (args.length > 1) {
            fast.env.rawset("knoxNewsRoad", fast.env.rawget("nativeRoad"));
            var bean = (com.sun.management.ThreadMXBean)java.lang.management.ManagementFactory.getThreadMXBean();
            int n = 120;
            for (var vm : new NewsRoadTest[] {slow, fast}) {
                for (int i = 0; i < n; ++i) vm.frame(48, 1100, 860, 16, 3, 40);
                for (int j = 0; j < 5; ++j) {
                    long bytes = bean.getCurrentThreadAllocatedBytes();
                    long start = System.nanoTime();
                    for (int i = 0; i < n; ++i) vm.frame(48, 1100, 860, 16, 3, 40);
                    long elapsed = System.nanoTime() - start;
                    bytes = bean.getCurrentThreadAllocatedBytes() - bytes;
                    System.out.printf("%s %.3f us, %d bytes/frame%n",
                        vm == fast ? "Java" : "Lua", elapsed / n / 1000., bytes / n);
                }
            }
        }
    }
}
