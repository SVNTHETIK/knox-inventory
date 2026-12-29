package knox.java;

import static org.lwjgl.opengl.GL33.*;

import java.nio.ByteBuffer;
import org.lwjgl.BufferUtils;
import zombie.core.Core;
import zombie.core.SpriteRenderer;
import zombie.core.skinnedmodel.advancedanimation.AnimatedModel;
import zombie.core.textures.TextureDraw;
import zombie.ui.UI3DModel;

/** Inventory fitting, author 2026-12-29. Draw both live poses on the same
 * background. Mix the finished pixels, including baked clothes and the
 * silhouettes that disappear. Identical pixels stay opaque throughout. */
final class KnoxFitting extends TextureDraw.GenericDrawer {
    private static final KnoxFitting[] commands = new KnoxFitting[9];
    private static volatile boolean failed;
    private static int program, vao, mix, base, other, width, height;
    private static final int[] viewport = new int[4];
    private static final ByteBuffer mask = BufferUtils.createByteBuffer(16);
    private static KnoxFitting active;
    private static boolean saved;
    private static volatile int readyId;
    private AnimatedModel preview;
    private int request;
    private int step, x, y, w, h;
    private float amount;
    private KnoxFitting first;

    static boolean queue(UI3DModel ui, int step, double value) {
        if (failed || ui == null || step < 0 || step > 2) return false;
        int slot = SpriteRenderer.instance.getMainStateIndex() * 3;
        if (slot < 0 || slot + 2 >= commands.length) return false;
        KnoxFitting cmd = commands[slot + step];
        if (cmd == null) commands[slot + step] = cmd = new KnoxFitting();
        cmd.step = step;
        cmd.first = commands[slot];
        if (step == 0) {
            cmd.x = ui.getAbsoluteX().intValue();
            cmd.w = ui.getWidth().intValue();
            cmd.h = ui.getHeight().intValue();
            cmd.y = Core.height - ui.getAbsoluteY().intValue() - cmd.h;
        }
        if (step == 0) cmd.request = (int) value;
        if (step == 2) {
            cmd.preview = KnoxAvatar.modelOf(ui);
            cmd.request = cmd.first == null ? 0 : cmd.first.request;
            cmd.amount = (float) value;
        }
        SpriteRenderer.instance.drawGeneric(cmd);
        return step != 2 || cmd.request == readyId;
    }

    private static int shader(int type, String src) {
        int s = glCreateShader(type);
        glShaderSource(s, src);
        glCompileShader(s);
        if (glGetShaderi(s, GL_COMPILE_STATUS) == 0) throw new IllegalStateException(glGetShaderInfoLog(s));
        return s;
    }

    private static void init() {
        int v = shader(GL_VERTEX_SHADER, "#version 330 core\nout vec2 uv; void main(){"
                + "uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2); gl_Position=vec4(uv*2.-1.,0.,1.);}");
        int f = shader(GL_FRAGMENT_SHADER, "#version 330 core\nin vec2 uv; out vec4 color;"
                + "uniform sampler2D a,b; uniform float k;"
                + "void main(){color=mix(texture(a,uv),texture(b,uv),k);}");
        program = glCreateProgram();
        glAttachShader(program, v);
        glAttachShader(program, f);
        glLinkProgram(program);
        glDeleteShader(v);
        glDeleteShader(f);
        if (glGetProgrami(program, GL_LINK_STATUS) == 0) throw new IllegalStateException(glGetProgramInfoLog(program));
        glUseProgram(program);
        glUniform1i(glGetUniformLocation(program, "a"), 14);
        glUniform1i(glGetUniformLocation(program, "b"), 15);
        mix = glGetUniformLocation(program, "k");
        vao = glGenVertexArrays();
        base = glGenTextures();
        other = glGenTextures();
    }

    private static void allocate(int id, int w, int h) {
        glBindTexture(GL_TEXTURE_2D, id);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, (ByteBuffer) null);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    }

    private static void restore(int cap, boolean on) {
        if (on) glEnable(cap); else glDisable(cap);
    }

    @Override public void render() {
        if (failed || (step != 0 && (first == null || active != first))) return;
        if (step == 0) { active = null; saved = false; }
        if (step == 2 && !saved) return;
        if (KnoxBarLua.glTooOld()) { failed = true; return; }
        int draw = glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING), read = glGetInteger(GL_READ_FRAMEBUFFER_BINDING);
        int unit = glGetInteger(GL_ACTIVE_TEXTURE), prev = glGetInteger(GL_CURRENT_PROGRAM);
        glActiveTexture(GL_TEXTURE14);
        int oldA = glGetInteger(GL_TEXTURE_BINDING_2D);
        glActiveTexture(GL_TEXTURE15);
        int oldB = glGetInteger(GL_TEXTURE_BINDING_2D);
        try {
            if (step == 0) {
                if (w <= 0 || h <= 0 || x < 0 || y < 0 || x + w > Core.width || y + h > Core.height) return;
                if (program == 0) init();
                if (width != w || height != h) {
                    allocate(base, w, h);
                    allocate(other, w, h);
                    width = w;
                    height = h;
                }
                active = this;
            }
            if (read != draw) glBindFramebuffer(GL_READ_FRAMEBUFFER, draw);
            // 0: save background. 1: save original outfit and restore background.
            // 2: reuse the background texture for the fitting, then composite.
            glBindTexture(GL_TEXTURE_2D, step == 1 ? base : other);
            glCopyTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, first.x, first.y, width, height);
            if (step == 0) return;
            glBindTexture(GL_TEXTURE_2D, other);
            glActiveTexture(GL_TEXTURE14);
            glBindTexture(GL_TEXTURE_2D, base);
            if (step == 1) {
                draw(first.x, first.y, 1f);
                saved = true;
            } else {
                // A new mesh may still be baking. Keep the original avatar
                // intact until the first complete frame of this fitting.
                if (preview != null && preview.isRendered()) readyId = request;
                draw(first.x, first.y, readyId == request ? amount : 0f);
                active = null;
            }
        } catch (RuntimeException e) {
            failed = true;
            System.out.println("[Knox] fitting without transition: " + e);
        } finally {
            glUseProgram(prev);
            glActiveTexture(GL_TEXTURE14);
            glBindTexture(GL_TEXTURE_2D, oldA);
            glActiveTexture(GL_TEXTURE15);
            glBindTexture(GL_TEXTURE_2D, oldB);
            glActiveTexture(unit);
            if (read != draw) glBindFramebuffer(GL_READ_FRAMEBUFFER, read);
        }
    }

    @Override public void postRender() {
        preview = null;
    }

    private static void draw(int x, int y, float amount) {
        int oldVao = glGetInteger(GL_VERTEX_ARRAY_BINDING);
        glGetIntegerv(GL_VIEWPORT, viewport);
        glGetBooleanv(GL_COLOR_WRITEMASK, mask);
        boolean blend = glIsEnabled(GL_BLEND), depth = glIsEnabled(GL_DEPTH_TEST), cull = glIsEnabled(GL_CULL_FACE);
        boolean stencil = glIsEnabled(GL_STENCIL_TEST), alpha = glIsEnabled(GL_ALPHA_TEST), srgb = glIsEnabled(GL_FRAMEBUFFER_SRGB);
        try {
            glViewport(x, y, width, height);
            glDisable(GL_BLEND);
            glDisable(GL_DEPTH_TEST);
            glDisable(GL_CULL_FACE);
            glDisable(GL_STENCIL_TEST);
            glDisable(GL_ALPHA_TEST);
            glDisable(GL_FRAMEBUFFER_SRGB);
            glColorMask(true, true, true, true);
            glUseProgram(program);
            glUniform1f(mix, amount);
            glBindVertexArray(vao);
            glDrawArrays(GL_TRIANGLES, 0, 3);
        } finally {
            glBindVertexArray(oldVao);
            glColorMask(mask.get(0) != 0, mask.get(1) != 0, mask.get(2) != 0, mask.get(3) != 0);
            restore(GL_BLEND, blend);
            restore(GL_DEPTH_TEST, depth);
            restore(GL_CULL_FACE, cull);
            restore(GL_STENCIL_TEST, stencil);
            restore(GL_ALPHA_TEST, alpha);
            restore(GL_FRAMEBUFFER_SRGB, srgb);
            glViewport(viewport[0], viewport[1], viewport[2], viewport[3]);
        }
    }
}
