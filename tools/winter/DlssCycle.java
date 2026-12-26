package knox.java;

import java.util.concurrent.CompletableFuture;
import org.lwjgl.opengl.GL;
import static org.lwjgl.glfw.GLFW.*;
import static org.lwjgl.opengl.GL45.*;

/** Optional RTX test, 26 Dec 2026. Run with the winter test classpath and the
 * installed DLSS kit. Uses an invisible GLFW context, never starts the game.
 * The ordinary offline suite must also work on machines without a GPU. */
public final class DlssCycle {
    private static final int[] SCALES = {67, 100, 58, 50, 33};

    private static void check(String phase) {
        int error = glGetError();
        if (error != GL_NO_ERROR) throw new AssertionError(phase + " GL " + Integer.toHexString(error));
    }

    private static int cycle(Neural n, int index) throws Exception {
        int scale = SCALES[index % SCALES.length];
        int w = index % 2 == 0 ? 2560 : 1536, h = index % 2 == 0 ? 1440 : 864;
        KnoxNGX sr = new KnoxNGX(KnoxNGX.directory());
        int[] source = new int[3];
        int output = 0;
        try {
            CompletableFuture.runAsync(() -> sr.open(w, h, scale)).get();
            if (index % 6 == 0) return 0; // menu left before first GL import
            n.ow = w;
            n.oh = h;
            n.iw = sr.width();
            n.ih = sr.height();
            source[0] = WinterUpscale.texture(n.iw, n.ih, GL_RGBA16F);
            source[1] = WinterUpscale.texture(n.iw, n.ih, GL_R32F);
            source[2] = WinterUpscale.texture(n.iw, n.ih, GL_RG16F);
            glClearTexImage(source[1], 0, GL_RED, GL_FLOAT, new float[]{.55f});
            glClearTexImage(source[2], 0, GL_RG, GL_FLOAT, new float[]{0, 0});
            check("init");
            float[] pixel = new float[4];
            for (int f = 0; f < 40; f++) {
                n.resetFrame = f % 10 == 0;
                float red = (f / 10 + 1) * .15f;
                if (n.resetFrame) glClearTexImage(source[0], 0, GL_RGBA, GL_FLOAT, new float[]{red, .4f, .7f, 1});
                output = sr.resolve(n, source[0], source[1], source[2]);
                if (f % 10 == 8) {
                    glGetTextureSubImage(output, 0, w / 2, h / 2, 0, 1, 1, 1, GL_RGBA, GL_FLOAT, pixel);
                    if (!(Math.abs(pixel[0] - red) < .05 && Math.abs(pixel[2] - .7) < .05))
                        throw new AssertionError("Wrong frame at " + index + "/" + f);
                }
                check("resolve");
            }
            return 40;
        } finally {
            glFinish();
            sr.close();
            sr.close();
            if (output != 0 && glIsTexture(output)) throw new AssertionError("Display texture still alive");
            glDeleteTextures(source);
            check("close");
        }
    }

    public static void main(String[] args) throws Exception {
        if (!glfwInit()) throw new IllegalStateException("GLFW init");
        glfwWindowHint(GLFW_VISIBLE, GLFW_FALSE);
        long window = glfwCreateWindow(64, 64, "Knox DLSS cycle", 0, 0);
        try {
            if (window == 0) throw new IllegalStateException("No GL context");
            glfwMakeContextCurrent(window);
            if (!GL.createCapabilities().OpenGL45) throw new IllegalStateException("Test readback needs GL 4.5");
            try (Neural n = new Neural(window, false)) {
                if (!n.upscalerAvailable()) throw new IllegalStateException("Missing RTX driver support or kit");
                int count = args.length == 0 ? 24 : Integer.parseInt(args[0]);
                if (count < 6) throw new IllegalArgumentException("Need at least six cycles");
                int frames = 0;
                for (int i = 0; i < count; i++) frames += cycle(n, i);
                System.out.println("DLSS cycles " + count + ", frames " + frames + ", all pass");
            }
        } finally {
            if (window != 0) glfwDestroyWindow(window);
            glfwTerminate();
        }
    }
}
