package knox.java;

import java.io.File;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.Future;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;

import org.lwjgl.BufferUtils;
import org.lwjgl.system.MemoryUtil;
import org.lwjgl.stb.STBImage;

/**
 * What the winter bar's own frame draws, read from its files (the author, 2026-10-31): our
 * generated .x models and textures. Nothing of the game in it - the frame
 * runs without the game too (tools\barframe).
 */
public final class KnoxBarMesh {
    // faces meeting at less than this are one smooth surface, where a file has no normals
    private static final float SMOOTH_COS = 0.766f;

    /** x y z, normal, u v of each vertex */
    public final float[] vertices;
    public final int[] indices;

    KnoxBarMesh(float[] vertices, int[] indices) {
        this.vertices = vertices;
        this.indices = indices;
    }

    /** A picture's RGBA, top row first; freed once uploaded. */
    public static final class Picture {
        public final int width;
        public final int height;
        public ByteBuffer pixels;
        private boolean managed;
        boolean opaque;

        // 21 Dec 2026, author. Scan decoded texels on the loading thread.
        // Only a fully opaque texture stays opaque at every mip level.
        boolean fullyOpaque() {
            for (int i = pixels.position() + 3; i < pixels.limit(); i += 4) {
                if (pixels.get(i) != -1) return false;
            }
            return true;
        }

        Picture(int width, int height, ByteBuffer pixels) {
            this.width = width;
            this.height = height;
            this.pixels = pixels;
        }

        void free() {
            if (pixels != null && !managed) STBImage.stbi_image_free(pixels);
            pixels = null;
        }
    }

    // The narrator's UVs are top-first regardless of the game's current STB flip flag.
    static Picture upright(File file) throws IOException {
        java.awt.image.BufferedImage image = javax.imageio.ImageIO.read(file);
        if (image == null) throw new IOException("unreadable texture " + file);
        int w = image.getWidth(), h = image.getHeight();
        ByteBuffer pixels = BufferUtils.createByteBuffer(w * h * 4).order(java.nio.ByteOrder.BIG_ENDIAN);
        int[] row = new int[w];
        for (int y = 0; y < h; y++) {
            image.getRGB(0, y, w, 1, row, 0, w);
            for (int argb : row) pixels.putInt(Integer.rotateLeft(argb, 8));
        }
        Picture pic = new Picture(w, h, pixels.flip());
        pic.managed = true;
        return pic;
    }

    // The game can flip STB's global load direction. Our UVs, including the
    // medical atlas, assume the first row is the top. Set the override only
    // on a short-lived Knox thread, never the game or render thread. The two
    // producers are the preloader and a synchronous miss (16 Dec 2026).
    // Author, 21 Dec. Overlap the large atlases with mesh parsing on entry.
    // Leave room for PZ and its render thread. Retain no pool threads in play.
    private static final int READERS = Math.min(3, Math.max(1, Runtime.getRuntime().availableProcessors() / 3));
    private static final ThreadPoolExecutor DECODER = new ThreadPoolExecutor(
        READERS, READERS, 1, TimeUnit.SECONDS, new LinkedBlockingQueue<>(), task -> {
            Thread t = new Thread(task, "Knox bar textures");
            t.setDaemon(true);
            return t;
        });

    static { DECODER.allowCoreThreadTimeOut(true); }

    static java.util.concurrent.CompletableFuture<Void> prepare(Runnable work) {
        return java.util.concurrent.CompletableFuture.runAsync(work, DECODER);
    }

    static Future<Picture> decode(File file) {
        return DECODER.submit(() -> readPicture(file));
    }

    public static Picture picture(File file) throws IOException {
        return collect(file.toString(), decode(file));
    }

    static Picture collect(String name, Future<Picture> job) throws IOException {
        boolean interrupted = false;
        try {
            // A successful decode owns native memory. Always collect the
            // result, even if a scene switch interrupts the waiting caller.
            for (;;) {
                try {
                    return job.get();
                } catch (InterruptedException stopped) {
                    interrupted = true;
                }
            }
        } catch (ExecutionException failed) {
            Throwable cause = failed.getCause();
            if (cause instanceof IOException io) throw io;
            if (cause instanceof RuntimeException err) throw err;
            if (cause instanceof Error err) throw err;
            throw new IOException(name, cause);
        } finally {
            if (interrupted) Thread.currentThread().interrupt();
        }
    }

    private static Picture readPicture(File file) throws IOException {
        try {
            STBImage.stbi_set_flip_vertically_on_load_thread(0);
        } catch (LinkageError oldBinding) {
            return upright(file);
        }
        byte[] bytes = Files.readAllBytes(file.toPath());
        // 16 Dec 2026. The STB result has its own lifetime. Retaining every
        // compressed copy until the next JVM collection made each Tab costly.
        ByteBuffer in = MemoryUtil.memAlloc(bytes.length);
        try {
            in.put(bytes).flip();
            int[] w = new int[1], h = new int[1], c = new int[1];
            ByteBuffer pixels = STBImage.stbi_load_from_memory(in, w, h, c, 4);
            if (pixels == null) throw new IOException(file + ": " + STBImage.stbi_failure_reason());
            Picture result = new Picture(w[0], h[0], pixels);
            result.opaque = result.fullyOpaque();
            return result;
        } finally {
            MemoryUtil.memFree(in);
        }
    }

    /** MenuGen .x files have one mesh and one normal and UV per vertex. */
    public static KnoxBarMesh readX(File file) throws IOException {
        XReader in = new XReader(file);
        in.section(" Mesh ");
        int count = in.count();
        float[] out = new float[count * 8];
        in.values(out, 0, 3);
        int[] indices = new int[in.count() * 3];
        for (int i = 0; i < indices.length; i += 3) {
            if (in.integer() != 3) throw in.error("expected a triangle");
            for (int j = 0; j < 3; j++) {
                int index = in.integer();
                if (index >= count) throw in.error("face outside mesh");
                indices[i + j] = index;
            }
        }
        in.section(" MeshNormals");
        if (in.count() != count) throw in.error("normal count differs from vertices");
        in.values(out, 3, 3);
        in.section(" MeshTextureCoords");
        if (in.count() != count) throw in.error("UV count differs from vertices");
        in.values(out, 6, 2);
        return new KnoxBarMesh(out, indices);
    }

    // 21 Dec, author. Splitting the bar into lines and strings for every
    // coordinate used over a GiB of temporary objects on a cold menu load.
    private static final class XReader {
        final File file;
        final byte[] data;
        int pos;

        XReader(File file) throws IOException {
            this.file = file;
            data = Files.readAllBytes(file.toPath());
        }

        IOException error(String reason) {
            return new IOException(file + " at byte " + pos + ": " + reason);
        }

        void section(String key) throws IOException {
            while (pos < data.length) {
                int start = pos;
                while (pos < data.length && data[pos++] != '\n') {}
                while (start + 1 < pos && data[start] == ' ' && data[start + 1] == ' ') start++;
                if (pos - start < key.length()) continue;
                int i = 0;
                while (i < key.length() && data[start + i] == key.charAt(i)) i++;
                if (i == key.length()) return;
            }
            throw error("missing " + key);
        }

        private void next() throws IOException {
            while (pos < data.length) {
                int c = data[pos];
                if (c > 32 && c != ';' && c != ',') return;
                pos++;
            }
            throw error("missing number");
        }

        int integer() throws IOException {
            next();
            int begin = pos, n = 0;
            while (pos < data.length) {
                int d = data[pos] - '0';
                if (d < 0 || d > 9) break;
                if (pos - begin == 9) throw error("integer too large");
                n = n * 10 + d;
                pos++;
            }
            if (begin == pos) throw error("expected index or count");
            return n;
        }

        int count() throws IOException {
            int n = integer();
            if (n > (data.length - pos) / 6) throw error("invalid count");
            return n;
        }

        void values(float[] out, int start, int size) throws IOException {
            for (int i = start; i < out.length; i += 8)
                for (int j = 0; j < size; j++) out[i + j] = number();
        }

        float number() throws IOException {
            next();
            int begin = pos;
            boolean negative = data[pos] == '-';
            if (negative) pos++;
            int n = 0, scale = 0, digits = 0;
            while (pos < data.length) {
                int c = data[pos];
                if (c == '.' && scale == 0) {
                    scale = 1;
                } else if (c >= '0' && c <= '9' && digits < 9) {
                    digits++;
                    n = 10 * n + c - '0';
                    scale *= 10;
                } else if (c == ';' || c == ',' || c <= 32) {
                    if (digits == 0) throw error("expected coordinate");
                    // Integer numerator and scale are exact. A binary64 halfway
                    // between floats (low 29 bits) needs the decimal tie rule.
                    double a = scale == 0 ? n : (double)n / scale;
                    if ((Double.doubleToRawLongBits(a) & 0x1fffffffL) == 0x10000000L) break;
                    return negative ? -(float)a : (float)a;
                } else break;
                pos++;
            }
            // Long decimals or exponents outside the generator's fixed format.
            while (pos < data.length && data[pos] > 32 && data[pos] != ';' && data[pos] != ',') pos++;
            try {
                return Float.parseFloat(new String(data, begin, pos - begin, StandardCharsets.US_ASCII));
            } catch (NumberFormatException e) {
                throw error("invalid coordinate");
            }
        }
    }


    /**
     * Normals smooth over shallow edges for a mesh whose faces come apart (the drifts, the
     * blanket: facets of a generated surface are not what's meant; sharp edges stay sharp).
     */
    public static KnoxBarMesh smoothed(KnoxBarMesh mesh) {
        float[] v = mesh.vertices;
        int count = v.length / 8;
        int tris = mesh.indices.length / 3;
        float[][] faces = new float[tris][];
        HashMap<Long, ArrayList<Integer>> around = new HashMap<>();
        int[] owner = new int[count];
        Arrays.fill(owner, -1);
        for (int t = 0; t < tris; t++) {
            int a = mesh.indices[t * 3], b = mesh.indices[t * 3 + 1], c = mesh.indices[t * 3 + 2];
            faces[t] = faceNormal(new float[] {v[a * 8], v[a * 8 + 1], v[a * 8 + 2]},
                new float[] {v[b * 8], v[b * 8 + 1], v[b * 8 + 2]}, new float[] {v[c * 8], v[c * 8 + 1], v[c * 8 + 2]});
            for (int k = 0; k < 3; k++) {
                int i = mesh.indices[t * 3 + k];
                around.computeIfAbsent(place(v, i), key -> new ArrayList<>()).add(t);
                owner[i] = t;
            }
        }
        float[] out = v.clone();
        for (int i = 0; i < count; i++) {
            if (owner[i] < 0) continue;
            float[] own = faces[owner[i]];
            float x = 0, y = 0, z = 0;
            for (int other : around.get(place(v, i))) {
                float[] f = faces[other];
                if (f[0] * own[0] + f[1] * own[1] + f[2] * own[2] < SMOOTH_COS) continue;
                x += f[0];
                y += f[1];
                z += f[2];
            }
            float l = (float) Math.sqrt(x * x + y * y + z * z);
            if (l <= 0) continue;
            out[i * 8 + 3] = x / l;
            out[i * 8 + 4] = y / l;
            out[i * 8 + 5] = z / l;
        }
        return new KnoxBarMesh(out, mesh.indices);
    }

    private static long place(float[] v, int i) {
        long x = Math.round(v[i * 8] * 2000f) & 0x1FFFFF, y = Math.round(v[i * 8 + 1] * 2000f) & 0x1FFFFF, z = Math.round(v[i * 8 + 2] * 2000f) & 0x1FFFFF;
        return x << 42 | y << 21 | z;
    }

    private static float[] faceNormal(float[] a, float[] b, float[] c) {
        float ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2];
        float vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
        float x = uy * vz - uz * vy, y = uz * vx - ux * vz, z = ux * vy - uy * vx;
        float l = (float) Math.sqrt(x * x + y * y + z * z);
        return l > 0 ? new float[] {x / l, y / l, z / l} : new float[] {0, 0, 1};
    }
}
