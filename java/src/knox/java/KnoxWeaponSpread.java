package knox.java;

import java.lang.reflect.Field;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.inventory.types.HandWeapon;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.network.fields.ContainerID;
import zombie.network.packets.SyncHandWeaponFieldsPacket;

/** B42.23 loads parts without their stat changes. Range is serialized,
 * projectile spread isn't (author's SP/MP audit, 2026-12-30). */
public final class KnoxWeaponSpread {
    // Restrict the repair to the two vanilla shotguns and their own chokes.
    // A modded gun, barrel or extra spread modifier keeps its own behavior.
    private static float expected(HandWeapon gun) {
        String type = gun.getFullType();
        if (!"Base.Shotgun".equals(type) && !"Base.DoubleBarrelShotgun".equals(type)) return Float.NaN;
        var script = gun.getScriptItem();
        if (script == null || !"pz-vanilla".equals(script.getModID())) return Float.NaN;
        var choke = gun.getWeaponPart("Canon");
        var parts = gun.getAllWeaponParts();
        for (int i = 0; i < parts.size(); ++i) {
            var part = parts.get(i);
            if (part != choke && part.getSpreadModifier() != 0f) return Float.NaN;
        }
        float base = script.projectileSpread;
        if (choke == null) return base;
        String name = choke.getFullType();
        if (!"Base.ChokeTubeFull".equals(name) && !"Base.ChokeTubeImproved".equals(name)) return Float.NaN;
        var source = choke.getScriptItem();
        if (source == null || !"pz-vanilla".equals(source.getModID())) return Float.NaN;
        return base + choke.getSpreadModifier();
    }

    // Only update an unmodified old value that B42 itself left unchanged.
    // Repeated packets and future versions that apply the stat are no-ops.
    public static float before(HandWeapon gun) {
        if (gun == null) return Float.NaN;
        float old = gun.getProjectileSpread();
        return old == expected(gun) ? old : Float.NaN;
    }

    public static void after(HandWeapon gun, float old) {
        if (!Float.isFinite(old) || gun == null || gun.getProjectileSpread() != old) return;
        float next = expected(gun);
        if (Float.isFinite(next) && next != old) gun.setProjectileSpread(next);
    }

    @Patch(className = "zombie.inventory.types.HandWeapon", methodName = "load")
    public static class Load {
        @Patch.OnEnter
        public static void enter(@Patch.This HandWeapon gun, @Patch.Local("knoxSpread") float old) {
            old = KnoxWeaponSpread.before(gun);
        }

        @Patch.OnExit
        public static void exit(@Patch.This HandWeapon gun, @Patch.Local("knoxSpread") float old) {
            KnoxWeaponSpread.after(gun, old);
        }
    }

    // The owner receives a field sync on the existing instance, without
    // HandWeapon.load. Use the same ID lookup as B42's processClient.
    private static final class Fields {
        static final Field ROOT = field("containerId", ContainerID.class);
        static final Field ID = field("itemId", int.class);

        static Field field(String name, Class<?> type) {
            try {
                Field f = SyncHandWeaponFieldsPacket.class.getDeclaredField(name);
                return f.getType() == type && f.trySetAccessible() ? f : null;
            } catch (ReflectiveOperationException | RuntimeException ignored) { return null; }
        }
    }

    public static HandWeapon target(Object packet) {
        if (!GameClient.client || GameServer.server || !(packet instanceof SyncHandWeaponFieldsPacket)
                || Fields.ROOT == null || Fields.ID == null) return null;
        try {
            var id = (ContainerID)Fields.ROOT.get(packet);
            var root = id == null ? null : id.getContainer();
            if (root != null && root.getItemWithID(Fields.ID.getInt(packet)) instanceof HandWeapon gun) return gun;
        } catch (IllegalAccessException ignored) { }
        return null;
    }

    @Patch(className = "zombie.network.packets.SyncHandWeaponFieldsPacket", methodName = "processClient")
    public static class Sync {
        @Patch.OnEnter
        public static void enter(@Patch.This Object packet, @Patch.Local("knoxGun") HandWeapon gun,
                                 @Patch.Local("knoxSpread") float old) {
            gun = KnoxWeaponSpread.target(packet);
            old = KnoxWeaponSpread.before(gun);
        }

        @Patch.OnExit
        public static void exit(@Patch.Local("knoxGun") HandWeapon gun, @Patch.Local("knoxSpread") float old) {
            KnoxWeaponSpread.after(gun, old);
        }
    }
}
