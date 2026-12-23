package knox.java;

import static java.lang.Math.*;
import static knox.java.BarWind.*;
import static knox.java.BarShelter.*;
import static knox.java.Blizzard.sine;
import org.joml.Matrix3f;

/** Loose objects in the draught. Translation, rolling, angular damping,
 * pressure and a spring spine are integrated at 60 Hz. No physics library
 * or per-frame allocation. Standalone bar VI, author 15-16 Dec 2026. */
final class WindLitter {
    static final int BAG=0, NEWS=1, FLYER=2, TICKET=3, CAN=5, FOIL=6;
    static final float H=1f/60f;
    private static final float PI=(float)Math.PI;
    private static final float[] WIDTH={.346f,.311f,.206f,.063f,.086f,.132f,.096f};
    private static final float[] LENGTH={.348f,.44f,.284f,.238f,.134f,.067f,.147f};
    private static final float[] DRAG={2.56f,1.22f,1.68f,2.52f,3.21f,.54f,2.62f};
    private static final float[] GRAVITY={.87f,2.85f,1.96f,1.65f,1.13f,9.81f,1.32f};
    private static final float[] LIFT={.62f,1.33f,1.11f,.86f,.55f,99f,.72f};
    // Author 16 Dec. Rotate the prints independently of the wind random stream.
    // A piece retains its print when it catches on something or lifts off again.
    static final int[][] PRINTS={{0,8,9,10},{1,11,12,13},{2,14,15,16,17,18,19},
        {3,20,21,22,23,24},{},{5,25,26},{6,4,27,28,29,30,31}};
    private final int[] cursor=new int[PRINTS.length];
    private void dress(Body item){
        int kind=item.kind;
        int[] deck=PRINTS[kind];
        for(int i=0;i<deck.length;i++){
            int next=cursor[kind],design=deck[next];
            cursor[kind]=next+1==deck.length?0:next+1;
            if(item.print==design)continue;
            boolean used=false;
            for(Body other:pieces)if(other.present&&other.print==design){used=true;break;}
            if(used)continue;
            item.print=design;
            return;
        }
        throw new IllegalStateException("Debris print pool exhausted");
    }
    static final int[] TYPES={FOIL,FLYER,BAG,NEWS,TICKET,CAN,FOIL,TICKET,FLYER,FOIL,FLYER,TICKET,BAG};
    static final int COUNT=TYPES.length;
    static final class Body {
        final int slot,kind;
        int print=-1;
        final float width,length,drag,gravity,radius,reach;
        float startX,startY,startZ,goalX,goalY,goalZ,route,duration,restFloor,crease;
        boolean incoming,doorway;
        boolean inBounds(){
            return incoming?(z>=-9.23f&&z<=-7.22f&&age<2.5f&&goalX>.82f&&goalX<4.39f)
                    :(z>=-8.03f&&z<=.27f);
        }
        final Matrix3f basis=new Matrix3f();
        final float[] flex=new float[11],vFlex=new float[11];
        float x,y,z,vx,vy,vz,pitch,yaw,roll,spin,omega,inflation,pressure,turn;
        float age,still,seed,loose,wait,uplift,hung,catchX,catchY,catchZ,tuck,flutter;
        int contacts,surge=-1;
        boolean present,grounded,asleep,hooked,modified,onSnow;
        Body(int i){
            slot=i;kind=TYPES[i];width=WIDTH[kind];length=LENGTH[kind];
            drag=DRAG[kind];gravity=GRAVITY[kind];
            radius=kind==CAN?.0335f:kind==BAG?.055f:kind==NEWS?.039f:.026f;
            // Padded bounding sphere includes the full handles, bent corners
            // and the arc described by the page while turning or snagged.
            reach=switch(kind){case BAG -> .36f;case NEWS -> .296f;case FLYER -> .194f;
                case TICKET -> .134f;case CAN -> .077f;default -> .105f;};
        }
        void reset(){
            age=still=loose=wait=uplift=hung=tuck=flutter=0;
            route=duration=restFloor=crease=0;incoming=doorway=false;
            x=y=z=vx=vy=vz=spin=omega=pitch=yaw=roll=inflation=pressure=turn=0;
            contacts=0;surge=-1;
            present=grounded=asleep=hooked=onSnow=false;modified=true;
            java.util.Arrays.fill(flex,0);java.util.Arrays.fill(vFlex,0);
        }
        float bottom(){
            if(kind==CAN)return radius;
            if(kind==BAG)return .012f+.043f*inflation;
            return kind==FOIL?.006f:.0031f;
        }
        void orient(){basis.rotationYXZ(yaw,pitch,roll);}
    }
    final Body[] pieces=new Body[COUNT];
    final BarShelter map;
    // The existing loose edge is held flat by the incoming rolling can.
    // Its footprint is read once from each actual newspaper in the room.
    static final class Sheet {
        float x0=999,z0=999,x1=-999,z1=-999,top;
        int middle;
        float outside(float x,float z){
            return max(max(x0-x,x-x1),max(z0-z,z-z1));
        }
    }
    final java.util.ArrayList<Sheet> sheets=new java.util.ArrayList<>();
    private float rollHeight(float x,float z,int k){
        float base=map.ground(k);
        for(int i=0;i<sheets.size();i++){
            Sheet s=sheets.get(i);
            float edge=s.outside(x,z);
            if(edge<.05f)base=max(base,(s.top+.0007f)*ease(1-edge/.05f));
        }
        return base;
    }
    float freeEdge(Sheet s){
        float factor=1-ease((map.extra[s.middle]-s.top)/.018f);
        for(int i=0;i<count;i++){
            Body b=pieces[i];
            if(!b.present||b.incoming||b.y>.32f)continue;
            float r=b.kind==CAN?.07f:b.reach;
            float edge=ease((s.outside(b.x,b.z)-r)/.22f);
            factor*=edge+(1-edge)*ease((b.y-.093f)/.227f);
        }
        return factor;
    }
    int count,airborne,resting,latched,hits,rests,freed,rolled,rebounds,arrived,snagged,wakes;
    float time,due,travel,high;
    boolean dirty;
    void recycle(org.joml.Matrix4f view){
        for(int i=0;i<count;i++){
            Body b=pieces[i];
            if(!b.present||b.kind==CAN||!b.asleep||b.age<14)continue;
            if(view.testSphere(b.x/1.22f,b.y/1.22f,b.z/1.22f,.39f))continue;
            b.present=false;batch[i]=false;dirty=true;
        }
    }
    private int key,serial;
    private final boolean[] batch=new boolean[COUNT];
    private float rand(){key^=key<<13;key^=key>>>17;key^=key<<5;return (key>>>8)*0x1.0p-24f;}
    private float signed(){return rand()*2-1;}
    WindLitter(BarShelter environment){
        map=environment;
        for(int i=0;i<COUNT;i++)pieces[i]=new Body(i);
        reset();
    }
    void reset(){reset(0);}
    void reset(int seed){
        for(Body q:pieces){q.reset();q.print=-1;}
        java.util.Arrays.fill(batch,false);
        count=airborne=resting=latched=hits=rests=freed=rolled=rebounds=arrived=snagged=wakes=0;
        due=time=travel=high=0;serial=0;dirty=true;
        key=seed;
        if(key==0)key=(int)System.nanoTime();
        key^=0x9DE56407;if(key==0)key=19;
        for(int i=0;i<cursor.length;i++){
            int h=key+i*0x9e3779b9;
            h=(h^(h>>>16))*0x7feb352d;
            cursor[i]=PRINTS[i].length==0?0:((h^(h>>>15))&0x7fffffff)%PRINTS[i].length;
        }
    }
    private void start(Body q){
        int i=q.slot;
        q.reset();q.seed=6.28f*rand();q.yaw=q.seed;
        switch(i){
            case 1,2,7,9,12 -> {
                // The first page must fly in, too. Never reveal one by turning up
                // the slider with the player looking straight at the window.
                batch[i]=i==1;q.wait=0;return;
            }
            case 3 -> {q.x=.91f;q.z=-5.4f;q.yaw=-.48f;}
            case 4 -> {q.x=1.98f;q.z=-5.71f;q.yaw=.62f;}
            case 5 -> {q.x=1.42f;q.z=-5.91f;q.yaw=-.145f;}
            case 6 -> {q.x=3.33f;q.z=-5.21f;}
            // 21 Dec, author. Loose sleeve on the floor, clear of the missing notices.
            case 8 -> {q.x=4.41f;q.z=-6.66f;}
            default -> {q.x=.56f+rand()*3.64f;q.z=-6.67f+rand()*2.61f;}
        }
        int tries=0;
        while(map.free(cell(q.x,q.z))<q.reach+.045f||occupied(q,q.x,q.z,.16f)
            ||i!=5&&dist2(q.x-1.42f,q.z+5.91f)<sq(q.reach+pieces[5].reach+.16f)){
            if(++tries==64)return; // remain available for the next front
            q.x=.27f+rand()*4.86f;q.z=-6.05f+rand()*3.29f;
        }
        q.restFloor=map.floorAt(q.x,q.z);
        q.y=q.restFloor+q.bottom();
        q.grounded=q.onSnow=true;q.still=.67f;q.crease=1;
        q.asleep=q.kind!=CAN;
        dress(q);q.present=true;q.orient();
    }

    private static float sq(float x){return x*x;}
    private static float dist2(float x,float z){return x*x+z*z;}
    private boolean occupied(Body me,float x,float z,float padding){
        for(int i=0;i<COUNT;i++){
            Body b=pieces[i];
            if(b!=me&&b.present&&!b.incoming&&b.y<.34f&&dist2(b.x-x,b.z-z)<sq(b.reach+me.reach+padding))return true;
        }
        return false;
    }

    // First a cross-draught behind the pier, then suction through the sash.
    // Keep out of the porch rails at -9.58, the exterior trim and the
    // swinging door. Defer a launch if the camera can see every start.
    private boolean bring(Body q,BarWind wind,float door){
        float margin=q.reach+.024f;
        boolean entry=q.kind!=BAG&&door>.55f&&wind.aperture>2*margin+.073f&&rand()<.49f;
        float y=.87f+.68f*rand(),z=-8.88f-.16f*rand();
        boolean right=entry||rand()<.54f;
        float x=right?2.89f:-.055f;
        if(!map.hidden(x,y,z,margin)){
            x=right?-.055f:2.87f;entry=false;
            if(!map.hidden(x,y,z,margin)){
                x=-3.83f;
                if(!map.hidden(x,y,z,margin))return false;
            }
        }
        q.reset();q.seed=rand()*6.28f;
        dress(q);q.incoming=q.present=true;q.doorway=entry;
        q.startX=q.x=x;q.startY=q.y=y;q.startZ=q.z=z;
        q.goalX=entry?wind.through(rand()*.6f,margin+.016f):1.472f+(.51f-margin)*signed();
        q.goalY=entry?.70f+rand()*.91f:1.75f+rand()*.27f;
        q.goalZ=-7.51f;
        float drive=1.38f+2.17f*wind.source;
        q.duration=min(1.86f,(1.74f+.59f*abs(x-q.goalX))/drive);
        q.vx=drive*(wind.cross+.14f*signed())*.48f;q.vy=signed()*.22f;q.vz=drive;
        q.yaw=.33f*signed();q.pitch=.94f+.48f*signed();
        q.inflation=q.kind==BAG?.84f:.31f;
        q.omega=-.46f+1.54f*signed();q.spin=-1.87f+signed()*1.42f;
        q.surge=wind.fronts();q.loose=1.77f;
        q.orient();return true;
    }
    private void approach(Body q,BarWind wind){
        dirty=q.modified=true;
        float t=sat(q.route+H/q.duration),g=wind.source;
        q.route=t;
        if(q.doorway&&t<.53f&&wind.aperture<q.goalX-3.337f+q.reach){
            q.doorway=false;
            q.startX=q.x;q.startY=q.y;q.startZ=q.z;
            q.goalX=1.55f;q.goalY=1.84f;q.duration=1.01f;t=q.route=0;
        }
        float curve=ease(t*1.62f),f=sat((t-.35f)/.65f);
        float phase=q.seed+q.age*7.61f;
        q.x=q.startX+(q.goalX-q.startX)*curve+.073f*sine(phase)*4*curve*(1-curve);
        q.y=q.startY+(q.goalY-q.startY)*curve+.117f*sine(t*PI)*sine(phase*.56f);
        float v=min(2.4f,.65f*q.duration*q.vz/(q.goalZ-q.startZ));
        q.z=q.startZ+(q.goalZ-q.startZ)*f*f*(3-v+(v-2)*f);
        q.flutter=phase;
        q.yaw+=q.omega*H*.52f;q.pitch+=q.spin*H;q.roll=.31f*sine(phase*.81f);
        q.orient();bend(q,g,sine(q.pitch),phase);
        if(t>=1){
            q.incoming=false;q.age=0;arrived++;
        }
    }
    void step(BarWind wind,float door,float dt){
        int desired=(int)ceil(COUNT*.01f*wind.litter()-.00001f);
        if(desired!=count){
            for(int i=count;i<desired;i++)start(pieces[i]);
            for(int i=desired;i<count;i++){pieces[i].reset();batch[i]=false;}
            count=desired;dirty=true;
        }
        if(count==0){airborne=resting=latched=0;return;}
        due+=dt;
        while(due>=H-1.e-6f){
            time+=H;due-=H;airborne=resting=latched=0;
            boolean first=serial!=wind.fronts();
            for(int i=0;i<count;i++){
                Body q=pieces[i];
                if(first){
                    if(!q.present){
                        batch[i]=i==2||rand()<.77f;
                        q.wait=.21f+rand()*1.41f;
                    }
                }
                if(!q.present){
                    // No scripted opening toss in calm weather, including
                    // a density change. Queue it for a real gust instead.
                    if(!batch[i]||(wind.airNow()<36&&wind.inGust()==0))continue;
                    q.wait-=H;
                    if(q.wait>0)continue;
                    if(!bring(q,wind,door)){q.wait=.16f;continue;}
                    batch[i]=false;dirty=true;
                }
                move(q,wind);
                if(q.hooked)latched++;
                else if(q.asleep||q.grounded)resting++;
                else airborne++;
                high=max(high,q.y);
            }
            serial=wind.fronts();
        }
    }
    private void bend(Body q,float wind,float sail,float phase){
        if(q.kind==CAN)return;
        // Ten coupled bands exchange bending momentum. Creases travel
        // downwind from the supported edge instead of rotating the whole page.
        float strength=q.grounded?.13f:1;
        float amplitude=strength*q.length*(q.kind==FOIL?.19f:q.kind==BAG?.094f:q.kind==TICKET?.18f:.125f);
        int n=q.flex.length-1;
        for(int j=0;j<=n;j++){
            float s=j/(float)n;
            float edge=.23f+abs(2*s-1)*.77f;
            float target=amplitude*edge*((.31f+wind*.39f)*sine(phase-s*5.36f)+.363f*sine(1.7f*phase+s*3.1f)+.44f*sail);
            if(q.hooked)target*=s;
            if(q.kind==TICKET)target+=q.length*.087f*(float)pow(s,5);
            float near=q.flex[max(0,j-1)]+q.flex[min(n,j+1)]-2*q.flex[j];
            q.vFlex[j]+=H*(287*(target-q.flex[j])+473*near-8.6f*q.vFlex[j]);
        }
        for(int j=0;j<=n;j++)q.flex[j]+=H*q.vFlex[j];
    }
    private void move(Body q,BarWind wind){
        q.age+=H;
        if(q.incoming){approach(q,wind);return;}
        int k=cell(q.x,q.z);
        float g=wind.at(q.z),front=wind.surge(q.z);
        float lee=map.lee(k,q.y+.108f);
        float reach=sat(1-(q.z+8)*.081f);
        float air=(.04f+g*2.85f+front*2.26f)*(.23f+.77f*lee)*reach;
        float phase=time*(5.72f+q.seed*.43f)+q.seed;
        float threshold=LIFT[q.kind]*(1.31f+.22f*sine(q.seed));
        boolean burst=front>.32f&&q.surge!=wind.fronts();
        if(q.hooked){
            dirty=q.modified=true;q.hung+=H;
            float fold=(.09f+.36f*g+.048f*sine(phase))*ease(q.hung*5);
            q.pitch=groundAngle(q.pitch,.28f)+.28f*fold;q.roll+=(q.catchZ-q.roll)*.28f;
            q.orient();
            q.restFloor=map.floorAt(q.x,q.z);
            q.y=q.restFloor+q.bottom()+abs(q.basis.m21())*.46f*q.length;
            bend(q,g,.65f,phase);
            if(q.hung<.51f||(!burst&&q.hung<q.tuck))return;
            q.hooked=q.grounded=false;q.still=0;q.vy=.22f;q.vz=.36f;
            q.omega=signed();q.spin=signed()*2;freed++;
        }
        if(q.asleep){
            q.restFloor=q.kind==CAN?rollHeight(q.x,q.z,k):map.floorAt(q.x,q.z);
            float ground=q.restFloor+q.bottom();
            if(q.onSnow&&abs(ground-q.y)>.0005f){q.y=ground;dirty=true;q.modified=true;}
            if((!burst||air<threshold*.52f)&&!(q.kind==CAN&&air>.81f))return;
            q.asleep=false;q.still=0;wakes++;
        }
        dirty=true;q.modified=true;
        if(burst&&q.kind!=CAN&&air>.54f*threshold){
            q.surge=wind.fronts();q.loose=1.45f+rand()*.97f;
            q.omega=signed()*2;q.spin=(rand()>.5f?1:-1)*(.87f+rand()*2.26f);
            if(q.grounded){
                q.grounded=false;q.vy=.63f+rand()*.93f;
                q.y+=.013f;
            }
        }
        if(q.kind==CAN){rollCan(q,air,wind.side(q.z),front);return;}
        if(q.grounded&&air>threshold&&q.age>.19f&&q.z<-2.16f&&q.loose<.1f){
            q.vy=.41f+rand()*.39f;q.spin=signed()*2.56f;
            q.omega=signed()*1.62f;q.grounded=false;q.loose=1.26f;
        }
        float whirl=sine(phase*.69f+q.z*.92f);
        float slip=sine(q.x*1.17f+q.z*1.9f-time*1.97f);
        float a=q.grounded?.21f:1;
        float pull=H*q.drag;
        q.loose=max(0,q.loose-H);
        float sail=sine(q.pitch+q.roll*.47f);
        float tumble=q.kind==BAG?1.32f:q.kind==NEWS?1.76f:3.47f;
        q.spin+=(sine(phase*.4f)*tumble+air*.54f-q.spin)*H*1.75f;
        q.omega+=(slip*tumble*.58f+whirl*.43f-q.omega)*H*1.22f;
        if(q.grounded){
            q.pitch=groundAngle(q.pitch,.28f);
            q.roll=groundAngle(q.roll,.33f);
            q.omega*=.91f;q.spin*=.87f;
        }else{
            float balance=sat((q.y-q.restFloor-.035f)/(.52f*q.length));
            q.pitch=groundAngle(q.pitch+q.spin*H,.32f*(1-balance));
            q.roll=groundAngle(q.roll+H*(.67f*whirl+.25f*q.spin),.42f*(1-balance));
        }
        q.yaw+=q.omega*H*a;
        q.orient();
        float lift=(.49f*front+.29f*whirl+.25f*slip+.24f*abs(sail))*air;
        float phaseSpeed=(q.kind==BAG?1.12f:1.76f);
        float target=sat(air*.35f+abs(q.vz)*.11f)*(.75f+.21f*sine(phase*phaseSpeed*.51f))*a*(1-.89f*q.crease);
        q.pressure+=H*(17*(target-q.inflation)-4.5f*q.pressure);
        q.inflation=sat(q.inflation+H*q.pressure);
        q.flutter=phase;
        bend(q,g,sail,phase);
        float gust=wind.side(q.z)-.091f;
        q.vx+=(air*(gust+.31f*slip+.22f*whirl)*a-q.vx)*pull;
        q.vz+=(air*(.77f+.12f*sail+.10f*slip)*a-q.vz)*pull;
        q.vy+=(lift*a-q.gravity-1.6f*q.vy)*H;
        if(q.grounded){q.vz*=.77f;q.vx*=.77f;}
        // Nearest free route is cached for the whole room. Decelerate into
        // the lee, then let the tangential component carry paper around it.
        boolean low=q.y<q.reach+.325f;
        float open=(low?map.free(k):map.air(k))-q.reach;
        if(open<.38f){
            float nx=low?map.free(k+1)-map.free(k-1):map.air(k+1)-map.air(k-1);
            float nz=low?map.free(k+W)-map.free(k-W):map.air(k+W)-map.air(k-W);
            // Do not hover over a low obstacle if the wind has died away.
            if(low&&open<0&&abs(nx)+abs(nz)<.001f){
                nx=map.free(k+4)-map.free(k-4);
                nz=map.free(k+4*W)-map.free(k-4*W);
            }
            float len=(float)sqrt(nx*nx+nz*nz);
            if(len>.001f){
                nx/=len;nz/=len;
                float slow=ease(1-open/.38f);
                float force=slow*(a*H*(low?2.45f+air:1.04f+.92f*air)-min(0,q.vx*nx+q.vz*nz)*.18f);
                q.vx+=nx*force;q.vz+=nz*force;
                q.vy-=H*slow*.68f*a;
            }
        }
        if(q.y<.87f)driftApart(q);
        // Static friction wins over wake steering when the front has gone.
        // Otherwise a resting wrapper can alternate between two floor cells
        // a fraction of a millimetre apart, repeatedly restarting its fall.
        if(q.grounded&&air<.13f&&dist2(q.vx,q.vz)<sq(.09f))q.vx=q.vz=0;
        float x=q.x+H*q.vx,y=q.y+H*q.vy,z=q.z+H*q.vz;
        if(!fits(q,x,z)){
            hits++;q.contacts++;
            if(fits(q,q.x,z)){x=q.x;q.vx*=-.23f;}
            else if(fits(q,x,q.z)){z=q.z;q.vz*=-.25f;}
            else{x=q.x;z=q.z;q.vz*=-.23f;q.vx*=-.23f;}
            q.spin*=.81f;q.omega*=-.48f;
        }
        if(y>2.56f-q.reach){y=2.56f-q.reach;q.vy=-.26f;}
        if(y<q.reach+.2f&&map.free(cell(x,z))<q.reach){
            y=q.reach+.2f;q.vy=max(0,q.vy);
        }
        float floor=map.floorAt(x,z);
        float bottom=floor+q.bottom();
        boolean was=q.grounded;
        q.grounded=y<=bottom+.00034f&&q.vy<=.014f;
        if(q.grounded||y<bottom){y=bottom;q.vy=max(0,q.vy);}
        q.x=x;q.y=y;q.z=z;q.restFloor=floor;
        q.crease=ease((.192f-y+bottom)/.192f)*ease((abs(q.basis.m11())-.53f)/.46f);
        if(q.grounded){
            if(!was)rests++;
            q.onSnow=true;q.still+=H;
            // Snag a corner in the lip of an actual drift, on litter or at
            // the foot of an obstruction. The far edge can still flap. Never
            // attach a body to a person's side or the top of furniture.
            if(!was&&q.hung==0&&air>.47f&&q.kind!=BAG&&q.kind!=FOIL&&
                (floor>.002f||open<.245f)&&rand()<.61f){
                q.hung=.001f;q.hooked=true;q.tuck=1.42f+rand()*4.32f;
                q.catchX=groundAngle(q.pitch,1);q.catchZ=groundAngle(q.roll,1);
                q.vx=q.vy=q.vz=0;q.omega=q.spin=0;snagged++;
                return;
            }
            if(q.still>.62f&&air<threshold*1.12f){
                q.asleep=true;q.vx=q.vy=q.vz=0;q.pitch=groundAngle(q.pitch,1);q.roll=groundAngle(q.roll,1);
                q.inflation=q.pressure=0;q.y=floor+q.bottom();q.orient();q.crease=1;
            }
        }else q.still=0;
    }
    private static float groundAngle(float v,float amount){return v+(round(v/PI)*PI-v)*amount;}
    private boolean fits(Body q,float x,float z){
        if(z< -7.91f+q.reach)return false;
        int next=cell(x,z);
        if(q.y>=q.reach+.325f)return map.air(next)>=q.reach;
        return map.free(next)>=q.reach||(map.air(next)>=q.reach
            &&map.free(next)>=map.free(cell(q.x,q.z))&&!q.grounded);
    }
    private void driftApart(Body q){
        for(int i=0;i<count;i++){
            Body b=pieces[i];
            if(b==q||!b.present||b.incoming||b.y>q.y+.074f||b.y>.51f)continue;
            float dx=q.x-b.x,dz=q.z-b.z,r=q.reach+b.reach+.115f;
            float d=dx*dx+dz*dz;
            if(d>=r*r||d<1.e-9f)continue;
            d=(float)sqrt(d);dx/=d;dz/=d;
            float edge=ease((r-d)/.16f);
            float force=(.189f-min(0,dx*q.vx+dz*q.vz)*.49f)*edge;
            q.vx+=dx*force;q.vz+=dz*force;
        }
    }
    private void rollCan(Body q,float air,float side,float front){
        float speed=air*(.19f+.27f*front);
        float ax=(float)cos(q.yaw),az=-(float)sin(q.yaw);
        float drive=(speed*(side*.46f*(-az)+ax)-q.vz*ax+q.vx*az)*.72f;
        float forward=q.vz*ax-q.vx*az;
        float friction=abs(forward)<.001f?0:copySign(.062f,forward);
        float v=forward+(drive-friction)*H;
        q.vx=-v*az;q.vz=v*ax;
        float x=q.x+H*q.vx,z=q.z+H*q.vz;
        float level=rollHeight(x,z,cell(x,z));
        q.vy=max(-3,q.vy-H*9.81f);
        float y=q.y+q.vy*H;
        if(y<level+q.radius){y=level+q.radius;q.vy=0;q.grounded=true;}
        float a=.059f*ax,b=.059f*az;
        float fx=x-.032f*az*signum(v),fz=z+.032f*ax*signum(v);
        boolean left=map.hit(fx-a,y,fz-b),right=map.hit(fx+a,y,fz+b);
        // The entire turning arc must stay clear of protected cells. Add
        // half a cell diagonal. Elsewhere test at axle height so the can
        // can still run over the loose edge of the newspaper.
        if(left||right||map.protectedArea(x,z,q.reach+.036f)||z>0||map.hit(fx,y,fz)||level>q.y-.011f){
            if(abs(v)>.04f){rebounds++;q.turn=(left?.81f:-.81f)*min(.97f,abs(v)*2);}
            q.vx*=-.43f;q.vz*=-.43f;v=0;hits++;
        }else{
            float run=(float)hypot(x-q.x,z-q.z);
            travel+=run;
            if(run>.00037f)rolled++;
            q.x=x;q.z=z;
        }
        q.y=y;q.yaw+=q.turn*H;q.turn*=.959f;
        q.pitch+=v*H/q.radius;
        q.orient();
        if(abs(v)<.005f&&air<.39f){
            q.still+=H;if(q.still>.55f)q.asleep=true;
        }else q.still=0;
    }
}
