package knox.java;

import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.core.textures.Texture;
import zombie.ui.UIElement;

/** Author, 2026-12-30. Same speedometer as KnoxDashboard.speedArc. Keep the
 *  four corners of each short bar in doubles instead of boxing every step. */
public final class KnoxSpeedArc {
    private KnoxSpeedArc() {}

    @LuaMethod(name = "knoxSpeedArc", global = true)
    public static void knoxSpeedArc(UIElement ui, Texture texture, double cx, double cy, double radius,
                                     double start, double sweep, double thickness,
                                     double red, double green, double blue, double alpha) {
        if (ui == null || texture == null || !(sweep > 0 && sweep <= 360) || !(alpha > .003)) return;
        int n = (int) Math.ceil(sweep / 4);
        double ax = ui.getAbsoluteX(), ay = ui.getAbsoluteY();
        double h = (thickness + 1) / 2;
        double px = 0, py = 0;
        for (int i = 0; i <= n; ++i) {
            double angle = Math.toRadians(start - sweep * i / n);
            double x = cx + radius * Math.cos(angle), y = cy - radius * Math.sin(angle);
            if (i > 0) {
                double dx = x - px, dy = y - py, length = Math.sqrt(dx * dx + dy * dy);
                if (length >= .01) {
                    double nx = -dy / length * h, ny = dx / length * h;
                    ui.DrawTexture(texture, ax + (px + nx), ay + (py + ny), ax + (x + nx), ay + (y + ny),
                            ax + (x - nx), ay + (y - ny), ax + (px - nx), ay + (py - ny), red, green, blue, alpha);
                }
            }
            px = x;
            py = y;
        }
    }
}
