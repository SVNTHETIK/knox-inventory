package knox.java;

import java.nio.IntBuffer;
import org.lwjgl.BufferUtils;
import org.lwjgl.opengl.GL;
import org.lwjgl.opengl.WGLCapabilities;
import org.lwjgl.system.Platform;

import static org.lwjgl.opengl.WGL.*;
import static org.lwjgl.opengl.WGLARBCreateContext.*;
import static org.lwjgl.opengl.WGLARBPbuffer.*;
import static org.lwjgl.opengl.WGLARBPixelFormat.*;

/**
 * Author, 16 Dec 2026. A one-pixel offscreen surface for background work.
 * The shader compiler has its own namespace. SR/FG setup must share texture
 * IDs with the renderer, but never take ownership of the window's context.
 * No change of focus, GLFW hints or swap interval on this path.
 */
final class WinterSurface implements AutoCloseable {
    private final IntBuffer error = BufferUtils.createIntBuffer(1);
    private long surface, dc, context;

    static long createBuffer() {
        WGLCapabilities caps = GL.getCapabilitiesWGL();
        if (!(caps.WGL_ARB_pbuffer && caps.WGL_ARB_pixel_format && caps.WGL_ARB_create_context)) return 0;
        long source = wglGetCurrentDC();
        int[] format = new int[1], n = new int[1];
        if (source == 0 || !wglChoosePixelFormatARB(source, new int[] {
                WGL_DRAW_TO_PBUFFER_ARB, 1, WGL_SUPPORT_OPENGL_ARB, 1,
                WGL_PIXEL_TYPE_ARB, WGL_TYPE_RGBA_ARB, 0
        }, null, format, n) || n[0] == 0) return 0;
        return wglCreatePbufferARB(source, format[0], 1, 1, (IntBuffer) null);
    }

    /** Called with the game's GL context current. No switch on this thread. */
    static WinterSurface share() {
        if (Platform.get() != Platform.WINDOWS) return null;
        WinterSurface s = new WinterSurface();
        try {
            long owner = wglGetCurrentContext(s.error);
            if (owner == 0) return null;
            s.surface = createBuffer();
            if (s.surface == 0) return null;
            s.dc = wglGetPbufferDCARB(s.surface);
            if (s.dc != 0) s.context = wglCreateContextAttribsARB(s.dc, owner, (IntBuffer) null);
            if (s.context != 0) return s;
        } catch (RuntimeException | LinkageError unavailable) {
            System.out.println("[Knox] shared offscreen context: " + unavailable);
        }
        s.close();
        return null;
    }

    void enter() {
        if (!wglMakeCurrent(error, dc, context)) throw new IllegalStateException("winter context: " + error.get(0));
    }

    void leave() { wglMakeCurrent(error, 0, 0); }

    /** Only after the last Future has released the context. */
    @Override public void close() {
        if (context != 0) wglDeleteContext(error, context);
        if (dc != 0) wglReleasePbufferDCARB(surface, dc);
        if (surface != 0) wglDestroyPbufferARB(surface);
        surface = dc = context = 0;
    }
}
