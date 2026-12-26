package knox.java;

import java.lang.reflect.Field;
import java.util.WeakHashMap;

import org.lwjgl.opengl.GL11;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.core.SpriteRenderer;
import zombie.core.sprite.GenericSpriteRenderState;
import zombie.core.textures.Texture;
import zombie.core.textures.TextureDraw;
import zombie.core.textures.TextureID;
import zombie.inventory.InventoryItem;

/** Pixel edges for enlarged mod icons (author, 2026-12-26).
 *  DrawItemIcon has already set the UVs, tint and mask on its sprites. Only
 *  change how those sprites sample their texture, never the shared atlas. */
public final class KnoxItemPixels {
    private static final WeakHashMap<Texture, View> views = new WeakHashMap<>();
    private static final Field mag = magField();
    private static int first = -1;

    private static Field magField() {
        try {
            Field f = TextureID.class.getDeclaredField("glMagFilter");
            return f.trySetAccessible() ? f : null;
        } catch (ReflectiveOperationException | SecurityException ignored) {
            return null;
        }
    }

    private static final class View extends Texture {
        View(Texture icon) {
            super(icon);
            widthOrig = icon.getWidthOrig();
            heightOrig = icon.getHeightOrig();
            offsetX = icon.offsetX;
            offsetY = icon.offsetY;
        }

        @Override public void bind() {
            super.bind();
            if (getID() <= 0 || Texture.lastTextureID != getID()) return;
            GL11.glTexParameteri(GL11.GL_TEXTURE_2D, GL11.GL_TEXTURE_MAG_FILTER, GL11.GL_NEAREST);
            // B42 re-applies TextureID's own filters on bind. Force a rebind
            // even if the next sprite is another region of this same page.
            Texture.lastTextureID = -1;
        }
    }

    static boolean pixelView(Texture icon) {
        return icon instanceof View;
    }

    private static boolean modded(InventoryItem item) {
        if (item == null || item.getScriptItem() == null) return false;
        String mod = item.getScriptItem().getModID();
        return mod != null && !"pz-vanilla".equals(mod);
    }

    // Ghosts, broken items and small weapon parts are drawn as plain textures.
    // Only the magnification filter changes, including for these direct draws.
    @LuaMethod(name = "knoxItemTexture", global = true)
    public static Texture knoxItemTexture(InventoryItem item) {
        Texture icon = item == null ? null : item.getTex();
        return icon != null && modded(item) ? nearest(icon) : icon;
    }

    private static Texture nearest(Texture icon) {
        View view = views.get(icon);
        if (view != null && view.getTextureId() == icon.getTextureId()) return view;
        if (view == null && views.containsKey(icon)) return icon;
        TextureID id = icon.getTextureId();
        if (id == null || !icon.isReady() || id.getID() <= 0) return icon;
        try {
            if (mag != null && mag.getInt(id) == GL11.GL_NEAREST) {
                views.put(icon, null);
                return icon;
            }
        } catch (IllegalAccessException ignored) {
            return icon;
        }
        view = new View(icon);
        views.put(icon, view);
        return view;
    }

    // UIElement.DrawItemIcon is synchronous and does not recurse. A list
    // replay passes through the same entry point as the first draw.
    public static void begin(InventoryItem item, double w, double h) {
        first = -1;
        if (!modded(item)) return;
        Texture icon = item.getTex();
        if (icon == null || w <= icon.getWidthOrig() || h <= icon.getHeightOrig()) return;
        first = SpriteRenderer.instance.getPopulatingState().getActiveState().numSprites;
    }

    public static void finish() {
        int start = first;
        first = -1;
        if (start < 0) return;
        GenericSpriteRenderState state = SpriteRenderer.instance.getPopulatingState().getActiveState();
        for (int i = start; i < state.numSprites; i++) {
            TextureDraw d = state.sprite[i];
            if (d.type == TextureDraw.Type.glDraw && d.tex != null) d.tex = nearest(d.tex);
        }
    }
}
