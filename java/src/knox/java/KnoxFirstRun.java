package knox.java;

import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.core.SpriteRenderer;
import zombie.core.textures.Texture;

/**
 * The first run window's end (KnoxFirstRun.lua; the author 2026-11-17: "крутая анимация логотипа", its mockup
 * .claude/mockups/first_run): the logo's X is painted in two strokes of a brush. A stroke is the X's picture seen
 * through the band the brush has covered so far - from just behind its start to its ragged front, where the bristles
 * end each at its own length, the middle ahead and the edges behind, trembling a little (the author: the straight cut
 * of the first try was "грубый срез"). The game's UI clips only by rectangles, so the band is drawn as a strip of
 * quads across the brush, each showing its own part of the picture (the game's SpriteRenderer draws a texture's part
 * onto any four corners). The mockup's canvas code, 1:1: its `front` and `pass`.
 */
public class KnoxFirstRun {

    private static final int BRISTLES = 90;      // points along the front
    private static final double HALF = 40;       // the brush's half width (the logo's pixels)
    private static final double BACK = 40;       // the band starts this far behind the stroke's start
    private static final double[] FRONT = new double[BRISTLES + 1];

    /** The mockup's hash: a bristle's own number, 0..1. */
    private static double hash(double seed, int j) {
        double r = Math.sin(seed * 12.9898 + j * 78.233) * 43758.5453;
        return r - Math.floor(r);
    }

    /**
     * One pass of a stroke from (ax, ay) to (bx, by) (the logo picture's pixels): the X's texture `tex` - covering the
     * logo's rectangle rx, ry, rw, rh - seen through the band up to `head` along the stroke (+ `extra`), its bristles
     * running on as far as `rough`; `seed` the stroke's own, `t` the clock (the tremble). The logo's pixel (0, 0) is at
     * the screen's ox, oy, `s` screen pixels to one of its own. Tinted r, g, b at alpha a.
     */
    @LuaMethod(name = "knoxBrushPass", global = true)
    public static void knoxBrushPass(Texture tex, double ox, double oy, double s, double ax, double ay, double bx, double by,
            double head, double extra, double rough, double seed, double t, double rx, double ry, double rw, double rh,
            double r, double g, double b, double a) {
        if (tex == null || a <= 0.003 || rw <= 0 || rh <= 0) return;
        double len = Math.hypot(bx - ax, by - ay);
        if (len <= 0) return;
        double dx = (bx - ax) / len, dy = (by - ay) / len, nx = -dy, ny = dx;
        for (int j = 0; j <= BRISTLES; j++) {
            double across = -HALF + 2 * HALF * j / BRISTLES, n = hash(seed, j), m = hash(seed, j + 500);
            double bend = Math.sin(j * 0.21 + seed * 3) * 5 + Math.sin(j * 0.07 + seed) * 7 + Math.sin(t * 7 + j * 0.3) * 1.5;
            double bristle = n > 0.82 ? (n - 0.82) / 0.18 * rough : n * 4;
            // (never behind the band's back: a quad turned inside out)
            FRONT[j] = Math.max(-BACK, head + extra + bend + bristle - Math.pow(Math.abs(across) / HALF, 2.5) * 26 - m * 3);
        }
        float u0 = tex.getXStart(), v0 = tex.getYStart(), du = tex.getXEnd() - u0, dv = tex.getYEnd() - v0;
        float fr = (float) r, fg = (float) g, fb = (float) b, fa = (float) a;
        for (int j = 0; j < BRISTLES; j++) {
            double s0 = -HALF + 2 * HALF * j / BRISTLES, s1 = -HALF + 2 * HALF * (j + 1) / BRISTLES;
            // (the band's sides a little wider than the brush, as the mockup's polygon)
            double b0 = j == 0 ? -HALF - 4 : s0, b1 = j + 1 == BRISTLES ? HALF + 4 : s1;
            double x1 = ax + dx * -BACK + nx * b0, y1 = ay + dy * -BACK + ny * b0;
            double x2 = ax + dx * FRONT[j] + nx * s0, y2 = ay + dy * FRONT[j] + ny * s0;
            double x3 = ax + dx * FRONT[j + 1] + nx * s1, y3 = ay + dy * FRONT[j + 1] + ny * s1;
            double x4 = ax + dx * -BACK + nx * b1, y4 = ay + dy * -BACK + ny * b1;
            SpriteRenderer.instance.render(tex,
                ox + x1 * s, oy + y1 * s, ox + x2 * s, oy + y2 * s, ox + x3 * s, oy + y3 * s, ox + x4 * s, oy + y4 * s,
                u0 + (x1 - rx) / rw * du, v0 + (y1 - ry) / rh * dv, u0 + (x2 - rx) / rw * du, v0 + (y2 - ry) / rh * dv,
                u0 + (x3 - rx) / rw * du, v0 + (y3 - ry) / rh * dv, u0 + (x4 - rx) / rw * du, v0 + (y4 - ry) / rh * dv,
                fr, fg, fb, fa);
        }
    }
}
