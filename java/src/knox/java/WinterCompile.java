package knox.java;

import java.util.ArrayList;
import org.lwjgl.opengl.GL;
import static org.lwjgl.opengl.GL33.*;
import static org.lwjgl.opengl.ARBParallelShaderCompile.GL_COMPLETION_STATUS_ARB;

/**
 * 16 Dec 2026. A cold driver may spend tens of seconds linking all winter
 * materials. Let it work on the advanced programs while the same room and
 * its buttons already run on the original lighting. The game keeps its own
 * GL context, compiler thread count, window and swap loop throughout.
 */
final class WinterCompile {
    private static final long SLICE = 3_000_000L;
    private static final int LANES = 8;
    private final boolean parallel = GL.getCapabilities().GL_ARB_parallel_shader_compile
                                  || GL.getCapabilities().GL_KHR_parallel_shader_compile;
    // 21 Dec 2026, author. The old light studies remain selectable. Build
    // only shared programs and the selected room until another is requested.
    static final int BASE=1, RAYS=2, FOURTH=4, CYCLE=8, SNOW=16, TUNED=32;
    private ArrayList<Job> jobs = new ArrayList<>();
    private final ArrayList<Job> waiting = new ArrayList<>();
    private int active, linked;
    private int submitted, complete;
    private WinterLinker worker;

    private long start;

    static final class Job {
        final int program, slot, variant;
        final String name;
        final String vertex, fragment;
        int clock = -1;

        Job(int program, int slot, String vert, String frag, String vertex, String fragment) {
            this.program = program;
            this.slot = slot;
            this.name = vert + " + " + frag;
            this.variant = switch (frag) {
                case "rays.frag" -> RAYS;
                case "room4.frag" -> FOURTH;
                case "cycle-room4.frag" -> CYCLE;
                case "snowbound-room4.frag" -> SNOW;
                case "room-tuned.frag", "timber-t.frag", "fixtures-t.frag", "paint-t.frag", "relight-t.frag" -> TUNED;
                default -> BASE;
            };
            this.vertex = vertex;
            this.fragment = fragment;
        }

        private static void attach(int program, int type, String text) {
            int shader = glCreateShader(type);
            try {
                glShaderSource(shader, text);
                glCompileShader(shader);
                glAttachShader(program, shader);
            } finally {
                glDeleteShader(shader);
            }
        }

        void send(int target) {
            attach(target, GL_VERTEX_SHADER, vertex);
            attach(target, GL_FRAGMENT_SHADER, fragment);
            glLinkProgram(target);
        }

        boolean finish(boolean parallel) {
            if (parallel && glGetProgrami(program, GL_COMPLETION_STATUS_ARB) == GL_FALSE) return false;
            if (glGetProgrami(program, GL_LINK_STATUS) == GL_FALSE) {
                StringBuilder diagnostic = new StringBuilder(name).append(": ").append(glGetProgramInfoLog(program));
                int[] count = new int[1], shaders = new int[2];
                glGetAttachedShaders(program, count, shaders);
                for (int i = 0; i < count[0]; i++) {
                    if (glGetShaderi(shaders[i], GL_COMPILE_STATUS) == GL_FALSE)
                        diagnostic.append(" ").append(glGetShaderInfoLog(shaders[i]));
                }
                throw new IllegalStateException(diagnostic.toString());
            }
            if (clock >= 0) bind(program, clock);
            return true;
        }
    }

    // Program lifetime is the frame's even for unsent jobs. Deleting a
    // pending program also deletes its attached shaders on the right thread.
    int queue(String vert, String frag, String vertex, String fragment) {
        int id = glCreateProgram();
        waiting.add(new Job(id, waiting.size(), vert, frag, vertex, fragment));
        return id;
    }

    static void bind(int id, int clock) {
        int block = glGetUniformBlockIndex(id, "WinterClock");
        if (block != GL_INVALID_INDEX) glUniformBlockBinding(id, block, clock);
    }

    void clock(int id, int slot) {
        for (int i = waiting.size() - 1; i >= 0; i--) {
            Job job = waiting.get(i);
            if (job.program == id) {
                job.clock = slot;
                return;
            }
        }
        throw new IllegalStateException("Unknown winter material");
    }

    void cancel() {
        if (worker != null) {
            worker.close();
            worker = null;
        }
    }

    boolean cold() { return linked == 0; }
    boolean finished() { return active == 0 && waiting.isEmpty(); }

    boolean ready(int variant) {
        if (active == 0) {
            if ((linked & variant) != 0) return true;
            active = BASE | variant;
            // Each worker owns its original list until the context is gone.
            // Never mutate it or renumber the slots on a quick second change.
            jobs = new ArrayList<>();
            for (Job job : waiting) if ((job.variant & active) != 0) jobs.add(job);
            waiting.removeAll(jobs);
            start = System.nanoTime();
            complete = submitted = 0;
            worker = jobs.isEmpty() ? null : WinterLinker.open(jobs);
        }
        if (!jobs.isEmpty() && !advance()) return (linked & variant) != 0;
        linked |= active;
        active = 0;
        jobs = null;
        return (linked & variant) != 0;
    }

    private boolean advance() {
        long until = System.nanoTime() + SLICE;
        do {
            if (worker != null) {
                Job job = jobs.get(complete);
                int result = worker.accept(job.program);
                if (result == 0) return false;
                if (result < 0) {
                    cancel();
                    submitted = complete;
                    continue;
                }
                if (job.clock >= 0) bind(job.program, job.clock);
                complete++;
            } else if (submitted < jobs.size() && submitted - complete < (parallel ? LANES : 1)) {
                Job next = jobs.get(submitted++);
                next.send(next.program);
            } else if (complete < submitted) {
                if (!jobs.get(complete).finish(parallel)) return false;
                complete++;
            }
        } while (complete < jobs.size() && System.nanoTime() < until);
        if (complete < jobs.size()) return false;
        System.out.println("[Knox] " + complete + " winter materials ready in " +
                (System.nanoTime() - start) / 1_000_000 + " ms, background " + (worker != null)
                + (worker != null ? ", cached " + worker.cached() : ""));
        cancel();
        return true;
    }
}
