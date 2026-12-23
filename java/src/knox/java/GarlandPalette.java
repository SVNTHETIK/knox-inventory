package knox.java;

/** Snapshot on the render thread so the glass, shadows and halos use the same
 * selection even if the player clicks during a draw. RGB in linear light. */
final class GarlandPalette {
    private static final float[][] SOLID = {
        {1f,.048f,.022f}, {1f,.386f,.045f}, {.052f,.88f,.174f},
        {.072f,.255f,1f}, {.56f,.103f,1f}, {.89f,.717f,.457f}
    };
    static int program;
    static float[] colour;
    static boolean animated;

    static boolean begin(int next) {
        boolean changed = next != program;
        program = next;
        colour = next >= 5 && next < 5 + SOLID.length ? SOLID[next-5] : null;
        animated = false;
        return changed;
    }
}
