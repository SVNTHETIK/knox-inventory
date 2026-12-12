package knox.java;

import java.io.IOException;
import java.lang.reflect.Constructor;
import java.lang.reflect.Field;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;

import org.luaj.kahluafork.compiler.FuncState;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import se.krka.kahlua.vm.KahluaTable;
import se.krka.kahlua.vm.LuaClosure;
import se.krka.kahlua.vm.Prototype;

/** Source metadata for both Kahlua formats (B42.22 and B42.23). */
public final class KnoxLuaSource {
    private static final Field ORIGIN = field(Prototype.class, "origin");
    private static final Field FILENAME = field(Prototype.class, "filename");
    private static final Field LEGACY_FILE = field(FuncState.class, "currentFile");
    private static final Field LEGACY_PATH = field(FuncState.class, "currentfullFile");
    private static final Constructor<?> ORIGIN_CONSTRUCTOR;
    private static final Method ORIGIN_PATH;
    private static final Method LOAD_WITH_ORIGIN;

    static {
        try {
            Class<?> type = ORIGIN == null ? null : ORIGIN.getType();
            ORIGIN_CONSTRUCTOR = type == null ? null : type.getConstructor(String.class, String.class, String.class);
            ORIGIN_PATH = type == null ? null : type.getMethod("filename");
            LOAD_WITH_ORIGIN = type == null ? null : LuaCompiler.class.getMethod(
                "loadstring", String.class, String.class, KahluaTable.class, type);
        } catch (ReflectiveOperationException e) {
            throw new ExceptionInInitializerError(e);
        }
    }

    private KnoxLuaSource() {}

    private static Field field(Class<?> type, String name) {
        try {
            return type.getField(name);
        } catch (NoSuchFieldException e) {
            return null;
        }
    }

    public static String path(LuaClosure closure) {
        if (closure == null || closure.prototype == null) return null;
        try {
            if (ORIGIN != null) {
                Object source = ORIGIN.get(closure.prototype);
                return source == null ? null : (String) ORIGIN_PATH.invoke(source);
            }
            return FILENAME == null ? null : (String) FILENAME.get(closure.prototype);
        } catch (ReflectiveOperationException e) {
            throw new IllegalStateException(e);
        }
    }

    public static LuaClosure compile(String source, String name, String path, String modId, KahluaTable env)
            throws IOException {
        try {
            if (LOAD_WITH_ORIGIN != null) {
                Object origin = ORIGIN_CONSTRUCTOR.newInstance(name, path, modId);
                return (LuaClosure) LOAD_WITH_ORIGIN.invoke(null, source, name, env, origin);
            }
            Object oldFile = LEGACY_FILE.get(null), oldPath = LEGACY_PATH.get(null);
            try {
                LEGACY_FILE.set(null, name);
                LEGACY_PATH.set(null, path);
                return LuaCompiler.loadstring(source, name, env);
            } finally {
                LEGACY_FILE.set(null, oldFile);
                LEGACY_PATH.set(null, oldPath);
            }
        } catch (InvocationTargetException e) {
            if (e.getCause() instanceof IOException io) throw io;
            if (e.getCause() instanceof RuntimeException runtime) throw runtime;
            throw new IllegalStateException(e.getCause());
        } catch (ReflectiveOperationException e) {
            throw new IllegalStateException(e);
        }
    }
}
