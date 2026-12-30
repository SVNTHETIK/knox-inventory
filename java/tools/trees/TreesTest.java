import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;

import knox.java.KnoxTrees;
import org.joml.Vector3f;
import se.krka.kahlua.converter.KahluaConverterManager;
import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import se.krka.kahlua.vm.*;
import zombie.Lua.LuaManager;
import zombie.vehicles.UI3DScene;

/** Run with the mod root, and optionally --bench. Real B42 scene objects,
 *  no renderer. Compare the saved angles after every frame, bit for bit. */
public final class TreesTest {
    final UI3DScene scene = new UI3DScene(null);
    final J2SEPlatform platform = new J2SEPlatform();
    final KahluaTable env = platform.newEnvironment();
    final KahluaThread thread = new KahluaThread(platform, env);
    final LuaClosure draw;
    final Vector3f[] angles;

    TreesTest(Path root, boolean fast) throws Exception {
        thread.debugOwnerThread = Thread.currentThread();
        var manager = new KahluaConverterManager();
        zombie.Lua.KahluaNumberConverter.install(manager);
        var expose = new LuaManager.Exposer(manager, platform, env);
        for (Class<?> type : new Class<?>[] {UI3DScene.class, Vector3f.class}) {
            expose.typeMap.put(type.getSimpleName(), type);
            expose.setExposed(type);
            expose.exposeLikeJava(type, env);
        }
        run(LuaCompiler.loadstring(Files.readString(root.resolve("tools/scene/stubs.lua")), "stubs", env));
        run(LuaCompiler.loadstring(Files.readString(root.resolve("42/media/lua/client/Knox/KnoxMenuScene.lua")),
                "KnoxMenuScene.lua", env));
        env.rawset("actualScene", scene);
        if (fast) {
            expose.exposeGlobalClassFunction(env, KnoxTrees.class, KnoxTrees.class.getMethod(
                "knoxTrees", UI3DScene.class, KahluaTable.class, double.class, double.class), "knoxTrees");
        }
        run(LuaCompiler.loadstring("""
            camp = setmetatable({width=1920, height=1080, camShift=0, cfg={eye={0,1.6,7.6}},
                scene={javaObject=actualScene}, addModel=function() return true end}, {__index=KnoxMenuScene})
            camp:addTrees()
            """, "camp", env));
        KahluaTable trees = (KahluaTable)((KahluaTable)env.rawget("camp")).rawget("trees");
        angles = new Vector3f[trees.len()];
        if (angles.length < 1) throw new AssertionError("no trees");
        for (int i = 0; i < angles.length; i++) {
            String id = (String)((KahluaTable)trees.rawget(i + 1)).rawget("id");
            scene.fromLua1("createBox", id);
            angles[i] = (Vector3f)scene.fromLua1("getObjectRotation", id);
        }
        if (fast) run(LuaCompiler.loadstring("assert(knoxTrees(actualScene, camp.trees, 0, 1.4))", "bridge", env));
        draw = LuaCompiler.loadstring("camp:swayTrees(...)", "frame", env);
    }

    void run(LuaClosure func, Object... args) {
        Object[] result = thread.pcall(func, args);
        if (!Boolean.TRUE.equals(result[0])) throw new AssertionError(Arrays.toString(result));
    }

    public static void main(String[] args) throws Exception {
        Path root = Path.of(args[0]);
        TreesTest slow = new TreesTest(root, false);
        TreesTest fast = new TreesTest(root, true);
        if (fast.angles.length != slow.angles.length) throw new AssertionError("different tree counts");
        for (int i = 0; i < 512; i++) {
            double t = i * 0.016 + (i / 100) * 14400;
            slow.run(slow.draw, t);
            fast.run(fast.draw, t);
            int j = Arrays.mismatch(slow.angles, fast.angles);
            if (j >= 0) throw new AssertionError("time " + t + " tree " + j + ": " +
                    slow.angles[j] + " != " + fast.angles[j]);
        }
        fast.env.rawset("ANIM_ON", false);
        fast.run(fast.draw, 8.1);
        if (!Arrays.equals(slow.angles, fast.angles)) throw new AssertionError("disabled animation moved");
        System.out.println("trees: " + fast.angles.length * 512 + " identical rotations, disabled still, all passed");
        if (args.length > 1) {
            var bean = (com.sun.management.ThreadMXBean)java.lang.management.ManagementFactory.getThreadMXBean();
            int n = 1200;
            for (var vm : new TreesTest[] {slow, fast}) {
                vm.env.rawset("ANIM_ON", true);
                for (int i = 0; i < n; i++) vm.run(vm.draw, i / 60.);
                for (int r = 0; r < 5; r++) {
                    long bytes = bean.getCurrentThreadAllocatedBytes();
                    long start = System.nanoTime();
                    for (int i = 0; i < n; i++) vm.run(vm.draw, i / 60.);
                    long elapsed = System.nanoTime() - start;
                    bytes = bean.getCurrentThreadAllocatedBytes() - bytes;
                    System.out.printf("%s %.3f us, %d bytes/frame%n",
                        vm == fast ? "Java" : "Lua", elapsed / n / 1000., bytes / n);
                }
            }
        }
    }
}
