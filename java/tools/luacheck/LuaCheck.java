import java.nio.file.Files;
import java.nio.file.Path;

import se.krka.kahlua.luaj.compiler.LuaCompiler;

/**
 * Syntax check of Lua files with the game's own compiler (Kahlua):
 * java -cp projectzomboid.jar LuaCheck.java file.lua ...
 */
public class LuaCheck {
    public static void main(String[] args) throws Exception {
        int bad = 0;
        // Debug emits local-variable metadata with its own 200-entry limit.
        // Use the same stream reader as the mod loader (2026-12-15).
        for (boolean debug : new boolean[]{false, true}) {
            zombie.core.Core.debug = debug;
            for (String a : args) {
                Path file = Path.of(a);
                try (var in = Files.newInputStream(file)) {
                    LuaCompiler.loadis(in, file.getFileName().toString(), null);
                } catch (Exception e) {
                    bad++;
                    System.out.println("FAIL debug=" + debug + " " + a + ": " + e);
                }
            }
        }
        if (bad != 0) {
            System.out.println(bad + " failed");
            System.exit(1);
        }
        System.out.println("all ok (" + args.length + " files, normal + debug)");
    }
}
