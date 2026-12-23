package knox.java;

import java.io.File;

import me.zed_0xff.zombie_buddy.Patch;
import se.krka.kahlua.vm.KahluaTable;

import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.ZomboidFileSystem;
import zombie.core.Core;
import zombie.core.SpriteRenderer;
import zombie.core.opengl.RenderThread;
import zombie.core.skinnedmodel.advancedanimation.AnimatedModel;
import zombie.core.skinnedmodel.animation.AnimationPlayer;
import zombie.core.skinnedmodel.model.SkinningData;
import zombie.core.textures.Texture;
import zombie.core.textures.TextureDraw;
import zombie.core.textures.TextureFBO;
import zombie.iso.IsoGridSquare;
import zombie.ui.UI3DModel;
import zombie.vehicles.UI3DScene;

/**
 * The winter bar's frame (KnoxBarFrame), for the menu's Lua (KnoxMenuSceneBar): the room's
 * list and the files on the main thread; begin and end of the frame queued to the render
 * thread among the menu's drawing, the heroes of UI3DScene between them.
 */
public final class KnoxBarLua {
    private static KnoxBarFrame frame;
    private static volatile boolean high = true;
    private static WinterMenu menu;
    private static WinterOptions options = new WinterOptions(null);
    private static boolean lights, restart, loaded, fallback;
    private static int gustRequest;

    // (the frame's own: they go with it. The camera goes with each frame as Lua had it: the heroes
    // are drawn with that one. More of these than the game can have queued)
    private static End queued;
    private static End open;  // render thread only
    private static End[] ends;
    private static int nextEnd;

    // The heroes as the frame has them (stage 4 of the plan, 2026-10-31), set from Lua each
    // frame on the main thread and copied into each End: capsules along their bones (their
    // shadows), the ember of the smoker's cigarette.
    private static final int HEROES = KnoxBarFrame.HEROES, CAPSULES = KnoxBarFrame.CAPSULES, CAPSULE = KnoxBarFrame.CAPSULE;
    private static final float[] CAPS = new float[HEROES * CAPSULES * CAPSULE];
    private static final int[] COUNT = new int[HEROES];
    private static final float[] BAGS = new float[HEROES * WinterSeats.BAG];
    // (stage 5) where each breathes from and which way: x y z, then the way; 0 0 0: not there
    private static final float[] MOUTHS = new float[HEROES * 6];
    private static float emberX, emberY, emberZ, emberGlow = -1, emberShown;

    // While the frame is open the game may bake a hero's clothes (AnimatedModel.DoRender:
    // ModelInstanceTextureCreator, into its own FBO): its endDrawing() binds back
    // TextureFBO.lastID - the menu's target, not ours - and the heroes after it went past
    // the frame. So ours is lastID while the frame is open (render thread only).
    private static int lastIdBefore;
    private static boolean lastIdOurs;
    private static int photoLastId;
    private static boolean photoLastIdOurs;

    @LuaMethod(name = "knoxNewsFilm", global = true)
    public static void knoxNewsFilm(String name, Texture texture) {
        NewsPlayer.show(name, texture);
    }

    static File find(String relative) {
        String path = ZomboidFileSystem.instance.getString(relative);
        File f = path == null ? null : new File(path);
        if (f != null && f.isFile()) return f;
        // DEV reload can add a local asset after PZ indexed the mod.
        // Resolve only the menu's own files beside the loaded manifest.
        if (!relative.startsWith("media/textures/knoxmenu/") &&
            !relative.startsWith("media/models_X/knoxmenu/")) return null;
        File manifest = find("media/knox/bar_models.txt");
        if (manifest == null) return null;
        File media = manifest.getAbsoluteFile().getParentFile().getParentFile();
        File local = new File(media, relative.substring("media/".length()));
        return local.isFile() ? local : null;
    }

    /** The bar's sounds, every frame (KnoxBarSound; stage 6, the author 2026-10-31). */
    @LuaMethod(name = "knoxBarSounds", global = true)
    public static void knoxBarSounds() {
        KnoxBarFrame f = frame;
        if (f != null) KnoxBarSound.tick(f);
    }

    /**
     * One of the dead out in the storm (the author, 2026-11-01: real zombies, not mannequins;
     * always random, always in winter clothes): scene character `id`, a body and clothes of its
     * own each time this is called. Item by item, not one of the game's outfits: those
     * leave their jackets to chance, and this one mustn't.
     */
    @LuaMethod(name = "knoxBarDead", global = true)
    public static boolean knoxBarDead(UI3DScene scene, String id) {
        AnimatedModel model = KnoxMenu.modelOf(scene, id);
        if (model == null) return false;
        try {
            java.util.concurrent.ThreadLocalRandom r = java.util.concurrent.ThreadLocalRandom.current();
            KnoxMenu.Owner o = new KnoxMenu.Owner();
            o.female = r.nextBoolean();
            o.zombie = true;
            o.visual.zombieRotStage = 1 + r.nextInt(3);
            String[] hair = o.female ? HAIR_F : HAIR;
            o.visual.setHairModel(hair[r.nextInt(hair.length)]);
            for (String[] row : WINTER) {
                String type = row[r.nextInt(row.length)];
                zombie.scripting.objects.Item script = type.isEmpty() ? null : zombie.scripting.ScriptManager.instance.getItem(type);
                zombie.core.skinnedmodel.population.ClothingItem ci = script == null ? null : script.getClothingItemAsset();
                if (ci == null) continue;
                zombie.core.skinnedmodel.visual.ItemVisual iv = new zombie.core.skinnedmodel.visual.ItemVisual();
                iv.setItemType(type);
                iv.setClothingItemName(ci.mame);
                iv.pickUninitializedValues(ci);
                o.items.add(iv);
            }
            o.visual.randomBlood();
            o.visual.randomDirt();
            model.setAnimSetName(KnoxMenu.ANIM_SET);
            model.setAnimate(true);
            model.setAlpha(1f);
            model.setOutfitName(null, o.female, true);
            KnoxMenu.setLook(model, o);
            return true;
        } catch (RuntimeException | LinkageError e) {
            return false;
        }
    }

    // ------------------------------------------------------------------- the wall of the missing

    /**
     * Where a photo goes: on sheet `slot` of the wall of the missing, in the sheet's own frame (metres
     * down from its pin, right of its middle), so it moves with it in the wind (2026-11-02). Before
     * knoxBarLoad's frame is drawn (the author, 2026-11-01: the dead heroes' portraits on the sheets).
     */
    @LuaMethod(name = "knoxBarPhotoPlace", global = true)
    public static void knoxBarPhotoPlace(double slot, double down, double across, double width, double height, double shade) {
        if (frame != null) frame.photoPlace((int) slot, (float) down, (float) across, (float) width, (float) height, (float) shade);
    }

    /**
     * One more take of a photo, into sheet `slot`'s own picture: `ui` is drawn there instead of on
     * the screen (never a child of the menu: only this draws it). `keep`: this take stays and goes
     * on the wall. False: its model isn't ready to be drawn yet.
     */
    @LuaMethod(name = "knoxBarPhotoTake", global = true)
    public static boolean knoxBarPhotoTake(UI3DModel ui, double slot, boolean keep) {
        KnoxBarFrame f = frame;
        AnimatedModel model = ui == null ? null : KnoxAvatar.modelOf(ui);
        if (f == null || model == null) return false;
        int s = (int) slot;
        // (the game's drawer: its viewport's y is Core.height - y - height; here 0)
        int size = KnoxBarFrame.PHOTO_SIZE;
        ui.setX(0);
        ui.setY(Core.height - size);
        ui.setWidth(size);
        ui.setHeight(size);
        ui.setVisible(true);
        SpriteRenderer.instance.drawGeneric(new PhotoBegin(f, s));
        try {
            ui.render();
        } catch (RuntimeException | LinkageError e) {
            SpriteRenderer.instance.drawGeneric(new PhotoEnd(f, s, false));
            return false;
        }
        boolean ready = model.isReadyToRender();
        SpriteRenderer.instance.drawGeneric(new PhotoEnd(f, s, keep && ready));
        return ready;
    }

    private static final class PhotoBegin extends TextureDraw.GenericDrawer {
        private final KnoxBarFrame frame;
        private final int slot;

        PhotoBegin(KnoxBarFrame frame, int slot) {
            this.frame = frame;
            this.slot = slot;
        }

        @Override
        public void render() {
            // (the photo's picture was bound by hand: the game's record of what is bound may be wrong -
            // the next of its sprites binds its own again; overhaul, 2026-11-04)
            Texture.lastTextureID = -1;
            if (frame.photoBegin(slot)) {
                // (a hero's clothes baked now bind back lastID: as for the frame's heroes)
                photoLastId = TextureFBO.lastID;
                photoLastIdOurs = true;
                TextureFBO.lastID = frame.photoTarget(slot);
            }
        }
    }

    private static final class PhotoEnd extends TextureDraw.GenericDrawer {
        private final KnoxBarFrame frame;
        private final int slot;
        private final boolean keep;

        PhotoEnd(KnoxBarFrame frame, int slot, boolean keep) {
            this.frame = frame;
            this.slot = slot;
            this.keep = keep;
        }

        @Override
        public void render() {
            if (photoLastIdOurs) {
                photoLastIdOurs = false;
                TextureFBO.lastID = photoLastId;
            }
            frame.photoEnd(slot, keep);
            Texture.lastTextureID = -1;
        }
    }

    // What the dead out in the storm can have on (the author, 2026-11-01): one of each row; "": nothing
    // there. An item the game hasn't got is left out. The rows in the order of the game's body
    // locations (BodyLocations.lua), as worn items come: each one's mask cuts the others, and out of
    // order parts of them were see-through (the author, 2026-11-01). Hoods down only: a hood up
    // can't go with a hat in the game, the hat stuck out through it.
    private static final String[][] WINTER = {
        {"Base.Hat_WinterHat", "Base.Hat_WoolyHat", "Base.Hat_WinterHat_SheepSkin", "Base.Hat_FurryEars"},
        {"Base.Gloves_LeatherGloves", "Base.Gloves_LeatherGlovesBlack", "Base.Gloves_HuntingCamo", ""},
        {"Base.Shoes_WorkBoots", "Base.Shoes_HikingBoots", "Base.Shoes_ArmyBoots", "Base.Shoes_BlackBoots"},
        {"Base.Trousers_Padded", "Base.Trousers_Padded_HuntingCamo", "Base.Trousers_SheepSkin"},
        {"Base.Jumper_RoundNeck", "Base.Jumper_PoloNeck"},
        {"Base.Jacket_PaddedDOWN", "Base.Jacket_Padded_HuntingCamoDOWN", "Base.Jacket_SheepSkin", "Base.JacketLong_SheepSkin"},
        {"Base.Scarf_White", "Base.Scarf_StripeBlackWhite", "Base.Scarf_StripeBlueWhite", "Base.Scarf_StripeRedWhite", "", ""},
    };
    private static final String[] HAIR = {"Bald", "CrewCut", "Short", "Messy", "Mullet", "Recede"};
    private static final String[] HAIR_F = {"Bob", "Long", "PonyTail", "Kate", "Rachel"};

    /** The game's wardrobe read? A character dressed before it stays half naked. */
    @LuaMethod(name = "knoxBarClothesLoaded", global = true)
    public static boolean knoxBarClothesLoaded() {
        zombie.core.skinnedmodel.population.OutfitManager om = zombie.core.skinnedmodel.population.OutfitManager.instance;
        return om != null && !om.isLoadingClothingItems();
    }

    /** A new frame for the room to be listed into; the one before goes. */
    @LuaMethod(name = "knoxBarStart", global = true)
    public static void knoxBarStart() {
        if (frame != null) knoxBarStop();
        lights = restart = fallback = loaded = false;
        assign(new KnoxBarFrame(KnoxBarLua::find, !options.enabled));
        // (nobody in the room yet)
        java.util.Arrays.fill(COUNT, 0);
        java.util.Arrays.fill(BAGS, 0f);
        java.util.Arrays.fill(MOUTHS, 0f);
        emberGlow = -1;
    }

    // 16 Dec. Register only the bags actually placed by addBag. Carry them
    // through an in-place graphics change, clear on the next room's cast.
    @LuaMethod(name = "knoxWinterBag", global = true)
    public static void knoxWinterBag(int slot, double x, double y, double z) {
        if (slot < 0 || slot >= HEROES) return;
        int b = slot * WinterSeats.BAG;
        BAGS[b] = (float)x;
        BAGS[b+1] = (float)y;
        BAGS[b+2] = (float)z;
        BAGS[b+3] = 1f;
    }

    private static void assign(KnoxBarFrame next) {
        frame = next;
        frame.quality(high);
        frame.standInWalkers = false;
        menu = new WinterMenu(frame);
        ends = new End[6];
        for (int i = 0; i < ends.length; i++) ends[i] = new End(menu);
        nextEnd = gustRequest = 0;
        queued = null;
    }

    // One snapshot per change, never a look-up of all settings in render.
    @LuaMethod(name = "knoxWinterSet", global = true)
    public static void knoxWinterSet(KahluaTable prefs) {
        // The wall switch is saved separately from graphics presets.
        if (prefs != null && prefs.rawget("garlandProgram") != null) {
            GarlandProgram.select(prefs.rawget("garlandProgram"));
            return;
        }
        WinterOptions next = new WinterOptions(prefs);
        if (loaded && next.enabled != options.enabled) {
            fallback = false;
            restart = frame.classic == next.enabled;
        }
        options = next;
    }

    @LuaMethod(name = "knoxWinterFocused", global = true)
    public static boolean knoxWinterFocused() {
        return org.lwjglx.opengl.Display.isActive() && KnoxMenu.knoxMenuInMenu();
    }

    @LuaMethod(name = "knoxWinterKit", global = true)
    public static String knoxWinterKit(boolean install, String prompt) {
        if (install) {
            File license = find("media/knox/ngx/LICENSE.txt");
            if (license == null) return "error";
            WinterKit.prompt(prompt, license.toPath().getParent());
        }
        return WinterKit.status();
    }

    @LuaMethod(name = "knoxWinterRetry", global = true)
    public static void knoxWinterRetry(int part) {
        if (menu == null || !loaded) return;
        if (part == 0 && fallback && options.enabled) {
            KnoxBarFrame.forget();
            fallback = false;
            restart = true;
        } else menu.retry(part);
    }

    @LuaMethod(name = "knoxWinterGust", global = true)
    public static void knoxWinterGust() {
        if (menu != null && !frame.classic) gustRequest++;
    }

    /** The same temporary uncapped comparison as the preview. DEV only. */
    @LuaMethod(name = "knoxWinterMeasure", global = true)
    public static boolean knoxWinterMeasure(int seconds) {
        if (menu == null || !KnoxHot.started()) return false;
        WinterPace.raw(seconds);
        return true;
    }

    @LuaMethod(name = "knoxWinterReload", global = true)
    public static boolean knoxWinterReload() {
        if (menu == null || !KnoxHot.started()) return false;
        KnoxBarFrame.forget();
        fallback = false;
        restart = true;
        return true;
    }

    @LuaMethod(name = "knoxWinterState", global = true)
    public static double knoxWinterState(int key) {
        if (menu == null || !loaded) return -1;
        if (key == 0 && fallback) return 4;
        if (key >= 20 && key <= 23) return WinterPace.read(key);
        return menu.read(key);
    }

    private static boolean replaceFrame(boolean classic) {
        KnoxBarFrame next = frame.replace(classic);
        KnoxBarWalkLua.watchInspect(false);
        menu.stopped = true;
        Release retire = new Release(menu, true);
        retire.successor = next;
        SpriteRenderer.instance.drawGeneric(retire);
        KnoxPlushInspection.stop();
        // Preserve the actual CYCLE phase, including when a modern load falls back.
        Watch clock = menu.watch;
        assign(next);
        if (clock != null && !clock.busy()) menu.watch = clock;
        restart = loaded = false;
        return knoxBarLoad();
    }

    // The preview rounds the metre inputs to float before the unit
    // conversion. Multiplying in Lua first displaced near silhouettes and
    // moved the finest texture taps (paired route, 16 Dec 2026).
    @LuaMethod(name = "knoxBarMetres", global = true)
    public static void knoxBarMetres(String model, double x, double ym, double z, double y, double rx, double ry, double rz,
                                     double sx, double sy, double sz, double s, double r, double g, double b, double moves) {
        float u = KnoxBarFrame.U, scale = (float) s;
        knoxBarProp(model, (float) x * u, (float) y + (float) ym * u, (float) z * u, rx, ry, rz,
            (float) sx * scale, (float) sy * scale, (float) sz * scale, r, g, b, moves);
    }

    /** Degrees and scene units; moves: KnoxBarFrame.STILL, DOOR, LAMP, PAPER, NEEDLE, PAGE, GARLAND, SWITCH, PENCIL, PINNED, BOTTLE, SWAG. */
    @LuaMethod(name = "knoxBarProp", global = true)
    public static void knoxBarProp(String model, double x, double y, double z, double rx, double ry, double rz,
                                   double sx, double sy, double sz, double r, double g, double b, double moves) {
        if (frame == null) return;
        frame.prop(model, (float) x, (float) y, (float) z, (float) rx, (float) ry, (float) rz,
            (float) sx, (float) sy, (float) sz, (float) r, (float) g, (float) b, "KnoxMenuBar.Raccoon".equals(model) ? KnoxBarFrame.PLUSH : (int) moves);
    }

    /** All its files read. False: a scene file is missing: the menu has its camp. */
    @LuaMethod(name = "knoxBarLoad", global = true)
    public static boolean knoxBarLoad() {
        if (frame == null) return false;
        try {
            frame.load();
            // Some file maps omit binary sidecars. Keep the rig next to the bar manifest.
            File manifest = find("media/knox/bar_models.txt");
            if (manifest != null) KnoxPlushInspection.prepare(frame, new File(manifest.getParentFile(), "bar_arms.bin"));
            try {
                menu.arms = new WatchArms(find("media/textures/Body/MaleBody01.png"),
                        find("media/textures/Clothes/Jacket/Jacket_White.png"));
            } catch (Exception e) {
                System.out.println("[Knox] K-92 hands unavailable: " + e);
            }
            loaded = true;
            return true;
        } catch (Throwable t) {
            System.out.println("[Knox] the bar's frame: " + t);
            if (!frame.classic) {
                fallback = true;
                return replaceFrame(true);
            }
            return false;
        }
    }

    private static final String[] WATCH_AUDIO = {
        "media/sound/knox_watch/0.wav", "media/sound/knox_watch/1.wav",
        "media/sound/knox_watch/2.wav", "media/sound/knox_watch/3.wav"
    };

    private static void watchSound(int id) {
        KnoxCamp.play(WATCH_AUDIO[id], KnoxBarSound.sfx(), 1f, false);
    }

    // 18 Dec, author. One input sample per UI frame, regardless of frame generation.
    // Return the active mode while the hands own the view, -1 once lowered.
    @LuaMethod(name = "knoxWinterWatch", global = true)
    public static double knoxWinterWatch(int command, boolean click, double dt, int saved) {
        if (menu == null || !loaded || menu.stopped) {
            KnoxBarWalkLua.watchInspect(false);
            return -1;
        }
        if (menu.watch == null) menu.watch = new Watch(options.watch, saved, KnoxBarLua::watchSound);
        Watch w = menu.watch;
        boolean available = !menu.watchFailed && menu.arms != null && menu.read(0) > 0;
        if (!available && w.opening) w.hide();
        boolean middle=false;
        if (available && (command != 0 || w.busy()) && knoxWinterFocused()) {
            if (command < 0) w.hide();
            else if (command > 0 && !KnoxPlushInspection.active) w.toggle();
            if (w.opening) {
                middle=w.phase>=1 && zombie.input.Mouse.getButtonCount()>2 && zombie.input.Mouse.isButtonDown(2);
                if (middle) {
                    w.inspect(true,zombie.input.Mouse.getXA(),zombie.input.Mouse.getYA(),
                        zombie.core.Core.getInstance().getScreenHeight());
                } else if (click && w.phase >= 1) {
                    zombie.core.Core core = zombie.core.Core.getInstance();
                    float x = 2f * zombie.input.Mouse.getXA() / core.getScreenWidth() - 1f;
                    float y = 1f - 2f * zombie.input.Mouse.getYA() / core.getScreenHeight();
                    w.select(w.hit(x, y));
                }
                if (!middle) w.scroll(Integer.signum(zombie.input.Mouse.getWheelState()));
            }
        }
        if (!middle) w.inspect(false,0,0,0);
        w.advance(dt, System.currentTimeMillis());
        KnoxBarWalkLua.watchCursor(available && w.busy());
        KnoxBarWalkLua.watchInspect(middle && w.opening);
        return available && w.busy() ? w.mode : -1;
    }

    // 13 Dec, author. Run after the ordinary camera, before UI3DScene draws the heroes.
    @LuaMethod(name = "knoxBarInspect", global = true)
    public static double knoxBarInspect(UI3DScene scene, double x, double y, boolean start, double keys, double dt) {
        boolean looking = KnoxPlushInspection.button == 2;
        if (scene == null || frame == null) {
            if (looking) {
                KnoxPlushInspection.button = -1;
                KnoxCursor.hide(false);
            }
            return 0;
        }
        try {
            int buttons = 0, wheel = 0;
            if (start || KnoxPlushInspection.active) {
                if (!org.lwjglx.opengl.Display.isActive()) {
                    KnoxPlushInspection.button = -1;
                    start = false;
                    keys = 0;
                } else {
                    int count = Math.min(3, zombie.input.Mouse.getButtonCount());
                    for (int i = 0; i < count; i++) if (zombie.input.Mouse.isButtonDown(i)) buttons |= 1 << i;
                    wheel = Integer.signum(zombie.input.Mouse.getWheelState());
                }
            }
            int state = KnoxPlushInspection.step(KnoxMenu.CAMERAS.get(scene), scene.getWidth().intValue(),
                scene.getHeight().intValue(), x, y, start, buttons, (int) keys, wheel, (float) dt);
            boolean nowLooking = state == 2 && KnoxPlushInspection.held && KnoxPlushInspection.button == 2;
            if (looking || nowLooking) KnoxCursor.hide(nowLooking);
            return state;
        } catch (RuntimeException e) {
            System.out.println("[Knox] raccoon inspection stopped: " + e);
            if (looking) KnoxCursor.hide(false);
            KnoxPlushInspection.stop();
            return 0;
        }
    }

    /** High: 4 samples a pixel, the shafts in the air, the AO. Low: without, a smaller shadow map. */
    @LuaMethod(name = "knoxBarQuality", global = true)
    public static void knoxBarQuality(boolean value) {
        high = value;
    }

    // The bar's frame and the menu's swipe are OpenGL 3.3: shaders of their own, vertex arrays,
    // targets. The game asks GLFW for no version of OpenGL, and macOS gives such a window the old
    // 2.1 - neither can be drawn there, and on a Mac they only tried and failed on the render
    // thread, through calls its driver doesn't have (the author, 2026-11-10: a Mac player's game
    // crashes since the 1.0 beta). On a Mac they aren't tried at all; elsewhere a context found
    // without 3.3 on the render thread (oldGL) stops them the same way. The menu keeps its camp.
    private static final boolean MAC = System.getProperty("os.name", "").toLowerCase(java.util.Locale.ROOT).startsWith("mac");
    private static volatile boolean oldGL;

    /** No bar and no swipe here (a Mac, or a context without OpenGL 3.3): the camp only. */
    @LuaMethod(name = "knoxBarCannot", global = true)
    public static boolean knoxBarCannot() {
        return MAC || oldGL;
    }

    /** Render thread: true if OpenGL 3.3 can't be used, before any call of it. */
    static boolean glTooOld() {
        if (MAC || oldGL) return true;
        try {
            if (org.lwjgl.opengl.GL.getCapabilities().OpenGL33) return false;
        } catch (Throwable t) {
            // (no capabilities on this thread: nothing of ours can be drawn either)
        }
        oldGL = true;
        System.out.println("[Knox] OpenGL 3.3 is not there: the menu has no bar and no swipe");
        return true;
    }

    /** The video card couldn't do it (see the console): back to the camp. */
    @LuaMethod(name = "knoxBarFailed", global = true)
    public static boolean knoxBarFailed() {
        if (knoxBarCannot()) return true;
        if (frame == null) return false;
        if (WinterKit.refresh.getAndSet(false) && options.enabled && !fallback) restart = true;
        if (restart) return !replaceFrame(!options.enabled);
        if (frame.failure() == null) return false;
        if (frame.classic) return true;
        fallback = true;
        return !replaceFrame(true);
    }

    @LuaMethod(name = "knoxBarBegin", global = true)
    public static void knoxBarBegin(UI3DScene scene, boolean walking, boolean swipe) {
        if (frame == null) return;
        End e = ends[nextEnd];
        nextEnd = (nextEnd + 1) % ends.length;
        queued = e;
        e.walking = walking;
        e.swipe = swipe;
        e.options = options;
        e.lights = lights;
        e.high = high;
        e.gust = gustRequest;
        e.now = System.nanoTime();
        float[] c = scene == null ? null : KnoxMenu.CAMERAS.get(scene);
        if (menu.watch != null) {
            e.pose.capture(menu.watch);
            if (c != null && !menu.watchFailed) menu.watch.tilt(c);
        }
        e.hasCamera = c != null;
        if (c != null) {
            c[7] = KnoxBarFrame.NEAR;
            System.arraycopy(c, 0, e.camera, 0, 7);
            System.arraycopy(c, 8, e.camera, 7, 3);
        }
        SpriteRenderer.instance.drawGeneric(e.begin);
    }

    @LuaMethod(name = "knoxBarEnd", global = true)
    public static void knoxBarEnd(UI3DScene scene, boolean animated) {
        End e = queued;
        if (e == null) return;
        queued = null;
        e.animated = animated;
        System.arraycopy(CAPS, 0, e.caps, 0, CAPS.length);
        System.arraycopy(COUNT, 0, e.count, 0, HEROES);
        System.arraycopy(BAGS, 0, e.bags, 0, BAGS.length);
        System.arraycopy(MOUTHS, 0, e.mouths, 0, MOUTHS.length);
        e.ember[0] = emberX;
        e.ember[1] = emberY;
        e.ember[2] = emberZ;
        e.ember[3] = emberGlow;
        e.ember[4] = emberShown;
        System.arraycopy(ATTACH, 0, e.attach, 0, 13);
        ATTACH[12] = 0;
        System.arraycopy(FOCUS, 0, e.focus, 0, 5);
        e.inspecting = KnoxPlushInspection.active;
        WinterPace.update(e.now, !frame.classic && e.options.light == 67108863, e.options.pace == 2,
                e.walking || e.inspecting || e.pose.phase > 0 || e.swipe, menu.read(2) > 1);
        if (e.inspecting) KnoxPlushInspection.capture(e.grip, e.focus);
        SpriteRenderer.instance.drawGeneric(e);
        menu.queueCover(e.swipe);
    }

    // 21 Dec, author. Skip only the stock movie, never the main-screen
    // state, the UI, the camp or a frame with no confirmed replacement.
    public static boolean coveringVideo() {
        WinterMenu room = menu;
        return room != null && loaded && !restart && !fallback && room.coversVideo();
    }

    @Patch(className = "zombie.gameStates.MainScreenState", methodName = "renderVideo")
    public static class Background {
        @Patch.OnEnter(skipOn = true)
        public static boolean enter() { return KnoxBarLua.coveringVideo(); }
    }

    // ------------------------------------------------------------------- the heroes

    // the capsules along a hero's bones, as tools\barframe\poses.py lays them (CHAINS): from,
    // to, radius in scene units; then the head on top of its neck
    private static final String[] BONES = {
        "Bip01_Pelvis", "Bip01_Neck", "Bip01_Neck", "Bip01_Head",
        "Bip01_L_UpperArm", "Bip01_L_Forearm", "Bip01_L_Forearm", "Bip01_L_Hand",
        "Bip01_R_UpperArm", "Bip01_R_Forearm", "Bip01_R_Forearm", "Bip01_R_Hand",
        "Bip01_L_Thigh", "Bip01_L_Calf", "Bip01_L_Calf", "Bip01_L_Foot",
        "Bip01_R_Thigh", "Bip01_R_Calf", "Bip01_R_Calf", "Bip01_R_Foot"};
    private static final float[] RADII = {0.135f, 0.06f, 0.05f, 0.042f, 0.05f, 0.042f, 0.075f, 0.055f, 0.075f, 0.055f};
    private static final float HEAD_UP = 0.1f, HEAD_RADIUS = 0.095f;   // (skeleton units, scene units)
    // the pack on the back of the one about to go, from the hero's place (poses.py's last line)
    private static final float[] PACK = {0f, 0.75f, -0.14f, 0f, 1.1f, -0.15f, 0.14f};
    // 21 Dec, author. Both ends are in the same bone frame as the fingers.
    private static final float[] TIP = {.002f, -.052f, .011f}, FILTER = {-.003f, .006f, -.009f};
    private static final float[] BACK = {0, 0, -.04f}, ATTACH = new float[13];

    private static boolean inspectWrist(UI3DScene scene, String id, double x, double y, double z, double face) {
        ATTACH[12] = 0;
        AnimationPlayer player = playerOf(KnoxMenu.modelOf(scene, id));
        if (player == null) return false;
        try {
            SkinningData data = player.getSkinningData();
            place(x, y, z, face);
            if (!bone(player, data, "Bip01_L_Hand", null, P) ||
                !bone(player, data, "Bip01_L_Forearm", null, Q)) return false;
            System.arraycopy(P, 0, ATTACH, 3, 3);
            System.arraycopy(Q, 0, ATTACH, 6, 3);
            if (!bone(player, data, "Bip01_L_Hand", BACK, P)) return false;
            System.arraycopy(P, 0, ATTACH, 9, 3);
            ATTACH[12] = 1;
            return true;
        } catch (RuntimeException e) {
            return false;
        }
    }

    private static final float DRAG_FAR = .135f, DRAG_SPAN = .095f;
    // The mouth in the head bone's space (its z is the face's way, its x up: Bob_Idle, poses.py),
    // skeleton units: a little ahead of the bone; and a point further on, for the way it faces.
    private static final float[] MOUTH = {0f, 0f, 0.055f}, MOUTH_AHEAD = {0f, 0f, 0.155f};

    // the place of the hero being read: scene units, its facing (the scene's rotY is -face)
    private static float placeX, placeY, placeZ, placeSin, placeCos;
    private static final float[] P = new float[3], Q = new float[3];

    /**
     * A bone of the hero's model in the scene, into `out`: the game's own reading
     * (UI3DScene.SceneCharacter: translate, rotateY(face), scale 1.5, the skeleton's z
     * turned round - rotateY(pi) and scale(-1, 1, 1)). `along`: a point in the bone's own
     * space, or null for the bone itself. False: no such bone yet.
     */
    private static boolean bone(AnimationPlayer player, SkinningData data, String name, float[] along, float[] out) {
        Integer i = data.boneIndices.get(name);
        if (i == null || i >= player.getModelTransformsCount()) return false;
        // (kept transposed by the game: the position is m03, m13, m23 - SceneCharacter.hitTestBone)
        org.lwjgl.util.vector.Matrix4f m = player.getModelTransformAt(i);
        float x = m.m03, y = m.m13, z = m.m23;
        if (along != null) {
            x += m.m00 * along[0] + m.m01 * along[1] + m.m02 * along[2];
            y += m.m10 * along[0] + m.m11 * along[1] + m.m12 * along[2];
            z += m.m20 * along[0] + m.m21 * along[1] + m.m22 * along[2];
        }
        x *= 1.5f;
        y *= 1.5f;
        z *= -1.5f;
        out[0] = placeX + x * placeCos + z * placeSin;
        out[1] = placeY + y;
        out[2] = placeZ - x * placeSin + z * placeCos;
        return true;
    }

    private static AnimationPlayer playerOf(AnimatedModel model) {
        if (model == null || !model.hasAnimationPlayer()) return null;
        AnimationPlayer player = model.getAnimationPlayer();
        if (player == null || !player.isReady() || player.getModelTransformsCount() == 0) return null;
        SkinningData data = player.getSkinningData();
        return data == null || data.boneIndices == null ? null : player;
    }

    private static void place(double x, double y, double z, double face) {
        placeX = (float) x;
        placeY = (float) y;
        placeZ = (float) z;
        placeSin = (float) Math.sin(Math.toRadians(face));
        placeCos = (float) Math.cos(Math.toRadians(face));
    }

    private static void capsule(int at, float[] a, float[] b, float r) {
        CAPS[at] = a[0];
        CAPS[at + 1] = a[1];
        CAPS[at + 2] = a[2];
        CAPS[at + 3] = b[0];
        CAPS[at + 4] = b[1];
        CAPS[at + 5] = b[2];
        CAPS[at + 6] = r;
    }

    /**
     * A hero's shadow for the frame: capsules along the bones of scene character `id` as it
     * stands now (scene units; face in degrees, 0 towards the camera). `pack`: the backpack
     * on its back. id null, or no model yet: that slot casts none. Main thread, each frame.
     */
    @LuaMethod(name = "knoxBarHero", global = true)
    public static boolean knoxBarHero(UI3DScene scene, String id, double slot, double x, double y, double z,
                                      double face, boolean pack) {
        int h = (int) slot;
        if (h == -1) return inspectWrist(scene, id, x, y, z, face);
        if (h == 1) emberGlow = -1;
        if (h < 0 || h >= HEROES) return false;
        COUNT[h] = 0;
        int mouth = h * 6;
        MOUTHS[mouth + 3] = MOUTHS[mouth + 4] = MOUTHS[mouth + 5] = 0f;
        AnimationPlayer player = id == null ? null : playerOf(KnoxMenu.modelOf(scene, id));
        if (player == null) return false;
        try {
            SkinningData data = player.getSkinningData();
            place(x, y, z, face);
            int at = h * CAPSULES * CAPSULE, n = 0;
            for (int i = 0; i < RADII.length; i++) {
                if (!bone(player, data, BONES[i * 2], null, P) || !bone(player, data, BONES[i * 2 + 1], null, Q)) return false;
                capsule(at + n++ * CAPSULE, P, Q, RADII[i]);
            }
            // (the head: from its bone on, the way the neck goes)
            if (!bone(player, data, "Bip01_Neck", null, P) || !bone(player, data, "Bip01_Head", null, Q)) return false;
            float dx = Q[0] - P[0], dy = Q[1] - P[1], dz = Q[2] - P[2];
            float len = (float) Math.sqrt(dx * dx + dy * dy + dz * dz);
            if (len < 1e-4f) return false;
            float up = HEAD_UP * 1.5f / len;
            P[0] = Q[0] + dx * up;
            P[1] = Q[1] + dy * up;
            P[2] = Q[2] + dz * up;
            capsule(at + n++ * CAPSULE, Q, P, HEAD_RADIUS);
            if (pack) {
                for (int k = 0; k < 2; k++) {
                    float px = PACK[k * 3], pz = PACK[k * 3 + 2];
                    float[] o = k == 0 ? P : Q;
                    o[0] = placeX + px * placeCos + pz * placeSin;
                    o[1] = placeY + PACK[k * 3 + 1];
                    o[2] = placeZ - px * placeSin + pz * placeCos;
                }
                capsule(at + n++ * CAPSULE, P, Q, PACK[6]);
            }
            COUNT[h] = n;
            if (bone(player, data, "Bip01_Head", MOUTH, P) && bone(player, data, "Bip01_Head", MOUTH_AHEAD, Q)) {
                MOUTHS[mouth] = P[0];
                MOUTHS[mouth + 1] = P[1];
                MOUTHS[mouth + 2] = P[2];
                MOUTHS[mouth + 3] = Q[0] - P[0];
                MOUTHS[mouth + 4] = Q[1] - P[1];
                MOUTHS[mouth + 5] = Q[2] - P[2];
            }
            return true;
        } catch (RuntimeException e) {
            COUNT[h] = 0;
            return false;
        }
    }

    /**
     * The ember of the cigarette in scene character `id`'s hand (its place as for knoxBarHero),
     * glowing for the frame; how much it draws now, 0..1 (the hand at the mouth: a drag), is
     * returned for its light on the face. id null: no ember (-1). shown 0..1: as far as the smoker
     * has come out of the dark.
     */
    @LuaMethod(name = "knoxBarEmber", global = true)
    public static double knoxBarEmber(UI3DScene scene, String id, double x, double y, double z, double face, double shown) {
        emberGlow = -1;
        AnimationPlayer player = id == null ? null : playerOf(KnoxMenu.modelOf(scene, id));
        if (player == null) return -1;
        try {
            SkinningData data = player.getSkinningData();
            place(x, y, z, face);
            if (!bone(player, data, "Bip01_Prop2", FILTER, P)) return -1;
            System.arraycopy(P, 0, ATTACH, 0, 3);
            if (!bone(player, data, "Bip01_Prop2", TIP, P) || !bone(player, data, "Bip01_Head", MOUTH, Q)) return -1;
            float dx = ATTACH[0] - Q[0], dy = ATTACH[1] - Q[1], dz = ATTACH[2] - Q[2];
            float d = (float) Math.sqrt(dx * dx + dy * dy + dz * dz);
            float glow = Math.max(0f, Math.min(1f, (DRAG_FAR - d) / DRAG_SPAN));
            // Seat the filter as the lips meet it. Keep a constant length through the drag.
            float seat = Math.max(0, 1-d/.061f);
            seat = Math.min(1, seat*1.65f);
            seat *= seat*(3-2*seat);
            for (int i=0;i<3;i++) ATTACH[i] += seat*(Q[i]-ATTACH[i]);
            dx=P[0]-ATTACH[0]; dy=P[1]-ATTACH[1]; dz=P[2]-ATTACH[2];
            float size=.106f*KnoxBarFrame.U/(float)Math.sqrt(dx*dx+dy*dy+dz*dz+.00000001f);
            for (int i=0;i<3;i++) P[i]=ATTACH[i]+size*(P[i]-ATTACH[i]);
            emberX = P[0];
            emberY = P[1];
            emberZ = P[2];
            emberGlow = glow;
            emberShown = (float) shown;
            return glow;
        } catch (RuntimeException e) {
            return -1;
        }
    }

    /** What scene character `id` holds in its other hand (Bip01_Prop2): set before it is dressed. */
    @LuaMethod(name = "knoxBarHand", global = true)
    public static boolean knoxBarHand(UI3DScene scene, String id, String model) {
        if ("Base.Cigarette_Lit".equals(model)) return true; // drawn with the coal by the bar
        AnimatedModel m = KnoxMenu.modelOf(scene, id);
        if (m == null) return false;
        // (its script's scale with it, as the screen's model has: the cigarette came out twice its
        // size - the author, 2026-11-01)
        KnoxAvatar.HANDS.put(m, new String[] {null, model});
        m.setSecondaryHandModelName(model);
        return true;
    }

    private static final IsoGridSquare.ResultLight[] LIGHTS = new IsoGridSquare.ResultLight[5];
    private static final float[] GARLAND = new float[6];

    // the depth of field as Lua has it now: the picture's u, v (from its bottom left), power, band, depth
    private static final float[] FOCUS = {0.5f, 0.5f, 0f, 0.12f, 0f};

    /**
     * The depth of field (the author, 2026-11-03; KnoxBarFrame.focus): the eye focused at (u, v) of
     * the picture, 0..1 from its bottom left; `power` 0..1 (0: all sharp); `band` how far off the
     * focus stays sharp; `depth` how far ahead the thing is, scene units along the view (0: the
     * depth at the point). Main thread, before knoxBarEnd.
     */
    @LuaMethod(name = "knoxBarFocus", global = true)
    public static void knoxBarFocus(double u, double v, double power, double band, double depth) {
        FOCUS[0] = (float) Math.max(0, Math.min(1, u));
        FOCUS[1] = (float) Math.max(0, Math.min(1, v));
        FOCUS[2] = (float) Math.max(0, Math.min(1, power));
        FOCUS[3] = (float) Math.max(0, band);
        FOCUS[4] = (float) Math.max(0, depth);
    }

    /** The mouse on the garland's switch. */
    @LuaMethod(name = "knoxBarSwitchLit", global = true)
    public static void knoxBarSwitchLit(boolean lit) {
        if (frame != null) frame.switchLit(lit);
    }

    /** The one asleep at the counter swats his bottle off it (KnoxBarFrame.bottleKnock; the author, 2026-11-02). */
    @LuaMethod(name = "knoxBarBottleKnock", global = true)
    public static void knoxBarBottleKnock() {
        if (frame != null) frame.bottleKnock();
    }

    /** How many times the bottle has broken on the floor since the room was built (for its sound). */
    @LuaMethod(name = "knoxBarBottleBreaks", global = true)
    public static double knoxBarBottleBreaks() {
        return frame != null ? frame.bottleBreaks() : 0;
    }

    // 16 Dec 2026. A false result keeps the old light in the legacy bar
    // and in modes 0-IV, as well as the first frame before the sky is ready.
    @LuaMethod(name = "knoxWinterActor", global = true)
    public static boolean knoxWinterActor(UI3DScene scene, String id, double x, double y, double z,
                                           double fx, double fz, double fill, double exposure, double tint, double ember) {
        if (frame == null || frame.actorLighting == null || options.light < 33554431) return false;
        return frame.actorLighting.actor(KnoxMenu.modelOf(scene, id), (float) x, (float) y, (float) z,
                (float) fx, (float) fz, (float) fill, (float) exposure, (float) tint, (float) ember);
    }

    static boolean winterProp(zombie.core.skinnedmodel.shader.Shader shader, float x, float y, float z, float scale) {
        return open != null && open.frame.actorLighting != null && open.options.light >= 33554431
                && open.frame.actorLighting.prop(shader, x, y, z, scale);
    }

    /** The garland's switch (KnoxBarFrame.garland). */
    @LuaMethod(name = "knoxBarGarland", global = true)
    public static void knoxBarGarland(boolean on, boolean atOnce) {
        lights = on;
    }

    @LuaMethod(name = "knoxBarWick", global = true)
    public static void knoxBarWick(boolean low) {
        if (frame != null) frame.wick(low);
    }

    /**
     * The bar's two lamps on a scene character: a and b, each a direction towards it in the
     * model's own space (x its side, y up, z its front) and a color; as knoxMenuFireLight
     * gives the fire's (Shader.setLight turns them into -x, z, y).
     */
    @LuaMethod(name = "knoxBarHeroLights", global = true)
    public static void knoxBarHeroLights(UI3DScene scene, String id, double ax, double ay, double az,
                                         double ar, double ag, double ab, double bx, double by, double bz,
                                         double br, double bg, double bb, double hx, double hy, double hz, double fx, double fz) {
        AnimatedModel model = KnoxMenu.modelOf(scene, id);
        if (model == null) return;
        synchronized (LIGHTS) {
            for (int i = 0; i < LIGHTS.length; i++) {
                if (LIGHTS[i] == null) LIGHTS[i] = new IsoGridSquare.ResultLight();
                LIGHTS[i].radius = 0;
            }
            light(LIGHTS[0], ax, ay, az, ar, ag, ab);
            light(LIGHTS[1], bx, by, bz, br, bg, bb);
            // (the garland's, if on and it reaches him, as one light: x y z of the room, in his own space)
            KnoxBarFrame f = frame;
            if (f != null) {
                f.garlandLight((float) hx, (float) hy, (float) hz, GARLAND);
                float gx = GARLAND[0], gy = GARLAND[1], gz = GARLAND[2];
                light(LIGHTS[2], gx * fz - gz * fx, gy, gx * fx + gz * fz, GARLAND[3], GARLAND[4], GARLAND[5]);
            }
            model.setLights(LIGHTS, 0.5f, 0.5f, 0.5f);
        }
    }

    private static void light(IsoGridSquare.ResultLight l, double mx, double my, double mz, double r, double g, double b) {
        if (r <= 0 && g <= 0 && b <= 0) return;
        l.x = (int) Math.round(-mx * 100);
        l.y = (int) Math.round(mz * 100);
        l.z = (int) Math.round(my * 100);
        l.r = (float) r;
        l.g = (float) g;
        l.b = (float) b;
        l.radius = 100000;   // no falloff: the color is the strength
    }

    /** Back to the game's own: the frame is closed (render thread). */
    private static void giveBackLastId() {
        if (!lastIdOurs) return;
        lastIdOurs = false;
        TextureFBO.lastID = lastIdBefore;
    }

    /** A save is loading: the frame's big targets go till the menu is back (the next begin rebuilds them). */
    @LuaMethod(name = "knoxBarRest", global = true)
    public static void knoxBarRest() {
        WinterPace.clear();
        if (menu != null) SpriteRenderer.instance.drawGeneric(new Release(menu, false));
    }

    // ---- the menu's scenes change by a swipe (the author, 2026-11-02): KnoxMenuSwipe, among the menu's drawing

    private static final class Cover extends TextureDraw.GenericDrawer {
        float alpha;
        int x, y, w, h;

        @Override public void render() {
            WinterPresent.settings(alpha, x, y, w, h);
        }
    }

    private static final Cover[] COVERS = new Cover[6];
    private static int nextCover;

    @LuaMethod(name = "knoxWinterModal", global = true)
    public static void knoxWinterModal(double alpha, int x, int y, int w, int h) {
        if (menu == null || frame.classic || options.factor <= 1 && (!options.defaultFactor || menu.read(2) <= 1)) return;
        Cover c = COVERS[nextCover];
        if (c == null) c = COVERS[nextCover] = new Cover();
        nextCover = (nextCover + 1) % COVERS.length;
        c.alpha = (float) alpha;
        c.x = x;
        c.y = y;
        c.w = w;
        c.h = h;
        SpriteRenderer.instance.drawGeneric(c);
    }

    private static final class Swipe extends TextureDraw.GenericDrawer {
        float k, blur;
        int dir;
        boolean coming;

        @Override
        public void render() {
            if (dir == 0) KnoxMenuSwipe.take(coming);
            else KnoxMenuSwipe.draw(k, dir, coming, blur);
        }
    }

    // What has to reach the video card whatever happens (QA, 2026-11-04). A drawer queued between two
    // frames - the game starting, a new resolution, a Lua reset - goes out with the state the next frame
    // clears, never drawn: the bar's ~40 MB of pictures, buffers and programs stayed on the card for the
    // rest of the game. Such a state calls postRender on the main thread though, drawn or not.
    private abstract static class Sure extends TextureDraw.GenericDrawer {
        private volatile boolean done;

        abstract void job();

        @Override
        public void render() {
            done = true;
            job();
        }

        @Override
        public void postRender() {
            if (done) return;
            done = true;
            RenderThread.queueInvokeOnRenderContext(() -> {
                try {
                    job();
                } catch (Throwable t) {
                    System.out.println("[Knox] the bar's frame: " + t);
                }
            });
        }
    }

    // (the states the game's renderer has queued, as End's; two a frame)
    private static final Swipe[] SWIPES = new Swipe[12];
    static {
        for (int i = 0; i < SWIPES.length; i++) SWIPES[i] = new Swipe();
    }
    private static int nextSwipe;

    /** What's been drawn so far this frame is the first of the two scenes: kept. */
    @LuaMethod(name = "knoxMenuSwipeTake", global = true)
    public static void knoxMenuSwipeTake(boolean coming) {
        knoxMenuSwipeDraw(0, 0, coming, 0);
    }

    /** The second of them: both up, the one coming k of the way in; dir 1: from the right; blur: of the screen's width. */
    @LuaMethod(name = "knoxMenuSwipeDraw", global = true)
    public static void knoxMenuSwipeDraw(double k, double dir, boolean coming, double blur) {
        Swipe s = SWIPES[nextSwipe];
        nextSwipe = (nextSwipe + 1) % SWIPES.length;
        s.k = (float) k;
        s.dir = (int) dir;
        s.coming = coming;
        s.blur = (float) blur;
        SpriteRenderer.instance.drawGeneric(s);
    }

    @LuaMethod(name = "knoxMenuSwipeFree", global = true)
    public static void knoxMenuSwipeFree() {
        // (a new one each time: a Sure is good for one job)
        SpriteRenderer.instance.drawGeneric(new Sure() {
            @Override
            void job() {
                KnoxMenuSwipe.free();
            }
        });
    }

    private static final class Lights extends TextureDraw.GenericDrawer {
        float[] lights;
        float flicker;

        @Override
        public void render() {
            KnoxMenu.sceneLights = lights;
            KnoxMenu.fireFlicker = flicker;
        }
    }

    /** Two scenes are drawn in a swipe, one set of lights in the game's shader: this one's from here on in the drawing. */
    @LuaMethod(name = "knoxMenuLightsQueued", global = true)
    public static void knoxMenuLightsQueued(se.krka.kahlua.vm.KahluaTable t, double flicker) {
        if (t == null) return;
        float[] v = new float[t.rawget(Double.valueOf(30)) != null ? 30 : 23];
        for (int i = 0; i < v.length; i++) {
            Object o = t.rawget(Double.valueOf(i + 1));
            v[i] = o instanceof Double ? ((Double) o).floatValue() : 0f;
        }
        Lights l = new Lights();
        l.lights = v;
        l.flicker = (float) flicker;
        SpriteRenderer.instance.drawGeneric(l);
    }

    /** The bar's files read in the background, for the next switch to it (the author, 2026-11-02). */
    @LuaMethod(name = "knoxBarPrepare", global = true)
    public static void knoxBarPrepare() {
        if (knoxBarCannot()) return;   // (a bar that can't be drawn: nothing of it into memory)
        KnoxBarFrame.prepare(KnoxBarLua::find);
    }

    /** Into the game: what was read off the memory. */
    @LuaMethod(name = "knoxBarForget", global = true)
    public static void knoxBarForget() {
        KnoxBarFrame.forget();
        KnoxPlushInspection.forget();
    }

    /** The video card refused it: the old dark instead. */
    @LuaMethod(name = "knoxMenuSwipeFailed", global = true)
    public static boolean knoxMenuSwipeFailed() {
        return knoxBarCannot() || KnoxMenuSwipe.failed();
    }

    /** A swipe to the camp. The room itself is released even on a short visit. */
    @LuaMethod(name = "knoxWinterTab", global = true)
    public static void knoxWinterTab() {
        stop(true);
    }

    /** Everything the frame holds, off the video card: the menu is gone. */
    @LuaMethod(name = "knoxBarStop", global = true)
    public static void knoxBarStop() {
        stop(false);
        SpriteRenderer.instance.drawGeneric(new Sure() {
            @Override void job() { WinterStandby.poll(true); }
        });
    }

    private static void stop(boolean tab) {
        WinterPace.clear();
        KnoxBarWalkLua.knoxBarWalkStop(null);
        if (frame == null) return;
        KnoxPlushInspection.stop();
        KnoxBarWalkLua.watchInspect(false);
        menu.stopped = true;
        SpriteRenderer.instance.drawGeneric(new Release(menu, true, tab));
        frame = null;
        menu = null;
        loaded = false;
        queued = null;
        ends = null;
    }

    // 16 Dec. The UI3DScene draw calls are already in the game's queue
    // when Tab retires this room on the main thread. They can still bind
    // textures and change the blend mode even though no bar frame starts.
    private static final WinterState skipped = new WinterState();
    private static boolean skipping;

    private static void interrupted() {
        if (skipping) {
            skipping = false;
            giveBackLastId();
            skipped.pop();
        }
        if (open == null) return;
        End last = open;
        open = null;
        giveBackLastId();
        last.owner.cancel();
    }

    private static final class Begin extends TextureDraw.GenericDrawer {
        private final End e;

        Begin(End e) {
            this.e = e;
        }

        @Override
        public void render() {
            interrupted();
            if (e.hasCamera) e.frame.camera(e.camera);
            if (e.owner.begin(e.options, e.high, e.walking, e.animated, e.lights, e.gust, e.now, e.swipe, e.pose)) {
                open = e;
                lastIdBefore = TextureFBO.lastID;
                lastIdOurs = true;
                TextureFBO.lastID = e.frame.target();
            } else if (!glTooOld()) {
                skipped.push(17);
                lastIdBefore = TextureFBO.lastID;
                lastIdOurs = true;
                skipping = true;
            }
        }
    }

    private static final class End extends TextureDraw.GenericDrawer {
        final WinterMenu owner;
        final KnoxBarFrame frame;
        final Begin begin;
        final float[] camera = new float[10];
        final WatchPose pose = new WatchPose();
        boolean hasCamera, animated, inspecting, walking, lights, high, swipe;
        int gust;
        long now;
        WinterOptions options;
        final KnoxBarFrame.Grip grip = new KnoxBarFrame.Grip();
        final float[] caps = new float[CAPS.length], ember = new float[5], attach = new float[13];
        final int[] count = new int[HEROES];
        final float[] bags = new float[HEROES * WinterSeats.BAG];
        final float[] mouths = new float[MOUTHS.length];
        final float[] focus = new float[5];

        End(WinterMenu owner) {
            this.owner = owner;
            this.frame = owner.frame;
            this.begin = new Begin(this);
        }

        @Override
        public void render() {
            if (open != this) {
                interrupted();
                return;
            }
            giveBackLastId();
            open = null;
            try {
                frame.grip = inspecting ? grip : null;
                frame.heroes(caps, count);
                frame.shelter(bags);
                frame.mouths(mouths);
                System.arraycopy(attach, 0, frame.attach, 0, 13);
                frame.ember(ember[0], ember[1], ember[2], ember[3], ember[4]);
                frame.focus(focus[0], focus[1], focus[2], focus[3], focus[4]);
                owner.finish(pose);
            } catch (Throwable t) {
                owner.cancel();
                frame.fail(t);
            }
        }
    }

    private static final class Release extends Sure {
        private final WinterMenu owner;
        private final boolean destroy, tab;
        private KnoxBarFrame successor;

        Release(WinterMenu owner, boolean destroy) {
            this(owner, destroy, false);
        }

        Release(WinterMenu owner, boolean destroy, boolean tab) {
            this.owner = owner;
            this.destroy = destroy;
            this.tab = tab;
        }

        @Override
        void job() {
            if (open != null && open.owner == owner) interrupted();
            if (successor != null) owner.frame.movePhotosTo(successor);
            owner.rest(destroy, tab);
        }
    }

    // The following three bridges are public. Patch bodies are inlined into
    // the game's own packages and must not reference private members here.
    public static void characterCamera() {
        if (open != null) open.frame.actorCamera(Core.getInstance().projectionMatrixStack.peek());
    }

    public static void beforeSwap() {
        interrupted();
        WinterStandby.poll(false);
        WinterPresent.beforeSwap();
    }

    public static void afterSwap() {
        WinterPresent.afterSwap();
    }

    // The nested UI3DScene camera is package-private and not transformed by
    // ZombieBuddy. This is the next call after that camera pushes both stacks.
    @Patch(className = "zombie.core.skinnedmodel.advancedanimation.AnimatedModel", methodName = "StartCharacter")
    public static class CharacterCamera {
        @Patch.OnEnter
        public static void enter() {
            KnoxBarLua.characterCamera();
        }
    }

    public static void capturePose(AnimatedModel.AnimatedModelInstanceRenderData part) {
        if (open != null && open.frame.actorMotion != null) open.frame.actorMotion.pose(part);
    }

    @Patch(className = "zombie.core.skinnedmodel.advancedanimation.AnimatedModel", methodName = "DrawChar")
    public static class ActorPose {
        @Patch.OnExit
        public static void exit(@Patch.Argument(0) AnimatedModel.AnimatedModelInstanceRenderData part) {
            KnoxBarLua.capturePose(part);
        }
    }

    // 16 Dec 2026. A bag or a hand prop uses the scene's other drawer. Its
    // viewport too is reset to the full window just before starting the shader.
    @Patch(className = "zombie.core.skinnedmodel.shader.Shader", methodName = "Start")
    public static class PropCamera {
        @Patch.OnEnter
        public static void enter() {
            KnoxBarLua.characterCamera();
        }
    }

    @Patch(className = "org.lwjglx.opengl.Display", methodName = "swapBuffers")
    public static class FrameSwap {
        @Patch.OnEnter
        public static void enter() {
            KnoxBarLua.beforeSwap();
        }

        @Patch.OnExit
        public static void exit() {
            KnoxBarLua.afterSwap();
        }
    }
}
