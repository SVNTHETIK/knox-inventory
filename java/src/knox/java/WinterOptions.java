package knox.java;

import se.krka.kahlua.vm.KahluaTable;

/**
 * Immutable, shared by queued views until a real change in the panel. Keep
 * requested values even when the optional driver is absent (16 Dec 2026).
 */
final class WinterOptions {
    private static final int[] MASK = {0, 63, 16383, 8388607, 16777215, 33554431, 67108863};
    final int light, aa, factor, pace, blur, focus, watch;
    final int cloud, snow, wind, litter, powder, cover, wire;
    final boolean enabled, tuned, automatic, defaultFactor;

    private static int get(KahluaTable t, String key, int fallback, int top) {
        if (t == null) return fallback;
        Object raw = t.rawget(key);
        if (raw != null) {
            try {
                double n = raw instanceof Number num ? num.doubleValue() : Double.parseDouble(raw.toString());
                if (n >= 0 && n <= top && (int) n == n) return (int) n;
            } catch (NumberFormatException ignored) {}
        }
        return fallback;
    }

    WinterOptions(KahluaTable t) {
        enabled = get(t, "bar.enabled", 1, 1) != 0;
        aa = get(t, "bar.aa", 1, 6);
        defaultFactor = t == null || t.rawget("bar.fg") == null;
        factor = get(t, "bar.fg", 1, 6) >= 2 ? 2 : 1;
        watch = get(t, "bar.watch", 0, 2);
        // A retired test slider must not silently turn off the storm or light.
        if (t != null && !KnoxHot.started()) t = null;
        light = MASK[get(t, "bar.light", 6, 6)];
        pace = get(t, "bar.pace", 0, 2);
        tuned = get(t, "bar.draw", 1, 1) != 0;
        blur = get(t, "bar.blur", 2, 3);
        focus = get(t, "bar.focus", 2, 3);
        cloud = get(t, "bar.cloud", 48, 100);
        snow = get(t, "bar.snow", 60, 100);
        wind = get(t, "bar.wind", 63, 100);
        automatic = get(t, "bar.auto", 1, 1) != 0;
        litter = get(t, "bar.litter", 64, 100);
        powder = get(t, "bar.powder", 72, 100);
        cover = get(t, "bar.cover", 72, 100);
        wire = get(t, "bar.wire", 100, 200);
    }

    void apply(WinterOptions before, KnoxBarFrame frame, Neural pipe, boolean high, boolean changedQuality) {
        frame.lighting(light);
        frame.tuned = tuned;
        frame.fullVI = pace == 1;
        frame.ecoShafts = pace == 2;
        if (before == null || before.light != light || before.tuned != tuned || changedQuality) pipe.invalidate();
        if (before == null || before.aa != aa || changedQuality) pipe.requestAA(high ? aa : Neural.NONE);
        if (before == null || before.factor != factor || before.defaultFactor != defaultFactor || changedQuality)
            pipe.requestFG(high ? factor : 1);
        pipe.optics(blur, focus);
        BarDay day = frame.dayV;
        BarWind breeze = frame.windVI;
        day.cloud(cloud);
        day.string(wire);
        day.oil(0);
        if (before == null || before.snow != snow || before.wind != wind || before.automatic != automatic) {
            day.snow(snow);
            breeze.wind(wind);
            breeze.auto(automatic, day);
        }
        breeze.litter(litter);
        breeze.powder(powder);
        breeze.cover(cover);
    }
}
