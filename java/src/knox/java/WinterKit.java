package knox.java;

import java.io.*;
import java.net.*;
import java.nio.file.*;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.zip.ZipFile;
/** Optional Windows pack. Only a verified previous install may update automatically
 * (author, 26 Dec 2026). Fixed sources, no arbitrary URL or path from Lua. */
final class WinterKit {
    static final AtomicBoolean refresh = new AtomicBoolean();
    static volatile boolean upgraded;
    private static final String OLD_BRIDGE = "CBD1D8781A8A52B53566245B932C0A705D33457349D8093460D5BD1AD2E19C71";
    static final String BRIDGE = "KnoxNGX.dll", RUNTIME = "nvngx_dlss.dll";
    private static final String KNOX = "https://github.com/SVNTHETIK/knox-inventory/releases/download/knox-ngx-2/KnoxNGX.dll";
    private static final int BRIDGE_BYTES = 52736;
    static final String NVIDIA = "https://raw.githubusercontent.com/NVIDIA/DLSS/9981c6350dc58c0ce21f024fd65e31e851c31689/lib/Windows_x86_64/rel/nvngx_dlss.dll";
    private static volatile String state;
    private static volatile int percent;
    private static boolean busy;

    static synchronized String status() {
        if (state == null) {
            Path dir = KnoxNGX.directory();
            if (dir == null || !System.getProperty("os.name","").startsWith("Windows")
                || !"amd64".equals(System.getProperty("os.arch"))) state = "unsupported";
            else if (KnoxNGX.available(dir)) run(() -> state = valid(dir.resolve(BRIDGE), KnoxNGX.BRIDGE)
                && valid(dir.resolve(RUNTIME), KnoxNGX.RUNTIME) ? "ready" : "repair");
            else {
                state = "missing";
                Path previous = dir.resolveSibling("ngx");
                if (KnoxNGX.available(previous) && Files.isDirectory(previous, LinkOption.NOFOLLOW_LINKS)
                        && !Files.isSymbolicLink(dir)) {
                    // Resolve mod files on the game thread. Hashing and all transfers run once off it.
                    File license = KnoxBarLua.find("media/knox/ngx/LICENSE.txt");
                    if (license != null) run(() -> upgrade(dir, previous, license.toPath().getParent()));
                }
            }
        }
        return "busy".equals(state) && percent > 0 ? Integer.toString(percent) : state;
    }

    private static void upgrade(Path dir, Path previous, Path notices) {
        Path runtime = previous.resolve(RUNTIME);
        if (!valid(previous.resolve(BRIDGE), OLD_BRIDGE) || !valid(runtime, KnoxNGX.RUNTIME)) {
            state = "missing";
            return;
        }
        try {
            install(dir, notices, null, runtime);
            upgraded = true;
            state = "ready";
            System.out.println("[Knox] DLSS bridge updated using the installed NVIDIA runtime");
        } catch (Exception e) {
            // Keep the old kit intact. Manual retry now, automatic retry next launch.
            state = "error";
            System.err.println("[Knox] DLSS bridge update deferred: " + e);
        }
    }

    private static boolean valid(Path path, String hash) {
        try {
            if (!Files.isRegularFile(path, LinkOption.NOFOLLOW_LINKS)) return false;
            KnoxNGX.verify(path, hash);
            return true;
        } catch (Exception e) { return false; }
    }

    static synchronized void prompt(String text, Path notices) {
        String old = status();
        if (busy || "unsupported".equals(old) || "ready".equals(old)) return;
        run(() -> {
            try {
                String picked = MenuPicker.ask("unpublished".equals(old) ? "archive" : "dlss", text);
                if (picked.isEmpty()) { state = old; return; }
                File source = picked.equals("download") ? null : new File(picked);
                install(KnoxNGX.directory(), notices, source);
                refresh.set(true);
                state = "ready";
            } catch (FileNotFoundException e) { state = "unpublished"; }
            catch (Exception | LinkageError e) {
                System.err.println("[Knox] DLSS install: " + e);
                state = "error";
            }
        });
    }

    private static synchronized void finish(String result) {
        state = result;
        busy = false;
    }

    private static synchronized void run(Runnable task) {
        state = "busy";
        busy = true;
        percent = 0;
        Thread worker = new Thread(() -> {
            try { task.run(); } finally { finish("busy".equals(state) ? "error" : state); }
        }, "Knox DLSS");
        worker.setDaemon(true);
        worker.start();
    }

    static void fetch(String url, Path dest, int size) throws IOException {
        URLConnection connection = new URL(url).openConnection();
        connection.setConnectTimeout(12000);
        connection.setReadTimeout(30000);
        connection.setRequestProperty("User-Agent", "KnoxInventory-DLSS/1");
        try (InputStream input = connection.getInputStream()) { copy(input, dest, size); }
    }

    private static void copy(InputStream input, Path dest, int size) throws IOException {
        try (OutputStream out = Files.newOutputStream(dest, StandardOpenOption.CREATE_NEW)) {
            byte[] buf = new byte[65536];
            int total = 0;
            for (int n; (n = input.read(buf)) != -1;) {
                if (n > size - total) throw new IOException("Unexpected component size");
                out.write(buf, 0, n);
                total += n;
                if (size > 1000000) percent = (int)(99L * total / size);
            }
            if (total != size) throw new IOException("Incomplete component");
        }
    }

    static void install(Path dir, Path notices, File source) throws Exception {
        install(dir, notices, source, null);
    }

    private static void install(Path dir, Path notices, File source, Path previousRuntime) throws Exception {
        Files.createDirectories(dir);
        Path stage = Files.createTempDirectory(dir, "pending-");
        Path bridge = dir.resolve(BRIDGE), runtime = dir.resolve(RUNTIME);
        Path b = stage.resolve(BRIDGE), r = stage.resolve(RUNTIME);
        try {
            if (source != null && source.getName().toLowerCase(java.util.Locale.ROOT).endsWith(".dll")) {
                try (var in = Files.newInputStream(source.toPath())) { copy(in, b, BRIDGE_BYTES); }
            } else if (source != null) {
                try (ZipFile zip = new ZipFile(source)) {
                    for (String file : new String[]{BRIDGE, RUNTIME}) {
                        var entry = zip.getEntry("KnoxInventory/ngx2/" + file);
                        if (entry == null) throw new IOException("Not a Knox pack");
                        try (var in = zip.getInputStream(entry)) {
                            copy(in, stage.resolve(file), file.equals(BRIDGE) ? BRIDGE_BYTES : 58956912);
                        }
                    }
                }
            } else if (!valid(bridge, KnoxNGX.BRIDGE)) fetch(KNOX, b, BRIDGE_BYTES);
            KnoxNGX.verify(Files.exists(b) ? b : bridge, KnoxNGX.BRIDGE);
            if (!Files.exists(r) && !valid(runtime, KnoxNGX.RUNTIME)) {
                if (previousRuntime != null) Files.copy(previousRuntime, r);
                else fetch(NVIDIA, r, 58956912);
            }
            KnoxNGX.verify(Files.exists(r) ? r : runtime, KnoxNGX.RUNTIME);
            for (String name : new String[]{"LICENSE.txt","CREDITS.txt"}) {
                Files.copy(notices.resolve(name), stage.resolve(name));
            }
            for (String name : new String[]{"LICENSE.txt","CREDITS.txt",RUNTIME,BRIDGE}) {
                Path next = stage.resolve(name);
                if (Files.exists(next)) Files.move(next, dir.resolve(name), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
            }
        } finally {
            for (String name : new String[]{"LICENSE.txt","CREDITS.txt",RUNTIME,BRIDGE}) Files.deleteIfExists(stage.resolve(name));
            Files.deleteIfExists(stage);
        }
    }
}
