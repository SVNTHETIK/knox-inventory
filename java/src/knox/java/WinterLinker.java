package knox.java;

import java.nio.ByteBuffer;
import java.nio.IntBuffer;
import java.nio.file.Path;
import knox.java.WinterPrograms.Binary;
import zombie.ZomboidFileSystem;
import java.util.ArrayList;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.locks.LockSupport;
import org.lwjgl.BufferUtils;
import org.lwjgl.opengl.GL;
import static org.lwjgl.opengl.GL33.*;
import static org.lwjgl.opengl.ARBGetProgramBinary.*;
import static org.lwjgl.opengl.ARBParallelShaderCompile.GL_COMPLETION_STATUS_ARB;
import static org.lwjgl.opengl.WGL.*;
import static org.lwjgl.opengl.WGLARBCreateContext.*;
import static org.lwjgl.opengl.WGLARBPbuffer.*;
import static org.lwjgl.system.MemoryUtil.*;

/**
 * On Windows even a parallel compiler can block glLinkProgram for seconds
 * on a cold driver (16 Dec 2026). Use a 1x1 offscreen pixel buffer. No new
 * window, no drawing commands, no shared GL objects and no access to the
 * game's context from the worker. Programs are cached only for this driver and profile.
 */
final class WinterLinker implements Runnable {
    private volatile int cached;
    int cached() { return cached; }
    private final ArrayList<WinterCompile.Job> jobs;
    private final ArrayBlockingQueue<Binary> ready = new ArrayBlockingQueue<>(4);
    private final WinterUpload staging = new WinterUpload();
    private final long surface;
    private volatile boolean closed, stopped;

    static WinterLinker open(ArrayList<WinterCompile.Job> jobs) {
        if (org.lwjgl.system.Platform.get() != org.lwjgl.system.Platform.WINDOWS) return null;
        long pbuffer = 0;
        try {
            if (!(GL.getCapabilities().OpenGL41 || GL.getCapabilities().GL_ARB_get_program_binary)
                    || glGetInteger(GL_NUM_PROGRAM_BINARY_FORMATS) == 0) return null;
            pbuffer = WinterSurface.createBuffer();
            if (pbuffer == 0) return null;
            WinterLinker link = new WinterLinker(pbuffer, jobs);
            Thread t = new Thread(link, "Knox winter materials");
            t.setDaemon(true);
            t.setPriority(Thread.NORM_PRIORITY - 1);
            t.start();
            pbuffer = 0;
            return link;
        } catch (RuntimeException | LinkageError unavailable) {
            System.out.println("[Knox] local material compilation: " + unavailable);
            return null;
        } finally {
            if (pbuffer != 0) wglDestroyPbufferARB(pbuffer);
        }
    }

    private WinterLinker(long surface, ArrayList<WinterCompile.Job> jobs) {
        this.surface = surface;
        this.jobs = jobs;
    }

    /** Render thread. A refused program is linked locally from its original text. */
    int accept(int id) {
        Binary b = ready.poll();
        if (b == null) return stopped && ready.isEmpty() ? -1 : 0;
        ByteBuffer data = staging.take(0, b.bytes().length);
        data.put(b.bytes()).flip();
        glProgramBinary(id, b.format(), data);
        return glGetProgrami(id, GL_LINK_STATUS) == GL_TRUE ? 1 : -1;
    }

    void close() {
        closed = true;
        ready.clear();
        staging.close();
    }

    private Binary compile(WinterCompile.Job job) {
        int id = glCreateProgram();
        try {
            glProgramParameteri(id, GL_PROGRAM_BINARY_RETRIEVABLE_HINT, GL_TRUE);
            job.send(id);
            if (GL.getCapabilities().GL_ARB_parallel_shader_compile || GL.getCapabilities().GL_KHR_parallel_shader_compile) {
                // A blocking status query also holds the driver's process
                // lock on some systems, starving unrelated menu draws.
                glFlush();
                while (!closed && glGetProgrami(id, GL_COMPLETION_STATUS_ARB) == GL_FALSE)
                    LockSupport.parkNanos(500_000L);
            }
            if (closed) return null;
            if (glGetProgrami(id, GL_LINK_STATUS) == GL_FALSE)
                throw new IllegalStateException(job.name + ": " + glGetProgramInfoLog(id));
            int bytes = glGetProgrami(id, GL_PROGRAM_BINARY_LENGTH);
            if (bytes <= 0 || bytes > WinterPrograms.LIMIT) throw new IllegalStateException("Driver material size");
            ByteBuffer data = memAlloc(bytes);
            try {
                int[] used = new int[1], format = new int[1];
                glGetProgramBinary(id, used, format, data);
                if (used[0] <= 0 || used[0] > bytes) throw new IllegalStateException("Empty program");
                byte[] binary = new byte[used[0]];
                data.get(binary);
                return new Binary(format[0], binary);
            } finally {
                memFree(data);
            }
        } finally {
            glDeleteProgram(id);
        }
    }

    private static WinterPrograms cache() {
        try {
            int n = glGetInteger(GL_NUM_PROGRAM_BINARY_FORMATS);
            if (n <= 0 || n > 256) return null;
            int[] formats = new int[n];
            glGetIntegerv(GL_PROGRAM_BINARY_FORMATS, formats);
            String driver = glGetString(GL_VENDOR) + "\n" + glGetString(GL_RENDERER) + "\n"
                    + glGetString(GL_VERSION) + "\n" + glGetString(GL_SHADING_LANGUAGE_VERSION)
                    + "\n" + glGetInteger(GL_CONTEXT_PROFILE_MASK) + "/" + glGetInteger(GL_CONTEXT_FLAGS);
            return WinterPrograms.open(Path.of(ZomboidFileSystem.instance.getCacheDir()), driver, formats);
        } catch (RuntimeException | LinkageError unavailable) {
            return null;
        }
    }

    // Only the private context ever gets an untested cache entry. If the
    // driver refuses it, recompile that one material and replace its slot.
    private boolean accepted(Binary binary) {
        int id = glCreateProgram();
        ByteBuffer data = null;
        try {
            data = memAlloc(binary.bytes().length);
            data.put(binary.bytes()).flip();
            glProgramBinary(id, binary.format(), data);
            return glGetProgrami(id, GL_LINK_STATUS) == GL_TRUE;
        } finally {
            memFree(data);
            glDeleteProgram(id);
        }
    }

    @Override public void run() {
        IntBuffer error = BufferUtils.createIntBuffer(1);
        long dc = 0, context = 0;
        try {
            dc = wglGetPbufferDCARB(surface);
            if (dc == 0) return;
            context = wglCreateContextAttribsARB(dc, 0, (IntBuffer) null);
            if (context == 0 || !wglMakeCurrent(error, dc, context)) return;
            GL.createCapabilities();
            if (!(GL.getCapabilities().OpenGL41 || GL.getCapabilities().GL_ARB_get_program_binary)) return;
            WinterPrograms programs = cache();
            for (int i = 0; i < jobs.size() && !closed; i++) {
                WinterCompile.Job job = jobs.get(i);
                byte[] key = programs == null ? null : programs.key(job.vertex, job.fragment);
                Binary result = programs == null ? null : programs.read(job.slot, key);
                if (result != null && accepted(result)) {
                    programs.used(result);
                    cached = programs.hits();
                } else {
                    if (closed) return;
                    result = compile(job);
                    if (result == null) return;
                    if (programs != null) programs.save(job.slot, key, result);
                }
                while (!closed && !ready.offer(result, 80, TimeUnit.MILLISECONDS)) {
                    // The menu can be minimized or destroyed while linking.
                }
            }
        } catch (InterruptedException stopped) {
            Thread.currentThread().interrupt();
        } catch (RuntimeException | LinkageError unavailable) {
            System.out.println("[Knox] retrying on the local driver: " + unavailable);
        } finally {
            stopped = true;
            if (context != 0) {
                GL.setCapabilities(null);
                wglMakeCurrent(error, 0, 0);
                wglDeleteContext(error, context);
            }
            if (dc != 0) wglReleasePbufferDCARB(surface, dc);
            wglDestroyPbufferARB(surface);
        }
    }
}
