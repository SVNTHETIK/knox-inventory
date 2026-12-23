package knox.java;

/** One controller on the bar wall. Indices count working bulbs along the cord. */
final class GarlandProgram {
    private static volatile int selected;

    static void select(Object value) {
        if (value instanceof Number n) {
            int mode = n.intValue();
            selected = mode >= 5 && mode <= 10 ? mode : 0;
        }
    }

    static int mode() { int id = selected; return id >= 5 && id <= 10 ? id : 0; }

    static float gain(int mode, float time, int bulb) {
        // Keep the method signature for live class replacement.
        return 1f;
    }
}
