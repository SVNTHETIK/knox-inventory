package knox.java;

/** Matched to the author's approved walk, 15-16 Dec 2026. Units are metres
 * only until the drop is applied to both ends of the sight line. */
final class WinterLens {
    private static final double ZOOM = 1.6, IN = .46, OUT = .46, LOWER = .34;
    private boolean left, right;
    private float zoom, crouch;
    boolean low;

    void reset(boolean ctrl, boolean other) {
        left = ctrl;
        right = other;
        low = false;
        crouch = zoom = 0;
    }

    void input(boolean active, boolean leaving, boolean ctrl, boolean other) {
        if (leaving) low = false;
        else if (active && (ctrl && !left || other && !right)) low = !low;
        left = ctrl;
        right = other;
    }

    private static float slide(float t, boolean on, double dt, double seconds) {
        return (float) Math.max(0, Math.min(1, t + (on ? dt : -dt) / seconds));
    }

    private static float ease(float t) {
        return t * t * (3 - 2 * t);
    }

    void apply(float[] view, double dt, boolean close) {
        zoom = slide(zoom, close, dt, close ? IN : OUT);
        crouch = slide(crouch, low, dt, LOWER);
        float drop = .44f * KnoxBarWalk.U * ease(crouch);
        view[1] -= drop;
        view[4] -= drop;
        if (zoom > 0) view[9] = (float) Math.toDegrees(2 * Math.atan(
            Math.tan(Math.toRadians(view[9]) * .5) / (1 + (ZOOM - 1) * ease(zoom))));
    }
}
