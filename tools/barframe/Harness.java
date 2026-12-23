import java.awt.image.BufferedImage;
import java.io.File;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.Properties;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import javax.imageio.ImageIO;

import knox.java.KnoxBarFrame;
import knox.java.KnoxBarWalk;
import knox.java.BarInspection;
import static org.lwjgl.glfw.GLFW.*;

import org.lwjgl.BufferUtils;
import org.lwjgl.glfw.GLFW;
import org.lwjgl.opengl.GL;
import org.lwjgl.opengl.GL11;
import org.lwjgl.opengl.GL33;

/**
 * The winter bar's frame without the game (2026-10-31): a hidden window on the real video
 * card, the frame's own code (KnoxBarFrame), the props of KnoxMenuSceneBar.lua. Takes a
 * picture and the time of each pass. No game process. Grey stand-ins use the heroes' poses.
 *
 * args: out.png width height [time] [low] [frames] or --walk for the interactive viewer
 * -Dbar.story=2 or -Dbar.story=phone: render one of the Lua conversations.
 * -Dbar.story=aim with -Dbar.cam: show the prompt for the object in view.
 */
public final class Harness {
    private static final float U = KnoxBarFrame.U;

    public static void main(String[] args) throws Exception {
        if (args.length == 0) throw new IllegalArgumentException("Expected out.png width height [time] [quality] [frames] or --walk");
        if ("--walk".equals(args[0])) {
            walk(new File(System.getProperty("knox.mod", ".")));
            return;
        }
        String out = args[0];
        int w = Integer.parseInt(args[1]), h = Integer.parseInt(args[2]);
        float time = args.length > 3 ? Float.parseFloat(args[3]) : 12f;
        boolean low = args.length > 4 && "low".equals(args[4]);
        int frames = args.length > 5 ? Integer.parseInt(args[5]) : 40;
        File mod = new File(System.getProperty("knox.mod", "."));
        File[] roots = roots(mod);
        String festive = "0".equals(System.getProperty("bar.heroes")) ? null : System.getProperty("bar.festive");

        if (!GLFW.glfwInit()) throw new IllegalStateException("glfw");
        GLFW.glfwWindowHint(GLFW.GLFW_VISIBLE, GLFW.GLFW_FALSE);
        long window = GLFW.glfwCreateWindow(64, 64, "knox bar", 0, 0);
        if (window == 0) throw new IllegalStateException("window");
        GLFW.glfwMakeContextCurrent(window);
        GLFW.glfwSwapInterval(0);
        GL.createCapabilities();
        System.out.println(GL33.glGetString(GL33.GL_RENDERER) + " | " + GL33.glGetString(GL33.GL_VERSION));

        KnoxBarFrame frame = new KnoxBarFrame(relative -> {
            if (festive != null) {
                File local = new File(festive, relative);
                if (local.isFile()) return local;
            }
            for (File r : roots) {
                File f = new File(r, relative);
                if (f.isFile()) return f;
            }
            return null;
        }, Boolean.getBoolean("bar.legacy"));
        BarInspection.selectGarland(Integer.getInteger("bar.program", 0));
        frame.weatherSeed(Integer.getInteger("bar.seed", 23));
        frame.dayV.hour(Double.parseDouble(System.getProperty("bar.hour", "18.25")));
        File lua = new File(mod, "42/media/lua/client/Knox/KnoxMenuSceneBar.lua");
        readProps(lua, frame);
        if (festive != null) {
            String actors = Files.readString(new File(festive, "figures.lua").toPath());
            readBlock(actors, frame, 0, 0);
        }
        long t0 = System.nanoTime();
        frame.load();
        System.out.printf("load %.0f ms%n", (System.nanoTime() - t0) / 1e6);
        // -Dbar.heroes=0: the room alone; -Dbar.glow=0..1: the smoker's drag
        if (!"0".equals(System.getProperty("bar.heroes"))) {
            readSeats(lua, frame, Float.parseFloat(System.getProperty("bar.glow", "0.3")));
            if (festive != null) frame.showStandIns(false);
        }
        frame.quality(!low);
        // -Dbar.cam=fov,ex,ey,ez,tx,ty,tz in metres: another look at the room
        String cam = System.getProperty("bar.cam");
        float[] eye = null;
        if (cam != null) {
            String[] c = cam.split(",");
            eye = new float[] {Float.parseFloat(c[0]), Float.parseFloat(c[1]) * U, Float.parseFloat(c[2]) * U, Float.parseFloat(c[3]) * U,
                Float.parseFloat(c[4]) * U, Float.parseFloat(c[5]) * U, Float.parseFloat(c[6]) * U};
            frame.camera(eye);
        }
        frame.profile = true;
        Runnable drop = Boolean.getBoolean("bar.watch") ? BarInspection.wrist(frame,mod,roots[2]) : null;

        int tex = GL33.glGenTextures();
        GL33.glBindTexture(GL33.GL_TEXTURE_2D, tex);
        GL33.glTexImage2D(GL33.GL_TEXTURE_2D, 0, GL33.GL_RGBA8, w, h, 0, GL33.GL_RGBA, GL33.GL_UNSIGNED_BYTE, (ByteBuffer) null);
        int fbo = GL33.glGenFramebuffers();
        GL33.glBindFramebuffer(GL33.GL_FRAMEBUFFER, fbo);
        GL33.glFramebufferTexture2D(GL33.GL_FRAMEBUFFER, GL33.GL_COLOR_ATTACHMENT0, GL33.GL_TEXTURE_2D, tex, 0);
        GL33.glViewport(0, 0, w, h);

        // -Dbar.garland=1: the garland on
        if ("1".equals(System.getProperty("bar.garland"))) frame.garland(true, true);
        if ("low".equals(System.getProperty("bar.wick"))) frame.wick(true);
        // -Dbar.pencil=seconds: the pencil held on its way off the counter; -Dbar.switch=1: the mouse on the switch
        knox.java.KnoxBarFrame.pencilHeld = Float.parseFloat(System.getProperty("bar.pencil", "-1"));
        frame.switchLit("1".equals(System.getProperty("bar.switch")));
        // -Dbar.page=0..1: a journal's page held on its way
        knox.java.KnoxBarFrame.pageHeld = Float.parseFloat(System.getProperty("bar.page", "-1"));
        // -Dbar.bottle=seconds: the whiskey bottle held on its way off the counter
        knox.java.KnoxBarFrame.bottleHeld = Float.parseFloat(System.getProperty("bar.bottle", "-1"));
        // -Dbar.focus=u,v,power,band[,depth]: the depth of field, focused at (u, v) of the picture (2026-11-03)
        String focus = System.getProperty("bar.focus");
        if (focus != null) {
            String[] f = focus.split(",");
            frame.focus(Float.parseFloat(f[0]), Float.parseFloat(f[1]), Float.parseFloat(f[2]), Float.parseFloat(f[3]),
                f.length > 4 ? Float.parseFloat(f[4]) : 0f);
        }
        knox.java.Neural pipeline = null;
        // WinterMenu bypasses Neural for classic lighting (no motion pass).
        if (!Boolean.getBoolean("bar.legacy") && System.getProperty("bar.aa") != null) {
            pipeline = new knox.java.Neural(window, Boolean.getBoolean("bar.async"));
            pipeline.requestAA(Integer.getInteger("bar.aa", 1));
            pipeline.requestFG(Integer.getInteger("bar.fg", 1));
        }
        double sum = 0;
        String report = "";
        for (int i = 0; i < frames; i++) {
            long a = System.nanoTime();
            String drag = System.getProperty("bar.drag");
            if (drag != null && emberAt != null) {
                float t = (time + i / 60f) / Float.parseFloat(drag);
                float g = Math.max(0f, 1f - Math.abs(t - (float) Math.floor(t) - 0.5f) * 8f);
                frame.ember(emberAt[0], emberAt[1], emberAt[2], g, 1f);
            }
            if (pipeline != null) {
                if (Boolean.getBoolean("bar.switchTest")) {
                    if (i == frames/4) pipeline.requestAA(2);
                    if (i == frames/2) pipeline.requestAA(1);
                    if (i == frames*3/4) pipeline.requestAA(4);
                    if (i == frames*2/3) pipeline.requestFG(1);
                    if (i == frames*5/6) pipeline.requestFG(2);
                }
                pipeline.draw(frame, time + i / 60f, w, h, true);
                if (i == frames - 1) {
                    System.out.println(pipeline.summary());
                    if (Boolean.getBoolean("bar.intermediate")) pipeline.show(0);
                }
            } else {
                frame.begin();
                frame.end(time + i / 60f * (frames > 50 ? 1 : 0));
            }
            GL33.glFinish();
            double ms = (System.nanoTime() - a) / 1e6;
            if (i > 4) sum += ms;
            if (i == frames - 1) report = frame.profileReport();
            if (frame.failure() != null) throw new IllegalStateException(frame.failure());
        }
        int err = GL33.glGetError();
        System.out.printf("door bangs %d%n", frame.doorBangs());
        System.out.printf("%dx%d %s: %.2f ms a frame (%.0f fps), gl error %d%n", w, h, low ? "low" : "high", sum / (frames - 5), 1000 / (sum / (frames - 5)), err);
        System.out.println(report);

        // -Dbar.swipe=k,dir: the menu's swipe (KnoxMenuSwipe): the room going, a plain colour coming
        String swipe = System.getProperty("bar.swipe");
        if (swipe != null) {
            String[] s = swipe.split(",");
            knox.java.KnoxMenuSwipe.take(false);
            GL33.glClearColor(0.5f, 0.1f, 0.1f, 1f);
            GL33.glClear(GL33.GL_COLOR_BUFFER_BIT);
            knox.java.KnoxMenuSwipe.draw(Float.parseFloat(s[0]), Integer.parseInt(s[1]), true, s.length > 2 ? Float.parseFloat(s[2]) : 0f);
            System.out.println("swipe failed: " + knox.java.KnoxMenuSwipe.failed() + ", gl error " + GL33.glGetError());
        }
        String story = System.getProperty("bar.story");
        if (story != null) {
            try (BarOverlay overlay = new BarOverlay(mod, 0, w, h)) {
                if ("aim".equals(story)) {
                    if (eye == null) throw new IllegalArgumentException("bar.story=aim needs bar.cam");
                    overlay.update(eye, 1, time);
                } else {
                    overlay.start(story, time);
                    if (!overlay.open()) throw new IllegalArgumentException("Story not open: " + story);
                }
                GL33.glBindFramebuffer(GL33.GL_DRAW_FRAMEBUFFER, fbo);
                overlay.draw(w, h);
                int error = GL33.glGetError();
                if (error != 0) throw new IllegalStateException("Overlay GL " + error);
            }
        }
        GL33.glBindFramebuffer(GL33.GL_READ_FRAMEBUFFER, fbo);
        ByteBuffer pixels = BufferUtils.createByteBuffer(w * h * 4);
        GL33.glPixelStorei(GL33.GL_PACK_ALIGNMENT, 1);
        GL33.glReadPixels(0, 0, w, h, GL33.GL_RGBA, GL33.GL_UNSIGNED_BYTE, pixels);
        BufferedImage img = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB);
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                int at = (x + (h - 1 - y) * w) * 4;
                img.setRGB(x, y, (pixels.get(at) & 255) << 16 | (pixels.get(at + 1) & 255) << 8 | (pixels.get(at + 2) & 255));
            }
        }
        ImageIO.write(img, "png", new File(out));
        if (pipeline != null) pipeline.close();
        if (drop != null) drop.run();
        frame.release();
        GLFW.glfwTerminate();
        System.exit(0);
    }

    // Author, 13 Dec. Interactive inspection without booting PZ. Look through
    // the same lens, run the same body, keep both across a successful reload.
    private static long revision(File mod) {
        File media = new File(mod, "42/media");
        long stamp = new File(media, "lua/client/Knox/KnoxMenuSceneBar.lua").lastModified()
            + new File(media, "knox/bar_models.txt").lastModified();
        for (String dir : new String[] {"shaders/knoxbar", "models_X/knoxmenu", "textures/knoxmenu"}) {
            File[] files = new File(media, dir).listFiles();
            if (files != null) for (File f : files) if (dir.startsWith("shaders") || f.getName().startsWith("bar_")) stamp += f.lastModified();
        }
        return stamp;
    }

    private static int down(long w, int key) { return glfwGetKey(w, key) == GLFW_PRESS ? 1 : 0; }

    // Author, 15 Dec: Esc returns the viewer to the menu shot, even after losing focus.
    // Keep advancing the walk through its exit and wait for old movement input to clear.
    static final class WalkMode {
        final KnoxBarWalk body = new KnoxBarWalk();
        boolean started, held, waitRelease, crouched;
        private boolean toggleCrouch;
        private float zoom, crouch;
        private double zoomScale = 1.6, zoomIn = .46, zoomOut = .46;

        // 15 Dec, author. Lens tuning is preview-only and can change on F5.
        void reloadLens(File mod) {
            File source = new File(mod, "tools/barframe/zoom.properties");
            if (!source.isFile()) return;
            try (var reader = Files.newBufferedReader(source.toPath())) {
                Properties p = new Properties();
                p.load(reader);
                double scale = Double.parseDouble(p.getProperty("scale", ""));
                double in = Double.parseDouble(p.getProperty("inSeconds", ""));
                double out = Double.parseDouble(p.getProperty("outSeconds", ""));
                if (!(scale >= 1 && scale <= 5 && in > 0 && in <= 5 && out > 0 && out <= 5))
                    throw new IllegalArgumentException("Invalid zoom settings");
                zoomScale = scale;
                zoomIn = in;
                zoomOut = out;
            } catch (java.io.IOException | IllegalArgumentException e) {
                System.err.println("Keeping previous preview zoom: " + e);
            }
        }

        WalkMode() { reset(); }

        // 15 Dec, author. Count taps even between frames, ignore keyboard repeat.
        void key(int key, int action) {
            if (action == GLFW_PRESS && (key == GLFW_KEY_LEFT_CONTROL || key == GLFW_KEY_RIGHT_CONTROL))
                toggleCrouch = !toggleCrouch;
        }

        void stance(boolean talking) {
            if (held && !talking && toggleCrouch) crouched = !crouched;
            toggleCrouch = false;
        }

        private void reset() {
            body.begin(-3.4f,1.95f,3.9f,-1,1.25f,-5);
            zoom = crouch = 0;
            started = crouched = false;
        }

        void input(boolean focus, boolean esc, boolean enter) {
            if (!focus) held = false;
            if (esc && started) {
                body.leave();
                crouched = false;
                held = false;
                waitRelease = true;
            }
            if (body.leaving()) return;
            if (!enter) waitRelease = false;
            if (focus && !esc && enter && !waitRelease) started = held = true;
        }

        private static float slide(float t, boolean on, double dt, double seconds) {
            return (float)Math.max(0, Math.min(1, t + (on ? dt : -dt) / seconds));
        }

        private static float ease(float t) { return t*t*(3-2*t); }

        // 15 Dec, author. Offset both ends of the sight line so crouching doesn't tilt it.
        void frame(double dt, boolean zooming) {
            body.frame(started ? dt : 0, -3.4f,1.95f,3.9f,-1,1.25f,-5,32);
            if (body.over()) reset();
            boolean close = held && zooming;
            zoom = slide(zoom, close, dt, close ? zoomIn : zoomOut);
            crouch = slide(crouch, crouched, dt, .34);
            float[] view = body.view;
            float drop = .44f * U * ease(crouch);
            view[1] -= drop;
            view[4] -= drop;
            if (zoom > 0) view[9] = (float)Math.toDegrees(2 * Math.atan(
                Math.tan(Math.toRadians(view[9]) * .5) / (1 + (zoomScale - 1) * ease(zoom))));
        }
    }

    // Same menu target and minimum hit area as KnoxMenuSceneBar:switchRect.
    static final class GarlandSwitch {
        private final Matrix4f pv = new Matrix4f();
        private final Vector3f base = new Vector3f(), top = new Vector3f();
        boolean pressed;

        boolean hit(float[] c, int w, int h, double x, double y) {
            pv.setPerspective((float)Math.toRadians(c[0]), w/(float)h, .1f, 200)
                .lookAt(c[1],c[2],c[3],c[4],c[5],c[6],0,1,0);
            pv.transformProject(base.set(2.4f*U,1.53f*U,-7.9f*U));
            pv.transformProject(top.set(2.4f*U,1.83f*U,-7.9f*U));
            double metre = Math.abs(base.y-top.y)*h/.6;
            return Math.abs(x-(1+base.x)*w*.5) <= Math.max(11,.10*metre)
                && Math.abs(y-(1-base.y)*h*.5) <= Math.max(14,.15*metre);
        }
    }

    private static int inspectionKeys(long win) {
        return down(win, GLFW_KEY_RIGHT) | down(win, GLFW_KEY_LEFT) << 1
            | down(win, GLFW_KEY_DOWN) << 2 | down(win, GLFW_KEY_UP) << 3
            | down(win, GLFW_KEY_Q) << 4 | down(win, GLFW_KEY_E) << 5
            | (down(win, GLFW_KEY_ESCAPE) | down(win, GLFW_KEY_ENTER)) << 6
            | down(win, GLFW_KEY_R) << 7;
    }

    // The standalone GLFW window has a compatibility context. Cover the long return
    // just as the game's menu panel does when the camera crosses the room.
    private static void fade(float dark) {
        if (dark <= 0) return;
        GL33.glUseProgram(0);
        GL11.glDisable(GL11.GL_DEPTH_TEST);
        GL11.glDisable(GL11.GL_CULL_FACE);
        GL11.glEnable(GL11.GL_BLEND);
        GL11.glBlendFunc(GL11.GL_SRC_ALPHA, GL11.GL_ONE_MINUS_SRC_ALPHA);
        GL11.glColor4f(0, 0, 0, dark);
        GL11.glRectf(-1, -1, 1, 1);
        GL11.glColor4f(1, 1, 1, 1);
        GL11.glDisable(GL11.GL_BLEND);
    }

    private static void walk(File mod) throws Exception {
        File[] roots = roots(mod);
        File lua = new File(mod, "42/media/lua/client/Knox/KnoxMenuSceneBar.lua");
        if (!glfwInit()) throw new IllegalStateException("GLFW");
        String title = "Knox  |  Ночь в баре     •     G - гирлянда    ЛКМ - енот    WASD - прогулка    Shift - быстрее    ПКМ - зум    Ctrl - присесть / встать    Esc - к меню    F5 - обновить";
        String storyTitle = title + "    E - взаимодействие    1 / 2 / 3 - выбор";
        long win = glfwCreateWindow(1440, 810, title, 0, 0);
        if (win == 0) throw new IllegalStateException("window");
        glfwMakeContextCurrent(win);
        glfwSwapInterval(1);
        GL.createCapabilities();
        WalkMode mode = new WalkMode();
        KnoxBarWalk body = mode.body;
        BarInspection inspection = new BarInspection();
        int[] wheel = new int[1], winW = new int[1], winH = new int[1];
        glfwSetScrollCallback(win, (window, dx, dy) -> wheel[0] += (int)Math.signum(dy));
        GarlandSwitch garland = new GarlandSwitch();
        glfwSetKeyCallback(win, (window, key, scan, action, mods) -> {
            mode.key(key, action);
            if (key == GLFW_KEY_G && action == GLFW_PRESS) garland.pressed = true;
        });
        boolean leftDown = false;
        float[] camera = new float[10];
        double[] x = new double[1], y = new double[1];
        int[] width = new int[1], height = new int[1];
        double last = glfwGetTime(), mx = 0, my = 0, poll = 0, update = 0;
        float time = 0;
        boolean f5 = false, lights = false, reload = true;
        boolean usedEscape = false, reloadStory = true;
        long scriptStamp = BarOverlay.revision(mod);
        double storyUpdate = 0;
        BarOverlay overlay = null;
        long stamp = revision(mod);
        KnoxBarFrame live = null;
        try {
            while (!glfwWindowShouldClose(win)) {
                wheel[0] = 0;
                glfwPollEvents();
                double now = glfwGetTime(), dt = Math.min(now - last, .05);
                last = now;
                boolean focus = glfwGetWindowAttrib(win, GLFW_FOCUSED) != 0;
                if (now >= poll) {
                    poll = now + .55;
                    long next = revision(mod);
                    if (next != stamp) { stamp = next; update = now + .85; }
                    else if (update > 0 && now >= update) { reload = true; update = 0; }
                    long files = BarOverlay.revision(mod);
                    if (files != scriptStamp) { scriptStamp = files; storyUpdate = now + .85; }
                    else if (storyUpdate > 0 && now >= storyUpdate) { reloadStory = true; storyUpdate = 0; }
                }
                boolean force = focus && down(win, GLFW_KEY_F5) != 0;
                if (force && !f5) reload = reloadStory = true;
                f5 = force;
                glfwGetFramebufferSize(win, width, height);
                boolean esc = down(win, GLFW_KEY_ESCAPE) != 0;
                if (!esc) usedEscape = false;
                boolean talking = overlay != null && overlay.open();
                if (talking && (!focus || esc && !usedEscape)) {
                    overlay.dismiss();
                    usedEscape = esc;
                }
                int ahead = down(win, GLFW_KEY_W) - down(win, GLFW_KEY_S);
                int right = down(win, GLFW_KEY_D) - down(win, GLFW_KEY_A);
                boolean left = glfwGetMouseButton(win, GLFW_MOUSE_BUTTON_LEFT) == GLFW_PRESS;
                boolean rmb = glfwGetMouseButton(win, GLFW_MOUSE_BUTTON_RIGHT) == GLFW_PRESS;
                boolean click = focus && left && !leftDown && !esc && !mode.started;
                leftDown = left;
                boolean moving = ahead != 0 || right != 0;
                if (inspection.active() && moving) mode.waitRelease = true;
                boolean wasHeld = mode.held;
                mode.input(focus && !inspection.active(), esc && !usedEscape, !esc && moving);
                boolean held = mode.held;
                mode.stance(talking);
                if (wasHeld && !held) glfwSetInputMode(win, GLFW_CURSOR, GLFW_CURSOR_NORMAL);
                if (!wasHeld && held) {
                    glfwSetInputMode(win, GLFW_CURSOR, GLFW_CURSOR_DISABLED);
                    if (glfwRawMouseMotionSupported()) glfwSetInputMode(win, GLFW_RAW_MOUSE_MOTION, GLFW_TRUE);
                    glfwGetCursorPos(win, x, y);
                    mx = x[0]; my = y[0];
                }
                if (width[0] < 2 || height[0] < 2) { glfwWaitEventsTimeout(.15); continue; }
                if (held) {
                    glfwGetCursorPos(win, x, y);
                    if (!talking) body.mouse((float)(x[0] - mx), (float)(y[0] - my));
                    mx = x[0]; my = y[0];
                }
                body.keys(held && !talking ? ahead : 0, held && !talking ? right : 0,
                    !mode.crouched && down(win, GLFW_KEY_LEFT_SHIFT) + down(win, GLFW_KEY_RIGHT_SHIFT) > 0);
                mode.frame(talking ? 0 : dt, rmb);
                camera[0] = body.view[9];
                System.arraycopy(body.view, 0, camera, 1, 9);
                time += dt;
                GL33.glViewport(0,0,width[0],height[0]);
                if (reload) {
                    reload = false;
                    mode.reloadLens(mod);
                    KnoxBarFrame.forget();
                    KnoxBarFrame next = new KnoxBarFrame(path -> {
                        for (File root : roots) {
                            File f = new File(root, path);
                            if (f.isFile()) return f;
                        }
                        return null;
                    });
                    try {
                        readProps(lua, next);
                        next.load();
                        readSeats(lua, next, .3f);
                        inspection.prepare(next, mod);
                        next.garland(lights, true);
                        next.camera(camera);
                        next.begin();
                        next.end(time);
                        if (next.failure() != null) throw new IllegalStateException(next.failure());
                        if (live != null) live.release();
                        live = next;
                        glfwSetWindowTitle(win, overlay == null ? title : storyTitle);
                        System.out.println("Scene ready " + java.time.LocalTime.now());
                    } catch (Exception e) {
                        next.release();
                        if (live == null) throw e;
                        e.printStackTrace();
                        glfwSetWindowTitle(win, "Knox  |  Предыдущая сцена. F5 - повторить загрузку");
                    }
                    last = glfwGetTime();
                }
                if (reloadStory) {
                    reloadStory = false;
                    try {
                        BarOverlay next = new BarOverlay(mod, win, width[0], height[0]);
                        if (overlay != null) overlay.close();
                        if (next.walkEnabled()) overlay = next;
                        else {
                            next.close();
                            overlay = null;
                        }
                        glfwSetWindowTitle(win, overlay == null ? title : storyTitle);
                    } catch (Exception e) {
                        e.printStackTrace();
                        glfwSetWindowTitle(win, "Knox  |  Ошибка загрузки диалогов. F5 - повторить");
                    }
                    last = glfwGetTime();
                }
                boolean hoverSwitch = false;
                if (!mode.started && (focus || inspection.active())) {
                    glfwGetWindowSize(win, winW, winH);
                    glfwGetCursorPos(win, x, y);
                    double px = x[0]*width[0]/Math.max(1,winW[0]), py = y[0]*height[0]/Math.max(1,winH[0]);
                    hoverSwitch = focus && !inspection.active() && garland.hit(camera, width[0], height[0], px, py);
                    int buttons = (left ? 1 : 0) | (rmb ? 2 : 0)
                        | (glfwGetMouseButton(win, GLFW_MOUSE_BUTTON_MIDDLE) == GLFW_PRESS ? 4 : 0);
                    inspection.update(live, camera, width[0], height[0], px, py,
                        click && !hoverSwitch, focus ? buttons : 0, focus && inspection.active() ? inspectionKeys(win) : 0,
                        focus ? Integer.signum(wheel[0]) : 0, (float)dt, focus);
                }
                live.switchLit(hoverSwitch);
                if (focus && !talking && (garland.pressed || (click && hoverSwitch))) {
                    lights = !lights;
                    live.garland(lights, false);
                }
                garland.pressed = false;
                live.camera(camera);
                live.begin();
                live.end(time);
                if (live.failure() != null) throw new IllegalStateException(live.failure());
                if (held && overlay != null) {
                    try {
                        if (!esc && overlay.update(body.view, 0, time)) {
                            lights = !lights;
                            live.garland(lights, false);
                        }
                        overlay.draw(width[0], height[0]);
                        live.wick(overlay.wickLow());
                    } catch (RuntimeException e) {
                        // A bad line in a live edit must not lose the walker's position.
                        e.printStackTrace();
                        overlay.close();
                        overlay = null;
                        glfwSetWindowTitle(win, "Knox  |  Ошибка диалога. F5 - повторить");
                    }
                }
                fade(body.dark());
                glfwSwapBuffers(win);
                if (!focus) glfwWaitEventsTimeout(.08);
                else java.util.concurrent.locks.LockSupport.parkNanos((long)((1.0 / 100 - (glfwGetTime() - last)) * 1e9));
            }
        } finally {
            inspection.stop();
            org.lwjgl.glfw.Callbacks.glfwFreeCallbacks(win);
            if (overlay != null) overlay.close();
            if (live != null) live.release();
            glfwDestroyWindow(win);
            glfwTerminate();
        }
    }

    private static File[] roots(File mod) {
        return new File[] {new File(mod, "42"), new File(mod, "common"),
            new File("C:/Program Files (x86)/Steam/steamapps/common/ProjectZomboid")};
    }

    private static final Pattern PROP = Pattern.compile("\\{id = \"(kb_\\w+)\", model = \"([\\w.]+)\"([^\\n]*)\\},?\\r?\\n");

    private static void readProps(File lua, KnoxBarFrame frame) throws Exception {
        String text = new String(Files.readAllBytes(lua.toPath()), StandardCharsets.UTF_8);
        Matcher fire = Pattern.compile("local FIRE_X, FIRE_Z = (-?[\\d.]+), (-?[\\d.]+)").matcher(text);
        fire.find();
        float fireX = Float.parseFloat(fire.group(1)), fireZ = Float.parseFloat(fire.group(2));
        String block = text.substring(text.indexOf("local PROPS = {"));
        block = block.substring(0, block.indexOf("\n}")) + "\n";
        readBlock(block, frame, fireX, fireZ);
    }

    private static void readBlock(String block, KnoxBarFrame frame, float fireX, float fireZ) {
        Matcher m = PROP.matcher(block);
        int count = 0;
        // -Dbar.skip=kb_ceiling,...: props left out (a look from above)
        String skip = "," + System.getProperty("bar.skip", "") + ",";
        while (m.find()) {
            if (skip.contains("," + m.group(1) + ",")) continue;
            String r = m.group(3);
            float[] tint = {1, 1, 1};
            Matcher t = Pattern.compile("tint = \\{([^}]*)\\}").matcher(r);
            if (t.find()) {
                String[] p = t.group(1).split(",");
                for (int i = 0; i < 3; i++) tint[i] = Float.parseFloat(p[i].trim());
            }
            float s = num(r, "s", 1, fireX, fireZ);
            frame.prop(m.group(2), num(r, "x", 0, fireX, fireZ) * U, num(r, "y", 0, fireX, fireZ) + num(r, "ym", 0, fireX, fireZ) * U, num(r, "z", 0, fireX, fireZ) * U,
                num(r, "rx", 0, fireX, fireZ), num(r, "yaw", 0, fireX, fireZ), num(r, "rz", 0, fireX, fireZ),
                num(r, "sx", 1, fireX, fireZ) * s, num(r, "sy", 1, fireX, fireZ) * s, num(r, "sz", 1, fireX, fireZ) * s,
                tint[0], tint[1], tint[2], BarInspection.movement(m.group(2), (int) num(r, "moves", 0, fireX, fireZ)));
            count++;
        }
        System.out.println(count + " props");
    }

    // (stage 4, 2026-10-31) the heroes as grey stand-ins of their poses (poses.py), at the
    // places SEATS gives them; the ember at the smoker's left hand
    private static final Pattern SEAT = Pattern.compile(
        "\\{x = (-?[\\d.]+), z = (-?[\\d.]+), y = (-?[\\d.]+), face = (-?[\\d.]+), anim = \"(\\w+)\"");

    // -Dbar.drag=seconds: the smoker draws on it every so often (the smoke breathed out after it)
    private static float[] emberAt;

    private static void readSeats(File lua, KnoxBarFrame frame, float glow) throws Exception {
        String text = new String(Files.readAllBytes(lua.toPath()), StandardCharsets.UTF_8);
        String block = text.substring(text.indexOf("local SEATS = {"));
        block = block.substring(0, block.indexOf("\n}"));
        Matcher m = SEAT.matcher(block);
        float[] caps = new float[KnoxBarFrame.HEROES * KnoxBarFrame.CAPSULES * KnoxBarFrame.CAPSULE];
        int[] count = new int[KnoxBarFrame.HEROES];
        float[] mouths = new float[KnoxBarFrame.HEROES * 6];
        int h = 0;
        while (m.find() && h < KnoxBarFrame.HEROES) {
            float x = Float.parseFloat(m.group(1)) * U, z = Float.parseFloat(m.group(2)) * U, y = Float.parseFloat(m.group(3));
            double face = Math.toRadians(Float.parseFloat(m.group(4)));
            String anim = m.group(5);
            String pose = anim.contains("stool") ? "stool" : anim.contains("smoke") ? "smoke" : "stand";
            float[] p = frame.pose(pose);
            if (p == null) throw new IllegalStateException("no pose " + pose);
            float s = (float) Math.sin(face), c = (float) Math.cos(face);
            int n = Math.min(p.length / KnoxBarFrame.CAPSULE, KnoxBarFrame.CAPSULES);
            int at = h * KnoxBarFrame.CAPSULES * KnoxBarFrame.CAPSULE;
            for (int i = 0; i < n; i++) {
                int o = i * KnoxBarFrame.CAPSULE;
                for (int e = 0; e < 2; e++) {
                    float px = p[o + e * 3], py = p[o + e * 3 + 1], pz = p[o + e * 3 + 2];
                    caps[at + o + e * 3] = x + px * c + pz * s;
                    caps[at + o + e * 3 + 1] = y + py;
                    caps[at + o + e * 3 + 2] = z - px * s + pz * c;
                }
                caps[at + o + 6] = p[o + 6];
            }
            count[h] = n;
            // (stage 5) the head capsule's foot and a little ahead: the mouth, breathing the way it faces
            int head = at + 10 * KnoxBarFrame.CAPSULE;
            mouths[h * 6] = caps[head] + s * 0.08f;
            mouths[h * 6 + 1] = caps[head + 1];
            mouths[h * 6 + 2] = caps[head + 2] + c * 0.08f;
            mouths[h * 6 + 3] = s;
            mouths[h * 6 + 5] = c;
            if (pose.equals("smoke")) {
                // (the left forearm's capsule ends at the hand: Bip01_L_Hand)
                int o = at + 3 * KnoxBarFrame.CAPSULE;
                frame.ember(caps[o + 3], caps[o + 4], caps[o + 5], glow, 1f);
                emberAt = new float[] {caps[o + 3], caps[o + 4], caps[o + 5]};
            }
            System.out.printf("seat %d: %s, %d capsules%n", h + 1, pose, n);
            h++;
        }
        frame.heroes(caps, count);
        frame.mouths(mouths);
        frame.showStandIns(true);
    }

    private static float num(String rest, String key, float otherwise, float fireX, float fireZ) {
        Matcher m = Pattern.compile("\\b" + key + " = (-?[\\d.]+|FIRE_[XZ])").matcher(rest);
        if (!m.find()) return otherwise;
        String v = m.group(1);
        if ("FIRE_X".equals(v)) return fireX;
        if ("FIRE_Z".equals(v)) return fireZ;
        return Float.parseFloat(v);
    }
}
