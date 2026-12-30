import zombie.inventory.InventoryItem;
import zombie.inventory.ItemContainer;
import zombie.inventory.types.InventoryContainer;
import zombie.inventory.types.Key;
import zombie.characters.IsoPlayer;
import zombie.network.GameServer;
import zombie.network.GameClient;
import zombie.vehicles.BaseVehicle;
import knox.java.KnoxCarKey;

/** Author, 2026-12-30. Exercise SP hooks on B42's actual vehicle and
 * inventory classes, using the network tests' isolated character setup. */
public class CarKeyTest {
    static int checks;
    static void expect(boolean ok, String m) {
        if (!ok) throw new AssertionError(m);
        ++checks;
    }
    static <T extends InventoryItem> T make(T it, String name, int id) {
        var script = zombie.scripting.ScriptManager.instance.FindItem("Base." + name, false);
        it.setScriptItem(script);
        it.setRegistry_id(script);
        it.setID(id);
        it.setWeight(.05f);
        it.setActualWeight(.05f);
        return it;
    }

    static InventoryContainer bag(ItemContainer c, int id) {
        InventoryContainer b = make(new InventoryContainer("Base", "Bag", "Bag", "Item_Bag"), "Bag", id);
        b.getInventory().setCapacity(20);
        c.addItem(b);
        return b;
    }

    public static void main(String[] args) throws Exception {
        NestedWire.expose(NestedWire.serverLua);
        NestedWire.expose(NestedWire.clientLua);
        NestedWire.setup();
        GameServer.server = false;
        GameClient.client = false;
        IsoPlayer p = NestedWire.players[0];
        ItemContainer inv = p.getInventory();
        var v = new BaseVehicle(null);
        v.setKeyId(73);
        var driver = new BaseVehicle.Passenger();
        driver.character = p;
        NestedWire.field(BaseVehicle.class, v, "passengers", new BaseVehicle.Passenger[]{driver});
        expect(v.getDriver() == p, "driver");
        var b = bag(inv, 72);
        Key k = make(new Key("Base","Nails","Nails","Item_Nails"), "Nails", -91);
        k.setKeyId(73);
        b.getInventory().addItem(k);
        expect(inv.haveThisKeyId(73) == null, "vanilla ignores a backpack");
        expect(KnoxCarKey.deep(inv, 73) == k, "SP deep");
        GameClient.client = true;
        expect(KnoxCarKey.deep(inv, 73) == null, "client untouched");
        GameClient.client = false;
        GameServer.server = true;
        expect(KnoxCarKey.deep(inv, 73) == null, "server untouched");
        GameServer.server = false;
        // No instrumentation in the isolated VM. Let B42 see the key as it
        // does with a direct ring for the entry hook, then restore the bag.
        b.setType("KeyRing");
        KnoxCarKey.goingIn(v);
        b.setType("Bag");
        expect(Double.valueOf(b.getID()).equals(k.getModData().rawget(KnoxCarKey.FROM)), "top-level source remembered");
        v.setCurrentKey(k); v.keysContainerId = -1;
        KnoxCarKey.goingOut(v);
        expect(KnoxCarKey.leaving == k, "leaving key");
        v.setKeysInIgnition(false);
        KnoxCarKey.cameOut(v);
        expect(k.getContainer() == b.getInventory(), "SP back into backpack");
        expect(k.getModData().rawget(KnoxCarKey.FROM) == null, "origin released");
        InventoryContainer deep = b;
        for (int i = 0; i < 4; i++) deep = bag(deep.getInventory(), 80+i);
        deep.getInventory().addItem(k);
        expect(KnoxCarKey.deep(inv, 73) == k, "key below four levels");
        k.getModData().rawset(KnoxCarKey.FROM, (double) deep.getID());
        v.setCurrentKey(k);
        KnoxCarKey.goingOut(v);
        v.setKeysInIgnition(false);
        KnoxCarKey.cameOut(v);
        expect(k.getContainer() == deep.getInventory(), "exact deep return");
        k.getModData().rawset(KnoxCarKey.FROM, (double) deep.getID());
        v.setCurrentKey(k);
        deep.getInventory().setOnlyAcceptCategory("Food");
        KnoxCarKey.goingOut(v);
        v.setKeysInIgnition(false);
        KnoxCarKey.cameOut(v);
        expect(k.getContainer() == inv, "restricted bag leaves key in pocket");
        k.getModData().rawset(KnoxCarKey.FROM, (double) b.getID());
        v.setCurrentKey(k);
        inv.DoRemoveItem(b);
        KnoxCarKey.goingOut(v);
        v.setKeysInIgnition(false);
        KnoxCarKey.cameOut(v);
        expect(k.getContainer() == inv, "bag removed");
        expect(inv.getItemWithID(k.getID()) == k && !v.isKeysInIgnition(), "single exact key");
        System.out.println("SP key checks: " + checks + " pass, 0 fail");
    }
}
