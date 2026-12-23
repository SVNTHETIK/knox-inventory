package knox.java;

import org.lwjglx.opengl.Display;
import static org.lwjgl.glfw.GLFW.glfwSwapBuffers;
import static org.lwjgl.opengl.GL33.*;

/**
 * Game-owned presentation (author, 16 Dec 2026). Only at the existing Display
 * swap, after the UI has been drawn, finish the whole group with one
 * immutable copy of the interface. Release the rest between GPU passes of
 * the next room frame. Do not block the render thread on a sleep, take
 * the game's context away, recurse into Display or poll input twice.
 */
final class WinterPresent {
    private static final String VERTEX = """
        #version 330
        void main() {
            vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
            gl_Position = vec4(p*2.-1.,0.,1.);
        }
        """;
    private static final String FRAGMENT = """
        #version 330
        uniform sampler2D clean, composed, between;
        uniform vec4 panel;
        uniform float transmission;
        out vec4 shown;
        void main() {
            ivec2 p = ivec2(gl_FragCoord.xy);
            vec4 ui = texelFetch(composed,p,0);
            vec3 base = texelFetch(clean,p,0).rgb;
            // Keep the actual blended menu pixel, including AA edges, fonts,
            // cursor, portraits and fades. Never warp a menu element.
            bool inside = all(greaterThanEqual(gl_FragCoord.xy,panel.xy)) &&
                          all(lessThan(gl_FragCoord.xy,panel.zw));
            vec3 diff=abs(ui.rgb-base*transmission);
            if (inside || any(greaterThan(diff,vec3(.501/255.)))) {
                shown=ui;
            } else {
                // Preserve the driver's 8-bit rounding of the black layer
                // where both views are equal. Only transmit the scene delta.
                shown=vec4(ui.rgb + (texelFetch(between,p,0).rgb-base)*transmission,ui.a);
            }
        }
        """;
    private final WinterState state = new WinterState();
    private int program, vao, copy, output, width, height;
    private static WinterMenu due, swapping, pending;
    private final int[] images = new int[4], slices = new int[4];
    private int count, next;
    private boolean armed;
    private float left, top, right, bottom, shade;
    private int panel, transmission;

    // Author, 21 Dec 2026. CPU slack includes queued GPU work. At native
    // resolution the room already fills half a frame. With upscaling and
    // sustained slack include motion too, but keep reconstruction and FG
    // between the swaps. Waiting until after FG can bunch them together.
    static final class Timing {
        long group, base, finished;
        private int votes;
        private boolean late;

        int split(boolean upscale) { return late && upscale ? 3 : 2; }

        void sample(long now) {
            long length = now - group, first = base - group, slack = now - finished;
            if (length <= 0 || length > 80_000_000L || first <= 0 || first >= length ||
                slack < 0 || slack >= length) {
                reset();
                return;
            }
            boolean spare = slack > 1_000_000L && (late
                ? slack * 6 > length && first * 5 < length * 3
                : slack * 4 > length && first * 7 < length * 3);
            votes = Math.min(8, Math.max(0, votes + (spare ? 1 : -2)));
            if (votes == 8) late = true;
            if (votes == 0) late = false;
        }

        void reset() {
            group = base = finished = 0;
            votes = 0;
            late = false;
        }
    }

    private final Timing timing = new Timing();

    // 16 Dec. The black dimmer is applied to the generated scene too.
    // The settings themselves are a finished, full-resolution UI layer.
    static void settings(float alpha, int x, int y, int w, int h) {
        if (due == null) return;
        WinterPresent view = due.show;
        view.left = x;
        view.top = y;
        view.right = x + w;
        view.bottom = y + h;
        view.shade = Math.min(1f, Math.max(0f, alpha));
    }

    static void offer(WinterMenu session) {
        session.show.shade = 0f;
        if (session.pipe.availableImages() == 2) session.show.timing.finished = System.nanoTime();
        due = session;
    }

    static void withdraw(WinterMenu session) {
        if (due == session) due = null;
        if (swapping == session) swapping = null;
    }

    static void discard(WinterMenu session) {
        if (pending == session) {
            session.skipped += session.show.count - session.show.next + 1;
            pending = null;
        }
    }

    static void beforeSwap() {
        if (pending != null) discard(pending); // no more bar (camp, loading, lost focus)
        WinterMenu job = due;
        due = null;
        swapping = job;
        if (job == null || job.stopped || job.pipe == null) return;
        Neural pipe = job.pipe;
        int n = pipe.availableImages() - 1;
        if (n == 0) return;
        try {
            if (!Display.isActive() || !KnoxMenu.knoxMenuInMenu() ||
                Display.getWidth() != pipe.ow || Display.getHeight() != pipe.oh) {
                pipe.invalidate();
                return;
            }
            if (n == 1) job.show.timing.sample(System.nanoTime());
            job.show.output(job, pipe, n);
        } catch (Throwable t) {
            pipe.stopGeneration(t);
        }
    }

    static void afterSwap() {
        WinterMenu job = swapping;
        swapping = null;
        if (job == null) return;
        WinterPresent view = job.show;
        if (!view.armed) {
            job.baseSwaps++;
            return;
        }
        view.armed = false;
        if (view.count == 1) {
            view.timing.group = System.nanoTime();
            view.timing.base = 0;
        } else view.timing.reset();
        job.extraSwaps++;
        pending = job;
        if (job.stopped) discard(job);
    }

    private static int compile(int kind, String source) {
        int shader = glCreateShader(kind);
        glShaderSource(shader, source);
        glCompileShader(shader);
        if (glGetShaderi(shader, GL_COMPILE_STATUS) == GL_FALSE) {
            String error = glGetShaderInfoLog(shader);
            glDeleteShader(shader);
            throw new IllegalStateException(error);
        }
        return shader;
    }

    private void allocate(int w, int h) {
        if (program == 0) {
            int v = compile(GL_VERTEX_SHADER, VERTEX), f = 0;
            try {
                f = compile(GL_FRAGMENT_SHADER, FRAGMENT);
                program = glCreateProgram();
                glAttachShader(program, v);
                glAttachShader(program, f);
                glLinkProgram(program);
                if (glGetProgrami(program, GL_LINK_STATUS) == GL_FALSE)
                    throw new IllegalStateException(glGetProgramInfoLog(program));
            } finally {
                glDeleteShader(v);
                if (f != 0) glDeleteShader(f);
            }
            glUseProgram(program);
            panel = glGetUniformLocation(program, "panel");
            transmission = glGetUniformLocation(program, "transmission");
            glUniform1i(glGetUniformLocation(program, "clean"), 0);
            glUniform1i(glGetUniformLocation(program, "composed"), 1);
            glUniform1i(glGetUniformLocation(program, "between"), 2);
            vao = glGenVertexArrays();
            copy = glGenTextures();
            output = glGenFramebuffers();
            glBindFramebuffer(GL_DRAW_FRAMEBUFFER, output);
            glBindTexture(GL_TEXTURE_2D, copy);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
            glFramebufferTexture2D(GL_DRAW_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, copy, 0);
        }
        if (w != width || h != height) {
            glBindTexture(GL_TEXTURE_2D, copy);
            glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, 0L);
            glBindFramebuffer(GL_DRAW_FRAMEBUFFER, output);
            if (glCheckFramebufferStatus(GL_DRAW_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE)
                throw new IllegalStateException("Winter UI transfer");
            width = w;
            height = h;
        }
    }

    private void tail(int n) {
        for (int i = 0; i < images.length; i++) {
            if (i < n - 1) {
                if (images[i] != 0) continue;
                images[i] = glGenTextures();
                slices[i] = glGenFramebuffers();
                glBindTexture(GL_TEXTURE_2D, images[i]);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
                glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
                glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, width, height, 0, GL_RGBA, GL_UNSIGNED_BYTE, 0L);
                glBindFramebuffer(GL_DRAW_FRAMEBUFFER, slices[i]);
                glFramebufferTexture2D(GL_DRAW_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, images[i], 0);
                if (glCheckFramebufferStatus(GL_DRAW_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE)
                    throw new IllegalStateException("Winter transfer surface");
            } else if (images[i] != 0) {
                glDeleteFramebuffers(slices[i]);
                glDeleteTextures(images[i]);
                images[i] = slices[i] = 0;
            }
        }
    }

    private void output(WinterMenu job, Neural pipe, int n) {
        state.push(3);
        boolean captured = false;
        try {
            if (state.target != 0) {
                pipe.invalidate();
                return;
            }
            glDisable(GL_SCISSOR_TEST);
            glDisable(GL_STENCIL_TEST);
            glDisable(GL_DEPTH_TEST);
            glDisable(GL_ALPHA_TEST);
            glDisable(GL_BLEND);
            glDisable(GL_CULL_FACE);
            glDisable(GL_DITHER);
            glColorMask(true, true, true, true);
            glDepthMask(false);
            if (width != pipe.ow || height != pipe.oh) tail(0);
            allocate(pipe.ow, pipe.oh);
            tail(n);
            glBindFramebuffer(GL_READ_FRAMEBUFFER, 0);
            glBindFramebuffer(GL_DRAW_FRAMEBUFFER, output);
            blit();
            captured = true;
            glBindFramebuffer(GL_FRAMEBUFFER, 0);
            glViewport(0, 0, width, height);
            glUseProgram(program);
            glBindVertexArray(vao);
            if (shade > 0) glUniform4f(panel, left, height-bottom, right, height-top);
            else glUniform4f(panel, 0, 0, 0, 0);
            glUniform1f(transmission, 1f - (int)(shade * 255f)/255f);
            glActiveTexture(GL_TEXTURE0);
            glBindTexture(GL_TEXTURE_2D, pipe.imageTexture(n));
            glActiveTexture(GL_TEXTURE1);
            glBindTexture(GL_TEXTURE_2D, copy);
            glActiveTexture(GL_TEXTURE2);
            // Display itself presents the earliest intermediate. The rest
            // are ready before the provider may resize or reuse its images.
            for (int i = n - 1; i >= 0; i--) {
                glBindFramebuffer(GL_DRAW_FRAMEBUFFER, i == 0 ? 0 : slices[i - 1]);
                glBindTexture(GL_TEXTURE_2D, pipe.imageTexture(i));
                glDrawArrays(GL_TRIANGLES, 0, 3);
            }
            count = n;
            next = 1;
            armed = true;
        } finally {
            try {
                if (captured && !armed) {
                    glBindFramebuffer(GL_READ_FRAMEBUFFER, output);
                    glBindFramebuffer(GL_DRAW_FRAMEBUFFER, 0);
                    blit();
                }
            } finally {
                state.pop();
            }
        }
    }

    // Measured positions in the GPU queue. During the next room frame all
    // writes go to private targets until the menu image is copied back. Use
    // that work to separate swaps, instead of a burst as soon as FG returns.
    static void checkpoint(Neural pipe, int part) {
        WinterMenu job = pending;
        if (job == null || job.pipe != pipe) return;
        WinterPresent view = job.show;
        int n = view.count, i = view.next;
        int step = n == 1 ? view.timing.split(pipe.iw < pipe.ow) : n == 3 ? 2 * i - 1 : i;
        if (part < step) return;
        if (job.stopped || pipe.activeFactor() != n + 1 || !Display.isActive() ||
                Display.getFramebufferWidth() != view.width || Display.getFramebufferHeight() != view.height ||
                !KnoxMenu.knoxMenuInMenu()) {
            discard(job);
            return;
        }
        int read = glGetInteger(GL_READ_FRAMEBUFFER_BINDING);
        int target = glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING);
        boolean clip = glIsEnabled(GL_SCISSOR_TEST);
        try {
            if (clip) glDisable(GL_SCISSOR_TEST);
            glBindFramebuffer(GL_READ_FRAMEBUFFER, i == n ? view.output : view.slices[i - 1]);
            glBindFramebuffer(GL_DRAW_FRAMEBUFFER, 0);
            view.blit();
            glfwSwapBuffers(Display.getWindow());
            if (i == n) {
                if (n == 1) view.timing.base = System.nanoTime();
                pending = null;
                job.baseSwaps++;
            } else {
                view.next++;
                job.extraSwaps++;
            }
        } catch (RuntimeException | LinkageError failure) {
            discard(job);
            pipe.stopGeneration(failure);
        } finally {
            glBindFramebuffer(GL_READ_FRAMEBUFFER, read);
            glBindFramebuffer(GL_DRAW_FRAMEBUFFER, target);
            if (clip) glEnable(GL_SCISSOR_TEST);
        }
    }

    private void blit() {
        glBlitFramebuffer(0, 0, width, height, 0, 0, width, height, GL_COLOR_BUFFER_BIT, GL_NEAREST);
    }

    void release() {
        tail(0);
        timing.reset();
        armed = false;
        if (program != 0) glDeleteProgram(program);
        if (vao != 0) glDeleteVertexArrays(vao);
        if (copy != 0) glDeleteTextures(copy);
        if (output != 0) glDeleteFramebuffers(output);
        program = vao = copy = output = width = height = 0;
    }
}
