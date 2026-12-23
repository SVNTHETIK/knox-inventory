package knox.java;

import java.io.File;

// 15 Dec, author. Same pickup, grip, lens and put-down as the menu, without game input.
public final class BarInspection {
    private final KnoxBarFrame.Grip grip = new KnoxBarFrame.Grip();
    private final float[] focus = new float[5];
    private boolean showing;

    public static void selectGarland(int program) {
        GarlandProgram.select(program);
    }

    public static int movement(String model, int fallback) {
        return "KnoxMenuBar.Raccoon".equals(model) ? KnoxBarFrame.PLUSH : fallback;
    }

    public void prepare(KnoxBarFrame room, File mod) {
        stop();
        KnoxPlushInspection.prepare(room, new File(mod, "42/media/knox/bar_arms.bin"));
    }

    /** Reproduce a live SAVE reading without any save file or game input. */
    public static Runnable wrist(KnoxBarFrame room, File mod, File game) throws java.io.IOException {
        new BarInspection().prepare(room,mod);
        var arms = new WatchArms(new File(game,"media/textures/Body/MaleBody01.png"),
                new File(game,"media/textures/Clothes/Jacket/Jacket_White.png"));
        Watch w = new Watch(2,room.dayV.minute(),ignored -> {});
        w.toggle();
        for(int i=0;i<100;i++) w.advance(1./60,0);
        WatchGL wrist = new WatchGL(arms);
        wrist.init();
        wrist.state = new WatchPose();
        wrist.state.capture(w);
        room.dayV.hour(wrist.state.hour);
        room.watch = wrist;
        return () -> { room.watch=null; wrist.close(); KnoxPlushInspection.stop(); };
    }

    public void stop() {
        KnoxPlushInspection.stop();
        showing = false;
    }

    public boolean active() { return KnoxPlushInspection.active; }

    public void update(KnoxBarFrame room, float[] camera, int w, int h, double x, double y,
                       boolean click, int buttons, int keys, int wheel, float dt, boolean focused) {
        if (!focused) KnoxPlushInspection.button = -1;
        if (!active() && !click) return;
        int state = KnoxPlushInspection.step(camera,w,h,x,y,click,buttons,keys,wheel,dt);
        if (state == 2) {
            camera[7] = camera[9] = 0;
            camera[8] = 1;
            KnoxPlushInspection.capture(grip, focus);
            room.grip = grip;
            room.focus(focus[0],focus[1],focus[2],focus[3],focus[4]);
            showing = true;
        } else if (showing) {
            room.grip = null;
            room.focus(.5f,.5f,0,0,0);
            showing = false;
        }
    }
}
