package knox.java;

import java.io.File;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Comparator;
import zombie.Lua.ModStorage;

/** Only the file API, on temporary folders. No LuaManager startup or game. */
public class StorageTest {
    static int checks;
    static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
        checks++;
    }

    static void test(Path tmp, String id) throws Exception {
        Path old = Files.createDirectories(tmp.resolve("Lua"));
        Path root = Files.createDirectories(tmp.resolve("mod_storage").resolve(id.toLowerCase()));
        var ctor = ModStorage.class.getDeclaredConstructor(String.class, File.class, File.class);
        ctor.setAccessible(true);
        var s = ctor.newInstance(id, root.toFile(), old.toFile());
        String name = "knox_settings.txt", pending = name + ".pending";
        Files.writeString(old.resolve(name), "old");
        try (var r = s.reader(name)) { check("old".equals(r.readLine()), "legacy read"); }
        String text = "key=База\r\nmod.unknown=42\r\n";
        var writer = s.writer(pending);
        writer.write(text);
        writer.close();
        check(KnoxPresetFiles.commit(root, name, text), "commit");
        check(Files.readString(old.resolve(name)).equals("old"), "original");
        check(Files.readString(root.resolve(name)).equals(text), "new");
        try (var r = s.reader(name)) { check("key=База".equals(r.readLine()), "priority"); }
        Files.writeString(root.resolve(pending), "short");
        check(!KnoxPresetFiles.commit(root, name, text), "truncated");
        check(Files.readString(root.resolve(name)).equals(text), "previous version retained");
        check(!KnoxPresetFiles.commit(root, "../knox_settings.txt", "short"), "bad path");
        check(!KnoxPresetFiles.commit(root, "knox_presets/../knox_settings.txt", "short"), "bad preset");
        Path a = Files.createDirectories(old.resolve("knox_presets"));
        Path b = Files.createDirectories(root.resolve("knox_presets"));
        Files.writeString(a.resolve("Сумки.txt"), "old");
        Files.writeString(a.resolve("Extra.txt"), "old");
        Files.writeString(a.resolve("Hidden.txt"), "old");
        Files.writeString(b.resolve("Hidden.txt"), "");
        Files.writeString(b.resolve("New.txt"), "new");
        String preset = "knox_presets/Сумки.txt";
        var p = s.writer(preset + ".pending");
        p.write(text);
        p.close();
        check(KnoxPresetFiles.commit(root, preset, text), "nested commit");
        String listed = KnoxPresetFiles.list(b.toFile(), a.toFile());
        check(listed.lines().count() == 3 && listed.contains("Extra.txt\t") && listed.contains("New.txt\t")
                && listed.contains("Сумки.txt\t") && !listed.contains("Hidden"), "imports");
        check("old".equals(Files.readString(a.resolve("Сумки.txt"))), "original preset");
        check(!s.exists("knox_snake.txt"), "fresh profile");
    }

    public static void main(String[] args) throws Exception {
        Path tmp = Files.createTempDirectory("knox-storage-");
        try {
            test(tmp, "KnoxInventoryBeta");
            test(tmp, "KnoxInventory");
        } finally {
            try (var tree = Files.walk(tmp)) {
                for (Path path : tree.sorted(Comparator.reverseOrder()).toList()) Files.delete(path);
            }
        }
        System.out.println("storage files: " + checks + " pass, 0 fail");
    }
}
