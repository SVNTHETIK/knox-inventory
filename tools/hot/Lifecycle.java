import java.nio.file.*;
import java.util.*;
import knox.java.KnoxHotEngine;
import knox.java.KnoxLuaSource;
import se.krka.kahlua.vm.*;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import zombie.Lua.Event;

// The real event tables and hot reloader from hot/HotLuaTest, but follow
// them past OnGameStart and compare what is left with a fresh Lua load.
public class Lifecycle extends HotLuaTest {
    static String root, stubs, mode;
    static KnoxHotEngine engine;
    static int checks;
    static Object[] call(LuaClosure fn, Object... args) {
        Object[] result = runChunk(fn, args);
        if (!Boolean.TRUE.equals(result[0])) throw new AssertionError(mode+" "+Arrays.toString(result));
        return result;
    }
    static Object[] lua(String s) throws Exception {
        return call(LuaCompiler.loadstring(s, "modular", env));
    }
    static void expect(boolean v, String msg) {
        checks++;
        if (!v) fail(mode+" "+msg);
    }
    static void expect(String expr) throws Exception {
        expect(Boolean.TRUE.equals(lua("return ("+expr+")")[1]), expr);
    }
    static void scan(String[] args) throws Exception {
        stubs = norm(Path.of(args[0]).toAbsolutePath().toString());
        root = norm(Path.of(args[1]).toAbsolutePath().toString())+"/";
        files.clear();
        for (String sub : List.of("shared", "client")) {
            try (var stream = Files.walk(Path.of(root, sub))) {
                stream.filter(p -> p.toString().endsWith(".lua")).map(p -> norm(p.toString()))
                    .sorted(String.CASE_INSENSITIVE_ORDER).forEach(p -> files.put(
                        p.substring((root + sub + "/").length(),p.length()-4),p));
            }
        }
    }
    static void boot(String version, boolean multiplayer, String profile, String... extra) throws Exception {
        mode = (multiplayer ? "MP" : "SP")+" java="+version+" "+profile;
        setup(stubs);
        if (!version.equals("none")) lua("function knoxJavaVersion() return "+version+" end");
        env.rawset("KM_MP", multiplayer);
        lua("""
            function isClient() return KM_MP end
            local storage = getModStorage()
            function storage:reader(name)
                if name ~= "knox_settings.txt" then return nil end
                local i = 0
                return {readLine = function() i = i + 1 return KM_PROFILE[i] end, close = function() end}
            end
            function knoxApplyCursor() return true end
            function knoxFontCovers() return false end
            function getPlayerInventory() return nil end
            function getPlayerLoot() return nil end
            function getPlayerHotbar() return nil end
            function getPlayerContextMenu() return nil end
            function ISInventoryPage.onKeyPressed() end
            Events.OnKeyPressed.Add(ISInventoryPage.onKeyPressed)
            local core = getCore()
            function core:getVersionNumber() return "42.23.2" end
            function core:getGameMode() return KM_MP and "Multiplayer" or "Survival" end
            local tm = {}
            function tm:MeasureStringX(font, text) return #text * 7 end
            function tm:getFontHeight() return 15 end
            function getTextManager() return tm end
            JoypadState = {players = {}}
            """);
        profile(profile);
        for (String setup : extra) lua(setup);
        engine = new KnoxHotEngine(env,HotLuaTest::lists);
        engine.setKnoxRoot(root);
        loadAll(engine);
        if (!loadError.isEmpty()) throw new AssertionError(mode+" "+loadError);
        expect("not KnoxTheme.gameStarted");
        expect("KnoxTheme.active == "+version.equals("999"));
    }
    static void profile(String s) throws Exception {
        lua("KM_PROFILE={\""+s.replace(",","\",\"")+"\"}");
    }
    static void hot(String file) throws Exception {
        String path = files.get("Knox/Knox"+file);
        String err = engine.run(path,path,HotLuaTest::runChunk);
        if (err != null) throw new AssertionError(mode+" "+file+" "+err);
    }
    static int fire(String event, String file, Object... args) {
        int n = 0;
        for (Event e : events) if (e.name.equals(event)) for (LuaClosure fn : List.copyOf(e.callbacks)) {
            if (fromFile(fn, files.get("Knox/Knox"+file))) { call(fn,args); n++; }
        }
        return n;
    }
    static void enter() throws Exception {
        expect(fire("OnGameStart","Theme")==1,"single module startup");
        expect("KnoxTheme.gameStarted");
    }
    static Map<String,Integer> counts() {
        Map<String,Integer> result = new TreeMap<>();
        for (Event e : events) for (LuaClosure fn : e.callbacks) {
            String name=String.valueOf(KnoxLuaSource.path(fn));
            result.merge(e.name+"."+name.substring(name.lastIndexOf('/')+1),1,Integer::sum);
        }
        return result;
    }
    static void unchanged(Map<String,Integer> wanted, String label) {
        Map<String,Integer> diff = counts();
        wanted.forEach((k,v) -> diff.merge(k,-v,Integer::sum));
        diff.values().removeIf(x->x==0);
        expect(diff.isEmpty(),label+" event diff="+diff);
    }
    static void compare(String version, boolean mp, String profile) throws Exception {
        boot(version,mp,profile);
        enter();
        Map<String,Integer> wanted=counts();
        boot(version,mp,profile);
        hot("Theme");
        hot("Theme");
        enter();
        unchanged(wanted,"two menu theme saves");
        boot(version,mp,profile);
        hot("MenuNews");
        hot("Theme");
        hot("MenuNews");
        hot("Main");
        enter();
        unchanged(wanted,"interleaved menu saves");
        for (String name : files.keySet()) {
            String file = name.substring("Knox/Knox".length());
            hot(file);
            unchanged(wanted,"in-game "+file);
        }
    }
    static void switchCase(boolean mp, boolean current) throws Exception {
        String initial = current ? "" : "module.inventory=0,module.menu=0";
        String changed = current ? "module.inventory=0,module.menu=0" : "";
        boot("999",mp,initial);
        enter();
        expect("KnoxTheme.on('inventory') == "+current);
        lua("KnoxTheme.setModule('inventory',"+(!current)+"); KnoxTheme.setModule('menu',"+(!current)+")");
        profile(changed);
        Map<String,Integer> before=counts();
        hot("Theme");
        expect("KnoxTheme.on('inventory') == "+current+" and KnoxTheme.on('menu') == "+current);
        expect("KnoxTheme.moduleSaved('inventory') == "+(!current));
        hot("Main");
        unchanged(before,"changed settings pending until next world");
        boot("999",!mp,changed);
        enter();
        expect("KnoxTheme.on('inventory') == "+(!current)+" and KnoxTheme.on('menu') == "+(!current));
    }
    static void viewpoint(boolean modern) throws Exception {
        // Two generations of Viewpoint's interface. A fresh parts query resets
        // Java's per-world state. A DEV save inside that world must not do so.
        boot("999",modern,"","""
            KM_PLAYER={getPlayerNum=function() return 0 end}
            KM_HERE, KM_DOWN, KM_FAIL, KM_PROBES = true, false, false, 0
            function getSpecificPlayer() if KM_HERE then return KM_PLAYER end end
            function isMouseButtonDown() return KM_DOWN end
            function knoxCursorPress(down) KM_PRESSED = down end
            function knoxViewpointParts()
                KM_PROBES, KM_SEARCH = KM_PROBES + 1, false
                return "cursor rows|"
            end
            function knoxViewpointCursor(want) KM_CURSOR = want end
            function knoxViewpointSearch(on) KM_SEARCH = on end
            local function stock() return true end
            ViewpointLoot = {openWindow=stock,closeWindow=stock,select=stock,take=stock,takeAll=stock}
            ViewpointInventory = KM_MP and {open=stock,close=stock,release=stock,up=stock} or false
            function KM_OPEN()
                if KM_MP then return ViewpointInventory.open("screen") end
                return ViewpointLoot.openWindow(KM_PLAYER,{})
            end
            """);
        lua("""
            KnoxInspectWindow.list, KnoxContainerWindow.list, KnoxScreen.building = {}, {}, false
            KnoxTheme.animOn, KnoxSearch.on = function() return true end, function() return true end
            local function open()
                if KM_FAIL then error("test") end
                KnoxScreen.instance = {close=function() KnoxScreen.instance=nil end}
            end
            KnoxScreen.toggle, KnoxScreen.openWith = open, open
            """);
        enter();
        expect(fire("OnGameStart","Main")==2,"main hooks loaded");
        lua("KM_OPEN()");
        fire("OnPreUIDraw","Main");
        expect("KnoxScreen.instance and Knox.viewpointLookAfter and KM_CURSOR and KM_SEARCH");
        for (int i=0;i<2;i++) {
            hot("Compat");
            lua("KnoxCompat.knoxHotReload()");
            fire("OnPreUIDraw","Main");
            expect("KM_PROBES==1 and KM_CURSOR and KM_SEARCH");
        }
        lua("KnoxScreen.instance:close(); KM_HERE=false");
        fire("OnPreUIDraw","Main");
        expect("not KM_CURSOR and not Knox.viewpointLookAfter");
        lua("KM_HERE=true; KM_OPEN(); KM_DOWN=true");
        fire("OnPreUIDraw","Main");
        expect("KM_CURSOR and KM_PRESSED");
        hot("Main");
        lua("KnoxScreen.instance:close(); KM_DOWN=false");
        fire("OnPreUIDraw","Main");
        expect("not KM_CURSOR and not KM_PRESSED");
        lua("KM_FAIL=true; KM_OPEN()");
        fire("OnPreUIDraw","Main");
        expect("not KnoxScreen.instance and not Knox.viewpointLookAfter and not KM_CURSOR");
    }
    public static void main(String[] args) throws Exception {
        scan(args);
        compare("999",false,"");
        compare("999",true,"module.ingame=0");
        compare("100",false,"");
        compare("none",true,"");
        switchCase(false,true);
        switchCase(true,false);
        viewpoint(false);
        viewpoint(true);
        System.out.printf("lifecycle: %d passed, %d failed%n",checks-fails,fails);
        if (fails>0) System.exit(1);
    }
}
