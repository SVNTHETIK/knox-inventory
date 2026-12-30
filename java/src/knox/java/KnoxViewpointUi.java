package knox.java;

import java.lang.invoke.MethodHandle;
import java.lang.invoke.MethodHandles;
import java.lang.invoke.MethodType;

import zombie.ui.UIManager;

/**
 * Viewpoint can force the offscreen UI even with that option off in the game.
 * PZ Opt then decides whether to reuse the UI before OnPreUIDraw, and may
 * replay individual children and the separate drag layer. Tell it about the
 * next UI pass from the existing cursor hook while Tab is open. No change to
 * either mod's settings or the game's input events (author, 2026-12-30).
 */
final class KnoxViewpointUi {
    private static MethodHandle active;
    private static MethodHandle uiEvent;

    static {
        try {
            Class<?> ui = Class.forName("pzopt.UiRetained", false, ClassLoader.getSystemClassLoader());
            MethodHandles.Lookup lookup = MethodHandles.publicLookup();
            active = lookup.findStatic(ui, "active", MethodType.methodType(boolean.class));
            uiEvent = lookup.findStatic(ui, "uiEvent", MethodType.methodType(void.class));
        } catch (ReflectiveOperationException | LinkageError | SecurityException ignored) {
            // PZ Opt is optional, as is its retained UI.
        }
    }

    static void requestFrame() {
        if (uiEvent == null || !UIManager.useUiFbo) return;
        try {
            if ((boolean) active.invokeExact()) uiEvent.invokeExact();
        } catch (Throwable ignored) {
            uiEvent = null;   // never let a failed optional hook interrupt cursor handling
        }
    }
}
