package knox.java;

import org.joml.Vector3f;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import zombie.vehicles.UI3DScene;

/** Camp wind, author 30 Dec 2026. Keep the scene, tree data and lifetime in
 *  Lua. Only the repeated arithmetic and vector writes move across the bridge. */
public final class KnoxTrees {
    private KnoxTrees() {}

    @LuaMethod(name = "knoxTrees", global = true)
    public static boolean knoxTrees(UI3DScene scene, KahluaTable trees, double t, double sway) {
        if (scene == null || trees == null) return false;
        try {
            double swell = 0.55 + 0.25 * Math.sin(t * 0.13) + 0.2 * Math.sin(t * 0.31 + 1.1);
            for (int i = 1, n = trees.len(); i <= n; ++i) {
                if (!(trees.rawget(i) instanceof KahluaTable o)
                        || !(o.rawget("id") instanceof String id)
                        || !(o.rawget("x") instanceof Double x)
                        || !(o.rawget("phase") instanceof Double phase)
                        || !(o.rawget("give") instanceof Double give)
                        || !(scene.fromLua1("getObjectRotation", id) instanceof Vector3f rotation)) return false;
                double yaw = o.rawget("yaw") instanceof Double y ? y : 0;
                double g = Math.max(0, Math.sin(t * 0.55 - x * 0.08 + 0.7));
                double gust = g * g * g;
                double lean = sway * give * (0.35 * Math.sin(t * 0.9 + phase) * swell + gust * 0.9 + 0.25 * swell);
                double twist = 0.4 * sway * give * Math.sin(t * 0.7 + phase * 1.7) * swell;
                rotation.set((float)twist, (float)yaw, (float)lean);
            }
            return true;
        } catch (RuntimeException | LinkageError incompatibleScene) {
            return false;
        }
    }
}
