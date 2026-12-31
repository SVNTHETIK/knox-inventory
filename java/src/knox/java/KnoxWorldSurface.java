package knox.java;

import static knox.java.KnoxWorldAnchor.field;
import static org.lwjgl.opengl.GL33.*;

import java.lang.invoke.MethodHandle;
import java.lang.invoke.MethodHandles;
import java.lang.invoke.MethodType;
import java.lang.reflect.Field;
import java.nio.ByteBuffer;

import org.joml.Matrix4f;
import org.lwjgl.BufferUtils;

import knox.java.KnoxWorldPanel.Pass;

/** Render-thread side of Viewpoint inspection (author, 2026-12-31). */
final class KnoxWorldSurface {
    // Optional Viewpoint 0.1.7.2 renderer. Resolve once, without any class
    // references to Viewpoint in Knox's signatures or ZombieBuddy patches.
    private final Field frame, targets, iris, scene, originX, originY, originZ;
    private final Field plain, relief, panini, d, tanX, tanY, halfX, halfY;
    private final MethodHandle lift;
    private final float[] matrix = new float[16], clear = new float[4];
    private final int[] viewport = new int[4];
    private final ByteBuffer mask = BufferUtils.createByteBuffer(16);
    private int program, vao, fbo, color, stencil, width, height;
    private int uPlane, uPosition, uRight, uUp, uView, uLens, uD, uOpacity;
    private String compiledVertex, compiledFragment;
    private volatile int requestedDensity;
    private int textureDensity;
    private Field thirdPerson;
    private boolean modeChecked;
    private int previousFbo, srcRGB, dstRGB, srcA, dstA, eqRGB, eqA;
    private boolean blend, zTest, stencilTest, scissor, srgb, alphaTest, cull;
    private Pass capturing, ready;

    KnoxWorldSurface() throws ReflectiveOperationException {
        Class<?> renderer = Class.forName("viewpoint.render.WorldRenderer", false, ClassLoader.getSystemClassLoader());
        frame = field(renderer, "frame");
        targets = field(renderer, "targets");
        iris = field(renderer, "irisDrawn");
        Class<?> context = frame.getType();
        plain = field(context, "plainViewProjection");
        scene = field(context, "scene");
        originX = field(scene.getType(), "originX");
        originY = field(scene.getType(), "originY");
        originZ = field(scene.getType(), "originZ");
        relief = field(scene.getType(), "relief");
        lift = MethodHandles.publicLookup().findVirtual(relief.getType(), "scene",
                MethodType.methodType(float.class, double.class, double.class))
                .asType(MethodType.methodType(float.class, Object.class, double.class, double.class));
        panini = field(context, "panini");
        Class<?> lens = panini.getType();
        d = field(lens, "d");
        tanX = field(lens, "tanX");
        tanY = field(lens, "tanY");
        halfX = field(lens, "halfX");
        halfY = field(lens, "halfY");
    }

    // One world-space quad, subdivided only for Viewpoint's wide-angle
    // lens. Project with the steady camera, then composite above the entire
    // scene, including the player's own legs and hands (author, 2026-12-31).
    private static final String VERTEX = """
            #version 330 core
            uniform vec4 plane, lens;
            uniform vec3 position, rightStep, upStep;
            uniform mat4 viewProjection;
            uniform float distortion;
            out vec2 uv;
            void main() {
                uv = vec2(gl_VertexID & 1, gl_VertexID >> 1);
                if (distortion > 0.0)
                    uv = (uv + vec2(gl_InstanceID % 12, gl_InstanceID / 12)) / vec2(12, 6);
                vec2 px = uv * plane.xy - plane.zw;
                vec4 world = vec4(position + px.x * rightStep + px.y * upStep, 1.0);
                vec4 clip = viewProjection * world;
                if (distortion > 0.0 && clip.w > 0.001) {
                    vec2 a = clip.xy / clip.w * lens.xy;
                    float c = inversesqrt(1.0 + a.x*a.x);
                    clip.xy = a * ((distortion+1.0)*c/(distortion+c)) / lens.zw * clip.w;
                }
                gl_Position = clip;
            }
            """;

    private static final String FRAGMENT = """
            #version 330 core
            uniform sampler2D ink;
            uniform float opacity;
            in vec2 uv;
            out vec4 result;
            void main() {
                // Filter the actual pixel footprint. Avoid blending a second
                // blurred mip into thin strokes when close to native size.
                vec2 dx = dFdx(uv), dy = dFdy(uv);
                vec2 size = vec2(textureSize(ink, 0));
                float span = max(length(dx * size), length(dy * size));
                vec4 color;
                if (span < 1.45) {
                    color = textureLod(ink, uv, 0.0);
                } else {
                    vec2 a = (dx + dy) * 0.25, b = (dx - dy) * 0.25;
                    float level = max(0.0, log2(span) - 1.2);
                    color = (textureLod(ink, uv-a, level) + textureLod(ink, uv+a, level)
                           + textureLod(ink, uv-b, level) + textureLod(ink, uv+b, level)) * 0.25;
                }
                if (color.a < 0.002) discard;
                result = color * opacity;
            }
            """;

    private static void attach(int id, int type, String text) {
        int shader = glCreateShader(type);
        try {
            glShaderSource(shader, text);
            glCompileShader(shader);
            if (glGetShaderi(shader, GL_COMPILE_STATUS) == 0) throw new IllegalStateException(glGetShaderInfoLog(shader));
            glAttachShader(id, shader);
        } finally {
            glDeleteShader(shader);
        }
    }

    private void init() {
        int old = glGetInteger(GL_CURRENT_PROGRAM);
        int id = glCreateProgram();
        try {
            attach(id, GL_VERTEX_SHADER, VERTEX);
            attach(id, GL_FRAGMENT_SHADER, FRAGMENT);
            glLinkProgram(id);
            if (glGetProgrami(id, GL_LINK_STATUS) == 0) throw new IllegalStateException(glGetProgramInfoLog(id));
            glUseProgram(id);
            glUniform1i(glGetUniformLocation(id, "ink"), 14);
            uOpacity = glGetUniformLocation(id, "opacity");
            uPlane = glGetUniformLocation(id, "plane");
            uPosition = glGetUniformLocation(id, "position");
            uRight = glGetUniformLocation(id, "rightStep");
            uUp = glGetUniformLocation(id, "upStep");
            uView = glGetUniformLocation(id, "viewProjection");
            uLens = glGetUniformLocation(id, "lens");
            uD = glGetUniformLocation(id, "distortion");
            if (program == 0) {
                vao = glGenVertexArrays();
                fbo = glGenFramebuffers();
                color = glGenTextures();
                stencil = glGenRenderbuffers();
            } else {
                glDeleteProgram(program);
            }
            program = id;
            compiledVertex = VERTEX;
            compiledFragment = FRAGMENT;
        } finally {
            glUseProgram(old);
            if (program != id) glDeleteProgram(id);
        }
    }

    // Author 2026-12-31. Sample the projection on the render thread, then
    // pass just a resolution tier back. Never query GL from the UI thread.
    int density(Pass p) {
        int n = requestedDensity;
        if (n < 1) n = 2;
        // Bound both the scratch allocation and the virtual UI viewport.
        while (n > 1 && (p.w * n > 4096 || p.h * n > 4096 || p.w * p.h * n * n > 8388608
                || p.sw * n > 16384 || p.sh * n > 16384)) n--;
        return n;
    }

    private void resolution(float pixels) {
        // Hysteresis keeps a stationary camera near a boundary from
        // repeatedly reallocating the attachment with every idle sway.
        int n = Math.max(1, requestedDensity);
        while (n < 4 && pixels > n - .16f) n++;
        while (n > 1 && pixels < n - 1.42f) n--;
        if (n != requestedDensity) requestedDensity = n;
    }

    // Lazy for a running DEV session. A missing optional camera flag must
    // leave the original projection working on older Viewpoint builds.
    private boolean overShoulder() {
        try {
            if (!modeChecked) {
                modeChecked = true;
                thirdPerson = field(Class.forName("viewpoint.core.View", false, ClassLoader.getSystemClassLoader()),
                        "thirdPerson");
            }
            return thirdPerson != null && thirdPerson.getBoolean(null);
        } catch (ReflectiveOperationException | LinkageError | RuntimeException ignored) {
            thirdPerson = null;
            return false;
        }
    }

    private void resize(int w, int h, int density) {
        int old = glGetInteger(GL_TEXTURE_BINDING_2D);
        int rb = glGetInteger(GL_RENDERBUFFER_BINDING);
        try {
            glBindTexture(GL_TEXTURE_2D, color);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, density == 1 ? GL_LINEAR_MIPMAP_LINEAR : GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_LEVEL, density == 1 ? 3 : 0);
            glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, (ByteBuffer) null);
            glFramebufferTexture2D(GL_DRAW_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, color, 0);
            glBindRenderbuffer(GL_RENDERBUFFER, stencil);
            glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH24_STENCIL8, w, h);
            glFramebufferRenderbuffer(GL_DRAW_FRAMEBUFFER, GL_DEPTH_STENCIL_ATTACHMENT, GL_RENDERBUFFER, stencil);
            if (glCheckFramebufferStatus(GL_DRAW_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE)
                throw new IllegalStateException("incomplete inspection framebuffer");
            width = w;
            height = h;
            textureDensity = density;
        } finally {
            glBindRenderbuffer(GL_RENDERBUFFER, rb);
            glBindTexture(GL_TEXTURE_2D, old);
        }
    }

    private void save() {
        glGetIntegerv(GL_VIEWPORT, viewport);
        glGetBooleanv(GL_COLOR_WRITEMASK, mask);
        blend = glIsEnabled(GL_BLEND);
        zTest = glIsEnabled(GL_DEPTH_TEST);
        alphaTest = glIsEnabled(GL_ALPHA_TEST);
        stencilTest = glIsEnabled(GL_STENCIL_TEST);
        scissor = glIsEnabled(GL_SCISSOR_TEST);
        srgb = glIsEnabled(GL_FRAMEBUFFER_SRGB);
        cull = glIsEnabled(GL_CULL_FACE);
        srcRGB = glGetInteger(GL_BLEND_SRC_RGB);
        dstRGB = glGetInteger(GL_BLEND_DST_RGB);
        srcA = glGetInteger(GL_BLEND_SRC_ALPHA);
        dstA = glGetInteger(GL_BLEND_DST_ALPHA);
        eqRGB = glGetInteger(GL_BLEND_EQUATION_RGB);
        eqA = glGetInteger(GL_BLEND_EQUATION_ALPHA);
    }

    private static void inkState(int source) {
        glEnable(GL_BLEND);
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_ALPHA_TEST);
        glDisable(GL_STENCIL_TEST);
        glDisable(GL_SCISSOR_TEST);
        glDisable(GL_FRAMEBUFFER_SRGB);
        glDisable(GL_CULL_FACE);
        glColorMask(true, true, true, true);
        glBlendEquation(GL_FUNC_ADD);
        glBlendFuncSeparate(source, GL_ONE_MINUS_SRC_ALPHA, GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    }

    private static void set(int cap, boolean on) {
        if (on) glEnable(cap); else glDisable(cap);
    }

    private void restore() {
        glViewport(viewport[0], viewport[1], viewport[2], viewport[3]);
        glColorMask(mask.get(0) != 0, mask.get(1) != 0, mask.get(2) != 0, mask.get(3) != 0);
        glBlendFuncSeparate(srcRGB, dstRGB, srcA, dstA);
        glBlendEquationSeparate(eqRGB, eqA);
        set(GL_BLEND, blend);
        set(GL_DEPTH_TEST, zTest);
        set(GL_ALPHA_TEST, alphaTest);
        set(GL_STENCIL_TEST, stencilTest);
        set(GL_SCISSOR_TEST, scissor);
        set(GL_FRAMEBUFFER_SRGB, srgb);
        set(GL_CULL_FACE, cull);
    }

    void begin(Pass p) throws IllegalAccessException {
        ready = null;
        // Keep the existing fallback for the alternate Iris pipeline.
        if (iris.getBoolean(null) || targets.get(null) == null) return;
        // In DEV, redefining Java does not replace an already linked GL program.
        if (compiledVertex != VERTEX || compiledFragment != FRAGMENT) init();
        previousFbo = glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING);
        save();
        try {
            glBindFramebuffer(GL_DRAW_FRAMEBUFFER, fbo);
            int n = Math.max(1, p.density);
            if (p.w * n != width || p.h * n != height || textureDensity != n) resize(p.w * n, p.h * n, n);
            // Rasterise the original geometry at a higher density. Keep the
            // pivot, the panel's physical dimensions and the layout unchanged.
            glViewport(-p.left * n, -p.bottom * n, p.sw * n, p.sh * n);
            inkState(GL_SRC_ALPHA);
            glClearBufferfv(GL_COLOR, 0, clear);
            glClearBufferfi(GL_DEPTH_STENCIL, 0, 1f, 0);
            capturing = p;
        } finally {
            if (capturing == null) {
                glBindFramebuffer(GL_DRAW_FRAMEBUFFER, previousFbo);
                restore();
            }
        }
    }

    void end(Pass p) {
        if (capturing != p) return;
        capturing = null;
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, previousFbo);
        restore();
        if (textureDensity <= 1) {
            int old = glGetInteger(GL_TEXTURE_BINDING_2D);
            try {
                glBindTexture(GL_TEXTURE_2D, color);
                glGenerateMipmap(GL_TEXTURE_2D);
            } finally {
                glBindTexture(GL_TEXTURE_2D, old);
            }
        }
        ready = KnoxWorldPanel.captured(p);
    }

    void present(Pass p) throws Throwable {
        if (ready != p || iris.getBoolean(null)) return;
        Object ctx = frame.get(null);
        if (ctx == null) return;
        Object world = scene.get(ctx), lens = panini.get(ctx);
        if (world == null || lens == null) return;
        Object terrain = relief.get(world);
        float rise = terrain == null ? 0f : (float) lift.invokeExact(terrain, (double) p.x, (double) p.y);
        // Viewpoint stores the floating scene origin in render coordinates
        // (-map X, height, -map Y). Subtract before converting to float.
        float x = (float) (-p.x - originX.getDouble(world));
        float y = (float) (p.z - originY.getDouble(world)) + rise;
        float zz = (float) (-p.y - originZ.getDouble(world));
        // Author 2026-12-31. The header stays on the picked spot, but the
        // plane turns with the rendered camera. The two rows already include
        // roll and pitch. Normalising removes the lens scale, not distance.
        // Unlike a cross product with world up this also works looking down.
        Matrix4f vp = (Matrix4f) plain.get(ctx);
        float rx = vp.m00(), ry = vp.m10(), rz = vp.m20();
        float ux = vp.m01(), uy = vp.m11(), uz = vp.m21();
        float right = p.metres / (float) Math.sqrt(rx * rx + ry * ry + rz * rz);
        float focal = (float) Math.sqrt(ux * ux + uy * uy + uz * uz);
        float up = p.metres / focal;
        float warp = (float) d.getDouble(lens);
        float distance = vp.m03() * x + vp.m13() * y + vp.m23() * zz + vp.m33();
        if (!(distance > .001f)) return;
        // Author 2026-12-31. Fade the entire premultiplied panel near the eye.
        // A step back follows the same curve without restarting inspection.
        boolean third = overShoulder();
        float opacity = 1f;
        // Author 2026-12-31. Window actions such as removing glass need
        // to stay legible even with the player's face against the pane.
        if (!third && !p.window && distance < .65f) {
            if (distance <= .25f) return;
            float t = (distance - .25f) / .40f;
            opacity = t * t * (3f - 2f * t);
        }
        float zoom = warp > 0 ? (float) (tanY.getDouble(lens) / halfY.getDouble(lens)) : 1f;
        float pixels = .5f * p.sh * focal * p.metres * zoom / distance;
        if (!(pixels > 0)) return;
        // Author 2026-12-31. Keep the third-person floor. In first person
        // ease the projection from 1:1 to a firm 1.25x limit, including
        // the last visible frame when walking through a doorway.
        if (third) {
            if (pixels < 1f) {
                right /= pixels;
                up /= pixels;
                pixels = 1f;
            }
        } else if (pixels > 1f) {
            float t = Math.min(.5f, pixels - 1f);
            float capped = 1f + t * (1f - t);
            float ratio = capped / pixels;
            right *= ratio;
            up *= ratio;
            pixels = capped;
        }
        resolution(pixels);
        int old = glGetInteger(GL_CURRENT_PROGRAM), array = glGetInteger(GL_VERTEX_ARRAY_BINDING);
        int unit = glGetInteger(GL_ACTIVE_TEXTURE);
        save();
        glActiveTexture(GL_TEXTURE14);
        int texA = glGetInteger(GL_TEXTURE_BINDING_2D), samplerA = glGetInteger(GL_SAMPLER_BINDING);
        try {
            glBindSampler(14, 0);
            glBindTexture(GL_TEXTURE_2D, color);
            glViewport(0, 0, p.sw, p.sh);
            inkState(GL_ONE); // the captured pixels are premultiplied
            glUseProgram(program);
            glUniform1f(uOpacity, opacity);
            glUniform4f(uPlane, p.w, p.h, p.pivotX, p.pivotY);
            glUniform3f(uPosition, x, y, zz);
            glUniform3f(uRight, rx * right, ry * right, rz * right);
            glUniform3f(uUp, ux * up, uy * up, uz * up);
            glUniformMatrix4fv(uView, false, vp.get(matrix));
            glUniform1f(uD, warp);
            if (warp > 0) glUniform4f(uLens, (float) tanX.getDouble(lens), (float) tanY.getDouble(lens),
                    (float) halfX.getDouble(lens), (float) halfY.getDouble(lens));
            glBindVertexArray(vao);
            glDrawArraysInstanced(GL_TRIANGLE_STRIP, 0, 4, warp > 0 ? 72 : 1);
        } finally {
            glBindVertexArray(array);
            glUseProgram(old);
            glActiveTexture(GL_TEXTURE14);
            glBindSampler(14, samplerA);
            glBindTexture(GL_TEXTURE_2D, texA);
            glActiveTexture(unit);
            restore();
        }
    }
}
