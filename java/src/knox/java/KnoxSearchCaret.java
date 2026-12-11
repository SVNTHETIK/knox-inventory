package knox.java;

import java.lang.reflect.Field;

import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import zombie.core.Color;
import zombie.core.fonts.AngelCodeFont;
import zombie.core.textures.Texture;
import zombie.ui.TextManager;
import zombie.ui.UITextBox2;

/** Draw the inventory search caret to the plate's size, using the game's blink and position. */
public final class KnoxSearchCaret {
    private static final Field BLINK = field("blinkState");
    private static final Field X_OFFSET = field("xOffset");
    private static final Field CARET_COLOR = field("textEntryCursorColour");

    private static Field field(String name) {
        try {
            Field field = UITextBox2.class.getDeclaredField(name);
            return field.trySetAccessible() ? field : null;
        } catch (ReflectiveOperationException | SecurityException e) {
            return null;
        }
    }

    @LuaMethod(name = "knoxDrawSearchCaret", global = true)
    public static void knoxDrawSearchCaret(UITextBox2 box) {
        if (BLINK == null || X_OFFSET == null || CARET_COLOR == null || box.isMultipleLine()) return;
        KahluaTable table = box.getTable();
        if (table == null || !(table.rawget("knoxSearchTopPad") instanceof Number topPad)) return;
        try {
            Color color = (Color) CARET_COLOR.get(box);
            if (color.a > 0) {
                table.rawset("knoxSearchCaretAlpha", (double) color.a);
                color.a = 0;
            }
            if (!box.isDoingTextEntry() || !box.isVisible() || box.getCursorLine() != 0 || !BLINK.getBoolean(box)
                    || !(table.rawget("knoxSearchCaretAlpha") instanceof Number alpha)) return;
            TextManager text = TextManager.instance;
            AngelCodeFont font = text.getFontFromEnum(box.font);
            if (font == null) return;
            int inset = box.getInset();
            int advance = 0;
            if (!box.lines.isEmpty()) {
                String line = box.lines.firstElement();
                int end = Math.min(box.getCursorPos(), line.length());
                if (end > 0) advance = Math.max(0, font.getWidth(line, 0, end - 1, true) - 1);
            }
            int x = inset - X_OFFSET.getInt(box) + advance;
            double width = Math.min(3, box.getWidth() - inset - x);
            int plateHeight = box.getHeight().intValue() + topPad.intValue();
            int height = plateHeight / 2;
            int y = (plateHeight - height) / 2 - topPad.intValue();
            if (x >= inset && width > 0 && height > 0) {
                box.DrawTextureScaledCol(Texture.getWhite(), x, y, width, height,
                        color.r, color.g, color.b, alpha.doubleValue());
            }
        } catch (IllegalAccessException ignored) {
            // The native caret is still drawn if its private state is unavailable.
        }
    }
}
