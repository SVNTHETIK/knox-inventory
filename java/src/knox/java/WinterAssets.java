package knox.java;

import java.io.File;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;

import static org.lwjgl.opengl.GL33.*;

/**
 * Author, 16 Dec 2026. Resolve the whole pack beside the mod's own manifest.
 * Zomboid does not always index binary sidecars. Do not look in subscriptions,
 * working directories or another copy of Knox for missing winter resources.
 */
final class WinterAssets {
    final File root;

    private final WinterUpload upload;

    WinterAssets(File manifest, WinterUpload upload) throws IOException {
        this.upload = upload;
        root = new File(manifest.getParentFile(), "winter");
        if (!root.isDirectory()) throw new IOException("Missing winter pack");
    }

    File file(String name) { return new File(root, name); }

    String text(String layer, String name) throws IOException {
        return Files.readString(new File(file(layer), name).toPath(), StandardCharsets.UTF_8).replace("\r\n","\n");
    }

    ByteBuffer buffer(String name, int bytes) throws IOException {
        // A direct read avoids a second, short-lived copy of the large room and
        // reflection fields on the Java heap. The GL upload expects native floats.
        try (FileChannel in = FileChannel.open(file(name).toPath())) {
            if (in.size() != bytes) throw new IOException("Wrong winter field size: " + name);
            ByteBuffer out = upload.take(0, bytes);
            while (out.hasRemaining()) {
                if (in.read(out) < 0) throw new IOException("Incomplete winter field: " + name);
            }
            return out.flip();
        }
    }

    int paper() {
        // Exact RGBA incl. coverage, grain, row order and cutouts from the artist's
        // rasterizer. Make the same five mip levels on the current GPU.
        ByteBuffer pixels;
        try {
            pixels = buffer("paper.bin", 2048 * 2304 * 4);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
        int id = glGenTextures();
        glBindTexture(GL_TEXTURE_2D, id);
        glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
        glPixelStorei(GL_UNPACK_ROW_LENGTH, 0);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_SRGB8_ALPHA8, 2048, 2304, 0, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_LEVEL, 5);
        glGenerateMipmap(GL_TEXTURE_2D);
        return id;
    }
}
