import java.util.Collections;
import knox.java.KnoxGridSnapshot;
import se.krka.kahlua.vm.KahluaTable;
import zombie.characters.IsoPlayer;
import zombie.core.textures.Texture;
import zombie.inventory.ItemContainer;
import zombie.inventory.types.ComboItem;
import zombie.inventory.types.Food;
import zombie.network.GameClient;
import zombie.network.GameServer;

/** Author, 2026-12-30. Real B42 containers and mutable Kahlua tables. */
public class GridSnapshotTest {
    static int checks;
    static IsoPlayer player;
    static ItemContainer bag;
    static KahluaTable layout, types;

    static void expect(boolean ok, String why) {
        if (!ok) throw new AssertionError(why);
        ++checks;
    }

    static boolean snapshot(boolean record) {
        return KnoxGridSnapshot.knoxGridSnapshot(layout, bag, player, types, record);
    }

    static void change(KahluaTable table, String key, Object next) {
        Object old = table.rawget(key);
        table.rawset(key, next);
        expect(!snapshot(false), "missed " + key);
        table.rawset(key, old);
        expect(snapshot(false), "failed to restore " + key);
    }

    static void images() {
        KahluaTable placed = NestedWire.platform.newTable();
        layout.rawset("placed", placed);
        for (int i = 1; i <= 600; i++) placed.rawset(i, NestedWire.platform.newTable());
        var tile = (KahluaTable)placed.rawget(414);
        var item = bag.getItems().get(413);
        var icon = new Texture();
        item.setTexture(icon);
        var draw = NestedWire.platform.newTable();
        draw.rawset("hasTex", true);
        tile.rawset("draw", draw);
        tile.rawset("item", item);
        var items = NestedWire.platform.newTable();
        items.rawset(1, item);
        tile.rawset("items", items);
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, false), "never recorded");
        expect(KnoxGridSnapshot.knoxGridIcons(layout, null, true), "record");
        expect(KnoxGridSnapshot.knoxGridIcons(layout, null, false), "replay");
        tile.rawset("draw", null);
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, false), "appearance was invalidated");
        tile.rawset("draw", draw);
        item.setTexture(new Texture());
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, false), "icon changed");
        item.setTexture(icon);
        item.setFavorite(true, false);
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, false), "favourite");
        item.setFavorite(false, false);
        item.setItemHeat(1.75f);
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, false), "heated");
        item.setItemHeat(1);
        items.rawset(2, item);
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, false), "stack");
        items.rawset(2, null);
        item.getModData().rawset("knoxLock", true);
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, false), "SP lock");
        var locks = NestedWire.platform.newTable();
        expect(KnoxGridSnapshot.knoxGridIcons(layout, locks, false), "neighbour in MP");
        locks.rawset((double)item.getID(), true);
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, locks, false), "MP lock");
        item.getModData().rawset("knoxLock", null);
        for (String key : new String[]{"level", "heat", "done", "fav", "locked", "broken", "iconOpaque"}) {
            draw.rawset(key, true);
            expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, false), "cached " + key);
            draw.rawset(key, null);
        }
        expect(KnoxGridSnapshot.knoxGridIcons(layout, null, false), "clean after temporary effects");
    }

    static void stackLocks() {
        var stack = NestedWire.platform.newTable();
        var locks = NestedWire.platform.newTable();
        for (int i = 1; i <= 2103; ++i) {
            var item = CarKeyTest.make(new ComboItem("Base", "Nails", "Nails", "Item_Nails"), "Nails", Integer.MIN_VALUE + i);
            stack.rawset(i, item);
        }
        var tail = (ComboItem) stack.rawget(2103);
        expect(!KnoxGridSnapshot.knoxStackLocked(stack, null), "plain SP stack");
        tail.getModData().rawset("knoxLock", true);
        expect(KnoxGridSnapshot.knoxStackLocked(stack, null), "saved SP lock on tail");
        expect(!KnoxGridSnapshot.knoxStackLocked(stack, locks), "MP ignores SP marker");
        locks.rawset((double)tail.getID(), true);
        expect(KnoxGridSnapshot.knoxStackLocked(stack, locks), "MP lock on tail");
        stack.rawset(2103, CarKeyTest.make(new ComboItem("Base", "Nails", "Nails", "Item_Nails"), "Nails", 123));
        expect(!KnoxGridSnapshot.knoxStackLocked(stack, locks), "tail replaced without resizing");
        stack.rawset(23, tail);
        expect(KnoxGridSnapshot.knoxStackLocked(stack, locks), "moved within stack");
        locks.wipe();
        expect(!KnoxGridSnapshot.knoxStackLocked(stack, locks), "MP lock removed");
        stack.rawset(13, NestedWire.platform.newTable());
        expect(KnoxGridSnapshot.knoxStackLocked(stack, null) == null, "Lua item needs Lua fallback");
    }

    public static void main(String[] args) throws Exception {
        NestedWire.expose(NestedWire.serverLua);
        NestedWire.expose(NestedWire.clientLua);
        NestedWire.setup();
        GameServer.server = GameClient.client = false;
        player = NestedWire.players[0];
        stackLocks();
        bag = CarKeyTest.bag(player.getInventory(), 65).getInventory();
        types = NestedWire.platform.newTable();
        types.rawset("Base.Nails", Boolean.TRUE);
        layout = NestedWire.platform.newTable();
        expect(!snapshot(true), "empty");
        for (int i = 0; i < 600; ++i) {
            var it = CarKeyTest.make(new ComboItem("Base", "Nails", "Nails", "Item_Nails"), "Nails", i + 100);
            it.setCondition(5, false);
            KahluaTable pos = NestedWire.platform.newTable();
            pos.rawset("k", "i65");
            pos.rawset("x", (double)(i % 10));
            pos.rawset("y", (double)(i / 10));
            it.getModData().rawset("knox", pos);
            bag.addItem(it);
        }
        var items = bag.getItems();
        expect(items.size() == 600, "fixture");
        expect(!snapshot(false), "no previous state");
        expect(snapshot(true) && snapshot(false), "stable");
        var item = items.get(413);
        var md = item.getModData();
        var p = (KahluaTable)md.rawget("knox");
        change(p, "k", "p");
        change(p, "x", 5.);
        change(p, "y", 42.);
        change(p, "r", 1.);
        change(md, "knoxS", "split");
        change(md, "knoxH", NestedWire.platform.newTable());
        change(md, "knoxP", NestedWire.platform.newTable());
        change(md, "knox", "invalid");
        change(types, "Base.Nails", null);
        Collections.swap(items, 0, 599);
        expect(!snapshot(false), "same-size reorder");
        Collections.swap(items, 0, 599);
        expect(snapshot(false), "order restored");
        int id = item.getID();
        item.setID(-77);
        expect(!snapshot(false), "new ID");
        item.setID(id);
        int condition = item.getCondition();
        item.setCondition(condition == 0 ? 1 : 0, false);
        expect(!snapshot(false), "condition");
        item.setCondition(condition, false);
        item.setAttachedSlot(0);
        expect(!snapshot(false) && !snapshot(true), "attached");
        item.setAttachedSlot(-1);
        expect(snapshot(false), "detached");
        var other = CarKeyTest.make(new ComboItem("Base", "Nails", "Nails", "Item_Nails"), "Nails", id);
        other.getModData().rawset("knox", p);
        other.setContainer(bag);
        items.set(413, other);
        expect(!snapshot(false), "different instance with same ID");
        var food = CarKeyTest.make(new Food("Base", "Snack", "Snack", "Item_Snack"), "Snack", 77);
        food.setContainer(bag);
        food.getModData().rawset("knox", p);
        types.rawset("Base.Snack", Boolean.TRUE);
        items.set(413, food);
        expect(!snapshot(false) && !snapshot(true), "no variable-item checks without a view");
        items.set(413, item);
        expect(snapshot(false), "clean after rejected candidates");
        images();
        var check = NestedWire.platform.newTable();
        layout.rawset("gridCheck", check);
        items.set(413, food);
        expect(snapshot(true) && check.len() == 1 && check.rawget(1) == food, "hand food to the Lua rules");
        expect(snapshot(false), "same variable item");
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, true), "stale tile after replacing item");
        var placed = (KahluaTable) layout.rawget("placed");
        var tile = (KahluaTable) placed.rawget(414);
        var draw = (KahluaTable) tile.rawget("draw");
        var members = (KahluaTable) tile.rawget("items");
        var plain = (KahluaTable) placed.rawget(413);
        var visible = items.get(412);
        visible.setTexture(new Texture());
        var single = NestedWire.platform.newTable();
        single.rawset(1, visible);
        plain.rawset("items", single);
        plain.rawset("item", visible);
        plain.rawset("draw", draw);
        members.rawset(1, food);
        tile.rawset("item", food);
        tile.rawset("draw", null);
        expect(KnoxGridSnapshot.knoxGridIcons(layout, null, true), "only plain item has been drawn");
        expect(KnoxGridSnapshot.knoxGridIcons(layout, null, false), "food out of view");
        tile.rawset("draw", NestedWire.platform.newTable());
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, false), "scrolled to food");
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, true), "food never replayed");
        tile.rawset("draw", null);
        visible.setMaxAmmo(15);
        expect(!KnoxGridSnapshot.knoxGridIcons(layout, null, true), "magazine without a level");
        visible.setMaxAmmo(0);
        check.rawset(1, item);
        expect(!snapshot(false), "wrong variable item");
        check.wipe();
        expect(!snapshot(false), "missing rules");
        items.set(413, item);
        expect(snapshot(true) && check.isEmpty() && snapshot(false), "back to plain");
        items.set(413, bag.getContainingItem());
        expect(!snapshot(true), "nested bags can grow");
        System.out.println("grid snapshot: " + checks + " pass, 0 fail");
    }
}
