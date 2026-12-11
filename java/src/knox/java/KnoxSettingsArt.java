package knox.java;

import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.zip.InflaterInputStream;
import org.lwjgl.opengl.GL11;
import org.lwjgl.opengl.GL13;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.ZomboidFileSystem;
import zombie.asset.AssetPath;
import zombie.core.SpriteRenderer;
import zombie.core.opengl.RenderThread;
import zombie.core.textures.Texture;
import zombie.core.textures.TextureAssetManager;
import zombie.core.textures.VideoTexture;
import zombie.ui.UIElement;

/** Frames recorded from the author's Canvas drawings (2026-12-06). Identical tiles
 * share an atlas location across the whole sequence, including the stationary text. */
public final class KnoxSettingsArt {
    private static final String DIR = "media/ui/knoxsettings/scenes/";
    private static final int COLUMNS = 20, PER_PAGE = COLUMNS * COLUMNS;
    private static final Map<String, Scene> cache = new LinkedHashMap<>(16, .75f, true);

    @LuaMethod(name = "knoxPreviewVideoFrame", global = true)
    public static void videoFrame(VideoTexture video) {
        video.RenderFrame();
        // The game's upload resets both filters to nearest. Follow it on the same render thread queue.
        RenderThread.queueInvokeOnRenderContext(() -> {
            GL13.glActiveTexture(GL13.GL_TEXTURE0);
            GL11.glBindTexture(GL11.GL_TEXTURE_2D, video.getID());
            GL11.glTexParameteri(GL11.GL_TEXTURE_2D, GL11.GL_TEXTURE_MIN_FILTER, GL11.GL_LINEAR);
            GL11.glTexParameteri(GL11.GL_TEXTURE_2D, GL11.GL_TEXTURE_MAG_FILTER, GL11.GL_LINEAR);
            Texture.lastTextureID = -1;
            SpriteRenderer.ringBuffer.restoreBoundTextures = true;
        });
    }

    private static final class Scene {
        final int width, height, count, cell, cols, rows;
        final Texture[] pages;
        final String[] paths;
        final char[] frames;

        Scene(String name) throws IOException {
            try (InputStream file = Files.newInputStream(Path.of(ZomboidFileSystem.instance.getString(DIR + name + ".dat")));
                 InputStream stream = new InflaterInputStream(file)) {
                byte[] header = stream.readNBytes(10);
                if (header.length != 10) throw new IOException("incomplete header");
                ByteBuffer in = ByteBuffer.wrap(header).order(ByteOrder.LITTLE_ENDIAN);
                width = in.getChar(); height = in.getChar(); count = in.getChar();
                int tiles = in.getChar();
                cell = in.getChar();
                if (width < 1 || height < 1 || count < 1 || cell != 48) throw new IOException("bad scene size");
                cols = (width + cell - 1) / cell;
                rows = (height + cell - 1) / cell;
                long entries = (long) cols * rows * count;
                if (entries > 2_000_000) throw new IOException("oversized scene");
                byte[] data = stream.readNBytes((int) entries * 2);
                if (data.length != entries * 2 || stream.read() != -1) throw new IOException("bad frame map");
                frames = new char[(int) entries];
                ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN).asCharBuffer().get(frames);
                for (char tile : frames) if (tile > tiles) throw new IOException("bad atlas index");
                pages = new Texture[(tiles + PER_PAGE - 1) / PER_PAGE];
                paths = new String[pages.length];
                for (int i = 0; i < paths.length; i++) paths[i] = DIR + name + "_" + i + ".png";
            }
        }

        void release() {
            for (Texture page : pages) if (page != null) TextureAssetManager.instance.unload(page);
        }

        void draw(int frame, float x, float y, float w, float h, float alpha) {
            int offset = Math.floorMod(frame, count) * cols * rows;
            float sx = w / width, sy = h / height;
            for (int row = 0; row < rows; row++) {
                int bh = Math.min(cell, height - row * cell);
                float y0 = Math.round(y + row * cell * sy), y1 = Math.round(y + (row * cell + bh) * sy);
                for (int col = 0; col < cols; col++) {
                    int tile = frames[offset++] - 1;
                    if (tile < 0) continue;
                    int p = tile / PER_PAGE;
                    Texture page = pages[p];
                    if (page == null) {
                        page = (Texture) TextureAssetManager.instance.load(new AssetPath(ZomboidFileSystem.instance.getString(paths[p])), new Texture.TextureAssetParams());
                        pages[p] = page;
                    }
                    if (page == null || !page.isReady()) continue;
                    int bw = Math.min(cell, width - col * cell);
                    float x0 = Math.round(x + col * cell * sx), x1 = Math.round(x + (col * cell + bw) * sx);
                    int u = tile % COLUMNS * (cell + 2) + 1;
                    int v = tile % PER_PAGE / COLUMNS * (cell + 2) + 1;
                    float u0 = u / (float) page.getWidthHW(), u1 = (u + bw) / (float) page.getWidthHW();
                    float v0 = v / (float) page.getHeightHW(), v1 = (v + bh) / (float) page.getHeightHW();
                    SpriteRenderer.instance.render(page, x0,y0, x1,y0, x1,y1, x0,y1,
                            u0,v0, u1,v0, u1,v1, u0,v1, 1,1,1,alpha);
                }
            }
        }
    }

    @LuaMethod(name = "knoxSettingsArt", global = true)
    public static boolean draw(UIElement ui, String name, int frame, double x, double y, double w, double h, double alpha) {
        if (ui == null || name == null || w <= 0 || h <= 0) return false;
        Scene scene = cache.get(name);
        if (scene == null) {
            if (cache.containsKey(name) || !name.matches("[a-z0-9_]{1,48}")) return false;
            if (cache.size() >= 12) {
                Scene old = cache.remove(cache.keySet().iterator().next());
                if (old != null) old.release();
            }
            try { scene = new Scene(name); }
            catch (IOException | RuntimeException e) {
                System.err.println("[KnoxSettings] " + name + ": " + e);
            }
            cache.put(name, scene);
            if (scene == null) return false;
        }
        scene.draw(frame, (float) (ui.getAbsoluteX() + ui.getXScroll() + x),
                (float) (ui.getAbsoluteY() + ui.getYScroll() + y), (float) w, (float) h, (float) alpha);
        return true;
    }

    @LuaMethod(name = "knoxSettingsArtClose", global = true)
    public static void close() {
        for (Scene scene : cache.values()) if (scene != null) scene.release();
        cache.clear();
    }
}
