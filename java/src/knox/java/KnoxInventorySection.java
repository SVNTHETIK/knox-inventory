package knox.java;

import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.core.SpriteRenderer;
import zombie.core.sprite.GenericSpriteRenderState;
import zombie.core.textures.TextureDraw;

/** Scale and fade the actual section's sprites before the UI frame is submitted. */
public final class KnoxInventorySection {
    private KnoxInventorySection() {}

    @LuaMethod(name = "knoxSectionDrawStart", global = true)
    public static int start() {
        return SpriteRenderer.instance.getPopulatingState().getActiveState().numSprites;
    }

    @LuaMethod(name = "knoxSectionDrawFinish", global = true)
    public static void finish(int first, double anchorX, double anchorY, double fraction) {
        if (first < 0 || fraction >= 1) return;
        GenericSpriteRenderState state = SpriteRenderer.instance.getPopulatingState().getActiveState();
        float scale = (float) Math.max(0, fraction);
        float dx = (float) anchorX * (1f - scale);
        float dy = (float) anchorY * (1f - scale);
        for (int i = first; i < state.numSprites; i++) {
            TextureDraw d = state.sprite[i];
            if (d.type != TextureDraw.Type.glDraw) continue;
            d.x0 = d.x0 * scale + dx;
            d.x1 = d.x1 * scale + dx;
            d.x2 = d.x2 * scale + dx;
            d.x3 = d.x3 * scale + dx;
            d.y0 = d.y0 * scale + dy;
            d.y1 = d.y1 * scale + dy;
            d.y2 = d.y2 * scale + dy;
            d.y3 = d.y3 * scale + dy;
            d.col0 = fade(d.col0, scale);
            if (!d.singleCol) {
                d.col1 = fade(d.col1, scale);
                d.col2 = fade(d.col2, scale);
                d.col3 = fade(d.col3, scale);
            }
        }
    }

    private static int fade(int abgr, float opacity) {
        return (abgr & 0x00ffffff) | (Math.round((abgr >>> 24) * opacity) << 24);
    }
}
