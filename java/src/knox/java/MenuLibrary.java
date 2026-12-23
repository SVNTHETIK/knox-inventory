package knox.java;

import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
/** Menu radio only. Never copy songs, write notes in a picked folder or expose it to car sync. */
final class MenuLibrary {
    private final File original;
    private final Path config;
    private volatile File selected;
    volatile String state = "idle";
    private long nextScan;
    private String songs = "";

    MenuLibrary(File original) {
        this.original = original;
        config = original.toPath().resolve(".menu-folder");
        try {
            if (Files.isRegularFile(config) && Files.size(config) < 32768) {
                File saved = new File(Files.readString(config));
                if (saved.isAbsolute() && saved.isDirectory()) selected = saved;
            }
        } catch (IOException | RuntimeException ignored) {}
    }

    File root() { File dir = selected; return dir == null ? original : dir; }

    static boolean child(File parent, File file) {
        try {
            return !Files.isSymbolicLink(file.toPath())
                && parent.toPath().toRealPath().equals(file.toPath().toRealPath().getParent());
        } catch (IOException | RuntimeException denied) { return false; }
    }

    File track(String name) {
        if (name == null || name.indexOf('\\') >= 0 || name.indexOf(':') >= 0) return null;
        String[] parts = name.split("/", -1);
        if (parts.length > 2) return null;
        File dir = root();
        for (String part : parts) {
            if (part.isBlank() || part.equals(".") || part.equals("..")) return null;
            File f = new File(dir, part);
            if (!child(dir, f)) return null;
            dir = f;
        }
        return KnoxMusic.isMusic(dir) ? dir : null;
    }

    synchronized String list() {
        long now = System.currentTimeMillis();
        if (now >= nextScan || nextScan - now > 2000) {
            songs = KnoxMusic.tracks(root(), true);
            nextScan = now + 2000;
        }
        return songs;
    }

    synchronized String save(File chosen) {
        try {
            if (chosen == null || chosen.getCanonicalFile().equals(original.getCanonicalFile())) {
                Files.deleteIfExists(config);
                selected = null;
            } else {
                File folder = chosen.getCanonicalFile();
                if (!folder.isDirectory() || !folder.canRead()) return "error";
                Path temp = Files.createTempFile(config.getParent(), "library-", ".tmp");
                try {
                    Files.writeString(temp, folder.getPath());
                    Files.move(temp, config, StandardCopyOption.REPLACE_EXISTING);
                } finally { Files.deleteIfExists(temp); }
                selected = folder;
            }
            nextScan = 0;
            return "changed";
        } catch (IOException | RuntimeException failure) { return "error"; }
    }

    synchronized String reset() {
        if (!"busy".equals(state)) state = save(null);
        return state;
    }

    synchronized String choose(String title) {
        if ("busy".equals(state)) return state;
        state = "busy";
        Thread worker = new Thread(() -> {
            try {
                String result = MenuPicker.ask("music", title);
                state = result.isEmpty() ? "cancel" : save(new File(result));
            } catch (Exception | LinkageError e) { state = "error"; }
        }, "Knox music folder");
        worker.setDaemon(true);
        worker.start();
        return state;
    }
}
