package knox.java;

import java.io.File;
import java.io.DataInputStream;
import java.io.FileInputStream;
import java.io.ByteArrayInputStream;
import java.lang.reflect.Field;
import java.nio.ByteBuffer;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.BlockingQueue;
import javax.imageio.ImageIO;
import javax.imageio.stream.MemoryCacheImageInputStream;

import se.krka.kahlua.converter.KahluaConverterManager;
import se.krka.kahlua.integration.LuaCaller;
import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.j2se.KahluaTableImpl;
import se.krka.kahlua.vm.JavaFunction;
import se.krka.kahlua.vm.KahluaThread;
import zombie.Lua.LuaManager;
import zombie.ZomboidFileSystem;
import zombie.core.opengl.RenderThread;
import zombie.core.skinnedmodel.population.OutfitManager;
import zombie.core.textures.Texture;
import zombie.core.textures.TextureDraw;
import zombie.inventory.types.ComboItem;
import zombie.ui.UI3DModel;
import zombie.ui.UIElement;

import static knox.java.KnoxWoundCanvas.*;
import static org.lwjgl.glfw.GLFW.*;
import static org.lwjgl.opengl.GL33.*;

/** Audit, 30 Dec 2026. A separate JVM using the game's classes. The
 * optional smoke test owns a hidden GL context, never a game window. */
public final class RuntimeTest {
    static int checks;

    static void check(boolean ok, String why) {
        if (!ok) throw new AssertionError(why);
        checks++;
    }

    static Field field(Class<?> owner, String name) throws Exception {
        var f = owner.getDeclaredField(name);
        f.setAccessible(true);
        return f;
    }

    static class Panel extends UIElement {
        int hits;
        @Override public void DrawSubTextureRGBA(Texture t, double sx, double sy, double sw, double sh,
                double dx, double dy, double dw, double dh, double r, double g, double b, double a) {
            check(sx == 0 && sy == 3 && sh == 12 && dx == 9 && dy == 5 && dw == 16 && dh == 20
                && r == .75 && g == 0 && b == 0 && a == .5, "recorded glow");
            hits++;
        }
    }

    static void avatars() throws Exception {
        OutfitManager saved = OutfitManager.instance;
        try {
            OutfitManager manager = new OutfitManager();
            OutfitManager.instance = manager;
            var listeners = (List<?>) field(OutfitManager.class, "clothingItemListeners").get(manager);
            UI3DModel other = new UI3DModel(new KahluaTableImpl(new HashMap<>()));
            for (int i = 0; i < 10; i++) {
                UI3DModel mine = new UI3DModel(new KahluaTableImpl(new HashMap<>()));
                check(listeners.contains(mine), "B42 registered a model");
                KnoxAvatar.knoxAvatarRelease(mine);
                KnoxAvatar.knoxAvatarRelease(mine);
            }
            KnoxAvatar.knoxAvatarRelease(null);
            check(listeners.size() == 1 && listeners.contains(other), "only the foreign listener survives");
            OutfitManager.instance = null;
            KnoxAvatar.knoxAvatarRelease(other);
            check(listeners.contains(other), "world already unloaded");
        } finally {
            OutfitManager.instance = saved;
        }
    }

    static void lists() {
        var panel = new Panel();
        var colour = new KahluaTableImpl(new HashMap<>());
        colour.rawset("r", .75);
        Texture glow = new Texture();
        KnoxDrawList.knoxListBegin(panel, 1);
        for (int i = 0; i < 2048; i++) KnoxDrawList.addSub(panel, glow, colour, 3, 12, 9, 5, 16, 20, .5);
        KnoxDrawList.knoxListEnd();
        KnoxDrawList.knoxListBegin(panel, 1);
        KnoxDrawList.addSub(panel, glow, colour, 3, 12, 9, 5, 16, 20, .5);
        var list = KnoxDrawList.rec;
        check(KnoxDrawList.knoxListEnd(), "shorter recording");
        check(list.obj[2047] == null && list.ui[30] == null && list.obj2[1] == null, "stale grid tail");
        KnoxDrawList.knoxListBegin(panel, 2);
        check(KnoxDrawList.knoxListDraw(panel, 1) == 1, "nested replay");
        check(KnoxDrawList.knoxListEnd(), "outer recording");
        check(KnoxDrawList.knoxListDraw(panel, 2) == 2 && panel.hits == 2, "lost glow");
        KnoxDrawList.knoxListBegin(panel, 3);
        KnoxDrawList.knoxListBegin(panel, 4);
        for (int i = 0; i <= KnoxDrawList.MAX_OPS; i++) KnoxDrawList.addSub(panel, glow, colour, 3, 12, 9, 5, 16, 20, .5);
        check(!KnoxDrawList.knoxListEnd() && !KnoxDrawList.knoxListEnd(), "partial nested recording");

        // An ordinary nested render may record a child and continue writing
        // the parent. A late end for another slot must not finish the parent.
        var child = new Panel();
        KnoxDrawList.UI.enter();
        KnoxDrawList.knoxListBegin(panel, 5);
        var parent = KnoxDrawList.rec;
        KnoxDrawList.addSub(panel, glow, colour, 3, 12, 9, 5, 16, 20, .5);
        KnoxDrawList.UI.enter();
        KnoxDrawList.knoxListBegin(child, 6);
        KnoxDrawList.addSub(child, glow, colour, 3, 12, 9, 5, 16, 20, .5);
        check(KnoxDrawList.knoxListEndFor(6), "child recording");
        KnoxDrawList.UI.exit(child);
        check(!KnoxDrawList.knoxListEndFor(6) && KnoxDrawList.rec == parent, "late end cut off parent");
        KnoxDrawList.addSub(panel, glow, colour, 3, 12, 9, 5, 16, 20, .5);
        check(KnoxDrawList.knoxListEndFor(5), "parent recording");
        KnoxDrawList.UI.exit(panel);
        panel.hits = 0;
        check(KnoxDrawList.knoxListDraw(panel, 5) == 2 && panel.hits == 2 && child.hits == 1, "nested replay order");

        // A protected callback may return without closing a recording.
        KnoxDrawList.knoxListBegin(panel, 7);
        var interrupted = KnoxDrawList.rec;
        KnoxDrawList.addSub(panel, glow, colour, 3, 12, 9, 5, 16, 20, .5);
        KnoxDrawList.skip = 1;
        KnoxDrawList.ItemIcon.exit(null, 0, 0, 1, 0, 0);
        check(KnoxDrawList.skip == 0, "skipping after failed icon");
        KnoxDrawList.UI.exit(panel);
        for (int i = 0; i < 12000; i++) KnoxDrawList.addSub(child, glow, colour, 3, 12, 9, 5, 16, 20, .5);
        check(!KnoxDrawList.counting && KnoxDrawList.rec == null && !KnoxDrawList.knoxListEndFor(7), "stuck recording");
        check(interrupted.owner == null && interrupted.ui[0] == null && interrupted.obj[0] == null
            && interrupted.obj2[0] == null && interrupted.n == 0 && !interrupted.ready, "foreign commands retained");
        check(KnoxDrawList.knoxListDraw(child, 6) == 2, "unrelated ready list lost");

        // Reopening an ancestor used to form A -> B -> A and play one
        // command into its own buffer all the way up to MAX_OPS.
        KnoxDrawList.knoxListBegin(panel, 7);
        KnoxDrawList.knoxListBegin(child, 8);
        var inner = KnoxDrawList.rec;
        KnoxDrawList.knoxListBegin(panel, 7);
        check(KnoxDrawList.rec == interrupted && interrupted.parent == null && inner.parent == null, "recording cycle");
        KnoxDrawList.addSub(panel, glow, colour, 3, 12, 9, 5, 16, 20, .5);
        check(KnoxDrawList.knoxListEndFor(7) && !KnoxDrawList.knoxListEndFor(8), "late ancestor end");
        panel.hits = 0;
        check(KnoxDrawList.knoxListDraw(panel, 7) == 2 && panel.hits == 1, "self replay");
        KnoxDrawList.knoxListBegin(panel, 7);
        KnoxDrawList.knoxListBegin(child, 8);
        check(!KnoxDrawList.knoxListEndFor(7) && KnoxDrawList.rec == null, "unfinished child");
        KnoxDrawList.knoxListClear();

        // Close can reuse the storage. The next world must not inherit it,
        // old UI owners, hidden devices or blocked player input.
        KnoxDrawList.knoxListBegin(panel, 5);
        check(KnoxDrawList.rec == parent, "storage not reused on Tab");
        KnoxInput.knoxSetScreenOpen(true);
        KnoxInput.rMenuOpen = true;
        KnoxInput.contextDoneAt = 333;
        KnoxInput.inks.put(glow, new double[3]);
        KnoxDeviceText.hidden = panel;
        KnoxDeviceText.hiddenTV = child;
        KnoxDeviceText.suppress = true;
        KnoxDrawList.ResetUI.enter();
        check(!KnoxInput.screenOpen && !KnoxInput.rMenuOpen && KnoxInput.contextDoneAt == 0 && KnoxInput.inks.isEmpty(),
            "old input state");
        check(KnoxDeviceText.hidden == null && KnoxDeviceText.hiddenTV == null && !KnoxDeviceText.suppress, "old devices");
        check(KnoxDrawList.LISTS.isEmpty() && KnoxDrawList.rec == null && parent.owner == null, "old list buffers");
        KnoxDrawList.knoxListBegin(child, 5);
        check(KnoxDrawList.rec != parent && KnoxDrawList.knoxListEndFor(5), "next world");
        KnoxDrawList.ResetUI.enter();
        check(KnoxDrawList.knoxListDraw(child, 5) == 0, "second reset");
        var cls = new KahluaTableImpl(new HashMap<>());
        var owner = new KahluaTableImpl(new HashMap<>());
        var entry = new KahluaTableImpl(new HashMap<>());
        entry.rawset("parent", owner);
        owner.setMetatable(cls);
        owner.rawset("searchBox", entry);
        cls.rawset("Type", "KnoxScreen");
        check(KnoxInput.ownsField(entry), "reset inventory search");
        cls.rawset("Type", "ISChat");
        check(!KnoxInput.ownsField(entry), "reset touched other mod");
        cls.rawset("Type", "KnoxDevPanel");
        check(!KnoxInput.ownsField(entry), "wrong input on correct class");
        owner.rawset("search", entry);
        check(KnoxInput.ownsField(entry), "reset developer search");
    }

    static void masks(File media) throws Exception {
        File[] masks = new File(media, "textures/KnoxHealth").listFiles((dir, name) ->
            name.startsWith("hl_") && name.endsWith(".png"));
        check(masks != null && masks.length >= 34, "health masks");
        for (File file : masks) {
            var raw = KnoxHealthPaint.load(file);
            var m = KnoxHealthPaint.soften(raw, 4);
            float[] fall = m.fall(3000);
            check(fall.length == (m.x1 - m.x0 + 1) * (m.y1 - m.y0 + 1), "bounds " + file);
            for (int y = 0; y < m.h; y++) for (int x = 0; x < m.w; x++) {
                int i = y * m.w + x;
                if (m.a[i] < raw.a[i] || m.a[i] > 1) throw new AssertionError("alpha " + file);
                if (m.a[i] <= .002f) continue;
                double dx = (x - m.cx) * KnoxHealthPaint.PX, dy = (y - m.cy) * KnoxHealthPaint.PX;
                int a = (y - m.y0) * (m.x1 - m.x0 + 1) + x - m.x0;
                if (fall[a] != (float) Math.exp(-(dx * dx + dy * dy) / 3000))
                    throw new AssertionError("falloff " + file + " " + i);
            }
            var layer = new KnoxHealthPaint.Layer();
            layer.mask = m;
            layer.a = .75f;
            layer.r = layer.b = .6f;
            for (int style = 0; style < 6; style++) {
                layer.mode = KnoxHealthPaint.MODE_STYLE + style;
                KnoxHealthPaint.styled(new byte[167 * 113 * 4], 167, 113, layer, 3.25f, .8f);
            }
        }
    }

    static void frames() throws Exception {
        var s = new KnoxWoundArt.Scene();
        s.kind = 1;
        s.stitched = true;
        long first = s.sig();
        s.kind = 2;
        s.stitched = false;
        s.bleed = true;
        check(first != s.sig(), "two wounds share a frame");
        var c = new Canvas(9);
        c.kind = KIND_ECG;
        c.w = 107;
        c.h = 83;
        List<Upload> live = new ArrayList<>();
        for (int i = 0; i < 3; i++) {
            check(render(c, System.nanoTime()), "new frame");
            live.add(new Upload(c, c.ready.getAndSet(null), null));
        }
        check(!render(c, System.nanoTime() + 10_000_000_000L), "stalled upload overwritten");
        c.w = 41;
        check(render(c, System.nanoTime()), "resize during upload");
        check(c.ready.get().w == 41 && live.get(0).frame.w == 107, "frame identity");
        for (var u : live) {
            u.postRender();
            check(!u.frame.busy, "skipped frame retained");
        }
        check(c.ready.get().busy && c.dirty, "cancelled upload needs redraw");
    }

    static void release(boolean gl) throws Exception {
        if (!knoxWoundOk()) return;
        Field worker = field(KnoxWoundCanvas.class, "worker");
        for (int i = 0; i < 3; i++) {
            knoxWoundEcg(42, 48, 32, 90, 0xeecc55);
            Canvas c = canvas(42);
            Thread t = (Thread) worker.get(null);
            long start = System.nanoTime();
            while (c.ready.get() == null && System.nanoTime() - start < 3_000_000_000L) Thread.sleep(5);
            check(c.ready.get() != null, "worker failed to resume");
            if (gl) c.tex = make(48, 32);
            knoxWoundRelease(42);
            t.join(3000);
            check(!t.isAlive() && worker.get(null) == null, "worker still polling after expiry");
            if (gl) {
                var flush = RenderThread.class.getDeclaredMethod("flushInvokeQueue");
                flush.setAccessible(true);
                flush.invoke(null);
                check(c.tex.getID() == -1, "private GL texture not released");
            }
        }
    }

    static void viewpoint() throws Exception {
        // The real B42 callback and item. Only the search result is scripted.
        // Viewpoint calls signature once, then group for each container.
        var env = new KahluaTableImpl(new HashMap<>());
        LuaManager.env = env;
        LuaManager.thread = new KahluaThread(new J2SEPlatform(), env);
        LuaManager.thread.debugOwnerThread = Thread.currentThread();
        LuaManager.caller = new LuaCaller(new KahluaConverterManager());
        var base = new File(System.getProperty("java.io.tmpdir"));
        ZomboidFileSystem.instance.base.set(base);
        var item = new ComboItem("Base", "Axe", "Axe", "Item_Axe");
        boolean[] hidden = {true};
        env.rawset("KnoxViewpointUnseen", (JavaFunction) (frame, n) -> {
            frame.push(hidden[0]);
            return 1;
        });
        long id = 189325798256989L;
        KnoxViewpoint.knoxViewpointSearch(false);
        long plain = KnoxViewpoint.refreshed(id);
        KnoxViewpoint.knoxViewpointSearch(true);
        long filtered = KnoxViewpoint.refreshed(id);
        check(plain != filtered, "enabling search left unfiltered rows visible");
        check(KnoxViewpoint.seenOnly(List.of(item)).isEmpty(), "fridge search");
        KnoxViewpoint.seenOnly(List.of());
        check(KnoxViewpoint.refreshed(id) != filtered, "empty freezer cancelled fridge search");
        hidden[0] = false;
        check(KnoxViewpoint.seenOnly(List.of(item)).size() == 1, "discovered item");
        check(KnoxViewpoint.refreshed(id) == filtered && KnoxViewpoint.refreshed(id) == filtered, "stable rows");
        KnoxViewpoint.knoxViewpointSearch(false);
        check(KnoxViewpoint.refreshed(id) == plain, "disabling search");
        String[] refs = {"lastFirst", "waterObject", "waterBuilding"};
        for (String ref : refs) field(KnoxViewpoint.class, ref).set(null, new Object());
        // A new profile with every in-game module off has no search callback.
        KnoxViewpoint.knoxViewpointSearch(true);
        KnoxViewpoint.knoxViewpointParts();
        check(KnoxViewpoint.refreshed(id) == plain, "previous world's search was still filtering rows");
        for (String ref : refs) check(field(KnoxViewpoint.class, ref).get(null) == null, ref + " pinned world");
    }

    static void hot() throws Exception {
        // Isolated fixture only. Do not start a watcher or touch the player's
        // marker, game folders, or remote input.
        se.krka.kahlua.stdlib.BaseLib.register(LuaManager.env);
        var file = Files.createTempFile("runtime-hot-", ".lua");
        String path = KnoxHotEngine.norm(file.toString());
        field(KnoxHot.class, "devOn").set(null, true);
        field(KnoxHot.class, "luaRoot").set(null, KnoxHotEngine.norm(file.getParent().toString()) + "/");
        try {
            Files.writeString(file, "return x((");
            check(KnoxHot.knoxHotRun(path).startsWith("error") && !LuaManager.loaded.contains(path), "broken new module");
            Files.writeString(file, "return {n=1}");
            check(KnoxHot.knoxHotRun(path).startsWith("ok") && LuaManager.loaded.contains(path), "fixed module");
            Object value = LuaManager.loadedReturn.get(path);
            Files.writeString(file, "return x((");
            check(KnoxHot.knoxHotRun(path).startsWith("error") && value != null
                && LuaManager.loadedReturn.get(path) == value, "failed reload lost previous return");
            Files.writeString(file, "return nil");
            check(KnoxHot.knoxHotRun(path).startsWith("ok") && !LuaManager.loadedReturn.containsKey(path), "stale module");

            var engine = field(KnoxHot.class, "engine");
            var old = engine.get(null);
            KnoxDrawList.ResetUI.enter();
            check(old != null && !KnoxHot.started() && engine.get(null) == null, "reset retained DEV session");
            field(KnoxHot.class, "devOn").set(null, true);
            field(KnoxHot.class, "luaRoot").set(null, KnoxHotEngine.norm(file.getParent().toString()) + "/");
            check(KnoxHot.knoxHotRun(path).startsWith("ok") && engine.get(null) != old, "DEV restart");
        } finally {
            KnoxHot.knoxHotStop();
            Files.deleteIfExists(file);
        }
        check(!KnoxHot.started() && field(KnoxHot.class, "engine").get(null) == null, "stale Lua session");
    }

    @SuppressWarnings("unchecked")
    static void mixer() throws Exception {
        var channels = (long[]) field(KnoxSettingsAudio.class, "channels").get(null);
        var sounds = (Map<String, Long>) field(KnoxSettingsAudio.class, "sounds").get(null);
        java.util.Arrays.fill(channels, 42L);
        sounds.put("take.ogg", 24L);
        KnoxMusic.forgetMixer();
        check(channels[0] == 0 && channels[1] == 0 && sounds.isEmpty(), "retired FMOD handles");
    }

    @SuppressWarnings("unchecked")
    static ByteBuffer film(File media) throws Exception {
        File file = new File(media, "knox/news/u14_hd_day.bin");
        var film = new NewsPlayer(file);
        var fill = NewsPlayer.class.getDeclaredMethod("fill");
        fill.setAccessible(true);
        fill.invoke(film);
        var ready = (BlockingQueue<?>) field(NewsPlayer.class, "ready").get(film);
        check(ready.size() == 3, "news decode");
        Object frame = ready.remove();
        ByteBuffer rgb = (ByteBuffer) field(frame.getClass(), "bytes").get(frame);
        try (var in = new DataInputStream(new FileInputStream(file))) {
            check(in.readInt() > 0, "source film");
            var jpeg = new ByteArrayInputStream(in.readNBytes(in.readInt()));
            var ref = ImageIO.read(new MemoryCacheImageInputStream(jpeg));
            for (int y = 0; y < NewsPlayer.H; y++) for (int x = 0; x < NewsPlayer.W; x++) {
                int src = (y * NewsPlayer.W + x) * 3;
                int value = ((rgb.get(src) & 255) << 16) | ((rgb.get(src + 1) & 255) << 8) | (rgb.get(src + 2) & 255);
                if (value != (ref.getRGB(x, y) & 0xffffff)) throw new AssertionError("RGB at " + x + " " + y);
            }
        }
        var films = (Map<String, NewsPlayer>) field(NewsPlayer.class, "films").get(null);
        var pool = (BlockingQueue<ByteBuffer>) field(NewsPlayer.class, "pool").get(null);
        films.put("day", film);
        pool.add(ByteBuffer.allocateDirect(32));
        field(NewsPlayer.class, "last").setLong(film, System.nanoTime() - 10_000_000_000L);
        var trim = NewsPlayer.class.getDeclaredMethod("trim");
        trim.setAccessible(true);
        trim.invoke(null);
        check(ready.isEmpty() && pool.isEmpty(), "idle news buffers");
        fill.invoke(film);
        check(ready.size() == 3 && field(frame.getClass(), "number").getLong(ready.element()) == 0, "reopen news");
        films.clear();
        return rgb;
    }

    static void uploadFilm(ByteBuffer rgb) throws Exception {
        Texture t = make(NewsPlayer.W, NewsPlayer.H);
        var ctor = Class.forName("knox.java.NewsPlayer$Upload").getDeclaredConstructor(Texture.class, ByteBuffer.class);
        ctor.setAccessible(true);
        var upload = (TextureDraw.GenericDrawer) ctor.newInstance(t, rgb);
        upload.render();
        check(glGetError() == GL_NO_ERROR, "news upload");
        ByteBuffer dst = ByteBuffer.allocateDirect(t.getWidthHW() * t.getHeightHW() * 4);
        KnoxHealthPaint.read(t, dst);
        for (int y = 0; y < NewsPlayer.H; y += 11) for (int x = 0; x < NewsPlayer.W; x += 13) {
            int src = (y * NewsPlayer.W + x) * 3, at = (y * t.getWidthHW() + x) * 4;
            for (int i = 0; i < 3; i++) if (rgb.get(src + i) != dst.get(at + i))
                throw new AssertionError("news pixel " + x + " " + y);
        }
        upload.postRender();
        t.destroy();
    }

    static void transfers(ByteBuffer rgb) throws Exception {
        // Simulate another renderer handing back a cropped transfer with PBOs bound.
        int original = glGenTextures(), in = glGenBuffers(), out = glGenBuffers();
        glBindTexture(GL_TEXTURE_2D, original);
        glBindBuffer(GL_PIXEL_PACK_BUFFER, in);
        glBindBuffer(GL_PIXEL_UNPACK_BUFFER, out);
        for (int offset : new int[]{GL_PACK_ROW_LENGTH, GL_UNPACK_ROW_LENGTH}) {
            glPixelStorei(offset, 38);
            glPixelStorei(offset + 1, 3);
            glPixelStorei(offset + 2, 2);
            glPixelStorei(offset + 3, 8);
        }
        Texture t = make(17, 21);
        check(dbgRespec == 0 && glGetError() == GL_NO_ERROR, "private texture");
        var src = ByteBuffer.allocateDirect(32 * 32 * 4);
        for (int i = 0; i < 32 * 32; i++) src.putInt(0x667788aa);
        src.flip();
        KnoxHealthPaint.write(t, src, 32, 32);
        var copy = ByteBuffer.allocateDirect(src.limit());
        KnoxHealthPaint.read(t, copy);
        check(src.equals(copy) && glGetError() == GL_NO_ERROR, "health pixels");
        Texture grey = KnoxIconFx.knoxGreyIcon(t), hatch = KnoxIconFx.knoxHatch(44, 55);
        check(grey != null && hatch != null && glGetError() == GL_NO_ERROR, "icon copies");
        uploadFilm(rgb);
        check(glGetInteger(GL_TEXTURE_BINDING_2D) == original && glGetInteger(GL_PIXEL_PACK_BUFFER_BINDING) == in
            && glGetInteger(GL_PIXEL_UNPACK_BUFFER_BINDING) == out, "bindings changed");
        for (int offset : new int[]{GL_PACK_ROW_LENGTH, GL_UNPACK_ROW_LENGTH})
            check(glGetInteger(offset) == 38 && glGetInteger(offset + 1) == 3 && glGetInteger(offset + 2) == 2
                && glGetInteger(offset + 3) == 8, "row layout changed");
        glDeleteBuffers(in);
        glDeleteBuffers(out);
        glDeleteTextures(original);
        t.destroy();
        grey.destroy();
        hatch.destroy();
        Field page = field(KnoxIconFx.class, "page");
        long start = System.nanoTime();
        while (System.nanoTime() - start < 5_000_000_000L) {
            synchronized (KnoxIconFx.class) { if (page.get(null) == null) return; }
            Thread.sleep(50);
        }
        throw new AssertionError("icon page pinned");
    }

    // The game can request bottom-first textures before the bar loads.
    // Check the real street texture against the old top-first ImageIO path.
    static void canopy(File media) throws Exception {
        var room = new KnoxBarFrame(File::new, false);
        var files = new WinterAssets(new File(media, "knox/bar_models.txt"), new WinterUpload());
        field(KnoxBarFrame.class, "winterFiles").set(room, files);
        field(KnoxBarFrame.class, "firsLegacy").set(room, new KnoxBarFrame.Part());
        var build = KnoxBarFrame.class.getDeclaredMethod("buildStreet");
        build.setAccessible(true);
        var pictures = (Map<?, ?>) field(KnoxBarFrame.class, "pictures").get(room);
        var expected = KnoxBarMesh.upright(files.file("canopy.png"));
        try {
            org.lwjgl.stb.STBImage.stbi_set_flip_vertically_on_load(true);
            build.invoke(room);
            var actual = (KnoxBarMesh.Picture) pictures.get("winter.street");
            try {
                check(actual.width == expected.width && actual.height == expected.height
                    && actual.opaque == expected.opaque, "street texture metadata");
                check(actual.pixels.equals(expected.pixels), "street texture pixels or orientation");
            } finally {
                actual.free();
            }
            check(actual.pixels == null, "street image still held");
        } finally {
            org.lwjgl.stb.STBImage.stbi_set_flip_vertically_on_load(false);
            expected.free();
        }
    }

    static void readBack() throws Exception {
        int tex = glGenTextures(), fb = glGenFramebuffers(), pack = glGenBuffers();
        try {
            glBindTexture(GL_TEXTURE_2D, tex);
            glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA32F, 32, 32, 0, GL_RGBA, GL_FLOAT, (ByteBuffer) null);
            glBindFramebuffer(GL_FRAMEBUFFER, fb);
            glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, tex, 0);
            check(glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE, "test framebuffer");
            glClearColor(.5f, .5f, .5f, 1f);
            glClear(GL_COLOR_BUFFER_BIT);
            glBindBuffer(GL_PIXEL_PACK_BUFFER, pack);
            glPixelStorei(GL_PACK_SWAP_BYTES, 1);
            glPixelStorei(GL_PACK_SKIP_ROWS, 3);
            var room = new KnoxBarFrame(File::new, true);
            field(KnoxBarFrame.class, "width").setInt(room, 32);
            field(KnoxBarFrame.class, "height").setInt(room, 32);
            field(KnoxBarFrame.class, "watchFbo").setInt(room, fb);
            var inspect = KnoxBarFrame.class.getDeclaredMethod("lookAtPicture");
            inspect.setAccessible(true);
            inspect.invoke(room);
            var shot = KnoxMenu.Shot.class.getDeclaredMethod("pixels", int.class, int.class, ByteBuffer.class);
            shot.setAccessible(true);
            var pixels = ByteBuffer.allocateDirect(32 * 32 * 4);
            shot.invoke(null, 32, 32, pixels);
            check(Math.abs((pixels.get(0) & 255) - 128) <= 1 && glGetInteger(GL_READ_BUFFER) == GL_COLOR_ATTACHMENT0,
                    "UI screenshot attachment");
            check(glGetInteger(GL_PIXEL_PACK_BUFFER_BINDING) == pack && glGetInteger(GL_PACK_SWAP_BYTES) == 1
                    && glGetInteger(GL_PACK_SKIP_ROWS) == 3 && glGetError() == GL_NO_ERROR, "bar readback state");
        } finally {
            glDeleteBuffers(pack);
            glDeleteFramebuffers(fb);
            glDeleteTextures(tex);
        }
    }

    static void gpu(ByteBuffer rgb) throws Exception {
        check(glfwInit(), "GLFW init");
        glfwWindowHint(GLFW_VISIBLE, GLFW_FALSE);
        long win = glfwCreateWindow(64, 64, "Knox GL check", 0, 0);
        try {
            check(win != 0, "GL context");
            glfwMakeContextCurrent(win);
            org.lwjglx.opengl.Display.capabilities = org.lwjgl.opengl.GL.createCapabilities();
            System.out.println("GL " + glGetString(GL_RENDERER));
            // Only in this standalone test VM. Give B42's texture constructor
            // the context it expects, without starting the game loop.
            field(RenderThread.class, "isInitialized").set(null, true);
            field(RenderThread.class, "contextThread").set(null, Thread.currentThread());
            RenderThread.renderThread = Thread.currentThread();
            release(true);
            transfers(rgb);
            readBack();
            check(glGetError() == GL_NO_ERROR, "GL teardown");
        } finally {
            if (win != 0) glfwDestroyWindow(win);
            glfwTerminate();
        }
    }

    public static void main(String[] args) throws Exception {
        File media = new File(args[0], "42/media");
        avatars();
        lists();
        masks(media);
        frames();
        release(false);
        viewpoint();
        hot();
        mixer();
        canopy(media);
        ByteBuffer rgb = film(media);
        if (args.length > 1 && args[1].equals("--gl")) gpu(rgb);
        System.out.println("runtime: " + checks + " pass, 0 fail");
    }
}
