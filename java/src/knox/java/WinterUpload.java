package knox.java;

import java.nio.ByteBuffer;
import java.nio.FloatBuffer;
import java.nio.IntBuffer;
import static org.lwjgl.system.MemoryUtil.*;

/**
 * 16 Dec 2026. A driver upload consumes the bytes during the call. Reuse
 * these two staging areas (base and bounce, or vertices and indices) across
 * the complete build and free them even on an incomplete shader or asset.
 * No ByteBuffer view from here may be kept by an animated part.
 */
final class WinterUpload implements AutoCloseable {
    private final ByteBuffer[] data = new ByteBuffer[2];

    ByteBuffer take(int slot, int bytes) {
        if (bytes < 0) throw new IllegalArgumentException("Invalid upload length");
        ByteBuffer b = data[slot];
        if (b == null || b.capacity() < bytes) {
            int allocated = Math.max(bytes, 65536);
            if (b != null) {
                memFree(b);
                data[slot] = null;
            }
            data[slot] = b = memAlloc(allocated);
        }
        return b.clear().limit(bytes);
    }

    FloatBuffer floats(int count) {
        return take(0, Math.multiplyExact(count, 4)).asFloatBuffer();
    }

    IntBuffer indices(int count) {
        return take(1, Math.multiplyExact(count, 4)).asIntBuffer();
    }

    @Override public void close() {
        for (int i = 0; i < data.length; i++) {
            if (data[i] != null) memFree(data[i]);
            data[i] = null;
        }
    }
}
