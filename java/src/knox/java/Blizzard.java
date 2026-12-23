package knox.java;

import static java.lang.Math.*;
import static knox.java.BarShelter.*;
import static knox.java.BarWind.*;

import java.nio.ByteBuffer;
import java.nio.FloatBuffer;
import org.joml.Matrix4f;
import org.lwjgl.BufferUtils;

/** Interior snow, suspended dust and condensate. All coordinates in metres.
 * Fixed time steps, density governed by the openings, not by the camera.
 * Standalone winter VI, author 15 Dec 2026. */
final class Blizzard {
    boolean tuned;
    private static final boolean DETAIL_T=false;
    long simT,meltT;
    static final int CAP=3648,STRIDE=12;
    static final int PUFF=3, FOG=4, CLUMP=5, FALL=6, REST=7, SPRAY=8;
    static final float H=1f/60f;
    private static final float[] wave=new float[4096];
    static {for(int i=0;i<4096;i++)wave[i]=(float)sin(i*(Math.PI*2/4096.));}
    static float sine(float v){return wave[(int)(v*651.8986469f)&4095];}
    final BarShelter map=new BarShelter();
    final FloatBuffer sprites=BufferUtils.createFloatBuffer(CAP*STRIDE);
    private final FloatBuffer far=BufferUtils.createFloatBuffer(CAP*STRIDE);
    int detailed;
    private final float[] x=new float[CAP],y=new float[CAP],z=new float[CAP],dx=new float[CAP],dy=new float[CAP],dz=new float[CAP],
        radius=new float[CAP],phase=new float[CAP],age=new float[CAP],ttl=new float[CAP],strength=new float[CAP],spin=new float[CAP];
    private final int[] type=new int[CAP];
    // Admission falls off before the pool is full. A burst of near-camera
    // powder cannot use the budget for fresh flakes at the openings.
    private final int[] inUse=new int[4];
    private static final int[] limits={2776,320,416,136};
    private static int partition(int kind){
        return kind<3?0:kind==PUFF||kind==FOG?1:kind==CLUMP?3:2;
    }
    private final float[] owed=new float[9],draft=new float[D],blast=new float[D],side=new float[D];
    private final float[] mantle=new float[S],wet=new float[S];
    final ByteBuffer field=BufferUtils.createByteBuffer(S*4);
    private int key,clock,last;
    private float runningSum;
    private float time,due,shedAt=1.8f,door=1;
    private boolean started,clean;
    int live,visible,landed,eroded,shed,back,settled,skipped,emitted,clouds,blocked,escape;
    int uploaded=-1,revision;
    float peak,mean;
    BarWind wind;
    private float random(){key^=key<<13;key^=key>>>17;key^=key<<5;return (key>>>8)*0x1.0p-24f;}
    private float signed(){return 2*random()-1;}
    Blizzard(){reset();}
    void reset(){reset(0);}
    void reset(int seed){
        key=seed==0?(int)System.nanoTime():seed;
        if(key==0)key=677;
        clearShelves();
        started=clean=false;due=time=runningSum=0;door=1;shedAt=1.8f;last=clock=0;
        live=landed=eroded=shed=back=settled=skipped=emitted=clouds=blocked=escape=0;
        outsideStarts=crossings=diverted=0;
        peak=mean=0;
        java.util.Arrays.fill(map.extra,0);
        java.util.Arrays.fill(mantle,0);java.util.Arrays.fill(wet,0);
        java.util.Arrays.fill(owed,0);java.util.Arrays.fill(inUse,0);
        uploaded=-1;
    }
    void step(BarWind air,float opening,float dt,float sun){
        wind=air;wind.opening(opening);door=wind.aperture/1.02f;
        if(!started){
            started=true;
            // Pre-roll only airborne particles; filling the menu must not
            // simulate several minutes of deposition on the first frame.
            time=-2.4f;
            for(int i=0;i<72;i++)simulate(1/30f,false);
            bank(0,sun,0,S);
        }
        due+=dt;
        while(due>=H-1.e-6f){
            due-=H;
            long t=DETAIL_T?System.nanoTime():0L;
            simulate(H,true);
            if(DETAIL_T){long s=System.nanoTime();simT+=s-t;t=s;}
            int row=clock++%9;
            bank(H*9,sun,row*S/9,(row+1)*S/9);
            if(DETAIL_T)meltT+=System.nanoTime()-t;
        }
    }
    private void simulate(float dt,boolean active){
        time+=dt;
        float g=wind.source, pulse=active?wind.pulse:0;
        for(int i=0;i<D;i++){
            float s=(i-159.5f)*UNIT;
            draft[i]=wind.at(s);side[i]=wind.side(s);blast[i]=active?wind.surge(s):0;
        }
        float gain=wind.flakes*(.86f+.14f*wind.level);
        float room=1-.91f*ease((inUse[0]-1280)/1440f);
        float rate=gain*(76+238*g+311*g*g+331*pulse)*room;
        float mist=1-.91f*ease((inUse[1]-148)/162f);
        float fine=wind.powder()*.01f;
        owed[0]+=dt*rate;
        owed[1]+=dt*rate*door*.92f;
        owed[2]+=dt*rate*g*.153f;
        owed[3]+=dt*fine*gain*mist*(11*g+57*g*g+69*pulse);
        owed[4]+=dt*fine*gain*mist*(3+11*g+18*pulse);
        owed[5]+=dt*fine*gain*g*(7+24*g);
        owed[6]+=dt*gain*(8+73*g+59*pulse)*(1-ease((inUse[2]-220)/171f));
        for(int i=0;i<7;i++)while(owed[i]>=1){
            owed[i]-=1;
            if(live>=CAP){skipped++;continue;}
            if(i==6)outside();else spawn(i,g,pulse);
        }
        if(active&&time>=shedAt&&wind.flakes>.17f&&g>.58f){
            slough();
            shedAt=time+7+random()*11;
        }
        if(active&&last!=wind.fronts()){
            if(wind.flakes>.19f&&time>=shedAt-4){slough();shedAt=time+6+random()*9;}
            last=wind.fronts();
        }
        for(int i=0;i<live;){
            age[i]+=dt;
            if(age[i]>ttl[i]||!move(i,dt,active))remove(i);
            else i++;
        }
    }
    private void emit(int k,float a,float b,float c,float vx,float vy,float vz,float r,float life,float alpha){
        int group=partition(k);
        if(live==CAP||inUse[group]>=limits[group]){skipped++;return;}
        inUse[group]++;
        int i=live++;
        x[i]=a;y[i]=b;z[i]=c;dx[i]=vx;dy[i]=vy;dz[i]=vz;
        radius[i]=r;phase[i]=random()*6.28318f;spin[i]=signed()*5.1f;type[i]=k;
        lead[i]=0;age[i]=0;ttl[i]=life;strength[i]=alpha;emitted++;
        if(k==PUFF||k==FOG)clouds++;
    }
    private void spawn(int inlet,float g,float pulse){
        int next=live;
        boolean low=inlet==3,cloud=inlet==4;
        boolean entry=inlet==1||inlet>=3&&random()<door*.54f;
        boolean slat=inlet==2;
        if(entry&&wind.aperture<.031f)return;
        float a=entry?wind.through(random(),.015f):slat?-1.44f+signed()*.60f:1.52f+signed()*.789f;
        float b=entry?.18f+random()*1.89f:slat?gap(a):1.02f+random()*1.31f;
        if(b<0)return;
        float c=-7.90f;
        if(low){a+=.71f*signed();b=.043f+random()*.17f;c+=.10f+random()*1.2f;}
        if(inlet==5){a+=.49f*signed();b=.04f;c+=random()*.55f;}
        b=max(map.ground(cell(a,c))+.056f,b);
        float speed=(.48f+g*3.48f+pulse*1.25f)*(.7f+.5f*random())*(slat?.55f:1);
        float vx=speed*(wind.cross+.289f*signed());
        float vy=(.17f*signed()-.038f)*speed;
        if(low||cloud){
            emit(low?PUFF:FOG,a,b,c,vx*.54f,low?.081f:vy*.53f,speed*.62f,
                low?.17f+.29f*random():.27f+.39f*random(),1.7f+1.79f*random(),low?.24f:.147f);
        }else{
            float s=random();
            int kind=inlet==5?SPRAY:(int)(random()*2.999f);
            float r=(.0031f+.0086f*s*s+.0076f*s*s*s)*(slat?.73f:1);
            if(inlet==5)vy=.45f+random()*.7f;
            emit(kind,a,b,c,vx,vy,speed,r,3.8f+random()*3.5f,.64f+.35f*random());
        }
        if(!low&&inlet!=5)inlet(next,entry,slat);
    }
    private void outside(){
        // Spindrift stripped from the exterior snow, just beyond the gap.
        float a=random()<.65f?1.48f+signed()*.9f:3.85f+.49f*signed();
        emit(FALL,a,.021f+random()*.066f,-8.51f-random()*.61f,-2.87f*wind.source,
            1.02f+1.07f*random(),-.22f,.01f+random()*.021f,.79f+random(),.64f);
    }
    private void slough(){
        float a=1.34f+signed()*.57f;
        for(int j=0;j<21;j++){
            emit(CLUMP,a+signed()*.139f,.874f+random()*.018f,-7.92f,signed()*.43f,.12f+random()*.5f,
                .46f+random()*.62f,.009f+random()*.026f,1.18f,.95f);
        }
        shed++;
    }
    private boolean move(int i,float dt,boolean active){
        int kind=type[i];
        if(lead[i]>0){
            dt=porch(i,dt);
            if(dt<=0)return true;
        }
        if(kind==REST)return true;
        if(kind==FALL){
            dx[i]-=dt*wind.source*2;dy[i]-=dt*1.32f;
            x[i]+=dx[i]*dt;y[i]+=dy[i]*dt;z[i]+=dz[i]*dt;return y[i]>0;
        }
        boolean fog=kind==PUFF||kind==FOG,low=kind==PUFF, clump=kind==CLUMP;
        float a=x[i],b=y[i],c=z[i],f=phase[i];
        int here=cell(a,c),row=here/W;
        float shield=map.lee(here,b);
        float d=c+8;
        float g=draft[row],s=blast[row];
        float reach=sat(1-d*.082f);
        float stream=(.37f+g*3.52f+s*1.75f)*reach*(.19f+.81f*shield);
        float whirl=sine(2.52f*a+1.75f*c-time*2.83f+f*.42f);
        float slip=sine(c*1.52f-b*3.72f+time*2.1f+f*.5f);
        float swirl=(.19f+.72f*g+.57f*s)*reach;
        float vx=stream*(side[row]-.09f)+swirl*(.78f*slip+.37f*sine(a*4+f));
        float vz=stream+swirl*whirl;
        float tip=sine(c*3.33f+a*1.54f+time*3.43f+f);
        float vy=swirl*(.82f*tip+.42f*slip)+.21f*s-.17f-radius[i]*18;
        if(fog){
            vx*=.57f;vz*=.74f;
            vy=low?.2f*tip+.41f*(map.ground(here)+.11f-b):.41f*tip-.14f;
        }
        float pull=min(1,dt*(fog?1.8f:3.6f));
        if(clump){dy[i]-=dt*7.7f;}
        else{
            dx[i]+=(vx-dx[i])*pull;
            dy[i]+=(vy-dy[i])*pull;
            dz[i]+=(vz-dz[i])*pull;
        }
        float tx=a+dt*dx[i],ty=b+dt*dy[i],tz=c+dt*dz[i];
        if(tx< -5.95f||tx>5.95f||tz>3.78f||tz< -7.993f||ty>3.15f)return false;
        // The preceding limits put both coordinates strictly inside the grid.
        int cell=tuned?(int)(tx*20+120)+W*(int)(tz*20+160):cell(tx,tz);
        float floor=map.ground(cell);
        // Reuse the current floor height. The upper limit was checked above.
        boolean wall=(tuned?ty<floor||ty<=0||(map.bits(cell)&(1L<<(int)(ty*20)))!=0:map.hit(cell,ty))||tz-c>.05f&&map.hit((a+tx)*.5f,(b+ty)*.5f,(c+tz)*.5f);
        if(wall){
            blocked++;
            if(fog){
                if(ty<floor+.11f)ty=floor+.082f;
                else{tz=c;tx=a;ty=b;dz[i]*=-.12f;dx[i]+=.45f*slip;ttl[i]=min(ttl[i],age[i]+.37f);}
            }else if(clump||ty<=floor+.016f||dy[i]<-.055f&&!map.hit(cell,ty+.055f)){
                if(map.reserved(cell)||map.reserved(here)){
                    if(active&&!map.actor(cell)&&!map.actor(here))deposit(cell,ty,clump?.078f:.028f);
                    return false;
                }
                if(active)deposit(cell,ty,clump?.078f:.021f+.014f*random());
                if(clump&&active&&wind.powder()>0)
                    emit(PUFF,a,b+.056f,c,.2f*signed(),.15f,.59f,.144f,.85f,.37f);
                if(!active||random()>.201f||inUse[2]>329)return false;
                inUse[partition(kind)]--;inUse[2]++;
                type[i]=REST;
                y[i]=ty<=floor+.016f?floor+.003f:b;
                age[i]=0;ttl[i]=(.46f+random()*1.25f)*(c>-.8f?.27f:1);
                dx[i]=dy[i]=dz[i]=0;settled++;return true;
            }else{
                tz=c;tx=a;ty=b;
                dz[i]*=-.26f;dx[i]+=.66f*slip;dy[i]=min(-.24f,dy[i]);
                ttl[i]=min(ttl[i],age[i]+.71f);
            }
        }
        if(c<.3f&&tz>=.3f)back++;
        x[i]=tx;y[i]=ty;z[i]=tz;return true;
    }
    private void remove(int i){
        inUse[partition(type[i])]--;
        int j=--live;
        if(i==j)return;
        lead[i]=lead[j];
        if(lead[i]>0){ax[i]=ax[j];ay[i]=ay[j];az[i]=az[j];}
        x[i]=x[j];y[i]=y[j];z[i]=z[j];
        dx[i]=dx[j];dy[i]=dy[j];dz[i]=dz[j];spin[i]=spin[j];
        age[i]=age[j];ttl[i]=ttl[j];radius[i]=radius[j];phase[i]=phase[j];type[i]=type[j];strength[i]=strength[j];
    }
    // 20 Dec, author. Independent receivers for floor, seats, tables, bar and shelves.
    // Upper deposits carry the height of the actual impact. No projection through a table.
    final ByteBuffer shelves=BufferUtils.createByteBuffer(S*8);
    private final float[] loads=new float[4*S],heights=new float[4*S];
    private final byte[] occupied=new byte[S];
    private void clearShelves(){
        java.util.Arrays.fill(loads,0);
        java.util.Arrays.fill(occupied,(byte)0);
        shelves.clear();while(shelves.hasRemaining())shelves.putLong(0);shelves.rewind();
    }
    private void deposit(int k,float y,float amount){
        landed++;
        if(wind.cover()==0)return;
        boolean floor=y<=map.ground(k)+.055f;
        int tier=y<.64f?0:y<1.01f?1:y<1.56f?2:3;
        float gain=amount*.14f*wind.cover()*.01f;
        int row=k/W,col=k%W;
        for(int j=max(-2,-row);j<=min(2,D-1-row);j++)
        for(int i=max(-2,-col);i<=min(2,W-1-col);i++){
            int p=k+j*W+i;
            float radius=i*i+j*j*.73f;
            float v=gain/(1+radius+radius*radius*.31f);
            if(floor){
                if(abs(map.drift[p]-map.drift[k])>.072f)continue;
                mantle[p]=sat(mantle[p]+v*(1+.53f*map.foot[p]));
            }else{
                if(p!=k&&(map.solid[p]&(7L<<max(0,(int)(y*20)-1)))==0)continue;
                int at=tier*S+p;
                if(loads[at]>0&&abs(heights[at]-y)>.082f)continue;
                heights[at]=loads[at]==0?y:heights[at]+(y-heights[at])*.12f;
                loads[at]=sat(loads[at]+v);
                occupied[p]|=1<<tier;
            }
        }
    }
    private static int encode(float a){return (int)(255*sqrt(sat(a))+.5);}
    private void bank(float dt,float sun,int start,int stop){
        float w=wind.cover()*.01f;
        if(w==0){
            if(clean)return;
            clearShelves();
            java.util.Arrays.fill(map.extra,0);
            java.util.Arrays.fill(mantle,0);java.util.Arrays.fill(wet,0);
            field.clear();while(field.remaining()>=8)field.putLong(0);field.rewind();
            mean=runningSum=peak=0;revision++;clean=true;return;
        }
        clean=false;
        float sum=start==0?0:runningSum;
        for(int k=start;k<stop;k++){
            float old=mantle[k],base=map.drift[k];
            // 20 Dec, author. Fine windborne snow beyond the visible flake budget.
            // Only the uppermost occupied slab above the oak catches this flux.
            boolean counter=abs(midZ(k)-.82f)<.34f&&abs(midX(k)-.2f)<3.6f;
            if(counter){
                long faces=map.solid[k]&0x7fe00000L;
                if(faces!=0){
                    float y=(63-Long.numberOfLeadingZeros(faces)+.5f)*UNIT;
                    float gust=ease((draft[k/W]-.26f)/.58f);
                    float open=map.lee(k,y+.14f);
                    float flux=w*wind.flakes*gust*open*(1.17f-midZ(k)*.57f);
                    int at=2*S+k;
                    if(flux>0){
                        heights[at]=y;
                        loads[at]+=dt*.0048f*flux*max(0,1-loads[at]/.27f);
                        occupied[k]|=4;
                    }
                }
            }
            if(old==0&&occupied[k]==0&&wet[k]==0&&map.extra[k]==0&&base==0)continue;
            float foot=map.foot[k],sweep=blast[k/W]*map.lee(k,.09f);
            float warmth=sat((midZ(k)+2)*.24f)+.17f*sun;
            float melt=dt*(.000021f+.00036f*warmth);
            // Only already modelled banks catch a continuous supply of fine powder.
            float feed=dt*.0027f*w*wind.flakes*(.12f+.88f*wind.source)*ease(base/.068f);
            float loss=old*dt*sweep*.018f*(1-.82f*foot);
            float mass=mantle[k]=sat(old+feed-loss-melt);
            if(loss>0&&k<S-W&&map.drift[k+W]<base+.03f){
                mantle[k+W]=sat(mantle[k+W]+loss*.56f);
                if(loss>.0001f&&inUse[2]<323&&wind.powder()!=0&&random()<loss*.45f){
                    emit(SPRAY,midX(k),map.ground(k)+.073f,midZ(k),.41f*signed(),.51f+random(),1.1f+random(),.009f,1.8f,.59f);
                    eroded++;
                }
            }
            float upper=0;
            for(int tier=0;tier<4&&occupied[k]!=0;tier++){
                if((occupied[k]&(1<<tier))==0)continue;
                int at=tier*S+k;
                boolean oak=counter&&tier==2;
                float load=loads[at]=max(0,loads[at]-melt*(oak?.38f:1.35f)-loads[at]*sweep*.009f*dt);
                if(load==0)occupied[k]&=~(1<<tier);
                upper=max(upper,load);
                int ix=4*(k+(tier>>1)*S)+(tier&1)*2;
                shelves.put(ix,(byte)encode(load)).put(ix+1,(byte)(255*sat(heights[at]/3.2f)));
            }
            float film=wet[k]=max(0,wet[k]*(1-dt*.17f)+min(melt,old+upper)*warmth*26-.000002f);
            // A light dusting is optically visible long before there is measurable depth.
            float target=.086f*ease((mass-.11f)/.89f)*ease((base-.003f)/.075f);
            float rise=map.extra[k]+(target-map.extra[k])*min(1,dt*.57f);
            if(rise<.00001f&&target==0)rise=0;
            map.extra[k]=rise;peak=max(peak,rise);sum+=mass;
            int index=4*k;
            field.put(index,(byte)encode(mass)).put(index+1,(byte)encode(upper))
                 .put(index+2,(byte)(255*sat(film))).put(index+3,(byte)(255*sat(rise*5)));
        }
        runningSum=sum;
        if(stop==S){mean=sum/S;revision++;}
    }

    void pack(Matrix4f vp,float size){
        sprites.clear();far.clear();
        if(tuned)snowViewT.set(vp);
        for(int i=0;i<live;i++){
            int kind=type[i];
            boolean fog=kind==PUFF||kind==FOG;
            float k=age[i]/ttl[i],turn=phase[i]+age[i]*spin[i];
            float r=radius[i]*(fog?.48f+1.62f*k:kind==REST?1-k*.42f:1);
            float alpha=strength[i]*(1-ease((k-.64f)/.36f))*ease(age[i]/(fog?.32f:.111f));
            if(lead[i]>0)alpha*=ease(age[i]*3.56f)*ease((z[i]+9.31f)*1.17f);
            if(kind==FALL)alpha*=ease(age[i]*2.63f);
            if(fog)alpha*=wind.powder()*.01f;
            if(kind==REST)alpha*=wind.cover()*.01f;
            float a=x[i]+dx[i]*due,b=y[i]+dy[i]*due,c=z[i]+dz[i]*due;
            if(alpha<.001f)continue;
            float limit=r*1.66f+.022f;
            if(tuned?!snowViewT.testSphere(a/1.22f,b/1.22f,c/1.22f,limit)
                :!vp.testSphere(a/1.22f,b/1.22f,c/1.22f,limit))continue;
            float depth=a*vp.m03()+b*vp.m13()+c*vp.m23()+vp.m33()*1.22f;
            boolean second=(kind==0||kind==2||kind==CLUMP)&&r*size>depth*3.1f;
            FloatBuffer out=second?sprites:far;
            out.put(a).put(b).put(c).put(r);
            out.put(dx[i]).put(dy[i]).put(dz[i]).put(alpha);
            out.put(turn).put(phase[i]).put(kind).put(fog?k:spin[i]);
        }
        detailed=sprites.position()/STRIDE;
        far.flip();sprites.put(far);
        sprites.flip();visible=sprites.remaining()/STRIDE;
    }

    private final org.joml.FrustumIntersection snowViewT=new org.joml.FrustumIntersection();
    // Author 16 Dec. Continue the outside wind through the holes. Only items
    // currently crossing the porch integrate these four extra values. No
    // second emitter on the inner wall and no second set of particles.
    private final float[] lead=new float[CAP],ax=new float[CAP],ay=new float[CAP],az=new float[CAP];
    int outsideStarts,crossings,diverted;
    private void inlet(int i,boolean doorway,boolean boarded){
        if(i>=live)return;
        float a=x[i],b=y[i],f=phase[i]*.15915494f;
        float left=boarded?-2.68f:doorway?2.846f:-.073f;
        float right=boarded?-.055f:doorway?4.92f:2.88f;
        float from=(dx[i]>.02f||f<.23f)?left:right;
        float r=type[i]==FOG?.325f:radius[i]+.014f;
        float c=-8.90f-.354f*f;
        float up=min(2.42f,max(.33f,b+.166f+.196f*sine(phase[i]*4.35f)));
        if(!map.hidden(from,up,c,r)){
            from=from==right?left:right;
            if(!map.hidden(from,up,c,r)){
                // Close to the sill the player may see around the mullion.
                // Come from the upwind end of the porch instead.
                from=boarded?-4.84f:5.48f;
                if(!map.hidden(from,up,c,r)){
                    from=boarded?5.56f:-5.22f;
                    if(!map.hidden(from,up,c,r)){
                        // No launch through the camera. Preserve the pool slot.
                        remove(i);emitted--;diverted++;return;
                    }
                }
            }
        }
        float dist=-7.971f-c;
        float travel=min(.375f+.16f*f+.067f*abs(from-a),1.81f*dist/max(.1f,dz[i]));
        // Analytic constant-acceleration segment ends at the mouth, with the
        // exact inlet velocity. Use the fractional part of the last step.
        float inv=1/travel;
        ax[i]=2*(dx[i]-(a-from)*inv)*inv;
        ay[i]=2*(dy[i]-(b-up)*inv)*inv;
        az[i]=2*(dz[i]-dist*inv)*inv;
        dx[i]-=ax[i]*travel;dy[i]-=ay[i]*travel;dz[i]-=az[i]*travel;
        x[i]=from;y[i]=up;z[i]=c;
        lead[i]=travel;ttl[i]+=travel;
        outsideStarts++;
    }
    private float porch(int i,float dt){
        float h=min(dt,lead[i]);
        x[i]+=h*(dx[i]+.5f*h*ax[i]);dx[i]+=h*ax[i];
        y[i]+=h*(dy[i]+.5f*h*ay[i]);dy[i]+=h*ay[i];
        z[i]+=h*(dz[i]+.5f*h*az[i]);dz[i]+=h*az[i];
        lead[i]-=h;
        if(lead[i]<=0)crossings++;
        return dt-h;
    }

    // Same upper edges as the rime on the real boards. Pick an exposed
    // opening, excluding the diagonal brace. Impacts with edges are still
    // settled by the actual scene lattice, just inside the mouth.
    private static final float[] EDGE={1.068115f,1.251095f,1.607309f,2.042639f,2.226381f,2.537385f};
    private static final float[] TILT={-.061163f,.073435f,-.027933f,-.091007f,.04541f,-.038417f};
    private static final float[] DEPTH={.15028f,.19051f,.13005f,.18074f,.15015f,.12009f};
    private float gap(float x){
        int j=(int)(random()*4.999f);
        float a=x+2.38f,diagonal=1.340146f+.424476f*a;
        float t=random();
        for(int i=0;i<5;i++){
            float bottom=EDGE[j]+a*TILT[j]+.022f;
            float top=EDGE[j+1]+a*TILT[j+1]-DEPTH[j+1]-.022f;
            if(diagonal+.021f>bottom&&diagonal-.162f<top){
                if(diagonal-.162f-bottom>top-diagonal-.021f)top=diagonal-.162f;
                else bottom=diagonal+.021f;
            }
            if(top>bottom+.016f)return bottom+(top-bottom)*t;
            j=(j+1)%5;
        }
        return -1;
    }


// Offline only. Reverse the fractional first step of each new flake.
    // Reproject its original position independent of the emitter's bounds.
    // This class is never instantiated by the interactive viewer.
    static final class PassageTrial {
        long entered,held,seen,wrongSide,resting,protectedRest,retired;
        int peak;
        void sample(Blizzard b,Matrix4f v,org.joml.Vector3f eye){
            peak=max(peak,b.live);
            for(int i=0;i<b.live;i++){
                int k=b.type[i];
                if(k==REST){
                    resting++;
                    if(b.map.reserved(cell(b.x[i],b.z[i])))protectedRest++;
                    continue;
                }
                if(k>=3&&k!=FOG||b.age[i]>H+.00001f)continue;
                entered++;
                float x=b.x[i]-H*(b.dx[i]-H*.5f*b.ax[i]);
                float y=b.y[i]-H*(b.dy[i]-H*.5f*b.ay[i]);
                float z=b.z[i]-H*(b.dz[i]-H*.5f*b.az[i]);
                if(b.lead[i]<=0||z>=-8.89f||!Float.isFinite(x+y+z))wrongSide++;
                if(!v.testPoint(x/1.22f,y/1.22f,z/1.22f))continue;
                float t=(eye.z*1.22f+8)/(eye.z*1.22f-z);
                float a=x*t+(1-t)*eye.x*1.22f,h=y*t+(1-t)*eye.y*1.22f;
                if((h<2.5f&&h>.85f&&(a>.6f&&a<2.4f||a> -2.2f&&a< -.7f))
                    ||(a>3.30f&&a<4.4f&&h>0&&h<2.15f))seen++;
            }
        }
        void finish(Blizzard b){
            held+=b.diverted;
            retired+=b.skipped;
        }
        void check(){
            System.out.printf("PASSAGE starts=%d visible=%d shallow=%d restSamples=%d protected=%d peak=%d/%d diverted=%d skipped=%d%n",
                entered,seen,wrongSide,resting,protectedRest,peak,CAP,held,retired);
            if(entered==0||resting==0||seen+wrongSide+protectedRest!=0||peak>CAP)throw new AssertionError("snow entry");
        }
    }

}
