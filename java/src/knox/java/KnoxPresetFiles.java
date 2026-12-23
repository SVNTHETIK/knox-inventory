package knox.java;

import java.io.File;
import java.text.SimpleDateFormat;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.HashMap;
import java.util.Map;
import java.util.Set;
import zombie.ZomboidFileSystem;
import java.util.Comparator;
import java.util.Date;

import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.Lua.LuaManager;

/** Dates for the preset picker and verified saves (author, 2026-12-14).
 * ModStorage writes the pending file. Its writer truncates on open and
 * PrintWriter can silently lose writes. Never promote a partial result. */
public class KnoxPresetFiles {
    private static final Set<String> PROFILE = Set.of(
        "knox_settings.txt", "knox_sizes.txt", "knox_overrides.txt", "knox_overrides_backup.txt",
        "knox_dev_item_defaults.txt", "knox_bar_stories.txt", "knox_bar_garland.txt", "knox_bar_walk.txt", "knox_watch.txt",
        "knox_camp_keepsakes.txt", "knox_menu_place.txt", "knox_menu_layout.txt", "knox_news_seen.txt",
        "knox_saveguard.txt", "knox_snake.txt", "knox_testbench.txt", "knox_testbench_sel.txt",
        "knox_remote_out.txt", "knox_studio.txt", "Knox_selftest.txt");

    private static File folder() {
        return new File(LuaManager.getLuaCacheDir(), "knox_presets");
    }

    // Same directory as ModStorage.forMod. Keep the jar loadable on 42.22.
    private static Path root(String id) {
        if (!"KnoxInventory".equals(id) && !"KnoxInventoryBeta".equals(id)) return null;
        return Path.of(ZomboidFileSystem.instance.getCacheDir(), "mod_storage", id.toLowerCase());
    }

    private static boolean preset(String file) {
        return file != null && file.toLowerCase(java.util.Locale.ROOT).endsWith(".txt")
            && !file.contains("..") && !file.matches("(?s).*[\\\\/:\\p{Cntrl}].*");
    }

    static boolean commit(Path dir, String name, String text) {
        if (dir == null || name == null || text == null) return false;
        if (!PROFILE.contains(name) && !(name.startsWith("knox_presets/") && preset(name.substring("knox_presets/".length())))) return false;
        try {
            Path target = dir.resolve(name);
            Path tmp = target.resolveSibling(target.getFileName() + ".pending");
            if (Files.isSymbolicLink(dir) || Files.isSymbolicLink(dir.getParent())
                    || Files.isSymbolicLink(target.getParent()) || Files.isSymbolicLink(target)
                    || Files.isSymbolicLink(tmp) || !Files.isRegularFile(tmp)) return false;
            if (!Files.readString(tmp).equals(text)) return false;
            Files.move(tmp, target, StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
            return true;
        } catch (Exception ex) {
            System.out.println("[Knox] storage: " + ex);
            return false;
        }
    }

    @LuaMethod(name = "knoxCommitProfile", global = true)
    public static boolean knoxCommitProfile(String id, String name, String text) {
        return commit(root(id), name, text);
    }

    // Author, 16 Dec. ModStorage falls back per file. A partly migrated
    // profile may still have bar preferences only in the former Lua file.
    // Read just the named numeric controls, never restore deleted bindings,
    // a DEV flag, a transient action, or another mod's modern profile.
    static Map<String, String> winterDefaults(Path dir, Path old) {
        if (dir == null || old == null) return Map.of();
        Path live = dir.resolve("knox_settings.txt"), prior = old.resolve("knox_settings.txt");
        Map<String, String> found = new HashMap<>();
        try {
            if (Files.isSymbolicLink(dir) || Files.isSymbolicLink(dir.getParent())
                    || Files.isSymbolicLink(old) || Files.isSymbolicLink(prior) || Files.isSymbolicLink(live)
                    || !Files.isRegularFile(live) || !Files.isRegularFile(prior)) return Map.of();
            try (var reader = Files.newBufferedReader(prior)) {
                for (String line; (line = reader.readLine()) != null;) {
                    int eq = line.indexOf('=');
                    if (eq < 1) continue;
                    String key = line.substring(0, eq).trim();
                    String value = line.substring(eq + 1).trim();
                    int max = switch (key) {
                        case "anim", "anim.bar", "barHigh", "bar.enabled", "bar.draw", "bar.auto" -> 1;
                        case "bar.watch", "bar.pace" -> 2;
                        case "bar.blur", "bar.focus" -> 3;
                        case "bar.aa" -> 6;
                        case "bar.fg", "bar.light" -> 6;
                        case "bar.snow", "bar.wind", "bar.litter", "bar.powder", "bar.cover", "bar.cloud" -> 100;
                        case "bar.oil", "bar.wire" -> 200;
                        default -> -1;
                    };
                    if (max < 0) continue;
                    try {
                        double n = Double.parseDouble(value);
                        if (!(n >= 0 && n <= max && (int) n == n)) continue;
                        if ("bar.fg".equals(key) && n != 1 && n != 2 && n != 4 && n != 6) continue;
                        found.put(key, Integer.toString((int) n));
                    } catch (NumberFormatException ignored) {}
                }
            }
        } catch (Exception ex) {
            System.out.println("[Knox] could not read previous winter settings: " + ex);
            return Map.of();
        }
        return found;
    }

    @LuaMethod(name = "knoxWinterLegacy", global = true)
    public static void knoxWinterLegacy(String id, se.krka.kahlua.vm.KahluaTable settings) {
        if (settings == null) return;
        for (var entry : winterDefaults(root(id), Path.of(LuaManager.getLuaCacheDir())).entrySet()) {
            if (settings.rawget(entry.getKey()) == null) settings.rawset(entry.getKey(), entry.getValue());
        }
    }

    // The new copy wins even when empty: a deleted preset must not reappear
    // through the game's legacy fallback. File keys follow the OS case rules.
    static String list(File... folders) {
        Map<File, File> entries = new HashMap<>();
        for (File dir : folders) {
            File[] files = dir.listFiles();
            if (files == null) continue;
            for (File f : files) {
                if (f.isFile() && preset(f.getName())) entries.putIfAbsent(new File(f.getName()), f);
            }
        }
        SimpleDateFormat day = new SimpleDateFormat("dd.MM");
        StringBuilder out = new StringBuilder();
        entries.values().stream().filter(f -> f.length() > 0)
            .sorted(Comparator.comparingLong(File::lastModified).reversed().thenComparing(File::getName))
            .forEach(f -> out.append(f.getName()).append('\t').append(day.format(new Date(f.lastModified()))).append('\n'));
        return out.toString();
    }

    @LuaMethod(name = "knoxProfilePresets", global = true)
    public static String knoxProfilePresets(String id) {
        Path dir = root(id);
        return dir == null ? "" : list(dir.resolve("knox_presets").toFile(), folder());
    }

    @LuaMethod(name = "knoxPresetFiles", global = true)
    public static String knoxPresetFiles() {
        return list(folder());
    }

    /** Take a preset's file away (a plain name of the folder, .txt). */
    @LuaMethod(name = "knoxPresetDelete", global = true)
    public static boolean knoxPresetDelete(String name) {
        if (name == null || name.contains("/") || name.contains("\\") || name.contains("..")
                || !name.toLowerCase().endsWith(".txt") || name.equalsIgnoreCase("index.txt")) {
            return false;
        }
        File f = new File(folder(), name);
        return f.isFile() && f.delete();
    }
}
