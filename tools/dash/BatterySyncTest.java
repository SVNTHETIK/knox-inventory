import java.nio.ByteBuffer;
import zombie.core.network.ByteBufferReader;
import zombie.core.network.ByteBufferWriter;
import zombie.inventory.ItemContainer;
import zombie.inventory.types.DrainableComboItem;
import zombie.network.packets.ItemStatsPacket;
import zombie.scripting.objects.ItemTag;
import knox.java.KnoxBatterySync;

/** A real ItemStats round trip, with the isolated B42 setup used by CarKeyTest.
 * No instrumentation in this VM, so invoke the exit hook after processClient. */
public class BatterySyncTest {
    static int checks;
    static void expect(boolean ok, String m) {
        if (!ok) throw new AssertionError(m);
        ++checks;
    }
    static DrainableComboItem light(ItemContainer inv, int id) {
        var it = CarKeyTest.make(new DrainableComboItem("Base", "HandTorch", "HandTorch", "Item_Nails"), "Nails", id);
        it.setUseDelta(.006f);
        it.setTorchCone(true);
        it.setCurrentUses(0);
        inv.addItem(it);
        return it;
    }

    static ItemStatsPacket incoming(DrainableComboItem from, int uses) {
        NestedWire.server.use();
        from.setCurrentUses(uses);
        var outgoing = new ItemStatsPacket();
        outgoing.setData(from.getContainer(), from);
        ByteBuffer bytes = NestedWire.buffer.clear();
        outgoing.write(new ByteBufferWriter(bytes));
        NestedWire.a.use();
        var packet = new ItemStatsPacket();
        packet.parse(new ByteBufferReader(bytes.flip()), null);
        return packet;
    }

    static void arm(DrainableComboItem to) {
        to.setCurrentUses(0);
        KnoxBatterySync.knoxBatteryWatch(to, 20000);
    }

    static void receive(ItemStatsPacket packet) {
        packet.processClient(null);
        KnoxBatterySync.Client.exit(packet);
    }

    public static void main(String[] args) throws Exception {
        NestedWire.expose(NestedWire.serverLua);
        NestedWire.expose(NestedWire.clientLua);
        NestedWire.setup();
        var from = light(NestedWire.players[0].getInventory(), -77);
        NestedWire.a.use();
        var inv = NestedWire.a.owner.getInventory();
        var to = light(inv, -77);
        var sample = incoming(from, 56);
        sample.processClient(null);
        expect(from.getCurrentUses() == 56 && to.getCurrentUses() == 55, "stock 0.336 becomes 0.33");
        KnoxBatterySync.Client.exit(sample);
        expect(to.getCurrentUses() == 55, "unrelated item stats");
        arm(to);
        receive(sample);
        expect(to.getCurrentUses() == 55, "missing battery tags");
        to.getTags().add(ItemTag.FLASHLIGHT);
        to.setTorchCone(false);
        arm(to);
        receive(sample);
        expect(to.getCurrentUses() == 55, "non-light drainable");
        to.setTorchCone(true);
        arm(to);
        KnoxBatterySync.knoxBatteryWatch(to, 0);
        KnoxBatterySync.knoxBatteryWatch(to, 2000);
        receive(sample);
        expect(to.getCurrentUses() == 55, "cancel followed by complete");
        arm(to);
        KnoxBatterySync.knoxBatteryWatch(to, 2000);
        receive(sample);
        expect(to.getCurrentUses() == 56 && to.getCurrentUsesFloat() == from.getCurrentUsesFloat(), "late packet");
        receive(sample);
        expect(to.getCurrentUses() == 56, "duplicate packet");
        receive(incoming(from, 151));
        expect(to.getCurrentUses() == 150, "unrelated later use");
        arm(to);
        var other = light(inv, 99);
        var otherFrom = light(NestedWire.players[0].getInventory(), 99);
        receive(incoming(otherFrom, 56));
        expect(other.getCurrentUses() == 55 && to.getCurrentUses() == 0, "another light");
        receive(sample);
        expect(to.getCurrentUses() == 56, "still tracking original light");
        arm(to);
        var packet = incoming(from, 56);
        NestedWire.field(ItemStatsPacket.class, packet, "usedDelta", .335f);
        receive(packet);
        expect(to.getCurrentUses() == 55, "fraction mismatch");
        arm(to);
        packet = incoming(from, 56);
        NestedWire.field(ItemStatsPacket.class, packet, "uses", 167);
        receive(packet);
        expect(to.getCurrentUses() == 55, "invalid count");
        arm(to);
        sample.processClient(null);
        to.setCurrentUses(54);
        KnoxBatterySync.Client.exit(sample);
        expect(to.getCurrentUses() == 54, "a different result was not overwritten");
        arm(to);
        sample.processClient(null);
        NestedWire.server.use();
        KnoxBatterySync.Client.exit(sample);
        expect(to.getCurrentUses() == 55, "server side excluded");
        NestedWire.a.use();
        arm(to);
        var current = KnoxBatterySync.class.getDeclaredField("current");
        current.setAccessible(true);
        Object watch = current.get(null);
        NestedWire.field(watch.getClass(), watch, "until", System.nanoTime() - 1);
        receive(sample);
        expect(to.getCurrentUses() == 55 && current.get(null) == null, "expired");
        arm(to);
        var sameId = CarKeyTest.bag(inv, 101).getInventory();
        inv.DoRemoveItem(to);
        sameId.addItem(to);
        to.setCurrentUses(55);
        KnoxBatterySync.Client.exit(sample);
        expect(to.getCurrentUses() == 55, "item moved");
        sameId.DoRemoveItem(to);
        inv.addItem(to);
        arm(to);
        inv.DoRemoveItem(to);
        var replacement = light(inv, -77);
        receive(sample);
        expect(replacement.getCurrentUses() == 55 && to.getCurrentUses() == 0, "new object, same ID");
        to = replacement;
        for (float step : new float[]{.006f, .01f, .005f, .02f}) {
            from.setUseDelta(step);
            to.setUseDelta(step);
            for (int n = 0; n <= from.getMaxUses(); n++) {
                arm(to);
                packet = incoming(from, n);
                receive(packet);
                expect(to.getCurrentUses() == n && from.getCurrentUses() == n, "count " + n + " step " + step);
            }
        }
        System.out.println("Battery sync: " + checks + " pass, 0 fail");
    }
}
