package knox.java;

import java.util.HashMap;
import java.util.HashSet;
import java.util.Objects;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.characters.IsoPlayer;
import zombie.inventory.InventoryItem;
import zombie.inventory.ItemContainer;
import zombie.inventory.types.ComboItem;
import zombie.inventory.types.DrainableComboItem;
import zombie.inventory.types.InventoryContainer;

/**
 * An idle grid's contents, owned only by that layout. The expensive part of a
 * look-over is rebuilding stacks and placing them again (author, 2026-12-30).
 * No hash, no reliance on a network event or an unchanged item count. Keep the
 * scalar values themselves: both modData and a place can be edited in place.
 *
 * The view rechecks the actual Lua stacking rules of food, clothes, magazines
 * and other variable items. Bags and unknown footprints keep the full build.
 * If the stack rules in KnoxGrid change, revisit the eligibility test here.
 */
public final class KnoxGridSnapshot {
    private static final String FIELD = "gridSnapshot";
    private static final int REFS = 7, INTS = 3;
    private final Object[] refs;
    private final int[] numbers;
    private int variable, drawn;

    // ZombieBuddy instantiates the declaring class even for a static Lua method.
    private KnoxGridSnapshot() {
        this(0);
    }

    private KnoxGridSnapshot(int size) {
        refs = new Object[size * REFS];
        numbers = new int[size * INTS];
    }

    /** Locks belong to individual items even in one shared stack. */
    @LuaMethod(name = "knoxStackLocked", global = true)
    public static Boolean knoxStackLocked(KahluaTable items, KahluaTable locks) {
        if (items == null || locks != null && locks.isEmpty()) return false;
        int n = items.len();
        for (int i = 1; i <= n; i++) {
            if (!(items.rawget(i) instanceof InventoryItem it)) return null;
            if (locks == null && !it.hasModData()) continue;
            Object locked = locks != null ? locks.rawget(it.getID()) : it.getModData().rawget("knoxLock");
            if (Boolean.TRUE.equals(locked)) return true;
        }
        return false;
    }

    private static boolean eligible(InventoryItem item, ItemContainer container, IsoPlayer player,
                                    KahluaTable types) {
        return item != null && plain(item) && located(item, container, player, types);
    }

    private static boolean plain(InventoryItem item) {
        return (item.getClass() == ComboItem.class || item.getClass() == DrainableComboItem.class)
                && item.getMaxAmmo() <= 0 && item.getFluidContainer() == null;
    }

    private static boolean located(InventoryItem item, ItemContainer container, IsoPlayer player,
                                   KahluaTable types) {
        if (item == null || item instanceof InventoryContainer || item.getContainer() != container
                || item.isHidden() || !item.hasModData()
                || item.getAttachedSlot() >= 0 || item.isEquipped() || player.isEquipped(item)
                || player.getPrimaryHandItem() == item || player.getSecondaryHandItem() == item) return false;
        String type = item.getFullType();
        return type != null && types.rawget(type) != null;
    }

    // Author, 2026-12-30. On opening a 600-item bag, gathering
    // the tiles alone took 5.6 ms. Produce the same ordinary Lua
    // tables as KnoxGrid.collectEntities, including the absent limit
    // on a group with one item. Nothing survives the call on this side.
    private static final class Stack {
        KahluaTable tally, items, tile;
        int count, filled;
    }

    @LuaMethod(name = "knoxGridCollect", global = true)
    public static boolean knoxGridCollect(ItemContainer container, IsoPlayer player,
            KahluaTable types, KahluaTable overrides, KahluaTable entities, KahluaTable tally) {
        if (container == null || player == null || types == null || overrides == null
                || entities == null || tally == null || entities == tally
                || !entities.isEmpty() || !tally.isEmpty() || types.getMetatable() != null
                || overrides.getMetatable() != null || LuaManager.platform == null) return false;
        boolean done = false;
        try {
            var items = container.getItems();
            int n = items.size();
            if (n < 64 || n > 32768) return false;
            // If one item needs Lua rules, its whole type goes through
            // Lua. A later member can change where this stack splits.
            HashSet<String> special = null;
            int simple = 0, needed = Math.max(64, (n + 1) / 2);
            for (int i = 0; i < n; i++) {
                var it = items.get(i);
                if (it == null) return false;
                String ft = it.getFullType();
                // The separator in stackKey must not occur in a type.
                if (ft == null || ft.indexOf('|') >= 0) return false;
                if (special != null) {
                    if (simple + n - i < needed) return false;
                    if (special.contains(ft)) continue;
                }
                if (eligible(it, container, player, types) && it.getCondition() >= it.getConditionMax()
                        && overrides.rawget(ft) == null) {
                    var md = it.getModData();
                    if (md != null && md.getMetatable() == null && md.rawget("knoxP") == null) {
                        var id = md.rawget("knoxS");
                        if (id == null || id instanceof String) {
                            simple++;
                            continue;
                        }
                    }
                }
                if (special == null) {
                    // Older Lua expects every entry to be a finished tile.
                    var options = entities.getMetatable();
                    if (options == null || !Boolean.TRUE.equals(options.rawget("allowMixed"))) return false;
                    special = new HashSet<>();
                }
                special.add(ft);
            }
            if (special != null) {
                // Earlier items may have become exceptions. Avoid any
                // partial result for containers dominated by such types.
                if (simple < needed) return false;
                int kept = 0;
                for (int i = 0; i < n && kept < needed; ++i)
                    if (!special.contains(items.get(i).getFullType())) kept++;
                if (kept < needed) return false;
            }
            int placed = 0;
            boolean pockets = container == player.getInventory();
            var stacks = new HashMap<String, Stack>();
            for (int i = 0; i < n; i++) {
                var it = items.get(i);
                String ft = it.getFullType();
                if (special != null && special.contains(ft)) {
                    entities.rawset(++placed, it);
                    continue;
                }
                if (!(types.rawget(ft) instanceof Double packed) || packed != Math.rint(packed)
                        || packed < 111 || packed > Integer.MAX_VALUE) return false;
                int size = packed.intValue(), w = size / 10 % 10, h = size % 10, limit = size / 100;
                if (w == 0 || h == 0) return false;
                var md = it.getModData();
                String id = (String) md.rawget("knoxS");
                String key = ft + "|" + (id == null ? "" : id);
                Stack st = stacks.get(key);
                if (st == null) {
                    st = new Stack();
                    stacks.put(key, st);
                    st.tally = LuaManager.platform.newTable();
                    st.tally.rawset("area", (double)(w * h));
                    st.tally.rawset("item", it);
                    tally.rawset(key, st.tally);
                } else if (st.count == 1) {
                    st.tally.rawset("limit", (double)limit);
                }
                st.tally.rawset("n", (double)++st.count);
                if (st.items == null || st.filled == limit) {
                    var e = LuaManager.platform.newTable();
                    st.items = LuaManager.platform.newTable();
                    st.filled = 0;
                    e.rawset("item", it);
                    e.rawset("items", st.items);
                    e.rawset("w", (double)w);
                    e.rawset("h", (double)h);
                    entities.rawset(++placed, e);
                    st.tile = e;
                } else {
                    // A returning item can join a stack whose first member
                    // already supplies its cell (audit, 2026-12-30).
                    var home = md.rawget("knoxH");
                    boolean arrival = home != null && !Boolean.FALSE.equals(home);
                    if (!arrival && pockets && md.rawget("knox") instanceof KahluaTable p) {
                        if (p.getMetatable() != null) return false;
                        arrival = !"p".equals(p.rawget("k"));
                    }
                    if (arrival && st.tile.rawget("firstPending") == null)
                        st.tile.rawset("firstPending", (double)(st.filled + 1));
                }
                st.items.rawset(++st.filled, it);
            }
            if (special != null) entities.rawset("mixed", true);
            done = items.size() == n;
            return done;
        } catch (RuntimeException unavailable) {
            return false;
        } finally {
            if (!done) {
                if (!entities.isEmpty()) entities.wipe();
                if (!tally.isEmpty()) tally.wipe();
            }
        }
    }

    private boolean visit(int i, InventoryItem item, boolean record) {
        KahluaTable md = item.getModData();
        if (md == null || md.getMetatable() != null || md.rawget("knoxP") != null || md.rawget("knoxH") != null)
            return false;
        Object stack = md.rawget("knoxS"), pos = md.rawget("knox");
        if (stack != null && !(stack instanceof String)) return false;
        Object key = null, x = null, y = null, r = null;
        if (pos != null) {
            if (!(pos instanceof KahluaTable p) || p.getMetatable() != null) return false;
            key = p.rawget("k");
            x = p.rawget("x");
            y = p.rawget("y");
            r = p.rawget("r");
            if (!(key instanceof String) || !(x instanceof Double) || !(y instanceof Double)
                    || (r != null && !(r instanceof Double))) return false;
        }
        int j = i * REFS, n = i * INTS;
        if (!record) {
            return refs[j] == item && Objects.equals(refs[j+1], item.getFullType())
                    && Objects.equals(refs[j+2], stack) && Objects.equals(refs[j+3], key)
                    && Objects.equals(refs[j+4], x) && Objects.equals(refs[j+5], y)
                    && Objects.equals(refs[j+6], r) && numbers[n] == item.getID()
                    && numbers[n+1] == item.getCondition() && numbers[n+2] == item.getConditionMax();
        }
        refs[j] = item;
        refs[j+1] = item.getFullType();
        refs[j+2] = stack;
        refs[j+3] = key;
        refs[j+4] = x;
        refs[j+5] = y;
        refs[j+6] = r;
        numbers[n] = item.getID();
        numbers[n+1] = item.getCondition();
        numbers[n+2] = item.getConditionMax();
        return true;
    }

    @LuaMethod(name = "knoxGridSnapshot", global = true)
    public static boolean knoxGridSnapshot(KahluaTable layout, ItemContainer container, IsoPlayer player,
                                           KahluaTable types, boolean record) {
        if (layout == null || container == null || player == null || types == null) return false;
        try {
            var items = container.getItems();
            int count = items.size();
            if (count == 0 || count > 32768) return false;
            KnoxGridSnapshot snapshot;
            if (record) {
                // Avoid allocating arrays when there is a moving, worn
                // or nested item, or the container has unknown types.
                for (int i = 0; i < count; i++)
                    if (!located(items.get(i), container, player, types)) return false;
                snapshot = new KnoxGridSnapshot(count);
            } else {
                if (!(layout.rawget(FIELD) instanceof KnoxGridSnapshot old)
                        || old.refs.length != count * REFS) return false;
                snapshot = old;
            }
            // Only reuse mixed layouts if the caller also verifies the
            // variable items through the original KnoxGrid rules. A new
            // bottle becoming a fluid container changes this list.
            KahluaTable check = layout.rawget("gridCheck") instanceof KahluaTable t ? t : null;
            if (record && check != null && !check.isEmpty()) return false;
            if (!record && (check == null ? 0 : check.len()) != snapshot.variable) return false;
            int variable = 0;
            for (int i = 0; i < count; i++) {
                InventoryItem item = items.get(i);
                if (!record && !located(item, container, player, types)) return false;
                if (!snapshot.visit(i, item, record)) return false;
                if (!plain(item)) {
                    if (check == null) return false;
                    ++variable;
                    if (record) check.rawset(variable, item);
                    else if (check.rawget(variable) != item) return false;
                }
            }
            if (items.size() != count) return false;
            if (record) {
                snapshot.variable = variable;
                layout.rawset(FIELD, snapshot);
            } else if (variable != snapshot.variable) return false;
            return true;
        } catch (RuntimeException unavailable) {
            // A disappearing container or foreign item must fall back to the usual Lua path.
            return false;
        }
    }

    /**
     * The static part of a ready list, only for a grid of single, plain items.
     * Record the actual texture when the list is written. On the regular look-over
     * compare the inputs to B42's DrawItemIcon and KnoxGridView.tileInfo, in addition
     * to the exact geometry check above. Never keep a read mark, charge, mixture,
     * tint, damaged icon, favourite or lock this way (author, 2026-12-30).
     */
    @LuaMethod(name = "knoxGridIcons", global = true)
    public static boolean knoxGridIcons(KahluaTable layout, KahluaTable locks, boolean record) {
        if (layout == null || !(layout.rawget(FIELD) instanceof KnoxGridSnapshot snap)
                || !(layout.rawget("placed") instanceof KahluaTable placed)) return false;
        try {
            int count = snap.refs.length / REFS;
            if (placed.len() != count) return false;
            // Mixed bags may have a whole window of plain tiles. Only a
            // previously unseen tile can be skipped. Scrolling rewrites
            // the list, as does a change to any previously drawn tile.
            int drawn = 0;
            for (int i = 1; i <= count; i++) {
                if (!(placed.rawget(i) instanceof KahluaTable tile)) return false;
                Object seen = tile.rawget("draw");
                if (seen == null) continue;
                drawn++;
                if (!(seen instanceof KahluaTable d)
                        || !(tile.rawget("item") instanceof ComboItem item) || item.getClass() != ComboItem.class
                        || snap.refs[(i - 1) * REFS] != item || !plain(item)
                        || !(tile.rawget("items") instanceof KahluaTable items) || items.len() != 1
                        || !Boolean.TRUE.equals(d.rawget("hasTex")) || d.rawget("level") != null
                        || d.rawget("heat") != null || Boolean.TRUE.equals(d.rawget("done"))
                        || Boolean.TRUE.equals(d.rawget("fav")) || Boolean.TRUE.equals(d.rawget("locked"))
                        || Boolean.TRUE.equals(d.rawget("broken")) || Boolean.TRUE.equals(d.rawget("iconOpaque"))
                        || item.isBroken() || item.isFavorite() || item.IsLiterature() || item.getMediaData() != null
                        || item.getItemHeat() != 1 || item.getWorldItem() != null || item.getTextureColorMask() != null
                        || item.getR() != 1 || item.getG() != 1 || item.getB() != 1) return false;
                Object lock = locks == null ? item.getModData().rawget("knoxLock") : locks.rawget(item.getID());
                if (Boolean.TRUE.equals(lock)) return false;
                var tex = item.getTex();
                if (tex == null || (!record && tex != d.rawget("gridIcon"))) return false;
                if (record) d.rawset("gridIcon", tex);
            }
            if (record) snap.drawn = drawn;
            return drawn > 0 && drawn == snap.drawn;
        } catch (RuntimeException unavailable) {
            return false;
        }
    }
}
