package knox.java;

import java.nio.IntBuffer;
import org.lwjgl.opengl.GL;
import org.lwjgl.opengl.WGLCapabilities;

import static org.lwjgl.opengl.WGL.*;
import static org.lwjgl.opengl.WGLARBPbuffer.*;
import static org.lwjgl.opengl.WGLARBPixelFormat.*;

/** Author, 16 Dec 2026. A one-pixel offscreen surface for the background
 * shader compiler. No change of focus, GLFW hints or swap interval. */
final class WinterSurface {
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
}
