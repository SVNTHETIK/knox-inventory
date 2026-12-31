package knox.java;

import java.lang.reflect.Field;
import java.util.List;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.objects.IsoDeadBody;

/** Third-person inspection, author 2026-12-31. Viewpoint picks a square
 * around the hips. The head and feet can lie outside it. Only assist a
 * miss, before LootMenu copies the target for both display and input. */
public final class KnoxBodyAim {
    private static Field third, found, ray, kind, object;
    private static boolean unavailable;

    private static void bind() throws ReflectiveOperationException {
        ClassLoader loader = ClassLoader.getSystemClassLoader();
        Class<?> targets = Class.forName("viewpoint.interact.LootTargets", false, loader);
        Class<?> target = Class.forName("viewpoint.interact.LootTargets$Target", false, loader);
        Class<?> aim = Class.forName("viewpoint.interact.LootAim", false, loader);
        if (KnoxWorldAnchor.field(aim, "BOX").getInt(null) != 9
                || KnoxWorldAnchor.field(targets, "BODY").getInt(null) != 1)
            throw new IllegalStateException("unknown Viewpoint body layout");
        found = KnoxWorldAnchor.field(targets, "found");
        ray = KnoxWorldAnchor.field(targets, "ray");
        kind = KnoxWorldAnchor.field(target, "kind");
        object = KnoxWorldAnchor.field(target, "object");
        third = KnoxWorldAnchor.field(Class.forName("viewpoint.core.View", false, loader), "thirdPerson");
    }

    public static int missed(float[] r, float[] boxes, int count, int walls, int previous, float from) {
        if (!KnoxViewpoint.panelOwned || unavailable || walls <= 0 || walls > count) return -1;
        try {
            if (third == null) bind();
            if (!third.getBoolean(null) || r != ray.get(null) || r.length < 6 || r[5] >= 0
                    || count > boxes.length / 9) return -1;
            // Only the current picker list: reach, floor, walls and MP loot
            // permissions have already been applied. Never add a new target.
            List<?> list = (List<?>) found.get(null);
            if (count != list.size()) return -1;
            int best = -1;
            float nearest = Float.MAX_VALUE;
            for (int i = 0; i < walls; i++) {
                Object candidate = list.get(i);
                if (kind.getInt(candidate) != 1 || !(object.get(candidate) instanceof IsoDeadBody body)) continue;
                int b = i * 9;
                // Intersect at mid-height. Keep the picker's near limit
                // behind the player and subtract map coordinates locally.
                float t = ((boxes[b+2] + boxes[b+5]) * .5f - r[2]) / r[5];
                if (!(t >= from)) continue;
                float x = (r[0] - body.getX()) + r[3] * t;
                float y = (r[1] - body.getY()) + r[4] * t;
                if (Math.abs(x) > 1.2f || Math.abs(y) > 1.2f) continue;
                // Same axis as IsoDeadBody.getGrabHeadPosition. Front/back
                // swaps its ends, so either pose uses the same segment.
                float angle = body.getAngle();
                float dx = (float) Math.cos(angle), dy = (float) Math.sin(angle);
                float along = Math.max(-.75f, Math.min(.75f, x * dx + y * dy));
                float sx = x - dx * along, sy = y - dy * along;
                // Allow the same 8 cm at the sides on first acquisition
                // that Viewpoint normally reserves for a retained target.
                boolean edge = Math.abs(x) <= (boxes[b+3] - boxes[b]) * .5f + .08f
                        && Math.abs(y) <= (boxes[b+4] - boxes[b+1]) * .5f + .08f;
                float margin = i == previous ? .08f : 0f;
                float radius = .36f + margin;
                float dist = sx * sx + sy * sy;
                if (!edge && dist > radius * radius) continue;
                float score = dist + .04f * along * along - margin * margin;
                if (score < nearest) {
                    nearest = score;
                    best = i;
                }
            }
            return best;
        } catch (ReflectiveOperationException | LinkageError | RuntimeException ignored) {
            unavailable = true;
            return -1;
        }
    }

    @Patch(className = "viewpoint.interact.LootAim", methodName = "pick")
    public static class Pick {
        @Patch.OnExit
        public static void exit(@Patch.Argument(0) float[] r, @Patch.Argument(1) float[] boxes,
                                @Patch.Argument(2) int count, @Patch.Argument(3) int walls,
                                @Patch.Argument(4) int previous, @Patch.Argument(5) float from,
                                @Patch.Return(readOnly = false) int result) {
            if (result < 0) result = KnoxBodyAim.missed(r, boxes, count, walls, previous, from);
        }
    }
}
