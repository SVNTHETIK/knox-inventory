package knox.java;

import java.lang.reflect.Field;
import java.util.ArrayList;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.inventory.InventoryItem;
import zombie.inventory.ItemContainer;
import zombie.inventory.types.HandWeapon;
import zombie.inventory.types.IAlarmClock;
import zombie.inventory.types.InventoryContainer;
import zombie.iso.objects.IsoDeadBody;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.network.fields.ContainerID;
import zombie.network.packets.AddInventoryItemToContainerPacket;

/** B42.23 preserves an equipped bag on a corpse when receiving Add with
 * the same ID. It swaps in the new inventory but leaves both owner links
 * pointing at the discarded packet copy (author's MP audit, 2026-12-30). */
public final class KnoxBodyBag {
    private static final String MARKER = "knoxBodySnapshot";

    private static boolean snapshot(ItemContainer root, InventoryItem incoming) {
        return root != null && root.getParent() instanceof IsoDeadBody body && !body.isAnimal()
                && body.getContainer() == root && body.getStaticMovingObjectIndex() >= 0
                && incoming.hasModData() && incoming.getModData().rawget(MARKER) instanceof Double id
                && id == (double)body.getObjectIDAsLong();
    }

    public static void link(InventoryContainer bag, ItemContainer contents) {
        if (!GameClient.client || GameServer.server || contents == null || bag.getInventory() != contents
                || !(contents.getContainingItem() instanceof InventoryContainer incoming)
                || incoming == bag || incoming.getInventory() != contents || incoming.getContainer() != null
                || incoming.getID() != bag.getID()) return;
        String type = incoming.getFullType();
        if (type == null || !type.equals(bag.getFullType())) return;
        ItemContainer root = bag.getContainer();
        if (!snapshot(root, incoming) || root.getItemWithID(bag.getID()) != bag) return;
        contents.containingItem = bag;
        contents.inventoryContainer = bag;
        incoming.getModData().rawset(MARKER, null);
    }

    @Patch(className = "zombie.inventory.types.InventoryContainer", methodName = "setItemContainer")
    public static class Receive {
        @Patch.OnExit
        public static void exit(@Patch.This InventoryContainer bag, @Patch.Argument(0) ItemContainer contents) {
            KnoxBodyBag.link(bag, contents);
        }
    }

    // A client that did not have this bag receives it as a new item instead.
    // Leave its native links alone and keep the wire marker out of saves.
    public static void inserted(InventoryContainer bag, ItemContainer root) {
        if (GameClient.client && !GameServer.server && bag.getContainer() == root && snapshot(root, bag))
            bag.getModData().rawset(MARKER, null);
    }

    @Patch(className = "zombie.inventory.InventoryItem", methodName = "OnAddedToContainer")
    public static class Insert {
        @Patch.OnExit
        public static void exit(@Patch.This InventoryItem item, @Patch.Argument(0) ItemContainer root) {
            if (item instanceof InventoryContainer bag) KnoxBodyBag.inserted(bag, root);
        }
    }

    // B42 ignores a second Add for the body's weapon or watch. Removing
    // and re-adding it unequips it. Only accept marked X.publish snapshots
    // for the original item (author's MP audit, 2026-12-30).
    private static final class Fields {
        static final Field ROOT = field("containerId", ContainerID.class);
        static final Field ITEMS = field("items", ArrayList.class);

        static Field field(String name, Class<?> type) {
            try {
                Field f = AddInventoryItemToContainerPacket.class.getDeclaredField(name);
                return f.getType() == type && f.trySetAccessible() ? f : null;
            } catch (ReflectiveOperationException | RuntimeException ignored) { return null; }
        }
    }

    public static void equipment(Object packet) {
        if (!GameClient.client || GameServer.server || !(packet instanceof AddInventoryItemToContainerPacket)
                || Fields.ROOT == null || Fields.ITEMS == null) return;
        try {
            ContainerID id = (ContainerID)Fields.ROOT.get(packet);
            if (id == null || id.containerType != ContainerID.ContainerType.DeadBody) return;
            ItemContainer root = id.getContainer();
            var items = (ArrayList<?>)Fields.ITEMS.get(packet);
            if (items == null || items.size() != 1 || !(items.get(0) instanceof InventoryItem incoming)
                    || !(incoming instanceof HandWeapon || incoming instanceof IAlarmClock)
                    || !snapshot(root, incoming)) return;
            incoming.getModData().rawset(MARKER, null);
            InventoryItem current = root.getItemWithID(incoming.getID());
            if (current == null || current == incoming || current.getContainer() != root
                    || current.getFullType() == null || !current.getFullType().equals(incoming.getFullType())) return;
            if (incoming instanceof IAlarmClock alarm && current instanceof IAlarmClock clock) {
                if (clock.isAlarmSet() != alarm.isAlarmSet() || clock.getHour() != alarm.getHour()
                        || clock.getMinute() != alarm.getMinute()) {
                    clock.setAlarmSet(alarm.isAlarmSet());
                    clock.setHour(alarm.getHour());
                    clock.setMinute(alarm.getMinute());
                    root.setDrawDirty(true);
                }
                return;
            }
            if (!(current instanceof HandWeapon gun) || !(incoming instanceof HandWeapon source)) return;
            // Same fields affected by attach/detach. No item creation, no
            // hand or clothing change and no second onAttach/onDetach event.
            float spread = KnoxWeaponSpread.before(gun);
            gun.clearAllWeaponParts();
            for (var part : source.getAllWeaponParts()) gun.setWeaponPart(part);
            KnoxWeaponSpread.after(gun, spread);
            gun.setMaxRange(source.getMaxRange());
            gun.setMinRangeRanged(source.getMinRangeRanged());
            gun.setClipSize(source.getClipSize());
            gun.setReloadTime(source.getReloadTime());
            gun.setRecoilDelay(source.getRecoilDelay());
            gun.setAimingTime(source.getAimingTime());
            gun.setHitChance(source.getHitChance());
            gun.setMinAngle(source.getMinAngle());
            gun.setMinDamage(source.getMinDamage());
            gun.setMaxDamage(source.getMaxDamage());
            root.setDrawDirty(true);
            ((IsoDeadBody)root.getParent()).invalidateCorpse();
        } catch (IllegalAccessException ignored) { }
    }

    @Patch(className = "zombie.network.packets.AddInventoryItemToContainerPacket", methodName = "processClient")
    public static class Equipment {
        @Patch.OnExit
        public static void exit(@Patch.This Object packet) {
            KnoxBodyBag.equipment(packet);
        }
    }
}
