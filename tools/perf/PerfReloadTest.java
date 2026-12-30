import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayDeque;
import java.util.IdentityHashMap;
import java.util.List;

import knox.java.KnoxHotEngine;
import knox.java.KnoxLuaSource;
import se.krka.kahlua.vm.KahluaTable;
import se.krka.kahlua.vm.LuaClosure;

/** Real Event.callbacks + KnoxHotEngine and B42 Kahlua, with the profiler on (audit, 2026-12-30). */
public class PerfReloadTest {
    private static int passed;

    private static Object lua(String source, String file) throws Exception {
        LuaClosure chunk = KnoxLuaSource.compile(source, file, file, "KnoxInventory", HotLuaTest.env);
        Object[] result = HotLuaTest.runChunk(chunk, new Object[0]);
        if (!Boolean.TRUE.equals(result[0])) throw new AssertionError(file + ": " + result[1]);
        return result.length > 1 ? result[1] : null;
    }

    private static void check(String why, boolean ok) {
        if (!ok) throw new AssertionError(why);
        passed++;
    }

    private static void fire(String event) {
        for (var e : HotLuaTest.events) {
            if (!e.name.equals(event)) continue;
            for (LuaClosure fn : List.copyOf(e.callbacks)) {
                Object[] result = HotLuaTest.runChunk(fn, new Object[0]);
                if (!Boolean.TRUE.equals(result[0])) throw new AssertionError(event + ": " + result[1]);
            }
        }
    }

    // Include keys as well as captured locals. GC and the owner's lifetime
    // outside the profiler are irrelevant to whether this reference remains.
    private static boolean holds(Object root, Object target) {
        var queue = new ArrayDeque<Object>();
        var seen = new IdentityHashMap<Object, Boolean>();
        java.util.function.Consumer<Object> add = value -> {
            if ((value instanceof KahluaTable || value instanceof LuaClosure)
                    && seen.put(value, true) == null) queue.add(value);
        };
        add.accept(root);
        while (!queue.isEmpty()) {
            Object value = queue.removeFirst();
            if (value == target) return true;
            if (value instanceof LuaClosure fn) {
                for (Object x : KnoxHotEngine.upvaluesOf(fn)) add.accept(x);
            } else if (value instanceof KahluaTable t) {
                var it = t.iterator();
                while (it.advance()) {
                    add.accept(it.getKey());
                    add.accept(it.getValue());
                }
            }
        }
        return false;
    }

    private static String version(String v) {
        return """
            KnoxGridView = {}
            local label = '%s'
            function KnoxGridView.render() return label end
            function KnoxGridView.drawTile() return label end
            local vanilla = ISContextMenu.prerender
            function ISContextMenu.prerender() return label .. vanilla() end
            local function tick() LastTick = label end
            Events.OnTick.Add(tick)
            local function save() LastSave = label end
            function KnoxGridView.start() Events.OnSave.Add(save) end
            function KnoxGridView.stop() Events.OnSave.Remove(save) Events.OnTick.Remove(tick) end
            """.formatted(v);
    }

    private static void run(Path tmp, String perf, String sort, boolean outer) throws Exception {
        String root = HotLuaTest.norm(tmp.resolve("media/lua").toString()) + "/";
        Path file = Path.of(root + "client/Knox/KnoxGridView.lua");
        Files.createDirectories(file.getParent());
        String path = HotLuaTest.norm(file.toString());
        String self = root + "shared/Knox/KnoxPerf.lua";
        Path stubs = tmp.resolve("stubs.lua");
        Files.writeString(stubs, """
            KnoxStorage = {
                available = function() return true end,
                reader = function()
                    local line = "dev.perf=1"
                    return {readLine=function() local old=line line=nil return old end, close=function() end}
                end,
                folder = function() return "memory" end,
                writer = function() return {write=function() end, close=function() end} end
            }
            function getTimestampMs() return 100000 end
            local clock = 0
            function knoxPerfNow() clock=clock+1 return clock end
            """);
        HotLuaTest.setup(stubs.toString());
        for (String e : List.of("OnTick", "OnGameStart", "OnMainMenuEnter", "OnPreUIDraw",
                "OnPostUIDraw", "OnPlayerDeath", "OnCreatePlayer", "OnSave", "OnDisconnect")) HotLuaTest.addEvent(e);
        if (outer) lua("""
            for _, e in ipairs({Events.OnTick, Events.OnSave}) do
                local add, remove, wrappers = e.Add, e.Remove, {}
                e.Add = function(fn)
                    local w = function(...) return fn(...) end
                    wrappers[fn] = w
                    add(w)
                end
                e.Remove = function(fn) remove(wrappers[fn] or fn) wrappers[fn] = nil end
            end
            """, "foreign.lua");
        var engine = new KnoxHotEngine(HotLuaTest.env, HotLuaTest::lists);
        engine.setKnoxRoot(root);
        lua(sort, root + "shared/Knox/KnoxSort.lua");
        lua(perf, self);
        lua("ISContextMenu = {prerender = function() return '(game)' end}", "game.lua");
        engine.baseline();
        int baseTicks = HotScenario.count("OnTick"), baseSaves = HotScenario.count("OnSave");
        lua(version("A"), path);
        fire("OnGameStart");
        fire("OnPreUIDraw");
        lua("KnoxGridView.start() KnoxPerf.setDetail(true)", "setup");
        if (outer) lua("""
            local prior = ISContextMenu.prerender
            ISContextMenu.prerender = function() return 'outer' .. prior() end
            """, "foreign.lua");
        String active = "A";
        for (String v : List.of("B", "C", "D", "E", "failed", "F")) {
            Object before = lua("return KnoxGridView.drawTile", "check");
            Object old = lua("for _, s in pairs(KnoxPerf.timers) do return s.fn end", "check");
            boolean ok = !v.equals("failed");
            Files.writeString(file, version(v) + (ok ? "" : "error('interrupted')\n"));
            String err = engine.run(path, path, HotLuaTest::runChunk);
            check(v + ": expected outcome", (err == null) == ok);
            check(v + ": no warnings " + engine.warnings, engine.warnings.isEmpty());
            if (ok) active = v;
            fire("OnTick");
            fire("OnSave");
            check(v + ": single callbacks", HotScenario.count("OnTick") == baseTicks + 1
                && HotScenario.count("OnSave") == baseSaves + 1);
            check(v + ": correct revisions", active.equals(HotLuaTest.env.rawget("LastTick"))
                && active.equals(HotLuaTest.env.rawget("LastSave")));
            check(v + ": two registrations", Boolean.TRUE.equals(lua("return KnoxPerf.knoxHandlers == 2", "check")));
            check(v + ": ordinary and detailed wrappers", self.equals(lua("return getFilenameOfClosure(KnoxGridView.render)", "check"))
                && self.equals(lua("return getFilenameOfClosure(KnoxGridView.drawTile)", "check")));
            check(v + ": current methods", v.equals(lua("return KnoxGridView.drawTile()", "check"))
                && v.equals(lua("return KnoxGridView.render()", "check")));
            check(v + ": game method wrapped once", (v + (outer ? "outer" : "") + "(game)")
                .equals(lua("return ISContextMenu.prerender()", "check")));
            check(v + ": game method timed once", Boolean.TRUE.equals(lua("""
                local n = 0
                for k,r in pairs(KnoxPerf.recs) do
                    if string.find(k, "ISContextMenu.prerender", 1, true) then
                        n = n + r.calls
                        r.calls = 0
                    end
                end
                return n == 1
                """, "check")));
            check(v + ": old detail released", !holds(lua("return KnoxPerf.setDetail", "check"), before));
            if (ok) check(v + ": old callback released", old != null && !holds(lua("return KnoxPerf.timers", "check"), old));
        }
        lua("KnoxGridView.stop() KnoxPerf.setDetail(false)", "check");
        check("both callbacks removable", HotScenario.count("OnTick") == baseTicks && HotScenario.count("OnSave") == baseSaves);
        check("released all timer entries", Boolean.TRUE.equals(lua("for _ in pairs(KnoxPerf.timers) do return false end return KnoxPerf.knoxHandlers == 0", "check")));
        check("latest detail restored", path.equals(lua("return getFilenameOfClosure(KnoxGridView.drawTile)", "check")));
    }

    private static void availability(Path tmp, String perf, String sort) throws Exception {
        String root = HotLuaTest.norm(tmp.resolve("media/lua").toString()) + "/";
        for (String mode : List.of("server", "nojava", "denied", "unreadable", "badclose", "oldjava", "current")) {
            HotLuaTest.setup(tmp.resolve("stubs.lua").toString());
            HotLuaTest.addEvent("OnTick");
            HotLuaTest.addEvent("OnPreUIDraw");
            HotLuaTest.addEvent("OnSave");
            HotLuaTest.env.rawset("mode", mode);
            lua(sort, root + "shared/Knox/KnoxSort.lua");
            lua("""
                originalAdd, closed, read, writes, stats = Events.OnTick.Add, 0, 0, 0, 0
                function isServer() return mode == "server" end
                if mode == "nojava" then knoxPerfNow = nil end
                function getCore() return {getVersionNumber = function() return "42.24.1" end} end
                function knoxJavaVersion() return mode == "oldjava" and 180 or 251 end
                function knoxPerfHandlers() stats = stats + 1 return "handlers" end
                local line = "dev.perf=1"
                function KnoxStorage.reader()
                    read = read + 1
                    if mode == "denied" then error("open") end
                    return {
                        readLine = function()
                            if mode == "unreadable" then error("read") end
                            local old = line
                            line = nil
                            return old
                        end,
                        close = function()
                            closed = closed + 1
                            if mode == "badclose" then error("close") end
                        end
                    }
                end
                local writer = KnoxStorage.writer
                function KnoxStorage.writer(...) writes = writes + 1 return writer(...) end
                """, "state");
            String self = root + "shared/Knox/KnoxPerf.lua";
            lua(perf, self);
            lua(perf, self);
            fire("OnPreUIDraw");
            fire("OnSave");
            check(mode + ": settings read once, reader closed", Boolean.TRUE.equals(lua("""
                return read == (mode == 'server' and 0 or 1)
                    and closed == ((mode == 'server' or mode == 'denied') and 0 or 1)
                """, "check")));
            if (mode.equals("oldjava") || mode.equals("current")) {
                check(mode + ": one counter", HotScenario.count("OnTick") == 1 && HotScenario.count("OnPreUIDraw") == 1);
                check(mode + ": compatible Java stats only", Boolean.TRUE.equals(lua("return stats == (mode == 'current' and 1 or 0)", "check")));
            } else {
                check(mode + ": no wrapper or output", Boolean.TRUE.equals(lua("return not KnoxPerf.on and writes == 0 and Events.OnTick.Add == originalAdd", "check")));
                check(mode + ": no frame handler", HotScenario.count("OnTick") == 0 && HotScenario.count("OnPreUIDraw") == 0);
            }
        }
    }

    // The real Viewpoint layer, including the expanded item grid. The
    // crosshair fixture supplies the target, game methods and drawing sink.
    private static void view(Path mod, Path tmp, String perf, String sort) throws Exception {
        HotLuaTest.setup(tmp.resolve("stubs.lua").toString());
        Object events = HotLuaTest.env.rawget("Events");
        lua(Files.readString(mod.resolve("tools/crosshair/stubs.lua")), "game.lua");
        HotLuaTest.env.rawset("Events", events);
        for (String e : List.of("OnGameStart", "OnPreUIDraw", "OnPostUIDraw", "OnPostRender")) HotLuaTest.addEvent(e);
        lua("""
            function ISUIElement:addToUIManager() end
            function ISUIElement:setWantKeyEvents() end
            function ISUIElement:setAlwaysOnTop() end
            """, "ui.lua");
        String root = HotLuaTest.norm(mod.resolve("42/media/lua").toString()) + "/";
        lua(sort, root + "shared/Knox/KnoxSort.lua");
        lua(perf, root + "shared/Knox/KnoxPerf.lua");
        for (String file : List.of("KnoxCrosshairLook.lua", "KnoxCrosshair.lua")) {
            String path = root + "client/Knox/" + file;
            lua(Files.readString(Path.of(path)), path);
        }
        fire("OnGameStart");
        fire("OnPreUIDraw");
        lua("""
            VP.shown, VP.kind, VP.obj = true, 3, {}
            VP.containers = jlist({container({item("Apple"), item("Knife")}, "crate")})
            function frameCount(prefix)
                local n = 0
                for key, r in pairs(KnoxPerf.recs) do
                    if string.find(key, prefix, 1, true) == 1 then n = n + r.calls end
                end
                return n
            end
            function look()
                clock = clock + 16
                DRAWN.begin()
                KnoxCrosshair.layer:render()
                return not KnoxCrosshair.failed and STENCIL.level == 0
            end
            """, "target");
        for (boolean detail : List.of(false, true, false)) {
            lua("KnoxPerf.setDetail(" + detail + ") KnoxCrosshair.dirty = true", "switch");
            if (detail) lua("VP.wheel = 1", "inspect");
            check("live layer, detail=" + detail, Boolean.TRUE.equals(lua("""
                for _ = 1, 24 do if not look() then return false end end
                return KnoxCrosshair.owned and KnoxCrosshair.visible and KnoxCrosshair.count == 2
                """, "frames")));
            if (detail) check("expanded inspection", Boolean.TRUE.equals(lua("return KnoxCrosshair.expanded and #DRAWN.icons > 0", "check")));
            fire("OnPostUIDraw");
            fire("OnPreUIDraw");
        }
        check("one layer row per real frame, no OnPostRender needed", Boolean.TRUE.equals(lua(
            "return frameCount('KnoxCrosshairLayer.render (') == 72", "check")));
        for (String name : List.of("KnoxCrosshair.step", "KnoxCrosshair.paint", "KnoxCrosshairLook.layout", "KnoxCrosshairLook.draw"))
            check(name + " only in Detail", Boolean.TRUE.equals(lua("return frameCount('" + name + " (') == 24", "check")));
        check("grid builds visible", Boolean.TRUE.equals(lua("return frameCount('KnoxCrosshair.build (') > 0", "check")));
    }

    public static void main(String[] args) throws Exception {
        String perf = Files.readString(Path.of(args[0]));
        Path tmp = Path.of(args[1]);
        String sort = Files.readString(Path.of(args[2]));
        run(tmp, perf, sort, false);
        run(tmp, perf, sort, true);
        availability(tmp, perf, sort);
        view(Path.of(args[3]), tmp, perf, sort);
        System.out.println("perf reload: " + passed + " pass, 0 fail");
    }
}
