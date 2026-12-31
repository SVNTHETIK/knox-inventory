package knox.java;

import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.core.Core;
import zombie.core.SpriteRenderer;
import zombie.core.sprite.SpriteRenderState;
import zombie.core.textures.TextureDraw;
import zombie.ui.UIManager;

/**
 * World-space inspection (author, 2026-12-31). The original Lua painter
 * supplies the pixels. No changes to the Viewpoint jar or its input hooks.
 */
public final class KnoxWorldPanel {
    private static KnoxWorldAnchor anchor;
    private static KnoxWorldSurface surface;
    private static final Pass[] passes = new Pass[SpriteRenderer.NUM_RENDER_STATES];
    private static Pass pending;
    private static volatile long retryAfter;

    // Only the live painter between begin/end may switch glyph sources.
    static int pixelDensity() {
        return pending == null ? 1 : pending.density;
    }

    private static boolean paused() {
        long until = retryAfter;
        return until != 0 && System.nanoTime() - until < 0;
    }

    static void fallback(Throwable t) {
        if (!paused()) System.out.println("[Knox] Viewpoint inspection on screen for 5s: " + t);
        retryAfter = System.nanoTime() + 5_000_000_000L;
    }

    // OnPostRender precedes StartFrameUI. A skipped UI frame would also
    // skip queuing the 3D plane. Only request frames while inspecting.
    @LuaMethod(name = "knoxVpSurfaceFrame", global = true)
    public static void knoxVpSurfaceFrame() {
        if (paused() || !UIManager.useUiFbo) return;
        KnoxViewpointUi.requestFrame();
        Core core = Core.getInstance();
        core.uiRenderAccumulator = Math.max(core.uiRenderAccumulator, 30f / Math.max(1, core.getOptionUIRenderFPS()));
    }

    @LuaMethod(name = "knoxVpSurfaceBegin", global = true)
    public static boolean knoxVpSurfaceBegin(boolean fresh, boolean freeze, double x, double y,
                                             double width, double height, double scale) {
        if (paused() || pending != null || width < 1 || height < 1 || scale <= 0) return false;
        try {
            if (anchor == null) anchor = new KnoxWorldAnchor();
            if (!anchor.update(fresh, freeze)) return false;
            if (surface == null) surface = new KnoxWorldSurface();
            SpriteRenderState state = SpriteRenderer.instance.getPopulatingState();
            Pass p = passes[state.index];
            if (p == null) passes[state.index] = p = new Pass();
            p.sw = Core.width;
            p.sh = Core.height;
            p.x = anchor.x;
            p.y = anchor.y;
            p.z = anchor.z;
            p.window = anchor.window;
            // Room for the vignette and both rows even while folded. One
            // fixed target per UI size, no reallocations on the opening tween.
            p.w = ((int) Math.ceil(width * 1.55) + 63) & ~63;
            p.h = ((int) Math.ceil(height) + 63) & ~63;
            p.left = (int) Math.floor(x - p.w * .5);
            p.bottom = (int) Math.floor(p.sh - y - p.h + width * .27);
            p.pivotX = (float) (x - p.left);
            p.pivotY = (float) (p.sh - y - p.bottom);
            p.metres = (float) (.70 * scale / width);
            p.density = surface.density(p);
            p.complete = false;
            state.getActiveState().drawGeneric(p.begin);
            pending = p;
            return true;
        } catch (Throwable t) {
            fallback(t);
            return false;
        }
    }

    @LuaMethod(name = "knoxVpSurfaceEnd", global = true)
    public static void knoxVpSurfaceEnd(boolean ok) {
        Pass p = pending;
        pending = null;
        if (p == null || !ok) return;
        try {
            // PZ draws the offscreen UI BEFORE the world. Queue the composite
            // on the main list after the world, so even between-tick frames
            // project with their own eye. With direct UI these
            // commands simply follow each other in the same list.
            SpriteRenderState state = SpriteRenderer.instance.getPopulatingState();
            state.getActiveState().drawGeneric(p.end);
            // B42.23: SpriteRenderState.CheckSpriteSlots follows stateUi.active
            // even for a direct call on the main list. Reserve and write the
            // SAME slot, then return to the UI list (author, 2026-12-31).
            boolean ui = state.stateUi.active;
            try {
                state.stateUi.active = false;
                state.drawGeneric(p);
            } finally {
                state.stateUi.active = ui;
            }
            p.complete = true;
        } catch (Throwable t) {
            fallback(t);
        }
    }

    // A snapshot per buffered frame. No references to mutable targets or
    // Lua objects reach the rendering thread.
    static final class Pass extends TextureDraw.GenericDrawer {
        final Capture begin = new Capture(this, true), end = new Capture(this, false);
        int sw, sh, w, h, left, bottom, density;
        float x, y, z, metres, pivotX, pivotY;
        boolean complete, window;

        @Override public void render() {
            if (!complete || paused()) return;
            try {
                surface.present(this);
            } catch (Throwable t) {
                fallback(t);
            }
        }
    }

    private static final class Capture extends TextureDraw.GenericDrawer {
        final Pass pass;
        final boolean first;
        Capture(Pass p, boolean first) { pass = p; this.first = first; }

        @Override public void render() {
            if (!pass.complete) return;
            try {
                if (!first) surface.end(pass);
                else if (!paused()) surface.begin(pass);
            } catch (Throwable t) {
                fallback(t);
            }
        }
    }
}
