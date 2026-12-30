package knox.java;

import java.io.File;
import java.io.IOException;
import java.lang.reflect.Field;
import java.nio.file.FileSystems;
import java.nio.file.FileVisitResult;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.SimpleFileVisitor;
import java.nio.file.StandardCopyOption;
import java.nio.file.WatchEvent;
import java.nio.file.WatchKey;
import java.nio.file.WatchService;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;

import se.krka.kahlua.integration.LuaReturn;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import se.krka.kahlua.vm.LuaClosure;
import zombie.Lua.Event;
import zombie.Lua.LuaEventManager;
import zombie.Lua.LuaManager;
import zombie.ZomboidFileSystem;
import zombie.core.Translator;

import static java.nio.file.StandardWatchEventKinds.*;

/**
 * The DEV reloader's Java side (the author 2026-11-10: "see the changes live, not restart the
 * game every time - even when you change something in Java"). Only on the author's computer:
 * Lua (Knox_Hot.lua) starts it where Zomboid/Lua/knox_dev.txt is; for players nothing here
 * runs and nothing is watched.
 *
 * A thread watches Knox's Lua folder (Lua files and the translations), the remote's
 * request file (Zomboid/Lua/knox_remote_in.lua) and the fast Java build's stamp
 * (java/build/hot/stamp.txt, written by java/hot.ps1) every 200 ms; what changed and stood
 * still for one more look waits for Lua, which asks (knoxHotPoll) on its own tick and does
 * the work on the game's thread: files run again (KnoxHotEngine), the texts read again, the
 * classes swapped (KnoxHotJava).
 */
public class KnoxHot {

    private static volatile Thread watcher;
    private static volatile String luaRoot;        // ".../42/media/lua/" as the game names files
    private static volatile File remoteIn;
    private static volatile File hotStamp;
    private static final LinkedHashSet<String> pending = new LinkedHashSet<>();
    private static KnoxHotEngine engine;

    // ----------------------------------------------------------------------------------------
    // the watcher

    private static final class Seen {
        long time, size;
        int scan;
        boolean reported;
    }

    // One directory listing already supplies size and modified time on
    // Windows. Avoid four separate file queries per Lua file (30 Dec 2026).
    private static final class Watch extends SimpleFileVisitor<Path> {
        final HashMap<Path, Seen> seen = new HashMap<>();
        WatchService changes;
        String name;
        Path root;
        int scan, age;
        boolean first = true, settling, incomplete;

        void listen(String path) {
            close();
            name = path;
            root = Path.of(path);
            try {
                // A handle in each subdirectory locks its parents against
                // renames on Windows. One recursive watch on media lets an
                // editor replace the entire Lua tree. Other providers poll.
                var option = Class.forName("com.sun.nio.file.ExtendedWatchEventModifier")
                        .getField("FILE_TREE").get(null);
                if (!(option instanceof WatchEvent.Modifier tree)) return;
                changes = FileSystems.getDefault().newWatchService();
                root.getParent().register(changes, new WatchEvent.Kind<?>[]{
                        ENTRY_CREATE, ENTRY_DELETE, ENTRY_MODIFY}, tree);
            } catch (IOException | ReflectiveOperationException | LinkageError
                     | UnsupportedOperationException | SecurityException ignored) {
                close(); // no notifications available: fall back to polling
            }
        }

        void close() {
            if (changes != null) try { changes.close(); } catch (IOException ignored) {}
            changes = null;
        }

        void note(Path file, long t, long size, String kind) {
            Seen prev = seen.get(file);
            if (prev == null) {
                prev = new Seen();
                prev.time = t;
                prev.size = size;
                prev.reported = first;
                seen.put(file, prev);
            } else if (prev.time != t || prev.size != size) {
                prev.time = t;
                prev.size = size;
                prev.reported = false;
            } else if (!prev.reported) {
                prev.reported = true;
                String what = kind;
                if (kind.endsWith("\t")) what += KnoxHotEngine.norm(file.toString());
                synchronized (pending) {
                    if (watcher == Thread.currentThread()) pending.add(what);
                }
            }
            prev.scan = scan;
            if (!prev.reported && kind.endsWith("\t")) settling = true;
        }

        @Override public FileVisitResult preVisitDirectory(Path dir, BasicFileAttributes attrs) {
            // The server's Lua is never run by the client.
            if (root.equals(dir.getParent()) && dir.getFileName().toString().equalsIgnoreCase("server"))
                return FileVisitResult.SKIP_SUBTREE;
            return FileVisitResult.CONTINUE;
        }

        @Override public FileVisitResult visitFile(Path file, BasicFileAttributes attrs) {
            String name = file.toString();
            if (attrs.isRegularFile()) {
                if (name.regionMatches(true, name.length() - 4, ".lua", 0, 4))
                    note(file, attrs.lastModifiedTime().toMillis(), attrs.size(), "lua\t");
                else if (name.regionMatches(true, name.length() - 5, ".json", 0, 5))
                    note(file, attrs.lastModifiedTime().toMillis(), attrs.size(), "lang\t");
            }
            return FileVisitResult.CONTINUE;
        }

        @Override public FileVisitResult visitFileFailed(Path file, IOException error) {
            incomplete = true; // do not treat a temporarily missing tree as deleted
            if (root.equals(file)) settling = true;
            return FileVisitResult.CONTINUE;
        }

        void marker(File file, String kind) {
            if (file == null) return;
            long time = file.lastModified();
            if (time != 0) note(file.toPath(), time, file.length(), kind);
            else seen.remove(file.toPath());
        }

        void poll() throws IOException {
            // A save can touch several files. One scan covers the batch, a
            // second confirms stable sizes. Also rescan every 10 s in case
            // the filesystem dropped a notification. Markers stay at 200 ms.
            String path = luaRoot;
            boolean reopen = !path.equals(name);
            boolean read = first || settling || changes == null || ++age >= 50;
            WatchKey key = changes == null ? null : changes.poll();
            if (key != null) {
                for (var event : key.pollEvents()) {
                    if (event.kind() == OVERFLOW) {
                        reopen = true;
                    } else if (event.context() instanceof Path child && child.startsWith(root.getFileName())) {
                        read = true;
                        // Atomic replacement can have the same size and timestamp.
                        if (event.kind() == ENTRY_CREATE) seen.remove(root.getParent().resolve(child));
                    }
                }
                if (!key.reset()) reopen = true;
            }
            if (reopen) {
                listen(path);
                read = true;
            }
            if (read) {
                scan++;
                age = 0;
                settling = incomplete = false;
                Files.walkFileTree(root, this);
            }
            marker(remoteIn, "cmd");
            marker(hotStamp, "java");
            if (read && !incomplete) seen.values().removeIf(f -> f.scan != scan);
            first = false;
        }
    }

    private static void watch() {
        Watch files = new Watch();
        try {
            while (watcher == Thread.currentThread()) {
                try {
                    files.poll();
                    Thread.sleep(200);
                } catch (IOException | RuntimeException e) {
                    files.close();
                    Thread.sleep(1000);
                }
            }
        } catch (InterruptedException ignored) {
            Thread.currentThread().interrupt();
        } finally {
            files.close();
        }
    }

    // ----------------------------------------------------------------------------------------
    // only on the author's computer
    //
    // ZombieBuddy puts every global @LuaMethod of the jar into every player's Lua, so the
    // check can't be Lua's alone (QA 2026-11-10: any mod could have called knoxHotStart with
    // its own folder and had its classes defined in Knox's package). Here: nothing works
    // without Zomboid/Lua/knox_dev.txt; Knox's folders come from where the jar itself lies,
    // not from what Lua says; only Knox's own .lua files are run.

    private static Boolean devOn;

    static boolean dev() {
        if (devOn == null) {
            boolean on;
            try {
                on = new File(ZomboidFileSystem.instance.getCacheDir() + File.separator + "Lua" + File.separator + "knox_dev.txt").isFile();
            } catch (Throwable t) {
                on = false;
            }
            devOn = on;
        }
        return devOn;
    }

    /** The jar's version folder ("<mod>/42/": the jar is <mod>/42/media/java/client/X.jar), or null. */
    private static File versionDir() {
        File f = KnoxHotJava.jarFile();
        for (int i = 0; i < 4 && f != null; i++) f = f.getParentFile();
        return f;
    }

    /** knoxHotStart said yes (the author's computer, Knox's own folder). */
    static boolean started() {
        return luaRoot != null && dev();
    }

    // B42.23 no longer exposes getModFileWriter. No path supplied by Lua,
    // no Workshop writes, and no partial defaults on a failed save (author, 2026-12-14).
    @LuaMethod(name = "knoxWriteItemDefaults", global = true)
    public static boolean knoxWriteItemDefaults(String text) {
        return writeDefaults("item_defaults", "# Knox Inventory: the mod's own item defaults ", text);
    }

    // Context-menu order uses the same fixed local destination and atomic replacement (30 Dec 2026).
    @LuaMethod(name = "knoxWriteMenuOrder", global = true)
    public static boolean knoxWriteMenuOrder(String text) {
        return writeDefaults("menu_order", "# Knox Inventory: the order of item menu options, ", text);
    }

    private static boolean writeDefaults(String stem, String header, String text) {
        if (!dev() || text == null || text.length() > 4194304 || !text.startsWith(header)) return false;
        Path tmp = null;
        try {
            File version = versionDir();
            if (version == null) return false;
            Path root = version.toPath().toRealPath().getParent();
            Path mods = Path.of(ZomboidFileSystem.instance.getCacheDir(), "mods").toRealPath();
            if (root == null || !mods.equals(root.getParent())) return false;
            Path file = root.resolve("common/media/knox/" + stem + ".txt");
            if (!Files.isRegularFile(file) || !file.equals(file.toRealPath())) return false;
            tmp = Files.createTempFile(file.getParent(), stem + "_", ".tmp");
            Files.writeString(tmp, text);
            Files.move(tmp, file, StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
            return true;
        } catch (Exception ex) {
            System.out.println("[Knox] " + stem + ": " + ex);
            return false;
        } finally {
            if (tmp != null) try { Files.deleteIfExists(tmp); } catch (Exception ignored) {}
        }
    }

    /** Is `path` one of Knox's own Lua files (under the folder the jar's mod has)? */
    private static boolean knoxLua(String path) {
        String r = luaRoot;
        if (r == null || path == null) return false;
        String p = KnoxHotEngine.norm(path);
        return p.toLowerCase().endsWith(".lua") && p.length() > r.length() && p.substring(0, r.length()).equalsIgnoreCase(r)
            && !p.contains("/../");
    }

    /**
     * Starts watching (once; again - the same thread goes on). `root` is Knox's media/lua/
     * folder as the game names its files - it must be the folder of the mod the jar is in.
     * Returns what is on: "lua", plus "java" when the fast Java build's folder is there and
     * the classes can be swapped, plus "jbr" when they can be swapped whole (new methods and
     * fields: JetBrains Runtime); nil - off (not the author's computer, or not Knox's folder).
     */
    @LuaMethod(name = "knoxHotStart", global = true)
    public static String knoxHotStart(String root) {
        if (!dev() || root == null || root.isEmpty()) return null;
        String r = KnoxHotEngine.norm(root);
        if (!r.endsWith("/")) r += "/";
        File ver = versionDir();
        if (ver == null) return null;
        String expected = KnoxHotEngine.norm(new File(ver, "media" + File.separator + "lua").getAbsolutePath()) + "/";
        if (!r.equalsIgnoreCase(expected)) {
            // (the same folder written another way - a junction, a short name: by what it is)
            try {
                if (!new File(r).getCanonicalFile().equals(new File(expected).getCanonicalFile())) return null;
            } catch (Exception ex) {
                return null;
            }
        }
        luaRoot = r;
        engine().setKnoxRoot(r);
        try {
            remoteIn = new File(ZomboidFileSystem.instance.getCacheDir() + File.separator + "Lua" + File.separator + "knox_remote_in.lua");
        } catch (Throwable t) {
            remoteIn = null;
        }
        // (the repository's layout: <mod>/42/ -> <mod>/java/build/hot)
        File modDir = ver.getParentFile();
        File hot = modDir != null ? new File(modDir, "java" + File.separator + "build" + File.separator + "hot") : null;
        hotStamp = hot != null ? new File(hot, "stamp.txt") : null;
        KnoxHotJava.setHotDir(hot);
        if (watcher == null || !watcher.isAlive()) {
            Thread t = new Thread(KnoxHot::watch, "Knox DEV reloader");
            t.setDaemon(true);
            t.setPriority(Thread.MIN_PRIORITY);
            watcher = t;
            t.start();
        }
        String on = "lua";
        if (hot != null && KnoxHotJava.available()) on += ",java";
        if (KnoxHotJava.enhanced()) on += ",jbr";
        return on;
    }

    /** Disabling DEV between two Lua environments must also release the old
     * session's engine, pending commands and directory notifications. */
    @LuaMethod(name = "knoxHotStop", global = true)
    public static void knoxHotStop() {
        Thread thread = watcher;
        devOn = null; // read the marker afresh in the next environment
        if (thread == null && engine == null) return;
        watcher = null;
        if (thread != null) thread.interrupt();
        luaRoot = null;
        remoteIn = hotStamp = null;
        engine = null;
        synchronized (pending) { pending.clear(); }
    }

    /** What changed since the last ask, a line each ("lua\t<path>", "lang\t<path>", "cmd", "java"); nil - nothing. */
    @LuaMethod(name = "knoxHotPoll", global = true)
    public static String knoxHotPoll() {
        if (!started()) return null;
        synchronized (pending) {
            if (pending.isEmpty()) return null;
            String s = String.join("\n", pending);
            pending.clear();
            return s;
        }
    }

    // ----------------------------------------------------------------------------------------
    // Lua files

    @SuppressWarnings("unchecked")
    private static List<ArrayList<LuaClosure>> eventLists() {
        List<ArrayList<LuaClosure>> out = new ArrayList<>();
        try {
            Field f = LuaEventManager.class.getDeclaredField("EventList");
            f.setAccessible(true);
            for (Event e : (ArrayList<Event>) f.get(null)) out.add(e.callbacks);
        } catch (Throwable t) {
            // (no lists: the handlers can't be swapped - the run still goes)
        }
        return out;
    }

    @SuppressWarnings("unchecked")
    private static List<String> eventNames() {
        List<String> out = new ArrayList<>();
        try {
            Field f = LuaEventManager.class.getDeclaredField("EventList");
            f.setAccessible(true);
            for (Event e : (ArrayList<Event>) f.get(null)) out.add(e.name);
        } catch (Throwable t) {
            // (by number then)
        }
        return out;
    }

    /** (a new one for each Lua of the game: going into a game and back to the menu the game makes its Lua anew) */
    private static KnoxHotEngine engine() {
        if (engine == null || engine.env != LuaManager.env) {
            engine = new KnoxHotEngine(LuaManager.env, KnoxHot::eventLists);
            engine.eventNames = KnoxHot::eventNames;
            if (luaRoot != null) engine.setKnoxRoot(luaRoot);
        }
        return engine;
    }

    /** What the game's tables hold now, before Knox's files (Knox_Hot.lua, the first of them, asks). */
    @LuaMethod(name = "knoxHotBaseline", global = true)
    public static int knoxHotBaseline() {
        devOn = null;
        if (!dev()) return 0;
        return engine().baseline();
    }

    /** The game's name of a file of its Lua (as `loaded` and the closures have it), or null. */
    private static String loadedName(String path) {
        for (String s : LuaManager.loaded) if (KnoxHotEngine.same(s, path)) return s;
        return null;
    }

    private static void clearCache(String field) {
        try {
            Field f = LuaManager.class.getDeclaredField(field);
            f.setAccessible(true);
            ((Map<?, ?>) f.get(null)).clear();
        } catch (Throwable t) {
            // (an older or newer game without it)
        }
    }

    /**
     * Runs a Lua file of Knox again (see KnoxHotEngine). Returns "ok\t<report>" or
     * "error\t<message and the Lua stack>"; a warning goes after the report on lines of its own.
     */
    @LuaMethod(name = "knoxHotRun", global = true)
    public static String knoxHotRun(String path) {
        if (!started()) return "error\toff";
        if (!knoxLua(path)) return "error\tnot a Lua file of Knox: " + path;
        KnoxHotEngine e = engine();
        String name = loadedName(path);
        boolean known = name != null;
        if (name == null) name = KnoxHotEngine.norm(path);
        String error = e.run(path, name, (f, args) -> {
            LuaReturn r = LuaManager.caller.protectedCall(LuaManager.thread, f, args);
            if (r.isSuccess()) {
                Object[] out = new Object[r.size() + 1];
                out[0] = Boolean.TRUE;
                for (int i = 0; i < r.size(); i++) out[i + 1] = r.get(i);
                return out;
            }
            String stack = r.getLuaStackTrace();
            Throwable j = r.getJavaException();
            return new Object[] {Boolean.FALSE, r.getErrorString(), (stack != null ? stack : "") + (j != null ? "\n" + j : "")};
        });
        clearCache("luaFunctionMap");
        clearCache("luaTableMap");
        // Keep a failed reload's previous result. A new broken file should
        // still be retried by require; a successful nil replaces an old return.
        if (error == null) {
            if (!known) LuaManager.loaded.add(name);
            if (e.lastReturn != null) LuaManager.loadedReturn.put(name, e.lastReturn);
            else LuaManager.loadedReturn.remove(name);
        }
        StringBuilder sb = new StringBuilder();
        sb.append(error == null ? "ok\t" + e.lastReport : "error\t" + error);
        for (String w : e.warnings) sb.append("\nwarning\t").append(w);
        return sb.toString();
    }

    /** The translations read again (the game's own, as when its language is changed). */
    @LuaMethod(name = "knoxHotLang", global = true)
    public static String knoxHotLang() {
        if (!started()) return "error\toff";
        try {
            Translator.loadFiles();
            return "ok";
        } catch (Throwable t) {
            return "error\t" + t;
        }
    }

    // ----------------------------------------------------------------------------------------
    // Java

    /** The fast Java build's classes swapped in (KnoxHotJava): a line for each class. */
    @LuaMethod(name = "knoxHotJava", global = true)
    public static String knoxHotJava() {
        if (!started()) return "off\tthe DEV reloader is off";
        return KnoxHotJava.apply();
    }

    /** Is the fast Java build newer than what the game started with (asked once, at the start)? */
    @LuaMethod(name = "knoxHotJavaNewer", global = true)
    public static boolean knoxHotJavaNewer() {
        return started() && KnoxHotJava.newerThanJar();
    }
}
