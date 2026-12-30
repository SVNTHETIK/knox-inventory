package knox.java;

import org.lwjgl.opengl.GL11;
import org.lwjgl.opengl.GL13;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.core.SpriteRenderer;
import zombie.core.opengl.RenderThread;
import zombie.core.textures.Texture;
import zombie.core.textures.VideoTexture;

/** Keep the author's settings previews smooth at fractional UI scales. */
public final class KnoxSettingsArt {
    @LuaMethod(name = "knoxPreviewVideoFrame", global = true)
    public static void videoFrame(VideoTexture video) {
        if (video == null || video.isDestroyed()) return;
        video.RenderFrame();
        // The game's upload resets both filters to nearest. Follow it on the same render thread queue.
        RenderThread.queueInvokeOnRenderContext(() -> {
            if (video.isDestroyed() || video.getID() <= 0) return;
            GL13.glActiveTexture(GL13.GL_TEXTURE0);
            GL11.glBindTexture(GL11.GL_TEXTURE_2D, video.getID());
            GL11.glTexParameteri(GL11.GL_TEXTURE_2D, GL11.GL_TEXTURE_MIN_FILTER, GL11.GL_LINEAR);
            GL11.glTexParameteri(GL11.GL_TEXTURE_2D, GL11.GL_TEXTURE_MAG_FILTER, GL11.GL_LINEAR);
            Texture.lastTextureID = -1;
            SpriteRenderer.ringBuffer.restoreBoundTextures = true;
        });
    }
}
