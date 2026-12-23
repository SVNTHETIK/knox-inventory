package knox.java;

import java.util.Arrays;
import org.joml.Vector3f;
import static java.lang.Math.*;
import static knox.java.KnoxPlushInspection.*;
import static knox.java.KnoxPlushHandRig.*;

// Fit the actual narrator's hand to the fabric. The four pressure zones are
// independent; keeping the nearest vertex close alone can leave a floating thumb.
final class KnoxPlushGripFit {
    static final int HEEL=0,PALM=1,FINGERS=2,THUMB=3,ZONES=4;
    static final float[] REG={.079f,.069f,.058f,.17f,.17f,.14f,.095f,.088f,.10f};
    static final float[] LO={28,-192,-94,rad(-9)*70,rad(-2)*72,rad(-36)*78,rad(12)*50,rad(10)*48,rad(1)*50};
    static final float[] HI={188,82,150,rad(85)*70,rad(57)*72,rad(24)*78,rad(73)*50,rad(69)*48,rad(67)*50};
    static final float[] FORCE={.51f,.91f,1.22f,1.54f};
    static final int N=DOF;
    static final class Pad {
        float x,y,z,thumb,fingers,dist,shaftX,shaftY,shaftZ,arm;
        int zone;
        final float[] g=new float[N];
        final float[] web=new float[12];
        Pad(KnoxPlushHands mesh,int a,int b,int c){
            float[] m=mesh.bind;
            for(int j=0;j<12;j++)web[j]=(mesh.web[a/11*12+j]+mesh.web[b/11*12+j]+mesh.web[c/11*12+j])/3;
            arm=1-(m[a+8]+m[b+8]+m[c+8])/3;
            int x0=a/11*6,x1=b/11*6,x2=c/11*6;
            shaftX=(mesh.shaft[x0]+mesh.shaft[x1]+mesh.shaft[x2])/3;
            shaftY=(mesh.shaft[x0+1]+mesh.shaft[x1+1]+mesh.shaft[x2+1])/3;
            shaftZ=(mesh.shaft[x0+2]+mesh.shaft[x1+2]+mesh.shaft[x2+2])/3;
            float scale=KnoxPlushHands.UNIT*KnoxPlushHands.HAND/3;
            float xx=(m[a]+m[b]+m[c])*scale, yy=(m[a+1]+m[b+1]+m[c+1])*scale;
            x=CO*xx-SI*yy;y=SI*xx+CO*yy;z=(m[a+2]+m[b+2]+m[c+2])*scale;
            thumb=(m[a+9]+m[b+9]+m[c+9])/3;fingers=(m[a+10]+m[b+10]+m[c+10])/3;
            zone=thumb>.6f&&x>76&&y<0?THUMB:fingers>.56f&&x>124&&y<-8?FINGERS:
                y<-8&&abs(z)<33&&thumb<.25f&&x>20&&x<116?(x<58?HEEL:PALM):-1;
        }
    }

    final KnoxPlushHandRig rig=new KnoxPlushHandRig();
    final KnoxPlushSoftForm form;
    final Pad[] pads;
    final Vector3f pos=new Vector3f(),normal=new Vector3f(),armPoint=new Vector3f();
    final KnoxPlushHandRig.Point t=new KnoxPlushHandRig.Point();
    final float[] region=new float[ZONES],strength=new float[ZONES];
    final float[][] avg=new float[ZONES][N];
    final float[] pose=new float[N],seed=new float[N],before=new float[N],gradient=new float[N];
    final float[] matrix=new float[N*N],step=new float[N];
    float deepest,inner,plant,stretch,replan,pressure;
    final float[] cuff;
    KnoxPlushGripFit(KnoxPlushHands m,KnoxPlushHands sleeve){
        float[] rim=new float[sleeve.shaft.length/2];
        int end=0;
        for(int i=0;i<sleeve.shaft.length;i+=6)if(sleeve.shaft[i]>-103){
            System.arraycopy(sleeve.shaft,i,rim,end,3);
            end+=3;
        }
        cuff=Arrays.copyOf(rim,end);
        form=m.sign<0?KnoxPlushSoftForm.left:KnoxPlushSoftForm.right;
        float[] p=m.bind;
        Pad[] list=new Pad[p.length/11+m.faces.length/3];
        int n=0;
        for(int i=0;i<p.length;i+=11)if(m.shaft[i/11*6]>-45)list[n++]=new Pad(m,i,i,i);
        Vector3f a=new Vector3f(),b=new Vector3f(),c=new Vector3f();
        for(int j=0;j<m.faces.length;j+=3){
            int i=m.faces[j]*11,k=m.faces[j+1]*11,l=m.faces[j+2]*11;
            if(p[i+8]+p[k+8]+p[l+8]<2)continue;
            a.set(p[i],p[i+1],p[i+2]);b.set(p[k],p[k+1],p[k+2]);c.set(p[l],p[l+1],p[l+2]);
            if(b.sub(a).cross(c.sub(a)).length()*KnoxPlushHands.UNIT*KnoxPlushHands.HAND*KnoxPlushHands.UNIT*KnoxPlushHands.HAND>85)
                list[n++]=new Pad(m,i,k,l);
        }
        pads=Arrays.copyOf(list,n);
    }
    void jacobian(float[] g,Vector3f grad){
        g[0]=grad.x;g[1]=grad.y;g[2]=grad.z;
        float dx=pos.x-pose[0],dy=pos.y-pose[1],dz=pos.z-pose[2];
        float a=dy*grad.z-dz*grad.y,b=dz*grad.x-dx*grad.z,c=dx*grad.y-dy*grad.x;
        g[ROLL]=-c/SCALE[ROLL];g[BANK]=(rig.cr*a-rig.sr*b)/SCALE[BANK];
        g[TILT]=(a*rig.c.x+b*rig.c.y+c*rig.c.z)/SCALE[TILT];
        float x=grad.dot(rig.f),y=grad.dot(rig.b),z=grad.dot(rig.c);
        g[GRIP]=(t.dX*x+t.dY*y+t.dZ*z)/SCALE[GRIP];
        g[SPREAD]=(t.sX*x+t.sZ*z)/SCALE[SPREAD];
        g[CURL]=(t.cX*x+t.cY*y)/SCALE[CURL];
    }
    void row(float[] g,float error,float weight){
        for(int i=0;i<N;i++){
            float v=weight*g[i];
            step[i]+=v*error;
            for(int j=0;j<=i;j++)matrix[i*N+j]+=v*g[j];
        }
    }
    // A palm cannot go *through* the striped tail to reach a recessed patch
    // of belly. Use the outer support of the same approach as a one-sided stop.
    // The soft limits follow the plush continuously, without switching zones.
    void envelope(){
        float r=seed[ROLL]/SCALE[ROLL],x=pose[0]-seed[0],y=pose[1]-seed[1];
        float c=(float)cos(r),s=(float)sin(r);
        float normal=c*x-s*y,tangent=s*x+c*y,z=pose[2]-seed[2];
        Arrays.fill(gradient,0);
        if(normal<-5){
            gradient[0]=c;gradient[1]=-s;
            row(gradient,-5-normal,3f);
        }
        if(abs(tangent)>31){
            gradient[0]=s;gradient[1]=c;
            row(gradient,clamp(tangent,-31,31)-tangent,1.35f);
        }
        if(abs(z)>38){matrix[2*N+2]+=1.4f;step[2]+=1.4f*(clamp(z,-38,38)-z);}
        float lean=pose[ROLL]-seed[ROLL];
        if(abs(lean)>25){matrix[ROLL*N+ROLL]+=1.6f;step[ROLL]+=1.6f*(clamp(lean,-25,25)-lean);}
    }
    void brace(){
        // Attach the sleeve to the pose at the wrist, not to the sliding contact.
        // Keep both forearms outside the opposing grip and in front of the elbows.
        rig.elbow(form.sign);
        pos.set(rig.origin);
        t.dX=t.dY=t.dZ=t.sX=t.sZ=t.cX=t.cY=0;
        if(pos.x<63){jacobian(gradient,normal.set(1,0,0));row(gradient,63-pos.x,2.4f);}
        if(pos.z<50){jacobian(gradient,normal.set(0,0,1));row(gradient,50-pos.z,1.4f);}
        if(pos.y>8){jacobian(gradient,normal.set(0,1,0));row(gradient,8-pos.y,.9f);}
        float floor=-91-smooth(0,.35f,lift)*155;
        if(lift<.6f){
            float table=(home.y-center.y)*1000+74f;
            floor=max(floor,mix(table,-246,smooth(.34f,.60f,lift)));
        }
        if(pos.y<floor){jacobian(gradient,normal.set(0,1,0));row(gradient,floor-pos.y,5);}
        if(rig.f.x>.28f){
            Arrays.fill(gradient,0);
            gradient[ROLL]=rig.f.y;
            gradient[BANK]=-rig.sr*rig.f.z*70/SCALE[BANK];
            gradient[TILT]=rig.b.x*70/SCALE[TILT];
            row(gradient,(.28f-rig.f.x)*70,3.8f);
        }
        cuff(3.6f);
    }
    void cuff(float margin){
        // Keep the cuff in the loaded fit too. Otherwise the fingers can
        // lose contact as the sleeve is pushed off a passing foot or tail.
        t.dX=t.dY=t.dZ=t.sX=t.sZ=t.cX=t.cY=0;
        for(int i=0;i<cuff.length;i+=3){
            pos.set(rig.origin).fma(cuff[i],rig.fore).fma(cuff[i+1],rig.back).fma(cuff[i+2],rig.pinky);
            float d=form.at(pos.x,pos.y,pos.z,normal);
            if(d<margin){
                pos.set(rig.origin);
                jacobian(gradient,normal);
                row(gradient,margin-d,2.4f);
            }
        }
    }
    final float[] carried=new float[N],last=new float[N],velocity=new float[N],plan=new float[N];
    final Vector3f anchor=new Vector3f();
    float recentRate;
    void follow(float dt,float rate,float free,float fine){
        // A newly accessible patch can be several centimetres away. Move
        // through a continuous wrist arc even when the candidate patch changes.
        // Couple orientation and translation: the wrist is below the knuckles.
        rig.set(last);anchor.set(rig.origin);
        // While lowering, let the wrist follow a turning paw before
        // committing the palm to the side. Leave mouse response alone.
        float righting=KnoxPlushFraming.righting();
        float k=1-(float)exp(-dt*mix(24+5*rate-7*fine,20+1.4f*rate,righting));
        float a=1;
        for(int i=0;i<N;i++){
            float v=mix(velocity[i],(pose[i]-last[i])/dt,k);
            float limit=i<3?780+rate*54:i<6?395+rate*46:440+rate*25;
            velocity[i]=clamp(v,-limit,limit);
            pose[i]=clamp(last[i]+velocity[i]*dt,LO[i],HI[i]);
        }
        rig.set(pose);
        float step=rig.origin.distance(anchor);
        float maxStep=mix(mix(570+rate*95+free*120,66+rate*138,fine),405+100*rate,righting)*dt;
        if(step>maxStep*.75f){
            float extra=(step/maxStep-.75f)*4;
            a=maxStep*(.75f+.25f*extra/(1+extra))/step;
            for(int i=0;i<N;i++)pose[i]=mix(last[i],pose[i],a);
        }
        for(int i=0;i<N;i++)velocity[i]=(pose[i]-last[i])/dt;
        rig.set(pose);
    }
    void track(float dt,Vector3f spin,float free,float load){
        pressure=load;
        if(dt<=0){
            Arrays.fill(velocity,0);replan=recentRate=0;
            System.arraycopy(seed,0,before,0,N);
            outside(24,0);
            return;
        }
        // Transport the support with the turning fabric before the fingers
        // close. Relax the other hand towards a fresh patch while it is free.
        System.arraycopy(pose,0,last,0,N);
        System.arraycopy(pose,0,carried,0,N);
        float x=spin.x,y=spin.y*form.sign,z=spin.z*form.sign;
        float w=clamp(1-free*.96f,0,1)*smooth(.46f,.93f,lift);
        float dx=pose[0]-seed[0],dy=pose[1]-seed[1],dz=pose[2]-seed[2];
        float outward=seed[ROLL]/SCALE[ROLL];
        float strain=max(-dx*(float)cos(outward)+dy*(float)sin(outward),
            .4f*(float)sqrt(dx*dx+dy*dy+dz*dz));
        float rate=min(spin.length()/dt,7);
        // A small inspection arc should roll across the palm, not send it to
        // a different grip. Ease into this hold only after a fast drag settles.
        recentRate=max(rate,recentRate*(float)exp(-8*dt));
        float fine=held&&lift==1&&KnoxPlushGrasp.moving==0?1-smooth(.34f,1.12f,recentRate):0;
        // Keep the planted hand on its patch instead of selecting a different
        // local minimum every time a foot crosses the silhouette. Re-plan from
        // the outside only when opening, at speed, or at the end of its reach.
        rig.set(last);
        float far=max(region[THUMB],max(region[FINGERS],region[PALM]));
        // If a planted grip is reduced to a fingertip, relax its patch lock.
        // Recover gradually once the hand finds a broad support again.
        float need=max(smooth(6,15,far),1-smooth(53,61,rig.origin.x));
        replan=mix(replan,need,1-(float)exp(-dt*(need>replan?24:5)));
        float comfort=min(smooth(51,62,rig.origin.x),smooth(4,13,inner))*(1-replan);
        float planted=comfort*(1-smooth(.05f,.75f,load))*smooth(.74f,.99f,lift)*(1-smooth(.015f,.58f,free))
            *(1-smooth(2.35f,4.65f,rate))*(1-smooth(21+10*fine,37+9*fine,strain));
        plant=planted;stretch=strain;
        float hold=1-.94f*max(smooth(6,23,strain),replan);
        float k=w*(.78f-.28f*load)*hold;
        carried[0]+=k*(y*pose[2]-z*pose[1]);
        carried[1]+=k*(z*pose[0]-x*pose[2]);
        carried[2]+=k*(x*pose[1]-y*pose[0]);
        float r=pose[ROLL]/SCALE[ROLL],s=pose[BANK]/SCALE[BANK];
        float cr=(float)cos(r),sr=(float)sin(r),da=-(sr*x+cr*y)/(float)cos(s);
        carried[ROLL]+=k*.65f*(-z-(float)sin(s)*da)*SCALE[ROLL];
        carried[BANK]+=k*.53f*(cr*x-sr*y)*SCALE[BANK];
        carried[TILT]+=k*.48f*da*SCALE[TILT];
        for(int j=0;j<N;j++)before[j]=carried[j];
        float memory=clamp(.24f/(60*dt),.09f,.76f)*(1-.78f*free-.45f*load)*(1+2*fine);
        if(planted<1){
            outside(17,memory*mix(hold,1,KnoxPlushFraming.righting()));
            if(planted>0)System.arraycopy(pose,0,plan,0,N);
        }
        if(planted>0){
            System.arraycopy(carried,0,pose,0,N);
            fit(7,1.8f*memory,true);
            if(planted<1)for(int j=0;j<N;j++)pose[j]=mix(plan[j],pose[j],planted);
        }
        float blend=1-(float)exp(-dt*(21+14*free+35*(1-hold)));
        float stick=w>.01f?.72f:0;
        for(int j=0;j<N;j++){
            float from=mix(last[j],carried[j],stick);
            float limit=dt*(j<3?930:540);
            pose[j]=last[j]+clamp(mix(from,pose[j],blend)-last[j],-limit,limit);
            pose[j]=clamp(pose[j],LO[j],HI[j]);
        }
        rig.set(pose);
        fit(3,(1.3f+2*fine)/(dt*60+.28f),true);
        // Pressure on the supporting hand also passes through the wrist's
        // damping, before the final fabric contact is resolved on the skin.
        if(pressure>.01f)fit(4,2.4f/(dt*60*pressure),true,true);
        follow(dt,rate,free,fine);
    }
    final float[] alternate=new float[N],savedRegions=new float[ZONES];
    float residual(){
        return .25f*max(0,region[HEEL])+max(0,region[PALM])+max(0,region[THUMB])+
            max(0,region[FINGERS])+2.4f*max(0,-deepest-3);
    }
    void outside(int times,float memory){
        fit(times,memory,false,false,0);
        // Where a paw meets the belly the first approach may leave only
        // a fingertip in contact. Try the two sides of the same patch before
        // choosing a target. Preserve the current hold on a near tie.
        float best=residual();
        if(best<7.5f)return;
        float reach=inner,low=deepest;
        System.arraycopy(pose,0,alternate,0,N);
        System.arraycopy(region,0,savedRegions,0,ZONES);
        for(int i=1;i>=-1;i-=2){
            fit(times,memory,false,false,i);
            float score=residual();
            if(score+.7f>=best)continue;
            if(score<4)return;
            best=score;reach=inner;low=deepest;
            System.arraycopy(pose,0,alternate,0,N);
            System.arraycopy(region,0,savedRegions,0,ZONES);
        }
        inner=reach;deepest=low;
        System.arraycopy(alternate,0,pose,0,N);
        System.arraycopy(savedRegions,0,region,0,ZONES);
        rig.set(pose);
    }
    void fit(int times,float memory,boolean refine){fit(times,memory,refine,false);}
    void fit(int times,float memory,boolean refine,boolean touch){fit(times,memory,refine,touch,0);}
    void fit(int times,float memory,boolean refine,boolean touch,int alternate){
        if(refine)System.arraycopy(pose,0,before,0,N);
        else{
            System.arraycopy(seed,0,pose,0,N);
            float angle=seed[ROLL]/SCALE[ROLL];
            float co=(float)cos(angle),si=(float)sin(angle);
            pose[0]+=56*co+alternate*27*si;
            pose[1]+=-56*si+alternate*27*co;
            pose[2]+=alternate*26;
            pose[ROLL]-=alternate*19;
            pose[BANK]-=alternate*10;
            pose[TILT]-=alternate*7;
            pose[CURL]+=alternate*10;
        }
        for(int iter=0;iter<times;iter++){
            rig.set(pose);
            Arrays.fill(matrix,0);Arrays.fill(region,200);Arrays.fill(strength,0);
            for(float[] g:avg)Arrays.fill(g,0);
            for(int i=0;i<N;i++){
                float prior=touch?0:REG[i];
                matrix[i*N+i]=prior+.16f+memory;
                step[i]=prior*(seed[i]-pose[i])+memory*(before[i]-pose[i]);
            }
            if(touch){rig.elbow(form.sign);cuff(-.5f);}
            else{envelope();brace();}
            deepest=inner=100;
            for(Pad pad:pads){
                rig.bend(t,pad.x,pad.y,pad.z,pad.thumb,pad.fingers,false,pad.web,0);
                rig.point(t,pos);
                if(pad.arm>.001f){
                    armPoint.set(rig.origin).fma(pad.shaftX,rig.fore).fma(pad.shaftY,rig.back).fma(pad.shaftZ,rig.pinky);
                    pos.lerp(armPoint,pad.arm);
                }
                inner=min(pos.x,inner);
                if(pos.x<13){
                    jacobian(gradient,normal.set(1,0,0));
                    row(gradient,13-pos.x,3.8f);
                }
                float d=form.at(pos.x,pos.y,pos.z,normal);
                pad.dist=d;deepest=min(deepest,d);
                if(pad.zone>=0)region[pad.zone]=min(region[pad.zone],d);
                if(d<9){
                    float barrier=pad.x<92?-4.2f:-6.6f;
                    float h=form.at(KnoxPlushSoftForm.shell,pos.x,pos.y,pos.z,armPoint);
                    if(h<barrier&&h<d-.45f){
                        jacobian(gradient,armPoint);
                        row(gradient,barrier-h,.84f);
                    }
                }
                if(pad.zone<0&&d>=-2.8f)continue;
                jacobian(pad.g,normal);
                if(d<-2.8f)row(pad.g,-2.8f-d,1.4f);
            }
            for(Pad pad:pads){
                int z=pad.zone;
                if(z<0||pad.dist>=region[z]+8)continue;
                float k=1-(pad.dist-region[z])*.125f;
                k=k*k;
                strength[z]+=k;
                for(int j=0;j<N;j++)avg[z][j]+=k*pad.g[j];
            }
            for(int z=0;z<ZONES;z++){
                if(strength[z]==0)continue;
                for(int j=0;j<N;j++)avg[z][j]/=strength[z];
                float d=region[z];
                // Seat the heel and centre before opening the other hand.
                // A fingertip catching the end of the tail cannot bear the load.
                float force=FORCE[z]*(1+pressure*(z==PALM?.8f:z==HEEL?.4f:.22f));
                if(touch)row(avg[z],clamp(-1.35f-d,-12,4),z==HEEL?.55f:z==PALM?5.2f:z==THUMB?4.7f:2.8f);
                else row(avg[z],clamp(-1.35f-d,-24,24),force);
            }
            solve();
            float speed=1;
            for(int j=0;j<N;j++)speed=max(speed,abs(step[j])/(j<3?12:9));
            float alpha=.69f/speed;
            for(int j=0;j<N;j++)pose[j]=clamp(pose[j]+step[j]*alpha,LO[j],HI[j]);
        }
        rig.set(pose);
    }
    // Cholesky factorisation of the damped 9 x 9 normal equations.
    void solve(){
        for(int i=0;i<N;i++){
            for(int j=0;j<=i;j++){
                float s=matrix[i*N+j];
                for(int k=0;k<j;k++)s-=matrix[i*N+k]*matrix[j*N+k];
                matrix[i*N+j]=i==j?(float)sqrt(max(1e-6f,s)):s/matrix[j*N+j];
            }
            for(int j=0;j<i;j++)step[i]-=step[j]*matrix[i*N+j];
            step[i]/=matrix[i*N+i];
        }
        for(int i=N-1;i>=0;i--){
            for(int j=i+1;j<N;j++)step[i]-=step[j]*matrix[j*N+i];
            step[i]/=matrix[i*N+i];
        }
    }
}
