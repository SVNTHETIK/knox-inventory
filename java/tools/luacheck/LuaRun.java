import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayDeque;
import java.util.IdentityHashMap;

import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import se.krka.kahlua.vm.JavaFunction;
import se.krka.kahlua.vm.KahluaTable;
import se.krka.kahlua.vm.KahluaThread;
import se.krka.kahlua.vm.LuaCallFrame;
import se.krka.kahlua.vm.LuaClosure;

/**
 * Runs Lua files, in order, in one environment of the game's own Lua (Kahlua), outside the game:
 *   java -cp projectzomboid.jar LuaRun.java stubs.lua SomeModFile.lua test.lua name=value
 * Run it from the game's folder (Kahlua reads stdlib.lua from the working directory).
 * Only the language and its standard library are there - the game's API is whatever the first
 * files define (stubs). Added: readfile(path) -> text, writefile(path, text), nanotime(), finiteArgs(...), luaHolds(root, target), print to the
 * console; an argument "name=value" becomes a global string.
 */
public class LuaRun {
    // Does Lua still keep this object through a table or a captured local?
    // Check by identity without relying on GC timing or traversing Java objects.
    private static boolean holds(Object root, Object target) {
        if (root == null || target == null) throw new IllegalArgumentException("luaHolds: two non-nil objects required");
        var todo = new ArrayDeque<Object>();
        var seen = new IdentityHashMap<Object, Boolean>();
        java.util.function.Consumer<Object> add = obj -> {
            if ((obj == target || obj instanceof LuaClosure || obj instanceof KahluaTable)
                    && seen.put(obj, Boolean.TRUE) == null) todo.add(obj);
        };
        add.accept(root);
        while (!todo.isEmpty()) {
            Object value = todo.removeFirst();
            if (value == target) return true;
            if (value instanceof LuaClosure f) {
                for (var uv : f.upvalues) if (uv != null) add.accept(uv.getValue());
            } else if (value instanceof KahluaTable t) {
                var it = t.iterator();
                while (it.advance()) {
                    add.accept(it.getKey());
                    add.accept(it.getValue());
                }
                add.accept(t.getMetatable());
            }
        }
        return false;
    }

    public static void main(String[] args) throws Exception {
        J2SEPlatform platform = new J2SEPlatform();
        KahluaTable env = platform.newEnvironment();
        KahluaThread thread = new KahluaThread(platform, env);
        thread.debugOwnerThread = Thread.currentThread();   // the game sets it; pcall reads it
        env.rawset("readfile", (JavaFunction) (LuaCallFrame frame, int n) -> {
            try {
                frame.push(Files.readString(Path.of((String) frame.get(0)), StandardCharsets.UTF_8));
            } catch (Exception e) {
                frame.push(null);
            }
            return 1;
        });
        // (offline profiles: microseconds of a run - the game's Lua has no clock of its own)
        // Dash stubs check millions of draw arguments. Walk the frame once,
        // keeping nil and other non-number arguments legal (audit, 2026-12-13).
        env.rawset("finiteArgs", (JavaFunction) (LuaCallFrame frame, int n) -> {
            for (int i = 0; i < n; i++) {
                if (frame.get(i) instanceof Number v && !Double.isFinite(v.doubleValue())) {
                    frame.push(false);
                    return 1;
                }
            }
            frame.push(true);
            return 1;
        });
        env.rawset("luaHolds", (JavaFunction) (LuaCallFrame frame, int n) -> {
            frame.push(holds(frame.get(0), frame.get(1)));
            return 1;
        });
        env.rawset("nanotime", (JavaFunction) (LuaCallFrame frame, int n) -> {
            frame.push((double) System.nanoTime());
            return 1;
        });
        env.rawset("writefile", (JavaFunction) (LuaCallFrame frame, int n) -> {
            try {
                Files.writeString(Path.of((String) frame.get(0)), (String) frame.get(1), StandardCharsets.UTF_8);
            } catch (Exception e) {
                throw new RuntimeException(e);
            }
            return 0;
        });
        // Keep the entire report on a failed check. The individual .ps1
        // must fail too, even without checkall parsing the output.
        boolean[] failed = {false};
        env.rawset("__out", (JavaFunction) (LuaCallFrame frame, int n) -> {
            String line = String.valueOf(frame.get(0));
            if (line.equals("FAIL") || line.startsWith("FAIL ") || line.startsWith("FAIL\t")
                    || line.startsWith("FAIL:")) failed[0] = true;
            System.out.println(line);
            return 0;
        });
        String prelude = "print = function(...) local t = {} for i = 1, select('#', ...) do t[i] = tostring(select(i, ...)) end __out(table.concat(t, '\\t')) end";
        thread.pcall(LuaCompiler.loadstring(prelude, "prelude", env), new Object[0]);
        // name=value: a global string for the scripts (a path to read, a file to write), set before any file runs
        for (String a : args) {
            if (a.matches("^[A-Za-z_]\\w+=.*")) env.rawset(a.substring(0, a.indexOf('=')), a.substring(a.indexOf('=') + 1));
        }
        for (String a : args) {
            if (a.matches("^[A-Za-z_]\\w+=.*")) continue;
            // The suites stub require(). Load the same shared helpers as the game before
            // the first Knox file, including suites that only exercise a single client.
            Path script = Path.of(a).toAbsolutePath().normalize();
            Path folder = script.getParent();
            if (folder.endsWith("Knox")) {
                for (String helper : new String[]{"KnoxStorage", "KnoxSort"}) {
                    if (env.rawget(helper) != null || script.endsWith(helper + ".lua")) continue;
                    Path path = folder.resolve("../../shared/Knox/" + helper + ".lua").normalize();
                    if (!Files.isRegularFile(path)) continue;
                    var init = LuaCompiler.loadstring(Files.readString(path), helper + ".lua", env);
                    var result = thread.pcall(init, new Object[0]);
                    if (!Boolean.TRUE.equals(result[0])) throw new IllegalStateException(helper + ": " + result[1]);
                }
            }
            String src = Files.readString(script, StandardCharsets.UTF_8);
            LuaClosure c = LuaCompiler.loadstring(src, Path.of(a).getFileName().toString(), env);
            Object[] r = thread.pcall(c, new Object[0]);
            if (r.length > 0 && !Boolean.TRUE.equals(r[0])) {
                System.out.println("ERROR in " + a + ": " + (r.length > 1 ? r[1] : "?"));
                if (r.length > 2 && r[2] != null) System.out.println(r[2]);
                if (r.length > 3 && r[3] instanceof Throwable t) t.printStackTrace(System.out);
                System.exit(1);
            }
        }
        if (failed[0]) System.exit(1);
    }
}
