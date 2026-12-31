package knox.java;

import me.zed_0xff.zombie_buddy.Patch;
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
    private static volatile boolean overlaySeen;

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
            // PZ draws the offscreen UI BEFORE the world. Viewpoint refuses
            // between-tick frames if our drawer appears on the world list.
            // Use its own overlay for the composite (author, 2026-12-31).
            SpriteRenderState state = SpriteRenderer.instance.getPopulatingState();
            state.getActiveState().drawGeneric(p.end);
            boolean ui = state.stateUi.active;
            p.overlay = ui && overlaySeen;
            if (p.overlay) {
                p.complete = true;
                return;
            }
            // Direct UI (no between-tick frames), or older Viewpoint without
            // the overlay hook. Keep the original order in these cases.
            // B42.23: SpriteRenderState.CheckSpriteSlots follows stateUi.active
            // even for a direct call on the main list. Reserve and write the
            // SAME slot, then return to the UI list (author, 2026-12-31).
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

    // Render thread only. UiBetween can populate another UI list with the
    // same index while the previous texture is still on screen. Keep the
    // geometry with the pixels, and expire both on the next world frame.
    private static final Pass projected = new Pass();
    private static SpriteRenderState world;
    private static long worldTime;

    static Pass captured(Pass p) {
        if (!p.overlay) return p;
        world = SpriteRenderer.instance.states.getRendering();
        if (world == null) return null;
        worldTime = world.time;
        projected.sw = p.sw;
        projected.sh = p.sh;
        projected.w = p.w;
        projected.h = p.h;
        projected.pivotX = p.pivotX;
        projected.pivotY = p.pivotY;
        projected.x = p.x;
        projected.y = p.y;
        projected.z = p.z;
        projected.metres = p.metres;
        projected.window = p.window;
        projected.complete = true;
        return projected;
    }

    public static void afterWorld() {
        if (!overlaySeen) overlaySeen = true;
        if (world == null) return;
        if (world != SpriteRenderer.instance.states.getRendering() || world.time != worldTime) {
            world = null;
            return;
        }
        projected.render();
    }

    @Patch(className = "viewpoint.OverWorldDrawer", methodName = "render")
    public static class Overlay {
        @Patch.OnExit
        public static void exit() {
            KnoxWorldPanel.afterWorld();
        }
    }

    // A snapshot per buffered frame. No references to mutable targets or
    // Lua objects reach the rendering thread.
    static final class Pass extends TextureDraw.GenericDrawer {
        final Capture begin = new Capture(this, true), end = new Capture(this, false);
        int sw, sh, w, h, left, bottom, density;
        float x, y, z, metres, pivotX, pivotY;
        boolean complete, window, overlay;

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
