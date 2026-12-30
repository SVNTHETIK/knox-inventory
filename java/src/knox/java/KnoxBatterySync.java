package knox.java;

import java.lang.ref.WeakReference;
import java.lang.reflect.Field;

import me.zed_0xff.zombie_buddy.Patch;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.characters.IsoPlayer;
import zombie.inventory.InventoryItem;
import zombie.inventory.ItemContainer;
import zombie.inventory.types.DrainableComboItem;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.network.fields.ContainerID;
import zombie.network.packets.ItemStatsPacket;
import zombie.scripting.objects.ItemTag;

/** Author, 2026-12-30. ItemStats in B42.23 carries the exact count and
 * its float equivalent. Reading only (int)(maxUses * usedDelta) loses
 * one use on a hand torch (56 * .006f -> .336f, .336f * 166 -> 55).
 * Only the local player's own Knox InsertBattery arms this correction. */
public final class KnoxBatterySync {
    public KnoxBatterySync() {}

    private static final int TIMEOUT = 20_000;
    private static volatile Watch current;

    private static final class Watch extends WeakReference<DrainableComboItem> {
        final WeakReference<ItemContainer> inventory;
        final int id;
        volatile long until = System.nanoTime() + TIMEOUT * 1_000_000L;
        int confirmed;

        Watch(DrainableComboItem item, ItemContainer inv) {
            super(item);
            inventory = new WeakReference<>(inv);
            id = item.getID();
        }
    }

    private static boolean local(ItemContainer inv) {
        return GameClient.client && !GameServer.server && inv != null
            && inv.getParent() instanceof IsoPlayer p && p.isLocalPlayer()
            && !p.isDead() && p.getInventory() == inv;
    }

    @LuaMethod(name = "knoxBatteryWatch", global = true)
    public static void knoxBatteryWatch(InventoryItem item, int ms) {
        if (ms == TIMEOUT) {
            if (item instanceof DrainableComboItem light && light.isTorchCone() && light.getCurrentUses() == 0
                    && (light.hasTag(ItemTag.FLASHLIGHT) || light.hasTag(ItemTag.USES_BATTERY))
                    && local(light.getContainer())) current = new Watch(light, light.getContainer());
            return;
        }
        // B42 calls onComplete after onCancel too. It may shorten an active
        // watch (for a late packet), never create or extend one.
        Watch w = current;
        if (w == null || w.get() != item) return;
        if (ms <= 0) current = null;
        else w.until = Math.min(w.until, System.nanoTime() + ms * 1_000_000L);
    }

    // Package-private packet fields. Cache once, only on the first watched
    // response. An incompatible game build keeps the original B42 result.
    private static final class Fields {
        static final Field ID = field("id", int.class), USES = field("uses", int.class),
            DELTA = field("usedDelta", float.class), CONTAINER = field("containerId", ContainerID.class);
        static final boolean ready = ID != null && USES != null && DELTA != null && CONTAINER != null;

        private static Field field(String name, Class<?> type) {
            try {
                Field f = ItemStatsPacket.class.getDeclaredField(name);
                return f.getType() == type && f.trySetAccessible() ? f : null;
            } catch (ReflectiveOperationException | RuntimeException ignored) { return null; }
        }
    }

    public static void received(Object packet) {
        Watch w = current;
        if (w == null) return;
        DrainableComboItem item = w.get();
        ItemContainer inv = w.inventory.get();
        if (item == null || System.nanoTime() - w.until >= 0 || !local(inv) || item.getContainer() != inv) {
            current = null;
            return;
        }
        if (!Fields.ready || !(packet instanceof ItemStatsPacket)) return;
        try {
            if (Fields.ID.getInt(packet) != w.id || item.getID() != w.id) return;
            ContainerID address = (ContainerID)Fields.CONTAINER.get(packet);
            if (address == null || address.getContainer() != inv || inv.getItemWithID(w.id) != item) return;
            int uses = Fields.USES.getInt(packet), max = item.getMaxUses();
            float fraction = Fields.DELTA.getFloat(packet);
            if (uses <= 0 || uses > max || (w.confirmed != 0 && w.confirmed != uses)
                    || !(fraction > 0 && fraction <= 1) || fraction != uses * item.getUseDelta()) return;
            // Accept duplicates of this reply only. No item or packet is
            // sent back: setCurrentUses just updates uses and local weight.
            w.confirmed = uses;
            if (item.getCurrentUses() == uses - 1 && (int)(max * fraction) == uses - 1) item.setCurrentUses(uses);
        } catch (ReflectiveOperationException | RuntimeException ignored) {
            current = null;
        }
    }

    @Patch(className = "zombie.network.packets.ItemStatsPacket", methodName = "processClient")
    public static class Client {
        @Patch.OnExit
        public static void exit(@Patch.This Object packet) {
            KnoxBatterySync.received(packet);
        }
    }
}
