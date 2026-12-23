package knox.java;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.time.ZoneId;
import java.util.Arrays;

import static knox.java.KnoxBarFrame.*;
import static knox.java.BarShelter.cell;

/** Author, 16 Dec 2026. CPU invariants in the production menu, without a GL context. */
public final class WinterTest {
    private static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }

    private static void near(double a, double b, String what) {
        check(Math.abs(a-b) < .00015, what + " " + a + " vs " + b);
    }

    private static double ease(double t) {
        t = Math.max(0, Math.min(1, t));
        return t*t*(3.-2.*t);
    }

    private static void walk(int fps) {
        WinterLens lens = new WinterLens();
        lens.reset(true, false);
        lens.input(true, false, true, false);
        check(!lens.low, "held Ctrl entered crouch on entry");
        lens.input(true, false, false, false);
        lens.input(true, false, true, false);
        float[] view = new float[10];
        for (int i = 1; i <= 2*fps; i++) {
            boolean in = i <= fps;
            lens.input(true, false, in, !in);
            check(lens.low == in, "one toggle per press");
            view[1] = 1.65f*U;
            view[4] = 1.92f*U;
            view[9] = 60f;
            lens.apply(view, 1./fps, in);
            double since = (in ? i : i-fps) / (double)fps;
            double f = ease(since/.46);
            double drop = ease(since/.34);
            near(view[1]/U, 1.65-.44*(in ? drop : 1.-drop), "eye height");
            near((view[4]-view[1])/U, .27, "pitch");
            near(Math.tan(Math.PI/6)/Math.tan(Math.toRadians(view[9])*.5),
                    1.+.6*(in ? f : 1.-f), "lens");
        }
        lens.input(false, false, true, false);
        lens.input(true, false, true, false);
        check(!lens.low, "Ctrl on focus loss");
        lens.input(true, true, false, true);
        check(!lens.low, "exit crouch");
    }

    private static void time() {
        BarDay sky = new BarDay();
        for (int i = 0; i < 7; i++) {
            sky.hour(23.99999);
            sky.speed(i);
            sky.drive(BarDay.RUN);
            sky.tick(100., 0);
            sky.tick(101., 0);
            near(sky.hour(), BarDay.SPEEDS[i]/3600.-.00001, "midnight");
            double h = sky.hour();
            sky.tick(101., 0);
            near(sky.hour(), h, "generated frame");
            sky.evaluate(.25f);
            for (float v : sky.axis) check(Float.isFinite(v), "invalid light");
        }
        sky.hour(-.5);
        sky.tick(111., 0);
        check(sky.minute()==1410, "fixed clock");
        sky.drive(BarDay.WALL);
        long now = 1765813285000L;
        sky.tick(121., now);
        var wall = Instant.ofEpochMilli(now).atZone(ZoneId.systemDefault());
        check(sky.minute() == wall.getHour()*60 + wall.getMinute(), "local clock");
        sky.string(0);
        sky.oil(180);
        check(sky.string()==0 && sky.oil()==180, "independent lamps");
        BarWind breeze = new BarWind(467);
        for (int i = 0; i < 4; i++) {
            breeze.preset(i, sky);
            check(!breeze.auto() && breeze.selection(sky)==i, "weather");
        }
        breeze.gust();
        for (int i=0;i<30;i++) breeze.advance(1f/60,sky);
        check(breeze.surge(-8)>.9f && breeze.surge(0)==0, "front travels");
        for (int i=0;i<115;i++) breeze.advance(1f/60,sky);
        check(breeze.surge(0)>.8f && breeze.fronts()==1, "front arrives once");
        check(WinterPace.limit(8,true)==100 && WinterPace.limit(8,false)==100, "idle delay");
        check(WinterPace.limit(10,true)==45 && WinterPace.limit(10,false)==60, "eco floor");
        for(boolean fg:new boolean[]{false,true}) {
            int prior=100;
            for(int i=1;i<=200;i++) {
                int next=WinterPace.limit(8+i*.01,fg);
                check(next<=prior && prior-next<=1, "eco transition");
                prior=next;
            }
        }
    }

    private static void cadence() {
        var t = new WinterPresent.Timing();
        long step = 10_000_000L;
        for (int i=0; i<36; i++) {
            t.group = step * (i+1);
            t.base = t.group + (i<20 ? (i<8 ? 2_500_000 : 4_600_000) : 6_000_000);
            t.finished = t.group + (i<20 ? 4_800_000 : 9_000_000);
            t.sample(t.group+step);
            check(t.split(true)==(i>=7 && i<23 ? 3 : 2), "scaled swap timing "+i);
            check(t.split(false)==2, "native swap timing "+i);
        }
        t.sample(t.group+500_000_000L);
        check(t.split(true)==2 && t.split(false)==2 && t.group==0, "stall discarded");
    }

    private static void cast() {
        var grid = new BarShelter();
        grid.finish(true);
        var pose = new float[HEROES*CAPSULES*CAPSULE];
        var counts = new int[HEROES];
        var bags = new float[HEROES*WinterSeats.BAG];
        int seat = cell(2.7f, -6.95f);
        int pack = cell(-2.55f,-4.25f);
        int reach = cell(3.44f,-6.95f);
        float free = grid.free(pack), clear = grid.air(reach);
        check(!grid.hit(seat,1.3f) && free>0 && clear>0,"empty places");
        long[] still=grid.solid.clone();
        int at=CAPSULES*CAPSULE;
        float[] arm = {2.7f,1.3f,-6.95f,3.44f,1.28f,-6.95f,.055f};
        for(int i=0;i<arm.length;i++) pose[at+i]=arm[i]*U;
        counts[1]=1;
        bags[0]=-2.55f*U; bags[2]=-4.25f*U; bags[3]=1;
        grid.actors(pose,counts,bags);
        check(grid.hit(seat,1.3f)&&grid.hit(reach,1.28f),"sleeve sweep");
        check(grid.air(reach)==0 && grid.reserved(reach), "arm blocks bag");
        check(grid.free(pack)==0 && grid.hit(pack,.3f) && !grid.hit(pack,.9f), "floor backpack");
        check(!grid.hit(reach,1.88f),"clearance above arm");
        check(grid.protectedArea(3.44f,-6.95f,.015f),"cannot snag an arm");
        for (int i=0;i<80;i++) {
            pose[at+4]=(1.28f+.24f*(float)Math.sin(i/23.))*U;
            grid.actors(pose,counts,bags);
            check(grid.hit(reach,pose[at+4]/U),"moving bone");
        }
        check(!grid.hit(reach,1.55f),"stale volume");
        Arrays.fill(counts,0);
        Arrays.fill(bags,0);
        grid.actors(pose,counts,bags);
        near(grid.free(pack), free,"bag removal");
        near(grid.air(reach),clear,"empty seat after load");
        for (int k=0;k<still.length;k++) check(grid.bits(k)==still[k],"scenery changed after cast");
    }

    private static void watch(int fps) {
        long wall = java.time.LocalDate.of(2026,12,18).atTime(14,30)
                .atZone(ZoneId.systemDefault()).toInstant().toEpochMilli();
        int[] sounds = new int[4];
        int save = 5 * 60 + 17;
        Watch w = new Watch(0,save,id -> sounds[id]++);
        double dt = 1. / fps;
        w.toggle();
        w.scroll(1);
        for (int i=0;i<2*fps;i++) w.advance(dt,wall);
        check(w.day.minute()==870 && w.mode==0 && w.phase==1 && sounds[1]==1,"lift and early input");
        w.scroll(1);
        for (int i=0;i<fps;i++) w.advance(dt,wall);
        check(w.mode==1 && w.glance==0 && w.day.minute()>=870 && w.day.minute()<872,"continuous cycle");
        check(w.light>.99 && sounds[1]==1,"scroll keeps the backlight on");
        double hour=w.day.hour();
        for (int i=0;i<720*fps;i++) w.advance(dt,wall);
        near(w.day.hour(),hour,"12 minute day");
        check(w.light==0,"dim");
        w.inspect(true,400,300,1080);
        w.inspect(true,790,690,1080);
        for(int i=0;i<fps;i++) w.advance(dt,wall);
        check(w.clearance==1 && w.yaw>.31 && w.yaw<=.32f && w.pitch>.47 && w.pitch<=.48f,"bounded wrist inspection");
        w.inspect(false,0,0,0);
        for(int i=0;i<fps;i++) w.advance(dt,wall);
        check(w.clearance==0 && w.yaw==0 && w.pitch==0 && w.mode==1,"inspection returns without mode change");
        var vp=new org.joml.Matrix4f().perspective(.6f,1.77f,.1f,20);
        var face=new org.joml.Matrix4f().translate(-.01f,-.04f,-.41f).rotateZ(.2f).rotateY(.18f).scale(.001f);
        w.project(vp,face);
        for(int i=0;i<3;i++){
            var point=new org.joml.Vector3f((98+13*i-74)*.25f,(64-38.5f)*.25f,0);
            face.transformPosition(point);vp.transformProject(point);
            check(w.hit(point.x,point.y)==i,"projected mode "+i);
        }
        for(int side=-1;side<=1;side++){
            var key=new org.joml.Vector3f(23.25f,11*side,-6.6f);
            face.transformPosition(key);vp.transformProject(key);
            int action=side>0?Dial.NEXT_MODE:side<0?Dial.BACKLIGHT:-1;
            check(w.hit(key.x,key.y)==action,"case key or gap "+side);
        }
        w.select(w.hit(-1,-1));
        w.select(1);
        for (int i=0;i<fps;i++) w.advance(dt,wall);
        check(w.mode==1 && w.light==0 && sounds[1]==1 && w.glance==0,"no light outside LCD or on selected mode");
        var lcd=new org.joml.Vector3f(0,0,0);
        face.transformPosition(lcd);vp.transformProject(lcd);
        w.select(w.hit(lcd.x,lcd.y));
        check(w.light==0 && sounds[1]==1,"wait for light key contact");
        for(int i=0;i<fps;i++) w.advance(dt,wall);
        check(w.light>.99 && sounds[1]==2 && w.keySide()==-1 && w.mode==1 && w.press<0 && w.glance==0,"LCD tap lights only");
        check(Dial.pick(7,24)==Dial.BACKLIGHT && Dial.pick(140,113)==Dial.BACKLIGHT
            && Dial.pick(6,24)==-1 && Dial.pick(141,113)==-1,"LCD edges");
        for(int i=0;i<5*fps;i++) w.advance(dt,wall);
        check(w.light==0,"tap fades");
        w.select(Dial.NEXT_MODE);
        for (int i=0;i<fps;i++) w.advance(dt,wall);
        check(w.mode==2 && w.keySide()==1 && w.light>.99 && sounds[1]==2 && w.glance==1,"SAVE refreshes light without a second click");
        for (int i=0;i<3*fps;i++) w.advance(dt,wall);
        check(w.day.minute()==save && w.glance==0 && w.day.drive()==BarDay.HOLD,"fixed save");
        w.scroll(-1);
        w.advance(dt,wall);
        w.hide();
        for (int i=0;i<2*fps;i++) w.advance(dt,wall);
        check(!w.busy() && w.mode==2 && sounds[2]==2 && sounds[3]==1,"no click when lowering");
        Watch fresh=new Watch(2,-1,id -> {});
        fresh.toggle();
        for(int i=0;i<2*fps;i++) fresh.advance(dt,wall);
        check(fresh.mode==0,"no sample save");
        fresh.select(2);
        for(int i=0;i<fps;i++) fresh.advance(dt,wall);
        check(fresh.mode==0,"no SAVE click without exit");
        fresh.scroll(-1);
        for(int i=0;i<fps;i++) fresh.advance(dt,wall);
        check(fresh.mode==1 && fresh.dir==-1 && fresh.keySide()==1,"reverse scroll uses upper key");
        for(int i=0;i<7;i++) fresh.scroll(1);
        for(int i=0;i<4*fps;i++) fresh.advance(dt,wall);
        check(fresh.mode==0 && fresh.day.minute()==870,"burst to REAL");
        check(Dial.segments(59,0,save)==-1 && Dial.segments(59,1,save)==20
            && Dial.segments(59,2,save)==-1,"hour track only in CYCLE");
    }

    // Author, 21 Dec 2026. A driver or shader change, truncated entry or
    // partially writable player profile must always allow a clean rebuild.
    private static void programs() throws Exception {
        Path root=Files.createTempDirectory("knox-winter-");
        Path dir=root.resolve("knox_winter_cache"),file=dir.resolve("material-3.bin");
        try {
            int[] fmt={37,52};
            check(WinterPrograms.open(null,"A",fmt)==null &&
                    WinterPrograms.open(Path.of("."),"A",fmt)==null &&
                    WinterPrograms.open(root,"A",new int[0])==null,"no program cache");
            Files.write(dir,new byte[0]);
            check(WinterPrograms.open(root,"A",fmt)==null,"occupied cache path");
            Files.delete(dir);
            WinterPrograms p=WinterPrograms.open(root,"A",fmt);
            check(p!=null,"cache in test profile");
            byte[] k=p.key("vertex","fragment"),bytes={0,42,-7,8};
            var b=new WinterPrograms.Binary(52,bytes);
            check(p.read(3,k)==null,"cold cache");
            p.save(-1,k,b);
            p.save(128,k,b);
            p.save(3,k,new WinterPrograms.Binary(17,bytes));
            p.save(3,k,new WinterPrograms.Binary(37,new byte[0]));
            try (var files=Files.list(dir)) {
                check(files.findAny().isEmpty(),"only known program formats and slots");
            }
            p.save(3,k,b);
            p=WinterPrograms.open(root,"A",fmt);
            var hit=p.read(3,k);
            check(hit!=null && hit.format()==52 && Arrays.equals(hit.bytes(),bytes),"cache round trip");
            check(p.hits()==0,"no speculative cache hits");
            p.used(hit);
            check(p.hits()==1,"driver accepted");
            check(p.read(3,p.key("vertex","new"))==null && p.read(3,p.key("v","ertexfragment"))==null &&
                    p.read(3,p.key("new","fragment"))==null,"shader sources");
            check(p.read(3,WinterPrograms.open(root,"B",fmt).key("vertex","fragment"))==null &&
                    WinterPrograms.open(root,"A",new int[]{37}).read(3,k)==null,"driver change");
            byte[] stored=Files.readAllBytes(file);
            for (int i:new int[]{0,7,8,12,44,stored.length-1}) {
                byte[] bad=stored.clone();
                bad[i]^=31;
                Files.write(file,bad);
                check(p.read(3,k)==null,"damaged entry at "+i);
            }
            for (int n:new int[]{0,1,39,stored.length-1,stored.length+5}) {
                Files.write(file,Arrays.copyOf(stored,n));
                check(p.read(3,k)==null,"entry length "+n);
            }
            p.save(3,k,b);
            check(Arrays.equals(stored,Files.readAllBytes(file)),"repair broken entry");
        } finally {
            if (Files.isDirectory(dir)) {
                try (var files=Files.list(dir)) {
                    for (Path child:files.toList()) Files.delete(child);
                }
            }
            Files.deleteIfExists(dir);
            Files.deleteIfExists(root);
        }
    }

    // Author, 21 Dec 2026. A deferred lighting study may use only programs
    // prepared by its own wave or by the shared wave.
    private static void variants() {
        int[] masks = {0, 63, 16383, 8388607, 16777215, 33554431, 67108863, 67108863};
        String[] parts = {"base", "light", "lights", "rays", "room4", "cycle-room4", "snowbound-room4", "room-tuned"};
        for (int i = 0; i < parts.length; i++) {
            var job = new WinterCompile.Job(1, i, "room.vert", parts[i] + ".frag", "", "");
            check(job.slot == i && lightPrograms(masks[i], i != 6) == job.variant, "light group " + i);
        }
        for (String part : new String[]{"timber-t", "fixtures-t", "relight-t", "paint-t"}) {
            var job = new WinterCompile.Job(1, 0, "room.vert", part + ".frag", "", "");
            check(job.variant == WinterCompile.TUNED, "tuned materials " + part);
        }
        var rgba = java.nio.ByteBuffer.allocate(16);
        rgba.putInt(0x102030ff).putInt(0x506070ff).putInt(0x000000ff).putInt(0xffffffff).flip();
        var pic = new KnoxBarMesh.Picture(2, 2, rgba);
        check(pic.fullyOpaque() && rgba.position() == 0, "solid depth texels");
        for (int i = 3; i < rgba.limit(); i += 4) {
            rgba.put(i, (byte)254);
            check(!pic.fullyOpaque() && rgba.position() == 0, "cutout texel " + i);
            rgba.put(i, (byte)255);
        }
    }

    private static void snowfall(Path root) throws Exception {
        check(SnowBanks.height(4, -7.65) > .25, "door snowbank");
        check(SnowBanks.height(1.6, -7.76) > .075, "window snowbank");
        check(SnowBanks.height(2.7, -6.95) < .02, "guard footprint");
        check(SnowBanks.height(0, -2) <= 0, "bank below room floor");
        check(KnoxBarWalk.groundAt(0, -2) == 0 && KnoxBarWalk.groundAt(3.2f, -5.4f) == 0,
            "footing away from snow");
        double worstStep = 0;
        for (int j = 0; j < 71; ++j) for (int i = 0; i < 144; ++i) {
            double x = .17 + .04 * i, z = -8.12 + .04 * j;
            double a = SnowBanks.height(x,z), b = SnowBanks.height(x+.04,z),
                c = SnowBanks.height(x,z+.04), d = SnowBanks.height(x+.04,z+.04);
            float near = KnoxBarWalk.groundAt((float)(x+.01), (float)(z+.01));
            float far = KnoxBarWalk.groundAt((float)(x+.03), (float)(z+.03));
            worstStep = Math.max(worstStep, Math.abs(near - Math.max(0, (a+a+b+c)*.25)));
            worstStep = Math.max(worstStep, Math.abs(far - Math.max(0, (b+c+d+d)*.25)));
        }
        check(worstStep < 2e-6, "walk on both halves of the snowbank grid, error " + worstStep);
        var mesh = KnoxBarMesh.readX(root.resolve("42/media/models_X/knoxmenu/bar_raccoon.x").toFile());
        var toy = new Part();
        toy.indices = mesh.indices;
        toy.indexCount = toy.indices.length;
        toy.size = mesh.vertices.length / 8 * PlushSnow.STRIDE;
        toy.data = new float[toy.size];
        for (int k = 0, i = 0; k < toy.size; k += PlushSnow.STRIDE, i += 8) {
            System.arraycopy(mesh.vertices, i, toy.data, k, 8);
            Arrays.fill(toy.data, k + 8, k + 11, 1f);
        }
        var snow = new PlushSnow(toy, new java.util.Random(215));
        snow.update(0, 0, .1f);
        check(snow.shell.hidden && snow.shell.indexCount == 0, "clean plush");
        for (int i = 0; i < 80; i++) snow.update(1, 1, .1f);
        var settled = snow.pose(null, toy.data);
        int n = snow.shell.indexCount / PlushSnow.GROUP;
        check(!snow.shell.hidden && n > 400 && n <= PlushSnow.CAP && snow.frost > .8f, "snow on fur");
        check(settled.remaining() == n * (PlushSnow.SIDES + 1) * PlushSnow.STRIDE, "grain stream length");
        float[] table = new float[settled.remaining()];
        settled.get(table);
        check(snow.pose(null, toy.data) == null, "resting snow needs no upload");
        float[] grip = toy.data.clone();
        for (int i = 0; i < grip.length; i += PlushSnow.STRIDE) {
            grip[i] += .3f;
            Arrays.fill(grip, i + 8, i + 11, 3f);
        }
        var held = snow.pose(grip, toy.data);
        check(held.remaining() == table.length, "grains kept in hands");
        for (int i = 0; i < table.length; i += PlushSnow.STRIDE) {
            check(Math.abs(held.get(i) - table[i] - .3f) < .00001f, "grain anchors follow grip");
            float r = held.get(i + 8);
            check(r > 0 && r == held.get(i + 9) && r == held.get(i + 10)
                    && r == 3f * table[i + 8], "neutral grains follow inspection lighting");
        }
        var back = snow.pose(null, toy.data);
        for (int i = 0; i < table.length; i++) check(table[i] == back.get(i), "put back on counter");
        snow.update(0, 0, .1f);
        check(snow.shell.hidden && snow.shell.indexCount == 0 && snow.frost == 0, "plush thaw");

        // A second flurry only rewrites the growing tail of the buffer. A
        // new hand pose and the return to the counter invalidate the prefix.
        for (int i = 0; i < 32; ++i) snow.update(.14f, 0, .1f);
        var dust = snow.pose(null, toy.data);
        int prefix = dust.remaining();
        float[] sample = new float[PlushSnow.CAP * (PlushSnow.SIDES+1) * PlushSnow.STRIDE];
        check(dust.position() == 0 && prefix > 0, "initial snow after thaw");
        dust.get(sample, 0, prefix);
        snow.update(.17f, 0, .1f);
        var tail = snow.pose(null, toy.data);
        check(tail.position() == prefix && tail.remaining() > 0, "only new snow sent to GPU");
        int end = tail.limit();
        tail.get(sample, prefix, tail.remaining());
        var hand = snow.pose(grip, toy.data);
        check(hand.position() == 0 && hand.limit() == end, "whole layer follows hand");
        back = snow.pose(null, toy.data);
        check(back.position() == 0 && back.limit() == end, "whole layer comes back");
        for (int i = 0; i < end; i++) {
            if (sample[i] != back.get(i)) throw new AssertionError("snow changed at " + i);
        }
        snow.update(.14f, 0, .1f);
        var melt = snow.pose(null, toy.data);
        check(melt.position() == prefix && melt.limit() == end, "melt spares the settled prefix");
    }

    // 21 Dec 2026, author. A block can skip or copy a range only if
    // every original triangle would get that verdict for this cube face.
    private static void shadowGroups() {
        var rng = new java.util.Random(215);
        int copied = 0, skipped = 0;
        for (int test = 0; test < 90; test++) {
            int n = 2*SHADOW_BATCH + test%SHADOW_BATCH;
            Part p = new Part();
            p.indexCount = n*3;
            p.indices = new int[n*3];
            p.finish = new byte[n];
            float[] box = new float[n*4];
            for (int i = 0; i < n; i++) {
                p.indices[i*3] = i;
                if (i == SHADOW_BATCH) p.finish[i] = 9;
                float scale = i < 2*SHADOW_BATCH ? .024f : 5f;
                for (int c = 0; c < 4; c++) box[i*4+c] = scale*rng.nextFloat();
            }
            float[] groups = rangesT(p,box);
            for (int light = 0; light < 25; light++) {
                float x = 14*rng.nextFloat()-7, y = 4*rng.nextFloat(), z = 16*rng.nextFloat()-8;
                float reach = (light%2==0?3.85f:21.5f)*U, margin = (light>20?.42f:.15f)*U;
                for (int j = 0; j < groups.length; j += 4) {
                    int from = j/4*SHADOW_BATCH, end = Math.min(n,from+SHADOW_BATCH);
                    float r = groups[j+3];
                    if (from==SHADOW_BATCH) check(r<0,"missing cutout");
                    for (int f = 0; f < 6; f++) {
                        boolean out = !intersects(groups[j]-x,groups[j+1]-y,groups[j+2]-z,Math.abs(r)+margin,reach,f);
                        boolean all = r>=0 && coversT(groups[j]-x,groups[j+1]-y,groups[j+2]-z,r,reach,f);
                        if (!out && !all) continue;
                        check(out!=all,"ambiguous face culling");
                        for (int i = from; i < end; i++) {
                            boolean old = p.finish[i]!=9 && intersects(box[i*4]-x, box[i*4+1]-y, box[i*4+2]-z,
                                    box[i*4+3]+margin,reach,f);
                            check(old==all,"shadow subset changed");
                            if (all) copied++; else skipped++;
                        }
                    }
                }
            }
        }
        check(copied>0 && skipped>0,"empty shadow check");
    }

    // 21 Dec 2026, author. The old triangle table passed a simple checksum
    // test, yet reflected the fallen machine and three different pendants.
    private static void reflectedMeshes(Path root) throws Exception {
        byte[] raw = Files.readAllBytes(root.resolve("42/media/knox/winter/trees.bin"));
        var data = java.nio.ByteBuffer.wrap(raw).order(java.nio.ByteOrder.LITTLE_ENDIAN).asFloatBuffer();
        int[] counts = new int[8];
        int crates = 0;
        for (int id = 0; id < counts.length; ++id) {
            int node = (int) data.get(id) * 4;
            int end = (int) data.get(node + 3) * 4;
            check(node >= 16 && end > node && end <= data.limit(), "reflection root");
            while (node < end) {
                int count = (int) data.get(node + 7);
                int next = (int) data.get(node + 3) * 4;
                node += 8;
                check(count >= 0 && next >= node && next <= end, "reflection branch");
                if (count == 0) continue;
                check(next == node + count * 12, "reflection leaf");
                counts[id] += count;
                if (id == 0) for (int i = node; i < next; i += 12) {
                    float x = data.get(i) + (data.get(i+4) + data.get(i+8)) / 3;
                    float z = data.get(i+2) + (data.get(i+6) + data.get(i+10)) / 3;
                    if (Math.abs(x + 4.2f) >= .8f || Math.abs(z + 1.15f) >= 1.17f) continue;
                    float y = data.get(i+1) + (data.get(i+5) + data.get(i+9)) / 3;
                    if (y <= .12f || y >= 1.5f) continue;
                    check(y < .35f, "obsolete vending machine above the crates");
                    crates++;
                }
                node = next;
            }
            check(node == end && counts[id] > 0, "missing reflection object");
        }
        check(crates > 0, "crates missing from reflections");
        check(counts[1] == 5520 && counts[2] == 392 && counts[3] == 856 && counts[4] == 144,
                "reflected toy, bottle, door or pencil out of date");
        for (int i = 5; i < 8; ++i) check(counts[i] == 524, "old pendant in reflection");
    }

    public static void main(String[] args) throws Exception {
        shadowGroups();
        programs();
        variants();
        snowfall(Path.of(args[0]));
        reflectedMeshes(Path.of(args[0]));
        WinterOptions standard = new WinterOptions(null);
        check(standard.aa == Neural.MSAA && standard.factor == 1,
                "no native library or generated frames by default");
        var prefs = new se.krka.kahlua.j2se.KahluaTableImpl(new java.util.HashMap<>());
        prefs.rawset("bar.aa", "6");
        prefs.rawset("bar.fg", "4");
        prefs.rawset("bar.watch", "2");
        prefs.rawset("bar.enabled", "0");
        prefs.rawset("bar.light", "0");
        WinterOptions saved = new WinterOptions(prefs);
        check(saved.factor == 2 && saved.aa == Neural.ULTRA, "migrate old factors to Knox x2");
        check(!saved.enabled && saved.watch == 2 && saved.light == standard.light, "public controls only");
        for(int rate : new int[]{24,60,144}) { walk(rate); watch(rate); }
        time();
        cadence();
        cast();
        System.out.println("winter: all passed (walk + K-92 24/60/144, eco, clocks, fronts, swap timing, moving cast, empty seats, shadow groups)");
    }
}
