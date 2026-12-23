package knox.java;

import static java.lang.Math.*;

/** User controls and the incoming front. Wall minutes can run at 3600x,
 * wind and material time never do. Standalone VI, author 15 Dec 2026. */
public final class BarWind {
    private static final int[] SNOW={9,39,68,99}, AIR={8,32,63,94};
    private int wind=63,rubbish=64,powder=72,settle=72;
    private boolean automatic=true;
    private int noise,state=2,serial;
    private float change,until=19,age=99,next=9,heading,breath,force;
    private float fromPush,fromJerk,fromHeading;
    float trailingAge=99,trailingPower;
    private final float[] history=new float[128],front=new float[128],sides=new float[128];
    private int cursor;
    private float accumulated;
    private boolean initial=true,queued;
    float t,flakes,source,pulse,cross,level,jerk,oilHeat=1;
    public BarWind(){this(0);}
    BarWind(int key){
        int seed=key!=0?key:(int)System.nanoTime();
        noise=seed==0?7107:seed;
        next=7+3*rand();
    }
    private float rand(){noise^=noise<<13;noise^=noise>>>17;noise^=noise<<5;return (noise>>>8)*0x1.0p-24f;}
    private static int clamp(int x){return min(100,max(0,x));}
    static float sat(float x){return min(1,max(0,x));}
    static float ease(float x){x=sat(x);return x*x*(3-2*x);}
    public int wind(){return wind;}
    public int litter(){return rubbish;}
    public int powder(){return powder;}
    public int cover(){return settle;}
    public void wind(int x){wind=clamp(x);automatic=false;}
    public void litter(int x){rubbish=clamp(x);}
    public void powder(int x){powder=clamp(x);}
    public void cover(int x){settle=clamp(x);}
    public void manual(){automatic=false;}
    public boolean auto(){return automatic;}
    public int fronts(){return serial;}
    public int inGust(){return queued||age<3.73f?1:0;}
    public int selection(BarDay day){
        if(automatic)return level();
        for(int i=0;i<4;i++)if(wind==AIR[i]&&day.snow()==SNOW[i])return i;
        return -1;
    }
    public void gust(){queued=true;}
    public int level(){return level<.21f?0:level<.52f?1:level<.8f?2:3;}
    public int snowNow(){return Math.round(flakes*100);}
    // The 1.1 m leaf pivots OUT of the room on its right jamb. Project
    // its free edge back onto the threshold along the incident draft.
    // Objects bigger than this gap may only come through the broken sash.
    float aperture=1.02f;
    void opening(float open){
        float theta=(1.6f+70*open)*.017453293f;
        aperture=max(0,min(1.02f,1.10f*(1-(float)cos(theta)+.25f*cross*(float)sin(theta))-.045f));
    }
    float through(float fraction,float margin){
        return 3.337f+margin+max(0,aperture-2*margin)*fraction;
    }
    public int airNow(){return initial?wind:Math.round(breath*100);}
    public void auto(boolean on,BarDay day){
        if(!on&&automatic&&!initial){wind(airNow());day.snow(snowNow());}
        automatic=on;
        state=level();change=0;until=on?9:19;
    }
    public void preset(int i,BarDay day){
        i=min(3,max(0,i));wind(AIR[i]);day.snow(SNOW[i]);state=i;
    }
    private void start(boolean manual){
        // A second click while the front is travelling never arrests the
        // first wave. Keep its tail in the room and blend the inlet pressure.
        if(age<4.96f&&age>.22f){
            trailingAge=age;trailingPower=force;
        }
        fromPush=pulse;fromJerk=jerk;
        fromHeading=heading+(fromHeading-heading)*(1-ease(age/.45f));
        age=0;serial++;
        force=manual?1:.73f+.27f*rand();
        heading=-.47f+.58f*rand();
        next=18+rand()*22-9*breath;
    }
    void advance(float dt,BarDay day){
        if(initial){initial=false;oilHeat=day.oil()*.01f;flakes=day.snow()*.01f;breath=wind*.01f;source=breath*.61f;
            java.util.Arrays.fill(history,source);change=0;}
        t+=dt;
        // The metal lantern warms up and cools down on the weather clock.
        float burner=day.oil()*.01f;
        oilHeat+=(burner-oilHeat)*min(1,dt*(burner>oilHeat?.39f:.17f));
        if(automatic){
            until-=dt;
            if(until<=0){
                state=state<=0?1:state>=3?2:state+(rand()<.48f?-1:1);
                change=6+rand()*6;
                until=change+(state==3?7:13)+rand()*17;
            }
            if(change>0){
                float k=min(1,dt/change);
                breath+=(AIR[state]*.01f-breath)*k;
                flakes+=(SNOW[state]*.01f-flakes)*k;
                change=max(0,change-dt);
            }
        }else{
            float k=1-(float)exp(-dt*3.1);
            flakes+=(day.snow()*.01f-flakes)*k;
            breath+=(wind*.01f-breath)*k;
            if(abs(flakes-day.snow()*.01f)<.0008f)flakes=day.snow()*.01f;
            if(abs(breath-wind*.01f)<.0008f)breath=wind*.01f;
        }
        next-=dt;age+=dt;trailingAge+=dt;
        if(queued||next<=0&&breath>.36f)start(queued);
        queued=false;
        pulse=(fromPush+(force-fromPush)*ease(age/.36f))*(1-ease((age-1.42f)/2.31f));
        jerk=(fromJerk+(force-fromJerk)*ease(age/.14f))*(1-ease((age-.37f)/.46f));
        float waves=(float)(.56+.165*sin(t*.71+.31)+.146*sin(t*1.52-1.12)+.056*sin(t*3.7));
        source=sat(breath*(waves+.1f*breath)+pulse*.984f);
        float steer=fromHeading+(heading-fromHeading)*ease(age/.45f);
        cross=(float)(-.14+.135*sin(t*.41+.14)+.13*sin(t*.84))+steer*pulse;
        level=flakes*.53f+breath*.47f;
        accumulated+=dt*30;
        while(accumulated>=1){
            accumulated-=1;
            cursor=(cursor+1)&127;
            history[cursor]=source;front[cursor]=pulse;sides[cursor]=cross;
        }
    }
    // A front takes about 2.4 s to reach the counter. Linear interpolation
    // between physical samples is independent of the frame interval.
    private float lag(float[] record,float z){
        float ticks=max(0,(z+8)*6.19f-accumulated);
        int k=(int)ticks;
        float a=record[(cursor-k)&127],b=record[(cursor-k-1)&127];
        return a+(b-a)*(ticks-k);
    }
    float distance(){return min(42.f,age*4.85f);}
    float swell(){return force*(1-ease((age-2.71f)/2.3f));}
    float at(float z){return lag(history,z);}
    float surge(float z){return lag(front,z);}
    float side(float z){return lag(sides,z);}
}
