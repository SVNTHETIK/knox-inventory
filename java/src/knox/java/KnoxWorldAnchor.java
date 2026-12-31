package knox.java;

import java.lang.invoke.MethodHandle;
import java.lang.invoke.MethodHandles;
import java.lang.invoke.MethodType;
import java.lang.reflect.Field;
import java.util.List;

import zombie.characters.IsoPlayer;
import zombie.inventory.InventoryItem;
import zombie.iso.IsoObject;
import zombie.iso.Vector2;
import zombie.iso.objects.IsoWindow;
import zombie.iso.objects.IsoWindowFrame;
import zombie.iso.objects.IsoWorldInventoryObject;
import zombie.vehicles.BaseVehicle;
import zombie.vehicles.VehiclePart;

/**
 * Viewpoint inspection in the world (author, 2026-12-31). Game thread only.
 * Use the box Viewpoint actually picked, including its rotated vehicle
 * footprint. The ray chooses a face on arrival, never a new pixel per frame.
 * In the picker's coordinates X/Y are map tiles and Z is already in metres.
 */
final class KnoxWorldAnchor {
    private final Field target, aims, kind, object, item, found, boxes, ray;
    private final MethodHandle same;
    private final Vector2 area = new Vector2();
    private int index = -1, generation;
    private boolean valid;
    private long nextPart;
    private String partArea;
    private float localX, localY, localZ, nx, ny;
    float x, y, z;
    boolean window;

    static Field field(Class<?> owner, String name) throws ReflectiveOperationException {
        Field f = owner.getDeclaredField(name);
        f.setAccessible(true);
        return f;
    }

    KnoxWorldAnchor() throws ReflectiveOperationException {
        ClassLoader loader = ClassLoader.getSystemClassLoader();
        Class<?> menu = Class.forName("viewpoint.interact.LootMenu", false, loader);
        Class<?> picker = Class.forName("viewpoint.interact.LootTargets", false, loader);
        Class<?> shape = Class.forName("viewpoint.interact.LootBoxes", false, loader);
        target = field(menu, "target");
        aims = field(menu, "aims");
        Class<?> t = target.getType();
        kind = field(t, "kind");
        object = field(t, "object");
        item = field(t, "item");
        found = field(picker, "found");
        ray = field(picker, "ray");
        boxes = field(shape, "boxes");
        if (field(Class.forName("viewpoint.interact.LootAim", false, loader), "BOX").getInt(null) != 9)
            throw new IllegalStateException("unknown Viewpoint pick boxes");
        same = MethodHandles.privateLookupIn(t, MethodHandles.lookup())
                .findVirtual(t, "same", MethodType.methodType(boolean.class, t))
                .asType(MethodType.methodType(boolean.class, Object.class, Object.class));
    }

    // The target in LootMenu is a copy. The candidates are pooled, can
    // change order, and two sides of the same wall can share an IsoObject.
    private int locate(Object active) throws Throwable {
        List<?> list = (List<?>) found.get(null);
        if (index >= 0 && index < list.size() && (boolean) same.invokeExact(active, list.get(index))) return index;
        for (int i = 0; i < list.size(); i++)
            if ((boolean) same.invokeExact(active, list.get(i))) return i;
        return -1;
    }

    boolean update(boolean fresh, boolean freeze) throws Throwable {
        if (freeze) return valid;  // outgoing or waiting for the new target to settle
        Object active = target.get(null);
        int serial = aims.getInt(null);
        boolean changed = fresh || !valid || serial != generation;
        if (changed) {
            valid = false;
            generation = serial;
            partArea = null;
            nextPart = 0;
        }
        if (active == null) return false;
        index = locate(active);
        if (index < 0) return valid;
        int i = index * 9;
        float[] b = (float[]) boxes.get(null);
        float[] r = (float[]) ray.get(null);
        if (i + 8 >= b.length || r.length < 6) return false;
        float halfX = (b[i+3] - b[i]) * .5f, halfY = (b[i+4] - b[i+1]) * .5f, h = b[i+5] - b[i+2];
        if (!(halfX >= 0 && halfY >= 0 && h >= 0 && halfX < 50 && halfY < 50 && h < 50)) return false;
        float cx = b[i] + halfX, cy = b[i+1] + halfY, floor = b[i+2];
        float c = b[i+6], s = b[i+7];
        int type = kind.getInt(active);
        // Author 2026-12-31. Keep the same window classification as the
        // Lua header, including broken panes and the frame on either side.
        if (changed) {
            Object obj = type == 2 || type == 4 ? object.get(active) : null;
            window = obj instanceof IsoWindow || obj instanceof IsoWindowFrame
                    || obj instanceof IsoObject tile && tile.isWindow();
        }
        if (type == 0 && item.get(active) instanceof InventoryItem it) {
            IsoWorldInventoryObject dropped = it.getWorldItem();
            if (dropped != null) {
                cx = dropped.getX() + dropped.xoff;
                cy = dropped.getY() + dropped.yoff;
                floor = (dropped.getZ() + dropped.zoff) * 2.4494896f;
                h = .3f;
            }
        }
        BaseVehicle car = type == 3 && object.get(active) instanceof BaseVehicle v ? v : null;
        if (car != null && System.nanoTime() >= nextPart) {
            nextPart = System.nanoTime() + 120_000_000L;
            // Same interaction area as ViewpointInteract.harvestVehicle.
            VehiclePart part = car.getUseablePart(IsoPlayer.getInstance());
            String id = part == null ? null : part.getArea();
            if (!java.util.Objects.equals(id, partArea)) {
                partArea = id;
                changed = true;
            }
        }
        float ex = (r[0] - cx) * c + (r[1] - cy) * s;
        float ey = (r[1] - cy) * c - (r[0] - cx) * s;
        // Only a side-mounted anchor needs to change faces when walking behind it.
        if (changed || (ex - localX) * nx + (ey - localY) * ny < -.18f && r[2] - floor < h + .3f) {
            Vector2 a = car == null || partArea == null ? null : car.getAreaCenter(partArea, area);
            float ax = a == null ? 0 : (a.x - cx) * c + (a.y - cy) * s;
            float ay = a == null ? 0 : (a.y - cy) * c - (a.x - cx) * s;
            place(type, halfX, halfY, h, ex, ey, r[2] - floor,
                    r[3] * c + r[4] * s, r[4] * c - r[3] * s, r[5], ax, ay);
        }
        // Carry the local point with the picked model, even as the vehicle turns.
        x = cx + localX * c - localY * s;
        y = cy + localY * c + localX * s;
        z = floor + localZ;
        valid = Float.isFinite(x + y + z);
        return valid;
    }

    private static float clamp(float x, float lo, float hi) {
        return Math.max(lo, Math.min(hi, x));
    }

    private static float entry(float eye, float direction, float radius) {
        if (Math.abs(direction) < .0001f) return -Float.MAX_VALUE;
        return (Math.copySign(-radius, -direction) - eye) / direction;
    }

    // Intersect in box space. Keep the header fixed when the grid unfolds.
    // Low objects get an anchor over the top, tall ones a point just
    // clear of the front. A car's usable area wins over its large aim box.
    private void place(int type, float w, float d, float h, float ex, float ey, float ez,
                       float dx, float dy, float dz, float ax, float ay) {
        float tx = entry(ex, dx, w), ty = entry(ey, dy, d);
        float tz = dz < -.0001f ? (h - ez) / dz : -Float.MAX_VALUE;
        float t = Math.max(0, Math.max(Math.max(tx, ty), tz));
        float hitX = clamp(ex + t * dx, -w, w), hitY = clamp(ey + t * dy, -d, d);
        boolean areaHit = Math.abs(ax) + Math.abs(ay) > .01f;
        boolean top = type == 0 || type == 1 || type == 7 || type == 8 || h < .48f
                || !areaHit && tz >= 0 && tz >= Math.max(tx, ty);
        if (top) {
            localX = type == 0 || type == 1 ? 0 : hitX * .70f;
            localY = type == 0 || type == 1 ? 0 : hitY * .70f;
            localZ = h + .18f;
            if (type == 0 || type == 1) localZ = h + .06f;
            nx = ny = 0;
            return;
        }
        boolean xFace = areaHit ? Math.abs(ax) - w > Math.abs(ay) - d : tx > ty;
        nx = xFace ? Math.copySign(1f, areaHit ? ax : ex) : 0;
        ny = xFace ? 0 : Math.copySign(1f, areaHit ? ay : ey);
        localX = xFace ? nx * (w + .07f) : clamp(areaHit ? ax : hitX * .72f, -w, w);
        localY = xFace ? clamp(areaHit ? ay : hitY * .72f, -d, d) : ny * (d + .07f);
        localZ = clamp(areaHit ? .90f : ez + t * dz, .40f, h - .04f);
    }
}
