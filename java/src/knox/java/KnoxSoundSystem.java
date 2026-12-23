package knox.java;

import java.lang.reflect.Method;
import java.util.List;
import org.lwjgl.system.JNI;
import org.lwjgl.system.MemoryStack;

/** Author, 2026-12-21. Viewpoint can replace FMOD while reloading the menu.
 * It redirects play and group creation, but not the game's DSP factory.
 * Resolve the five DSP calls from the active provider, only at loading.
 * Never pass a DSP across mixers or release handles of a retired system. */
final class KnoxSoundSystem {
    private static long master;
    private static boolean checked;
    static KnoxSoundSystem active;
    static boolean unavailable;

    private final long system, create, setInt, setFloat, release, add;

    private static long address(Method resolve, String name) throws ReflectiveOperationException {
        long address = (long) resolve.invoke(null, name);
        if (address == 0) throw new IllegalStateException(name);
        return address;
    }

    KnoxSoundSystem(long core, Method resolve, long expected) throws ReflectiveOperationException {
        system = core;
        if (system == 0 || expected == 0) throw new IllegalStateException("FMOD not ready");
        try (MemoryStack stack = MemoryStack.stackPush()) {
            var out = stack.callocPointer(1);
            long get = address(resolve, "FMOD_System_GetMasterChannelGroup");
            if (JNI.callPPI(system, out.address(), get) != 0 || out.get(0) != expected)
                throw new IllegalStateException("Different sound system");
        }
        create = address(resolve, "FMOD_System_CreateDSPByType");
        setInt = address(resolve, "FMOD_DSP_SetParameterInt");
        setFloat = address(resolve, "FMOD_DSP_SetParameterFloat");
        release = address(resolve, "FMOD_DSP_Release");
        add = address(resolve, "FMOD_ChannelGroup_AddDSP");
    }

    private static KnoxSoundSystem viewpoint(long current) throws ReflectiveOperationException {
        ClassLoader cl = ClassLoader.getSystemClassLoader();
        Class<?> bridge;
        try {
            bridge = Class.forName("viewpoint.sound.SoundNatives", false, cl);
        } catch (ClassNotFoundException absent) {
            return null;
        }
        var bound = bridge.getDeclaredField("BOUND");
        bound.setAccessible(true);
        if (((List<?>) bound.get(null)).isEmpty()) return null;
        Method core = Class.forName("viewpoint.sound.FmodSystem", false, cl).getDeclaredMethod("core");
        Method resolve = Class.forName("viewpoint.sound.Fmod", false, cl).getDeclaredMethod("core", String.class);
        core.setAccessible(true);
        resolve.setAccessible(true);
        return new KnoxSoundSystem((long) core.invoke(null), resolve, current);
    }

    static void refresh() {
        if (zombie.core.Core.soundDisabled) return;
        long current = 0;
        KnoxSoundSystem next = null;
        boolean failed = false;
        try {
            current = fmod.javafmod.FMOD_System_GetMasterChannelGroup();
            if (current == 0) throw new IllegalStateException("FMOD not ready");
            next = viewpoint(current);
        } catch (Throwable problem) {
            failed = true;
            System.out.println("[Knox] radio mixer unavailable: " + problem);
        }
        if (checked && current == master && failed == unavailable &&
                (next == null ? active == null : active != null && active.system == next.system)) return;
        if (checked) KnoxMusic.forgetMixer();
        active = next;
        master = current;
        checked = true;
        unavailable = failed;
        if (next != null) System.out.println("[Knox] radio effects: Viewpoint mixer verified");
    }

    static void ensure() {
        if (!checked || unavailable) refresh();
    }

    long create(int type) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            var out = stack.callocPointer(1);
            return JNI.callPPI(system, type, out.address(), create) == 0 ? out.get(0) : 0L;
        }
    }

    int integer(long dsp, int index, int value) { return JNI.callPI(dsp, index, value, setInt); }
    int number(long dsp, int index, float value) { return JNI.callPI(dsp, index, value, setFloat); }
    int attach(long group, long dsp) { return JNI.callPPI(group, 0, dsp, add); }
    void release(long dsp) { JNI.callPI(dsp, release); }
}
