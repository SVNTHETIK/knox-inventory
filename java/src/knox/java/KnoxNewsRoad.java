package knox.java;

import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import zombie.core.textures.Texture;
import zombie.ui.UIElement;

/** Night road in the news, author's audit, 30 Dec 2026. Lua supplies the
 *  Catmull-Rom points, picture placement, game clock and live embers. Draw
 *  the same route, also through the reader's three-pixel fade strips.
 *  One scratch buffer belongs to the Lua road. Never hold the UI object. */
public final class KnoxNewsRoad {
    private static final int SAND = 0xd4c38a, GOLD = 0xe0b65e, DARK = 0x121414, WALKER = 0xffecbe;
    private static final int ROW = 16;
    private double width, height, scale, frame = -1;
    private double[] px, py, len, dash = new double[0], sparks = new double[0];
    private int[] stops;
    private int dashSize, sparkSize, picCount;
    private double total, walk, head, tail, wx, wy, th, q;
    private final Texture[] pictures = new Texture[8];
    private final double[] pics = new double[pictures.length * 8];

    private KnoxNewsRoad() {}

    @LuaMethod(name = "knoxNewsRoad", global = true)
    public static boolean knoxNewsRoad(UIElement ui, KahluaTable road, Texture bar,
            double x, double y, double w, double h, double s, double ax, double ay,
            boolean all, double ya, double yb, double alpha) {
        if (ui == null || road == null || !(s > 0) || !(w > 0) || !(h > 0)) return false;
        KnoxNewsRoad r;
        try {
            if (road.rawget("javaRoad") instanceof KnoxNewsRoad saved) r = saved;
            else {
                if (!all) return false;
                r = new KnoxNewsRoad();
                road.rawset("javaRoad", r);
            }
            double number = (Double) road.rawget("frame");
            if (all) {
                r.frame = -1;
                if (!r.prepare(road, w, h, s)) return false;
                r.frame = number;
            } else if (number != r.frame || s != r.scale || yb < ya) return false;
        } catch (RuntimeException | LinkageError incompatibleData) {
            // Nothing drawn yet. An older DEV table may use another layout.
            road.rawset("javaRoad", null);
            return false;
        }
        if (!all) r.slices(ui, x, x + w, ya, yb, ax, ay, alpha);
        r.route(ui, bar, x, y, w, h, ax, ay, all, ya, yb, alpha);
        return true;
    }

    private static double[] points(KahluaTable road, String key) {
        KahluaTable t = (KahluaTable) road.rawget(key);
        int n = t.len();
        if (n < 2 || n > 4096) throw new IllegalArgumentException(key);
        double[] a = new double[n];
        for (int i = 0; i < n; ++i) a[i] = (Double) t.rawget(i + 1);
        return a;
    }

    private boolean prepare(KahluaTable road, double w, double h, double s) {
        if (w != width || h != height) {
            px = points(road, "px");
            py = points(road, "py");
            len = points(road, "len");
            if (px.length != len.length || py.length != len.length) return false;
            KahluaTable stopAt = (KahluaTable) road.rawget("stopAt");
            int n = stopAt.len();
            if (n > px.length) return false;
            stops = new int[n];
            for (int i = 0; i < n; ++i) {
                stops[i] = ((Double) stopAt.rawget(i + 1)).intValue() - 1;
                if (stops[i] < 0 || stops[i] >= px.length) return false;
            }
            total = len[len.length - 1];
            width = w;
            height = h;
        }
        scale = s;
        th = Math.max(2, Math.floor(2 * s + 0.5));
        q = Math.floor(5 * s + 0.5);
        walk = (Double) road.rawget("walk");
        head = Math.min(walk, total);
        tail = Math.max(0, head - 260 * s);
        double time = (Double) road.rawget("t");
        if (!Double.isFinite(time) || !Double.isFinite(walk) || !(total > 0) || !(total / s < 200000)) return false;
        dashes(time);

        KahluaTable embers = (KahluaTable) road.rawget("embers");
        int count = embers.len();
        if (count > 2048) return false;
        sparkSize = count * 7;
        if (sparks.length < sparkSize) sparks = new double[sparkSize];
        for (int i = 0; i < count; ++i) {
            KahluaTable e = (KahluaTable) embers.rawget(i + 1);
            double life = (Double) e.rawget("life");
            double fade = Math.min(1, life * 2) * (1 - life / (Double) e.rawget("max"));
            double tw = 0.6 + 0.4 * Math.sin(time * 9 + (Double) e.rawget("ph"));
            KahluaTable c = (KahluaTable) e.rawget("c");
            int j = i * 7;
            sparks[j] = (Double) e.rawget("x");
            sparks[j + 1] = (Double) e.rawget("y");
            sparks[j + 2] = Math.max(2, Math.floor((Double) e.rawget("s") * s + 0.5));
            sparks[j + 3] = 0.75 * fade * tw;
            sparks[j + 4] = (Double) c.rawget("r");
            sparks[j + 5] = (Double) c.rawget("g");
            sparks[j + 6] = (Double) c.rawget("b");
        }
        KahluaTable p = (KahluaTable) road.rawget("pics");
        int n = ((Double) road.rawget("picN")).intValue();
        if (n < 0 || n % 9 != 0 || n / 9 > pictures.length) return false;
        int previous = picCount;
        picCount = n / 9;
        for (int i = picCount; i < previous; ++i) pictures[i] = null;
        for (int i = 0; i < picCount; ++i) {
            if (!(p.rawget(9 * i + 1) instanceof Texture image)) return false;
            pictures[i] = image;
            for (int j = 0; j < 8; ++j) pics[8 * i + j] = (Double) p.rawget(9 * i + 2 + j);
        }
        return true;
    }

    private double factor(int i, int j, double d) {
        return Math.max(0, Math.min(1, (d - len[i]) / Math.max(0.0001, len[j] - len[i])));
    }

    private void dashes(double t) {
        double on = 6 * scale, period = 14 * scale, phase = t * 6 * scale;
        int capacity = ((int) Math.ceil(total / period) + 2) * 4;
        if (dash.length < capacity) dash = new double[capacity];
        int i = 0, last = len.length - 1, n = 0;
        for (double d = -(phase - Math.floor(phase / period) * period); d < total; d += period) {
            double a = Math.max(d, 0), b = Math.min(d + on, total);
            if (b <= a) continue;
            while (i < last && len[i + 1] < a) ++i;
            int j = Math.min(last, i + 1);
            double f = factor(i, j, a);
            dash[n++] = px[i] + (px[j] - px[i]) * f;
            dash[n++] = py[i] + (py[j] - py[i]) * f;
            while (i < last && len[i + 1] < b) ++i;
            j = Math.min(last, i + 1);
            f = factor(i, j, b);
            dash[n++] = px[i] + (px[j] - px[i]) * f;
            dash[n++] = py[i] + (py[j] - py[i]) * f;
        }
        dashSize = n;
        i = 0;
        while (i < last && len[i + 1] < head) ++i;
        int j = Math.min(last, i + 1);
        double f = factor(i, j, head);
        wx = px[i] + (px[j] - px[i]) * f;
        wy = py[i] + (py[j] - py[i]) * f;
    }

    private void slices(UIElement ui, double xa, double xb, double ya, double yb,
            double ax, double ay, double alpha) {
        for (int i = 0; i < picCount; ++i) {
            int k = i * 8;
            double x = Math.floor(ax + pics[k]) - ax, y = Math.floor(ay + pics[k + 1]) - ay;
            double w = Math.floor(pics[k + 2]), h = Math.floor(pics[k + 3]);
            double a = Math.max(x, xa), b = Math.max(y, ya);
            double dw = Math.min(x + w, xb) - a, dh = Math.min(y + h, yb) - b;
            if (dw <= 0 || dh <= 0) continue;
            Texture t = pictures[i];
            double tw = t.getWidth(), th = t.getHeight();
            ui.DrawSubTextureRGBA(t, (a - x) / w * tw, (b - y) / h * th, dw / w * tw, dh / h * th,
                a, b, dw, dh, pics[k + 5], pics[k + 6], pics[k + 7], pics[k + 4] * alpha);
        }
    }

    private static void rect(UIElement ui, double x, double y, double w, double h, int color, double alpha) {
        ui.DrawTextureScaledCol(null, x, y, w, h, (color >> 16) / 255., (color >> 8 & 255) / 255.,
            (color & 255) / 255., alpha);
    }

    private void bar(UIElement ui, Texture texture, double ax, double ay, double x0,
            double y0, double x1, double y1, int color, double alpha) {
        double dx = x1 - x0, dy = y1 - y0, l = Math.sqrt(dx * dx + dy * dy);
        if (texture == null || l < 0.01 || alpha <= 0.003) return;
        double h = (th + 1) / 2, nx = -dy / l * h, ny = dx / l * h;
        double ex = dx / l * th * 0.4, ey = dy / l * th * 0.4;
        ui.DrawTexture(texture, ax + x0 - ex + nx, ay + y0 - ey + ny, ax + x1 + ex + nx, ay + y1 + ey + ny,
            ax + x1 + ex - nx, ay + y1 + ey - ny, ax + x0 - ex - nx, ay + y0 - ey - ny,
            (color >> 16) / 255., (color >> 8 & 255) / 255., (color & 255) / 255., alpha);
    }

    private void stop(UIElement ui, int i, double sx, double sy, double am) {
        double lit = walk >= len[i] && walk < total + 400 * scale
            ? Math.max(0, 1 - (walk - len[i]) / (70 * scale) / 5) : 0;
        rect(ui, sx - q, sy - q, q * 2, q * 2, DARK, am);
        double b = q - 1, a = (0.25 + 0.6 * lit) * am;
        rect(ui, sx - b, sy - b, b * 2, 2, GOLD, a);
        rect(ui, sx - b, sy + b - 2, b * 2, 2, GOLD, a);
        rect(ui, sx - b, sy - b + 2, 2, b * 2 - 4, GOLD, a);
        rect(ui, sx + b - 2, sy - b + 2, 2, b * 2 - 4, GOLD, a);
        if (lit <= 0) return;
        double m = Math.floor(2 * scale + 0.5), r = (6 + 10 * (1 - lit)) * scale;
        rect(ui, sx - m, sy - m, m * 2, m * 2, GOLD, 0.5 * lit * am);
        double x = Math.floor(sx - r + 0.5), y = Math.floor(sy - r + 0.5);
        double side = Math.floor(r * 2 + 0.5);
        a = 0.25 * lit * am;
        rect(ui, x, y, 1, side, GOLD, a);
        rect(ui, x + 1, y, side - 2, 1, GOLD, a);
        rect(ui, x + side - 1, y, 1, side, GOLD, a);
        rect(ui, x + 1, y + side - 1, side - 2, 1, GOLD, a);
    }

    // Preserve the Lua bucket order, including a strip crossing a row boundary.
    // The small native arrays need no table of buckets or per-strip stamps.
    private static boolean firstRow(double start, int row, int first) {
        return row == first ? start < (row + 1) * ROW : start >= row * ROW && start < (row + 1) * ROW;
    }

    private void route(UIElement ui, Texture texture, double x, double y, double w, double h, double ax,
            double ay, boolean all, double ya, double yb, double am) {
        int first = all ? 0 : Math.max(-2, (int) Math.floor((ya - y) / ROW));
        int last = all ? 0 : Math.min((int) Math.floor((h + 32) / ROW), (int) Math.floor((yb - y) / ROW));
        for (int row = first; row <= last; ++row) {
            for (int i = 0; i < dashSize; i += 4) {
                double y1 = y + dash[i + 1], y2 = y + dash[i + 3];
                if (!all && (Math.max(y1, y2) < ya - th || Math.min(y1, y2) > yb + th
                        || !firstRow(Math.min(dash[i + 1], dash[i + 3]) - th - 1, row, first))) continue;
                bar(ui, texture, ax, ay, x + dash[i], y1, x + dash[i + 2], y2, SAND, 0.24 * am);
            }
        }
        for (int row = first; row <= last; ++row) {
            for (int i = 1; i < len.length; ++i) {
                if (len[i] < tail || len[i - 1] > head) continue;
                double y1 = y + py[i - 1], y2 = y + py[i];
                if (!all && (Math.max(y1, y2) < ya - th || Math.min(y1, y2) > yb + th
                        || !firstRow(Math.min(py[i - 1], py[i]) - th - 1, row, first))) continue;
                double a = (len[i] - tail) / (head - tail + 1);
                bar(ui, texture, ax, ay, x + px[i - 1], y1, x + px[i], y2, GOLD, 0.85 * a * a * am);
            }
        }
        for (int row = first; row <= last; ++row) {
            for (int i : stops) {
                double sy = Math.floor(y + py[i] + 0.5);
                if (all || (sy + q * 3 >= ya && sy - q * 3 <= yb && firstRow(py[i] - q * 3 - 2, row, first)))
                    stop(ui, i, Math.floor(x + px[i] + 0.5), sy, am);
            }
        }
        if (walk <= total) {
            double sx = Math.floor(x + wx + 0.5), sy = Math.floor(y + wy + 0.5);
            if (all || (sy + 7 * scale >= ya && sy - 7 * scale <= yb)) {
                double o = Math.floor(7 * scale + 0.5), m = Math.max(2, Math.floor(2.5 * scale + 0.5));
                rect(ui, sx - o, sy - o, o * 2, o * 2, GOLD, 0.18 * am);
                rect(ui, sx - m, sy - m, m * 2, m * 2, WALKER, 0.95 * am);
            }
        }
        for (int row = first; row <= last; ++row) {
            for (int i = 0; i < sparkSize; i += 7) {
                double ey = y + sparks[i + 1];
                if (!all && (ey + 3 < ya || ey > yb || !firstRow(sparks[i + 1] - 2, row, first))) continue;
                double mid = Math.abs(sparks[i] - w / 2) < w * 0.3 ? 0.45 : 1;
                ui.DrawTextureScaledCol(null, Math.floor(x + sparks[i] + 0.5), Math.floor(ey + 0.5),
                    sparks[i + 2], sparks[i + 2], sparks[i + 4], sparks[i + 5], sparks[i + 6],
                    sparks[i + 3] * mid * am);
            }
        }
    }
}
