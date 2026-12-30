package knox.java;

import static org.lwjgl.opengl.GL21.*;

/**
 * UI transfers and 2D readbacks (audit, 30 Dec 2026). Other renderers
 * can leave PBOs or a cropped row layout active. A direct buffer then
 * becomes a GPU offset, or GL steps past the end of our image. Save only
 * the direction in use and put everything back even after a failed upload.
 */
final class KnoxPixels implements AutoCloseable {
    private final boolean read;
    private final int texture, row, pixels, rows, align, swap;
    final int pbo;

    static KnoxPixels pack() { return new KnoxPixels(true); }
    static KnoxPixels unpack() { return new KnoxPixels(false); }

    private KnoxPixels(boolean read) {
        this.read = read;
        texture = glGetInteger(GL_TEXTURE_BINDING_2D);
        pbo = glGetInteger(read ? GL_PIXEL_PACK_BUFFER_BINDING : GL_PIXEL_UNPACK_BUFFER_BINDING);
        row = glGetInteger(read ? GL_PACK_ROW_LENGTH : GL_UNPACK_ROW_LENGTH);
        pixels = glGetInteger(read ? GL_PACK_SKIP_PIXELS : GL_UNPACK_SKIP_PIXELS);
        rows = glGetInteger(read ? GL_PACK_SKIP_ROWS : GL_UNPACK_SKIP_ROWS);
        align = glGetInteger(read ? GL_PACK_ALIGNMENT : GL_UNPACK_ALIGNMENT);
        // The bar checks a few float pixels once after loading. Swapping
        // their bytes can make a lit room appear black to the watchdog.
        swap = read ? glGetInteger(GL_PACK_SWAP_BYTES) : 0;
        if (swap != 0) glPixelStorei(GL_PACK_SWAP_BYTES, 0);
        if (pbo != 0) glBindBuffer(read ? GL_PIXEL_PACK_BUFFER : GL_PIXEL_UNPACK_BUFFER, 0);
        if (row != 0) glPixelStorei(read ? GL_PACK_ROW_LENGTH : GL_UNPACK_ROW_LENGTH, 0);
        if (pixels != 0) glPixelStorei(read ? GL_PACK_SKIP_PIXELS : GL_UNPACK_SKIP_PIXELS, 0);
        if (rows != 0) glPixelStorei(read ? GL_PACK_SKIP_ROWS : GL_UNPACK_SKIP_ROWS, 0);
        // All our row sizes, including RGB at 1280 px, are multiples of 4.
        if (align != 4) glPixelStorei(read ? GL_PACK_ALIGNMENT : GL_UNPACK_ALIGNMENT, 4);
    }

    void bind(int id) { glBindTexture(GL_TEXTURE_2D, id); }

    @Override public void close() {
        // TextureID can change this while creating the initial level.
        glPixelStorei(read ? GL_PACK_ALIGNMENT : GL_UNPACK_ALIGNMENT, align);
        if (swap != 0) glPixelStorei(GL_PACK_SWAP_BYTES, swap);
        if (rows != 0) glPixelStorei(read ? GL_PACK_SKIP_ROWS : GL_UNPACK_SKIP_ROWS, rows);
        if (pixels != 0) glPixelStorei(read ? GL_PACK_SKIP_PIXELS : GL_UNPACK_SKIP_PIXELS, pixels);
        if (row != 0) glPixelStorei(read ? GL_PACK_ROW_LENGTH : GL_UNPACK_ROW_LENGTH, row);
        if (pbo != 0) glBindBuffer(read ? GL_PIXEL_PACK_BUFFER : GL_PIXEL_UNPACK_BUFFER, pbo);
        glBindTexture(GL_TEXTURE_2D, texture);
    }
}
