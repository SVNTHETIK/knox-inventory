import java.lang.reflect.Method;
import knox.java.KnoxDrawList;
import zombie.ui.UIElement;

/** B42 coordinates and the actual origin of Knox's ready lists. This
 * detached root is the only substitute for the live UI manager. */
public class WindowGeometry {
    static int checks;

    static void expect(boolean ok, String m) {
        if (!ok) throw new AssertionError(m);
        ++checks;
    }

    static class Root extends UIElement {
        @Override public Boolean isPointOver(double x, double y) {
            return x >= 0 && y >= 0 && x < getWidth() && y < getHeight();
        }
    }

    static UIElement child(UIElement p, int x, int y, int w, int h) {
        var e = new UIElement();
        e.setWidthOnly(w);
        e.setHeightOnly(h);
        e.setX(x);
        e.setY(y);
        p.AddChild(e);
        return e;
    }

    private static Method origin(String method) throws ReflectiveOperationException {
        Method m = KnoxDrawList.class.getDeclaredMethod(method, UIElement.class);
        m.setAccessible(true);
        return m;
    }

    public static void main(String[] args) throws ReflectiveOperationException {
        Method x = origin("originX"), y = origin("originY");
        var root = new Root();
        root.setWidthOnly(1920);
        root.setHeightOnly(1080);
        var win = child(root, 81, 8, 457, 704);
        var area = child(win, 84, 40, 289, 652);
        var grid = child(area, 0, 0, 289, 4801);
        area.setScrollChildren(true);
        area.setScrollHeight(4801);
        for (int pos = 0; pos <= 4149; ++pos) {
            area.setYScroll(-pos);
            expect(grid.getAbsoluteY() == 48 - pos, "grid origin " + pos);
            expect((double)y.invoke(null, grid) == 48 - pos, "list y " + pos);
            expect((double)x.invoke(null, grid) == 165, "list x " + pos);
            expect(grid.isPointOver(166, 49), "upper " + pos);
            expect(grid.isPointOver(452, 698), "lower " + pos);
            expect(!grid.isPointOver(166, 46), "header " + pos);
            expect(!grid.isPointOver(166, 701), "hidden " + pos);
            expect(!grid.isPointOver(164, 51), "left " + pos);
        }
        area.setVisible(false);
        expect(!grid.isPointOver(166, 49), "fold");
        area.setVisible(true);
        area.RemoveChild(grid);
        win.RemoveChild(area);
        win.AddChild(grid);
        grid.setX(84);
        grid.setY(40);
        grid.setHeightOnly(98);
        expect(grid.getAbsoluteY() == 48 && (double)y.invoke(null, grid) == 48, "restore");
        expect(grid.isPointOver(166, 49) && !grid.isPointOver(166, 147), "normal");
        System.out.println("Window geometry: " + checks + " pass, 0 fail");
    }
}
