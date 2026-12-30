package knox.java;

import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.ui.UIElement;

/** Author, 2026-12-30. An idle TV burns 780 Lua random samples per frame,
 *  a channel change 1260. Keep the same samples in exactly the same order. */
public final class KnoxTVSnow {
    private static final long MOD = 2147483647L;
    private KnoxTVSnow() {}

    @LuaMethod(name = "knoxTVSnow", global = true)
    public static double knoxTVSnow(UIElement ui, double x, double y, double rw, double rh,
                                    double size, double count, double alpha, double seed) {
        if (ui == null || !(count >= 0 && count <= 420) || !(seed >= 1 && seed < MOD)) return seed;
        long state = (long) seed;
        for (int i = 0; i < (int) count; ++i) {
            state = (state * 16807L) % MOD;
            double v = 0.35 + Math.floor((double) state / MOD * 60) / 100;
            state = (state * 16807L) % MOD;
            double px = x + Math.floor((double) state / MOD * rw);
            state = (state * 16807L) % MOD;
            double py = y + Math.floor((double) state / MOD * rh);
            ui.DrawTextureScaledCol(null, px, py, size, size, v, v, v, alpha);
        }
        return state;
    }
}
