package knox.java;

import org.joml.Matrix4f;
import java.util.ArrayDeque;
import java.util.function.IntConsumer;
import static java.lang.Math.*;

// 18 Dec, author. Each queued view gets its own pose. Only the UI thread
// advances the clock, consumes mouse input and fires the button sounds.
class WatchPose {
    final WatchIdle idle=new WatchIdle();
    int saved,mode,dir=1,anchor,minute;
    double hour,phase,elapsed,press=-1,light,retreat,returning,glance;
    boolean opening,raising;
    float yaw,pitch,clearance,withdrawSpeed;
    // 18 Dec, author. Both scroll directions use the upper key. Zero is light.
    int keySide(){return dir==0?-1:1;}

    Watch input;
    void capture(Watch w){
        input=w;
        hour=w.day.hour();minute=w.day.minute();
        phase=w.phase;
        saved=w.saved;mode=w.mode;
        if(phase<=0)return;
        dir=w.dir;anchor=w.anchor;
        elapsed=w.elapsed;press=w.press;light=w.light;retreat=w.retreat;
        returning=w.returning;glance=w.glance;opening=w.opening;raising=w.raising;
        yaw=w.yaw;pitch=w.pitch;clearance=w.clearance;withdrawSpeed=w.withdrawSpeed;idle.shake=w.idle.shake;
        idle.tilt=w.idle.tilt;idle.strap=w.idle.strap;idle.tug=w.idle.tug;idle.near=w.idle.near;
    }
}

final class Watch extends WatchPose {
    final BarDay day=new BarDay();
    private final BarDay real=new BarDay();
    private final IntConsumer sound;
    private final ArrayDeque<Integer> queue=new ArrayDeque<>(3);
    private double lightUntil,from,delta,travel=2,scrollRest,lookUntil;
    private boolean clicked,lit,lightPending;
    private Matrix4f panel;
    private boolean inspecting;
    private int mouseX,mouseY,starts;
    private float turn,bend;
    private double weakStart;
    static final String[] names={"REAL","CYCLE","SAVE"};
    static double ease(double a,double b,double x){
        double t=max(0,min(1,(x-a)/(b-a)));return t*t*(3-2*t);
    }
    boolean hasSave(){return saved>=0&&saved<1440;}
    Watch(int selected,int last,IntConsumer sound){
        this.sound=sound;
        saved=last;
        mode=selected==1||selected==2&&hasSave()?selected:0;
        real.drive(BarDay.WALL);
        day.speed(2);day.drive(BarDay.WALL);day.tick(0,System.currentTimeMillis());
        apply();
    }
    void apply(){
        if(mode==2)day.hour(saved/60.);
        else day.drive(mode==1?BarDay.RUN:BarDay.WALL);
    }
    boolean busy(){return phase>0||opening;}
    void toggle(){
        if(opening){hide();return;}
        if(phase>0){anchor++;returning=1;}
        if(phase==0)raising=true;
        opening=true;sound.accept(0);
    }
    void hide(){
        if(!opening)return;
        anchor++;
        inspecting=false;
        opening=false;retreat=returning=0;press=-1;clicked=true;
        queue.clear();scrollRest=0;lightPending=false;lit=false;lookUntil=0;sound.accept(3);
    }
    // Render thread publishes the exact printed plane including idle movement,
    // the walk lens and the focus shift. A click intersects it in clip space.
    synchronized void project(Matrix4f vp,Matrix4f face){
        if(panel==null)panel=new Matrix4f();
        vp.mul(face,panel);
    }
    synchronized int hit(float x,float y){
        Matrix4f p=panel;
        if(p==null)return -1;
        float a=p.m00()-x*p.m03(),b=p.m10()-x*p.m13(),c=x*p.m33()-p.m30();
        float d=p.m01()-y*p.m03(),e=p.m11()-y*p.m13(),f=y*p.m33()-p.m31();
        float det=a*e-b*d;
        if(Math.abs(det)<1e-12f)return -1;
        float u=(c*e-b*f)/det,v=(a*f-c*d)/det;
        int lcd=Dial.pick((.5f+u/37)*Dial.W,(.5f-v/32)*Dial.H);
        if(lcd>=0)return lcd;
        // 18 Dec, author. Follow the pointer ray behind the LCD to the
        // physical keys, including the side faces and the full key travel.
        float g=x*p.m23()-p.m20(),h=y*p.m23()-p.m21();
        float du=(g*e-b*h)/det,dv=(a*h-g*d)/det;
        float near=Dial.KEY_Z-Dial.SURFACE-Dial.KEY_DEPTH*.5f;
        float far=near+Dial.KEY_DEPTH;
        float left=WatchGL.KEY_EDGE-WatchGL.KEY_WIDTH-WatchGL.KEY_TRAVEL;
        float right=WatchGL.KEY_EDGE+.55f;
        if(abs(du)<1e-6f){
            if(u<left||u>right)return -1;
        }else{
            float z1=(left-u)/du,z2=(right-u)/du;
            near=max(near,min(z1,z2));far=min(far,max(z1,z2));
            if(near>far)return -1;
        }
        float y1=v+dv*near,y2=v+dv*far;
        float low=min(y1,y2)-Dial.KEY_HEIGHT*.5f-.55f;
        float high=max(y1,y2)+Dial.KEY_HEIGHT*.5f+.55f;
        if(low<=Dial.KEY_Y&&high>=Dial.KEY_Y)return Dial.NEXT_MODE;
        if(low<=-Dial.KEY_Y&&high>=-Dial.KEY_Y)return Dial.BACKLIGHT;
        return -1;
    }
    void select(int target){
        if(!opening||phase<1)return;
        if(target==Dial.NEXT_MODE){
            scroll(1);
            return;
        }
        if(target==Dial.BACKLIGHT){
            lightPending=true;
            return;
        }
        if(target<0||target>2||(target==2&&!hasSave()))return;
        int count=hasSave()?3:2;
        int next=press>=0&&!clicked?Math.floorMod(mode+dir,count):mode;
        queue.clear();scrollRest=0;
        if(target!=next)queue.add(Math.floorMod(target-next,count)==1?1:-1);
    }
    void scroll(double dy){
        if(!opening||phase<1||dy==0)return;
        scrollRest+=dy;
        int n=(int)scrollRest;scrollRest-=n;
        for(int i=0;i<min(16,abs(n));i++){
            int change=n>0?1:-1;
            if(queue.size()<2)queue.add(change);
            else { // coalesce bursts while retaining the final selection
                int sum=Math.floorMod(queue.removeLast()+change,hasSave()?3:2);
                if(sum!=0)queue.add(sum==2?-1:1);
            }
        }
    }
    void change(int step,long wall){
        mode=Math.floorMod(mode+step,hasSave()?3:2);
        if(mode==1){travel=2;apply();}
        else {
            from=day.hour();day.hour(from);
            real.tick(0,wall+1800);
            double end=mode==0?real.hour():saved/60.;
            delta=end-from;
            if(delta>12)delta-=24;if(delta< -12)delta+=24;
            travel=0;
        }
    }
    // 18 Dec, author. Relative drag avoids a snap at the initial cursor position.
    void inspect(boolean held,int x,int y,int height){
        if(!held||!opening||phase<1){inspecting=false;return;}
        if(!inspecting){turn=yaw;bend=pitch;scrollRest=0;}
        else {
            float scale=1.65f/max(1,height);
            turn=max(-.32f,min(.32f,turn+(x-mouseX)*scale));
            bend=max(-.48f,min(.48f,bend+(y-mouseY)*scale));
        }
        mouseX=x;mouseY=y;inspecting=true;
    }
    void illuminate(double duration,int buttonSound){
        // A warm lamp only extends its timer. Avoid a repeating pulse.
        if(light<.08 && (starts++==0||java.util.concurrent.ThreadLocalRandom.current().nextInt(3)==0))
            weakStart=elapsed;
        lightUntil=elapsed+duration;sound.accept(buttonSound);
    }
    void advance(double dt,long wall){
        elapsed+=dt;
        if(!busy()&&travel>=1.8){
            day.tick(elapsed,wall);
            return;
        }
        phase=max(0,min(1,phase+dt/(opening?1.82:-1.38)));
        retreat=opening?0:min(1,retreat+dt/.58);
        returning=max(0,returning-dt/.32);
        if(phase<=0)retreat=0;
        // Swap tracks only at the common resting pose. A second T during
        // either motion can then reverse it without a jump.
        if(phase>=.85)raising=false;
        if(opening&&phase>=.832&&!lit){
            lit=true;illuminate(4.3,1);
        }
        boolean pending=lightPending||!queue.isEmpty();
        // 18 Dec, author. Let a stroke finish before pulling the right hand away.
        boolean free=inspecting&&press<0&&idle.strap==0;
        // 19 Dec, author. Brake through zero on a short middle-button tap.
        // Integrate the ramp so a frame-rate change does not alter the arc.
        float speed=free?1/.75f:-1/.81f;
        float ramp=min((float)dt,abs(speed-withdrawSpeed)/12f);
        float before=withdrawSpeed;
        withdrawSpeed+=copySign(12f*ramp,speed-before);
        clearance+=(before+withdrawSpeed)*.5f*ramp+speed*((float)dt-ramp);
        if(clearance<=0||clearance>=1){
            clearance=max(0,min(1,clearance));withdrawSpeed=0;
        }
        float follow=(float)-expm1(-dt*(inspecting?17:10));
        yaw+=((inspecting?turn:0)-yaw)*follow;
        pitch+=((inspecting?bend:0)-pitch)*follow;
        if(!inspecting&&abs(yaw)+abs(pitch)<.0001f)yaw=pitch=0;
        idle.advance(dt,opening&&!inspecting&&phase>=1&&press<0&&!pending&&glance==0);
        if(press<0&&pending&&!inspecting&&clearance==0&&idle.strap==0){
            dir=lightPending?0:queue.remove();
            lightPending=false;press=0;clicked=false;
        }
        if(press>=0){
            press+=dt;
            if(opening&&press>=.134&&!clicked){
                clicked=true;
                if(dir==0){
                    illuminate(4,1);
                }else{
                    change(dir,wall);illuminate(4,2);
                    // CYCLE keeps the current hour. Only REAL and SAVE shift focus.
                    lookUntil=mode==1?0:elapsed+2.03;
                }
            }
            if(press>=.285)press=-1;
        }
        // The opening press stays latched even after the LCD has gone dim.
        double brightness=lit?1-ease(lightUntil,lightUntil+.68,elapsed):0;
        double age=elapsed-weakStart;
        if(age<.21 && weakStart>0)
            brightness*=1-.32*ease(.045,.085,age)*(1-ease(.105,.205,age));
        light+=-expm1(-dt*(lit?25:18))*(brightness-light);
        if(light<.0001)light=0;
        if(travel<1.8){
            travel+=dt;day.hour(from+delta*ease(0,1.8,travel));
            if(travel>=1.8)apply();
        }
        day.tick(elapsed,wall);
        // Hold the offset during dismissal so the arms can leave directly.
        if(phase<=0)glance=0;
        else if(opening&&phase>=1)
            glance=elapsed<lookUntil?min(1,glance+dt/.61):max(0,glance-dt/.56);
    }
    void tilt(float[] camera){
        if(busy()){
            double dx=camera[4]-camera[1],dz=camera[6]-camera[3],dy=camera[5]-camera[2];
            double h=hypot(dx,dz),a=atan2(dy,h);
            double tilt=min(.14,max(0,a+1.50))*ease(0,.62,phase)*(1-.76*ease(.08,1,glance));
            double scale=cos(a-tilt)/max(.00001,cos(a));
            camera[4]=(float)(camera[1]+dx*scale);
            camera[5]=(float)(camera[2]+hypot(dy,h)*sin(a-tilt));
            camera[6]=(float)(camera[3]+dz*scale);
        }
    }
}
