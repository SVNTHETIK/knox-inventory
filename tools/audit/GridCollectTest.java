import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

import knox.java.KnoxGridSnapshot;
import se.krka.kahlua.vm.JavaFunction;
import se.krka.kahlua.vm.KahluaTable;
import zombie.characters.IsoPlayer;
import zombie.entity.GameEntityFactory;
import zombie.entity.components.fluids.FluidContainer;
import zombie.inventory.InventoryItem;
import zombie.inventory.ItemContainer;
import zombie.inventory.types.Clothing;
import zombie.inventory.types.ComboItem;
import zombie.inventory.types.DrainableComboItem;
import zombie.inventory.types.Food;
import zombie.inventory.types.InventoryContainer;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.scripting.ScriptManager;
import zombie.scripting.objects.Item;
import zombie.scripting.objects.ItemType;

/** Author, 2026-12-30. Compare both routes through the actual KnoxGrid.build
 * on B42 objects and the game's own Lua VM. No game, saves or profiles. */
public class GridCollectTest {
    static short registry = 100;
    static int nextID = 11000;

    // Extend only this JVM's tiny NestedWire script registry. Geometry and
    // stack limits come from the mod's actual KnoxFootprintData.
    static Item definition(String name, boolean drain) {
        var base = ScriptManager.instance.moduleMap.get("Base");
        var defs = base.items.getScriptMap();
        var script = defs.get(name);
        if (script == null) {
            script = new Item();
            script.setModule(base);
            script.setName(name);
            script.setDisplayName(name);
            script.setRegistry_id(++registry);
            script.setItemType(drain ? ItemType.DRAINABLE : name.equals("Apple") ? ItemType.FOOD :
                    name.equals("Socks_Long") ? ItemType.CLOTHING : ItemType.NORMAL);
            defs.put(name, script);
        }
        return script;
    }

    static void fill(ItemContainer c, int count, String name, boolean md) {
        boolean drain = name.equals("Battery") || name.equals("Thread");
        Item script = definition(name, drain);
        for (int i = 0; i < count; ++i) {
            InventoryItem it;
            if (drain) {
                var cell = new DrainableComboItem("Base", name, name, "Item_" + name);
                cell.setUseDelta(.05f);
                cell.setCurrentUses(1 + i % 20);
                it = cell;
            } else if (name.equals("Apple")) {
                it = new Food("Base", name, name, "Item_" + name);
            } else if (name.equals("Socks_Long")) {
                it = new Clothing("Base", name, name, "Item_" + name, "Socks", "Socks");
            } else if (name.equals("Toolbox")) {
                it = new InventoryContainer("Base", name, name, "Item_" + name);
            } else {
                it = new ComboItem("Base", name, name, "Item_" + name);
            }
            CarKeyTest.make(it, name, ++nextID);
            it.setConditionMax(5);
            it.setCondition(5, false);
            if (name.equals("WaterBottle")) {
                GameEntityFactory.AddComponent(it, FluidContainer.CreateContainer());
                if (it.getFluidContainer() == null) throw new AssertionError("missing fluid container");
            }
            if (name.equals("9mmClip")) {
                it.setMaxAmmo(15);
                it.setCurrentAmmoCount(i % 16);
            }
            if (md) it.getModData().rawset("fixture", true);
            if (it.hasModData() != md || it.getScriptItem() != script || !it.getFullType().equals("Base." + name))
                throw new AssertionError("invalid " + name + " fixture");
            // Do not pay for a quadratic ID search when seeding 32,769 items.
            it.setContainer(c);
            c.getItems().add(it);
        }
    }

    public static void main(String[] args) throws Exception {
        Path root = Path.of(args[0]);
        var mod = root.resolve("42/media/lua/shared/Knox");
        NestedWire.expose(NestedWire.serverLua);
        NestedWire.expose(NestedWire.clientLua);
        NestedWire.setup();
        // B42 unregisters an equipped entity when it leaves a hand.
        NestedWire.field(zombie.entity.GameEntityManager.class, null, "engine", new zombie.entity.Engine());
        GameServer.server = GameClient.client = false;
        var env = NestedWire.env;
        var exp = NestedWire.clientLua.exp;
        String name = "knoxGridCollect";
        var method = KnoxGridSnapshot.class.getMethod(name, ItemContainer.class, IsoPlayer.class,
                KahluaTable.class, KahluaTable.class, KahluaTable.class, KahluaTable.class);
        exp.exposeGlobalClassFunction(env, KnoxGridSnapshot.class, method, name);
        for (String fn : List.of("knoxGridSnapshot", "knoxGridIcons")) {
            for (var m : KnoxGridSnapshot.class.getMethods()) {
                if (fn.equals(m.getName())) exp.exposeGlobalClassFunction(env, KnoxGridSnapshot.class, m, fn);
            }
        }

        var p = NestedWire.players[0];
        IsoPlayer.setLocalPlayer(0, p);
        env.rawset("owner", p);
        env.rawset("other", NestedWire.players[1]);
        env.rawset("pack", CarKeyTest.bag(p.getInventory(), 65).getInventory());
        env.rawset("shelf", NestedWire.a.shelf);
        env.rawset("fill", (JavaFunction) (f, n) -> {
            fill((ItemContainer) f.get(0), ((Double) f.get(1)).intValue(), (String) f.get(2), n < 4 || f.get(3) != Boolean.FALSE);
            return 0;
        });
        env.rawset("foreign", (JavaFunction) (f, n) -> {
            var c = (ItemContainer) f.get(0);
            String module = (String) f.get(1), id = (String) f.get(2);
            var m = new zombie.scripting.objects.ScriptModule();
            m.name = module;
            var script = new Item();
            script.setModule(m);
            script.setName(id);
            script.setDisplayName(id);
            script.setRegistry_id(++registry);
            script.setItemType(ItemType.NORMAL);
            var it = new ComboItem(module, id, id, "Item_" + id);
            it.setScriptItem(script);
            it.setRegistry_id(script);
            it.setID(++nextID);
            it.setConditionMax(5);
            it.setCondition(5, false);
            it.setWeight(.05f);
            it.setActualWeight(.05f);
            it.setContainer(c);
            c.getItems().add(it);
            it.getModData().rawset("fixture", true);
            if (!it.getFullType().equals(module + "." + id)) throw new AssertionError("foreign name");
            f.push(it);
            return 1;
        });
        env.rawset("clientMode", (JavaFunction) (f, n) -> {
            GameClient.client = f.get(0) == Boolean.TRUE;
            return 0;
        });
        env.rawset("hideType", (JavaFunction) (f, n) -> {
            ((InventoryItem) f.get(0)).getScriptItem().hidden = f.get(1) == Boolean.TRUE;
            return 0;
        });
        NestedWire.run("fixture", "require=function() end; KnoxStorage={available=function() return false end}; "
                + "KnoxTheme={switch=function() return false end}");
        for (String file : List.of("KnoxFootprintData", "KnoxBagShapes", "KnoxFootprint", "KnoxSort", "KnoxNet", "KnoxGrid"))
            NestedWire.run(file, Files.readString(mod.resolve(file + ".lua")));
        // Use the real profiler and its existing isolated settings and event fixture.
        NestedWire.run("profile", "perf='1'");
        NestedWire.run("stubs.lua", Files.readString(root.resolve("tools/perf/stubs.lua")));
        NestedWire.run("storage", "KnoxStorage={available=function() return true end, reader=getFileReader, "
                + "writer=getFileWriter, folder=function() return 'fixture' end}");
        NestedWire.run("KnoxPerf.lua", Files.readString(mod.resolve("KnoxPerf.lua")));
        NestedWire.run("grid_collect.lua", Files.readString(root.resolve("tools/audit/grid_collect.lua")));
        NestedWire.run("grid_view.lua", Files.readString(root.resolve("tools/audit/grid_view.lua")));
        NestedWire.run("KnoxGridView.lua", Files.readString(root.resolve("42/media/lua/client/Knox/KnoxGridView.lua")));
        NestedWire.run("grid_idle.lua", Files.readString(root.resolve("tools/audit/grid_idle.lua")));
        System.out.println("grid collect: " + ((Double) env.rawget("checked")).intValue() + " pass, 0 fail");
    }
}
