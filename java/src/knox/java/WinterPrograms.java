package knox.java;

import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Arrays;

/**
 * Author, 21 Dec 2026. Driver programs for the winter room only. One fixed
 * slot per material in the player's cache, never in the mod or a save.
 * No disk I/O or hashing on the render thread. A cache miss, a partial file
 * or a different driver always falls back to the original shader sources.
 */
final class WinterPrograms {
    static final int LIMIT = 32 * 1024 * 1024;
    private static final int MAGIC = 0x4b575001;
    private static final int HEADER = 12 + 32 + 32;
    private final Path folder;
    private final String driver;
    private final MessageDigest digest;
    private final int[] formats;
    private int hits;
    private long remaining = 128L * 1024 * 1024;

    record Binary(int format, byte[] bytes) {}

    private WinterPrograms(Path folder, String driver, int[] formats) throws NoSuchAlgorithmException {
        this.folder = folder;
        this.driver = driver;
        this.formats = formats;
        digest = MessageDigest.getInstance("SHA-256");
    }

    static WinterPrograms open(Path root, String driver, int[] formats) {
        if (root == null || !root.isAbsolute() || formats.length == 0) return null;
        try {
            Path dir = root.resolve("knox_winter_cache");
            Files.createDirectories(dir);
            if (!Files.isDirectory(dir, LinkOption.NOFOLLOW_LINKS)) return null;
            return new WinterPrograms(dir, driver, formats);
        } catch (IOException | NoSuchAlgorithmException | RuntimeException ignored) {
            return null;
        }
    }

    private void update(String text) {
        digest.update(text.getBytes(StandardCharsets.UTF_8));
        digest.update((byte) 0);
    }

    byte[] key(String vertex, String fragment) {
        digest.reset();
        update(driver);
        update(vertex);
        update(fragment);
        return digest.digest();
    }

    private boolean supported(int format) {
        for (int id : formats) if (format == id) return true;
        return false;
    }

    private Path file(int slot) {
        return folder.resolve("material-" + slot + ".bin");
    }

    private byte[] checksum(int format, byte[] bytes) {
        digest.reset();
        for (int i = 0; i < 32; i += 8) digest.update((byte) (format >>> i));
        return digest.digest(bytes);
    }

    Binary read(int slot, byte[] key) {
        if (slot < 0 || slot >= 128) return null;
        Path f = file(slot);
        try {
            if (!Files.isRegularFile(f, LinkOption.NOFOLLOW_LINKS)) return null;
            try (DataInputStream in = new DataInputStream(Files.newInputStream(f, LinkOption.NOFOLLOW_LINKS))) {
                if (in.readInt() != MAGIC) return null;
                int format = in.readInt(), count = in.readInt();
                if (count < 1 || count > LIMIT || count > remaining || !supported(format)
                        || Files.size(f) != HEADER + count || !Arrays.equals(in.readNBytes(32), key)) return null;
                byte[] expected = in.readNBytes(32);
                byte[] bytes = new byte[count];
                in.readFully(bytes);
                if (!Arrays.equals(expected, checksum(format, bytes))) return null;
                return new Binary(format, bytes);
            }
        } catch (IOException | RuntimeException skipped) {
            return null;
        }
    }

    void used(Binary program) {
        remaining -= program.bytes.length;
        hits++;
    }

    int hits() { return hits; }

    void save(int slot, byte[] key, Binary program) {
        int n = program.bytes.length;
        if (slot < 0 || slot >= 128 || n < 1 || n > LIMIT || n > remaining
                || !supported(program.format)) return;
        remaining -= n;
        Path temporary = null;
        try {
            temporary = Files.createTempFile(folder, "material-", ".part");
            try (DataOutputStream out = new DataOutputStream(Files.newOutputStream(temporary))) {
                out.writeInt(MAGIC);
                out.writeInt(program.format);
                out.writeInt(n);
                out.write(key);
                out.write(checksum(program.format, program.bytes));
                out.write(program.bytes);
            }
            Files.move(temporary, file(slot), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
            temporary = null;
        } catch (IOException | RuntimeException ignored) {
            // Read-only, full or busy cache. The compiled program is still usable.
        } finally {
            if (temporary != null) {
                try { Files.deleteIfExists(temporary); } catch (IOException | RuntimeException ignored) {}
            }
        }
    }
}
