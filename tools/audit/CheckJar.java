package knox.java;

import java.io.IOException;
import java.lang.classfile.*;
import java.lang.classfile.instruction.ConstantInstruction;
import java.lang.classfile.instruction.FieldInstruction;
import java.lang.classfile.instruction.InvokeInstruction;
import java.lang.constant.ClassDesc;
import java.lang.reflect.AccessFlag;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.*;
import java.util.jar.JarFile;

/** Offline B42 audit (2026-12-13). Read class files, never run the game's entry points.
 * ZombieBuddy copies the advice into other packages: every direct access to Knox
 * from the copied code must work from there as well as from knox.java. */
public class CheckJar {
    static final String PATCH = "Lme/zed_0xff/zombie_buddy/Patch";
    static final String LUA_METHOD = "Lse/krka/kahlua/integration/annotations/LuaMethod;";
    static final Map<String, ClassModel> classes = new HashMap<>();
    static final Set<String> rotationOwners = Set.of("oldpoint.viewpoint.Bridge", "oldpoint.viewpoint.CameraController");
    static final Set<String> rotationMatches = new TreeSet<>();
    static boolean oldPointPresent;
    static int alternatives;
    static int patches, members, methods, optional, matched, luaClasses, checks, fails;

    static void check(boolean ok, String why) {
        checks++;
        if (!ok) { System.out.println("FAIL " + why); fails++; }
    }

    // ZombieBuddy's Exposer instantiates even static global functions' owners
    // with getDeclaredConstructor() and setAccessible(true). A private no-arg
    // constructor works. Missing one silently drops the whole API in game
    // (KnoxGridSnapshot, 30 Dec 2026). Check bytecode without running <clinit>.
    static boolean hasGlobals(ClassModel c) {
        while (c != null) {
            for (var m : c.methods()) {
                var attr = m.findAttribute(Attributes.runtimeVisibleAnnotations());
                if (attr.isEmpty()) continue;
                for (var a : attr.get().annotations()) {
                    if (!a.className().equalsString(LUA_METHOD)) continue;
                    for (var e : a.elements()) if (e.name().equalsString("global")
                            && e.value() instanceof AnnotationValue.OfBoolean flag && flag.booleanValue()) return true;
                }
            }
            // Accessor.allMethods walks the superclass chain as well.
            c = c.superclass().map(s -> classes.get(s.asInternalName())).orElse(null);
        }
        return false;
    }

    static void exposure(ClassModel c) {
        if (!hasGlobals(c)) return;
        luaClasses++;
        check(!c.flags().has(AccessFlag.ABSTRACT) && !c.flags().has(AccessFlag.INTERFACE)
            && c.methods().stream().anyMatch(m -> m.methodName().equalsString("<init>") && m.methodType().equalsString("()V")),
            c.thisClass().asInternalName() + ": ZombieBuddy needs a concrete class with a no-arg constructor for global @LuaMethod");
    }

    static void member(String caller, String owner, String name, String desc, boolean method) {
        if (!owner.startsWith("knox/java/")) return;
        members++;
        ClassModel c = classes.get(owner);
        boolean ok = c != null && c.flags().has(AccessFlag.PUBLIC) && (method ?
            c.methods().stream().anyMatch(m -> m.methodName().equalsString(name)
                && m.methodType().equalsString(desc) && m.flags().has(AccessFlag.PUBLIC)) :
            c.fields().stream().anyMatch(f -> f.fieldName().equalsString(name)
                && f.fieldType().equalsString(desc) && f.flags().has(AccessFlag.PUBLIC)));
        check(ok, caller + " needs public " + owner + "." + name + desc);
    }

    static boolean accepts(ClassDesc advice, ClassDesc arg) {
        return advice.equals(arg) || (!arg.isPrimitive() && advice.equals(ClassDesc.of("java.lang.Object")));
    }

    // Only the arguments an advice actually binds constrain a candidate overload.
    static boolean matches(MethodModel advice, MethodModel target) {
        var attr = advice.findAttribute(Attributes.runtimeVisibleParameterAnnotations());
        if (attr.isEmpty()) return true;
        var params = attr.get().parameterAnnotations();
        var type = target.methodTypeSymbol();
        for (int i = 0; i < params.size(); i++) {
            var bound = advice.methodTypeSymbol().parameterType(i);
            for (var a : params.get(i)) {
                if (a.className().equalsString(PATCH + "$Argument;")) {
                    for (var e : a.elements()) if (e.name().equalsString("value")) {
                        int n = ((AnnotationValue.OfInt)e.value()).intValue();
                        if (n >= type.parameterCount() || !accepts(bound, type.parameterType(n))) return false;
                    }
                }
                if (a.className().equalsString(PATCH + "$Return;") && !accepts(bound, type.returnType())) return false;
            }
        }
        return true;
    }

    static ClassModel find(String name, String[] paths) throws IOException {
        // 16 Dec 2026. pzopt distributes the scheduler alongside the game jar.
        // If installed, both return types must match, even in a vanilla launch.
        if ("pzopt.FrameCap".equals(name)) {
            var cap = Path.of(paths[1]).resolveSibling("pzopt/FrameCap.class");
            if (Files.isRegularFile(cap)) {
                var scheduler = ClassFile.of().parse(cap);
                check(scheduler.thisClass().asInternalName().equals("pzopt/FrameCap"), "pzopt FrameCap class name");
                return scheduler;
            }
        }
        for (int n = 1; n < paths.length; n++) {
            try (JarFile jar = new JarFile(paths[n])) {
                var entry = jar.getJarEntry(name.replace('.', '/') + ".class");
                if (entry != null) return ClassFile.of().parse(jar.getInputStream(entry).readAllBytes());
            }
        }
        return null;
    }

    // The game jar comes first, then optional Workshop jars. OldPoint moved
    // rotationHeld() from Bridge to CameraController in October. It is
    // optional to install the mod, but one binding must work if installed.
    static boolean hasOldPoint(String[] paths) throws IOException {
        for (int i = 2; i < paths.length; i++) {
            if (Path.of(paths[i]).getFileName().toString().equalsIgnoreCase("OldPoint.jar")) return true;
            try (JarFile jar = new JarFile(paths[i])) {
                if (jar.stream().anyMatch(e -> e.getName().startsWith("oldpoint/") && e.getName().endsWith(".class")))
                    return true;
            }
        }
        return false;
    }

    static void inspect(ClassModel c, Annotation patch, String[] paths) throws IOException {
        patches++;
        Map<String,String> p = new HashMap<>();
        for (var e : patch.elements()) if (e.value() instanceof AnnotationValue.OfString s)
            p.put(e.name().stringValue(), s.stringValue());
        String name = p.get("className"), fn = p.get("methodName");
        String caller = c.thisClass().asInternalName();
        var target = find(name, paths);
        boolean addon = name.startsWith("viewpoint.") || name.startsWith("oldpoint.")
                || (target == null && "pzopt.FrameCap".equals(name));
        var candidates = new ArrayList<MethodModel>();
        if (target != null) for (var m : target.methods()) if (m.methodName().equalsString(fn)) candidates.add(m);
        for (var m : c.methods()) {
            if (!m.flags().has(AccessFlag.STATIC) || m.methodName().equalsString("<clinit>")) continue;
            methods++;
            candidates.removeIf(t -> !matches(m, t));
            for (var op : m.code().orElseThrow()) {
                if (op instanceof InvokeInstruction i)
                    member(caller, i.owner().asInternalName(), i.name().stringValue(), i.type().stringValue(), true);
                if (op instanceof FieldInstruction i)
                    member(caller, i.owner().asInternalName(), i.name().stringValue(), i.type().stringValue(), false);
            }
        }
        boolean rotation = oldPointPresent && rotationOwners.contains(name) && "rotationHeld".equals(fn);
        if (rotation) candidates.removeIf(t -> !t.methodType().equalsString("()Z"));
        if (!candidates.isEmpty()) {
            matched++;
            checks++;
            if (rotation) rotationMatches.add(name);
        }
        else if (rotation) alternatives++;
        else if (addon) {
            System.out.println("Optional target not present or signature differs: " + name + "." + fn);
            optional++;
        } else check(false, caller + ": no matching " + name + "." + fn);
    }

    // A changed field type is just as fatal as a removed method. Inspect JVM
    // descriptors in the installed jars, including inherited class members,
    // without loading any game class through an initializer (audit, 2026-12-13).
    static final Map<String, ClassModel> api = new HashMap<>();
    static final Set<String> links = new HashSet<>();

    static ClassModel model(String name) throws IOException {
        if (api.containsKey(name)) return api.get(name);
        try (var in = ClassLoader.getSystemResourceAsStream(name + ".class")) {
            ClassModel c = in == null ? null : ClassFile.of().parse(in.readAllBytes());
            api.put(name, c);
            return c;
        }
    }

    static boolean resolves(String owner, String name, String type, boolean method) throws IOException {
        ClassModel c = model(owner);
        if (c == null) return false;
        if (method) {
            for (var m : c.methods()) if (m.methodName().equalsString(name) && m.methodType().equalsString(type)) return true;
            if (name.equals("<init>")) return false;
        } else {
            for (var f : c.fields()) if (f.fieldName().equalsString(name) && f.fieldType().equalsString(type)) return true;
        }
        if (c.superclass().isPresent() && resolves(c.superclass().get().asInternalName(), name, type, method)) return true;
        for (var i : c.interfaces()) if (resolves(i.asInternalName(), name, type, method)) return true;
        return false;
    }

    static void link(ClassModel caller) throws IOException {
        for (var e : caller.constantPool()) {
            if (!(e instanceof java.lang.classfile.constantpool.MemberRefEntry ref)) continue;
            String owner = ref.owner().asInternalName();
            if (!(owner.startsWith("zombie/") || owner.startsWith("se/krka/") ||
                    owner.startsWith("org/luaj/") || owner.startsWith("me/zed_0xff/"))) continue;
            String name = ref.name().stringValue(), type = ref.type().stringValue();
            String key = owner + "." + name + type;
            if (links.add(key)) check(resolves(owner, name, type, type.startsWith("(")),
                caller.thisClass().asInternalName() + ": unresolved " + key);
        }
    }

    static void version() {
        // Compare the literal in the jar with the working source without
        // initializing KnoxModels or any game class.
        String expected = System.getProperty("knox.audit.version");
        var c = classes.get("knox/java/KnoxModels");
        String actual = null;
        if (c != null) for (var m : c.methods()) {
            if (!m.methodName().equalsString("knoxJavaVersion")) continue;
            for (var op : m.code().orElseThrow()) {
                if (op instanceof ConstantInstruction k && k.constantValue() instanceof String s) actual = s;
            }
        }
        check(actual != null && actual.equals(expected), "built Knox version " + actual + ", source " + expected);
    }

    static void lists() {
        // A shorter recording doesn't overwrite the old tail; clearing must drop both.
        KnoxDrawList.knoxListBegin(null, 9);
        var l = KnoxDrawList.rec;
        Object old = new Object();
        for (int i = 0; i < 100; i++) l.push(0, null, old, old, 0,0,0,0,0,0,0,0,0);
        KnoxDrawList.knoxListEnd();
        KnoxDrawList.knoxListBegin(null, 9);
        l.push(0, null, new Object(), null, 0,0,0,0,0,0,0,0,0);
        KnoxDrawList.knoxListBegin(null, 10);
        KnoxDrawList.skip = 2;
        KnoxDrawList.knoxListClear();
        check(KnoxDrawList.rec == null && !KnoxDrawList.counting && KnoxDrawList.skip == 0, "unfinished recording");
        check(l.obj[0] == null && l.obj[99] == null && l.obj2[99] == null && l.n == 0 && !l.ready,
            "old list data retained after close");
        KnoxDrawList.knoxListBegin(null, 9);
        check(KnoxDrawList.rec == l && l.parent == null, "list reuse after close");
        KnoxDrawList.knoxListEnd();
    }

    static void captions() {
        Object tv = new Object(), radio = new Object();
        KnoxDeviceText.knoxHideTVText(tv);
        KnoxDeviceText.knoxHideDeviceText(radio);
        check(KnoxDeviceText.hidden == radio && KnoxDeviceText.hiddenTV == tv, "shared caption owner");
        KnoxDeviceText.knoxHideTVText(null);
        check(KnoxDeviceText.hidden == radio && KnoxDeviceText.hiddenTV == null, "radio lost when TV closed");
        KnoxDeviceText.knoxHideDeviceText(null);
        var q = new ArrayDeque<KnoxDeviceText.Line>();
        KnoxDeviceText.lines.put(tv, q);
        check(KnoxDeviceText.knoxDeviceText(tv, 0).isEmpty(), "empty caption queue");
        for (int i = 1; i <= KnoxDeviceText.KEEP; i++) {
            var l = new KnoxDeviceText.Line();
            l.seq = i * 2;
            l.text = "line " + i;
            l.ms = System.currentTimeMillis();
            q.addLast(l);
        }
        long last = q.getLast().seq;
        check(KnoxDeviceText.knoxDeviceText(tv, last).isEmpty(), "replayed read captions");
        check(KnoxDeviceText.knoxDeviceText(radio, 0).isEmpty(), "foreign captions");
        String[] result = KnoxDeviceText.knoxDeviceText(tv, last - 3).split("\n");
        check(result.length == 2 && result[0].startsWith((last - 2) + "\t") &&
            result[1].startsWith(last + "\t") && result[1].endsWith("\t" + q.getLast().text),
            "lost or reordered new captions");
        check(KnoxDeviceText.knoxDeviceText(tv, 0).lines().count() == q.size(), "incomplete history");
    }

    public static void main(String[] args) throws Exception {
        oldPointPresent = hasOldPoint(args);
        try (JarFile jar = new JarFile(args[0])) {
            for (var e : Collections.list(jar.entries())) if (e.getName().endsWith(".class")) {
                var c = ClassFile.of().parse(jar.getInputStream(e).readAllBytes());
                classes.put(c.thisClass().asInternalName(), c);
            }
        }
        for (var c : classes.values()) {
            link(c);
            exposure(c);
            var attr = c.findAttribute(Attributes.runtimeVisibleAnnotations());
            if (attr.isEmpty()) continue;
            for (var a : attr.get().annotations()) if (a.className().equalsString(PATCH + ";")) inspect(c, a, args);
        }
        check(patches > 0 && members > 0 && matched > 0 && !links.isEmpty(), "no advice inspected");
        check(luaClasses > 0, "no global @LuaMethod classes inspected");
        if (oldPointPresent) {
            check(!rotationMatches.isEmpty(), "OldPoint needs Bridge.rotationHeld()Z or CameraController.rotationHeld()Z");
            if (!rotationMatches.isEmpty()) System.out.println("OldPoint rotationHeld()Z in " + rotationMatches);
        }
        version();
        lists();
        captions();
        System.out.printf("jar: %d classes, %d patches, %d matches, %d alternatives, %d optional, %d methods, %d accesses, %d direct API references, %d Lua classes, %d pass, %d fail%n",
            classes.size(), patches, matched, alternatives, optional, methods, members, links.size(), luaClasses, checks - fails, fails);
        if (fails != 0) System.exit(1);
    }
}
