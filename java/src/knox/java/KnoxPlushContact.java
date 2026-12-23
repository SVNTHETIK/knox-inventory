package knox.java;

import static knox.java.KnoxPlushInspection.*;
import static java.lang.Math.*;
import org.joml.Vector3f;
import java.util.Arrays;

// Last millimetres of contact, after skinning the actual arm. The fabric is soft:
// distribute pressure over the hand instead of snapping the wrist at a stitch.
final class KnoxPlushContact {
    final Vector3f normal=new Vector3f(),push=new Vector3f(),best=new Vector3f(),delta=new Vector3f();
    float closest,mass,thumb,pad,fingers;
    final Vector3f outer=new Vector3f();
    final KnoxPlushSoftForm form;
    KnoxPlushContact(KnoxPlushSoftForm f){form=f;}

    // A wide triangle can cut through a foot even if all three corners clear
    // it. Test long edges and broad faces as well, on the final skinned mesh.
    static final class Surface {
        final KnoxPlushHands mesh;
        final int[] probes,join;
        final float[] offset;
        Surface(KnoxPlushHands m){
            mesh=m;
            float[] a=m.bind;
            int n=a.length/11;
            join=new int[n];offset=new float[4*n];
            int[] out=new int[(n+m.faces.length*2)*3];
            int at=0;
            for(int i=0;i<n;i++){
                join[i]=i;
                for(int j=0;j<i;j++){
                    if(a[11*i]==a[11*j]&&a[11*i+1]==a[11*j+1]&&a[11*i+2]==a[11*j+2]){
                        join[i]=j;break;
                    }
                }
                if(join[i]==i&&m.shaft[i*6]>-140){
                    out[at++]=12*i;out[at++]=-1;out[at++]=-1;
                }
            }
            boolean[] used=new boolean[n*n];
            for(int j=0;j<m.faces.length;j+=3){
                int first=join[m.faces[j]];
                if(m.shaft[first*6]<-135)continue;
                int large=0;
                for(int k=0;k<3;k++){
                    int i=join[m.faces[j+k]],l=join[m.faces[j+(k+1)%3]];
                    float u=a[i*11]-a[l*11],v=a[i*11+1]-a[l*11+1],w=a[i*11+2]-a[l*11+2];
                    float scale=KnoxPlushHands.UNIT*(m.skin?KnoxPlushHands.HAND:1);
                    float d2=(u*u+v*v+w*w)*scale*scale;
                    if(d2>15*15)large++;
                    if(d2<12*12||used[i*n+l])continue;
                    used[i*n+l]=used[l*n+i]=true;
                    out[at++]=12*i;out[at++]=12*l;out[at++]=-1;
                }
                if(large>=2){
                    out[at++]=12*first;out[at++]=12*join[m.faces[j+1]];out[at++]=12*join[m.faces[j+2]];
                }
            }
            probes=Arrays.copyOf(out,at);
        }
        void correct(int index,float depth,Vector3f normal){
            if(index<0)return;
            int i=index/3;
            if(offset[i+3]>=depth)return;
            float amount=min(depth,mesh.skin?4.8f:9)/max(.72f,normal.length());
            offset[i]=amount*normal.x;offset[i+1]=amount*normal.y;offset[i+2]=amount*normal.z;
            offset[i+3]=depth;
        }
    }

    Surface palm,sleeve;
    void points(Surface surface,float limit,boolean local){
        KnoxPlushHands m=surface.mesh;
        float[] a=m.stream;
        int[] probes=surface.probes;
        if(local)Arrays.fill(surface.offset,0);
        for(int p=0;p<probes.length;p+=3){
            int i=probes[p],j=probes[p+1],k=probes[p+2];
            float x=a[i],y=a[i+1],z=a[i+2];
            if(j>=0){
                x+=a[j];y+=a[j+1];z+=a[j+2];
                if(k>=0){x+=a[k];y+=a[k+1];z+=a[k+2];}
                float u=k<0?.5f:1f/3;
                x*=u;y*=u;z*=u;
            }
            float d=form.at(x*m.sign+delta.x,y+delta.y,z+delta.z,normal);
            if(m.skin&&d<closest){closest=d;best.set(normal);}
            if(d>=limit)continue;
            // The distance gradient can vanish on the centre plane of a
            // thin ear or paw. Fall back to the rolling-ball normal there.
            if(d<-3&&normal.lengthSquared()<.36f){
                form.at(KnoxPlushSoftForm.shell,x*m.sign+delta.x,y+delta.y,z+delta.z,outer);
                if(outer.lengthSquared()>.25f)normal.set(outer).normalize();
            }
            float penetration=limit-d;
            if(local){
                surface.correct(i,penetration,normal);
                surface.correct(j,penetration,normal);
                surface.correct(k,penetration,normal);
            }else{
                float w=penetration*penetration;
                push.fma(penetration*w,normal);mass+=w;
            }
        }
    }
    void press(KnoxPlushHands hand,KnoxPlushHands coat,Vector3f wrist,float release){
        press(hand,coat,wrist,release,0);
    }
    void press(KnoxPlushHands hand,KnoxPlushHands coat,Vector3f wrist,float release,float compliance){
        if(palm==null){palm=new Surface(hand);sleeve=new Surface(coat);}
        float clear=smooth(.04f,.78f,release);
        delta.zero();
        for(int j=0;j<7;j++){
            push.zero();mass=0;closest=300;
            points(palm,-2.8f-2.1f*compliance+clear*6,false);
            // The loose cuff may yield a few millimetres. It cannot support
            // the toy in place of a hand or prise the fingers off it.
            points(sleeve,release<.07f&&closest>-2?-5.5f:.25f-3.8f*compliance,false);
            if(mass>.001f){
                push.mul(.88f/mass);
            }else if(j<2&&release<.07f&&pinch==1&&closest>-.8f){
                push.set(best).mul(-min(closest+1.1f,9f)*(1-smooth(.015f,.07f,release)));
            }else break;
            if(push.lengthSquared()<.0225f)break;
            delta.add(push);
            float maxShift=21+6*clear;
            if(delta.lengthSquared()>maxShift*maxShift){delta.normalize(maxShift);break;}
        }
        // At full load the cloth of the rolled cuff can stop first. Check
        // the actual palm after the last push and seat it. The last few mm
        // are taken up locally by the loose sleeve in finish().
        if(pinch==1&&release<.06f&&(closest>-.55f||mass>.001f)){
            closest=300;
            points(palm,-Float.MAX_VALUE,false);
            if(closest>-.55f&&best.lengthSquared()>.18f){
                float seat=min(closest+.55f,4.5f)*(1-smooth(.015f,.06f,release));
                delta.fma(-seat,best.normalize());
            }
        }
        wrist.add(delta);
        thumb=pad=fingers=1000;
        finish(palm,-1.45f+2*clear);finish(sleeve,.2f);
    }

    void finish(Surface surface,float target){
        KnoxPlushHands m=surface.mesh;
        float[] a=m.stream,c=surface.offset;
        points(surface,target,true);
        for(int i=0;i<a.length;i+=12){
            int k=surface.join[i/12]*4;
            float x=m.sign*a[i]+delta.x+c[k],y=a[i+1]+delta.y+c[k+1],z=a[i+2]+delta.z+c[k+2];
            float d=form.at(x,y,z,null);
            if(m.skin){
                int j=i/12*11;
                if(m.bind[j+9]>.6f)thumb=min(thumb,d);
                else if(m.bind[j+10]>.6f)fingers=min(fingers,d);
                else if(m.bind[j+8]>.65f)pad=min(pad,d);
            }
            if(d<26){
                float contact=1-smooth(0,26,d);
                float shade=1-contact*(m.skin?.53f:.39f);
                a[i+8]*=shade;a[i+9]*=shade;a[i+10]*=shade;
            }
            a[i]=x*m.sign;a[i+1]=y;a[i+2]=z;
        }
    }

    // Local contact occlusion only. Evaluate in toy space once per unique cloth
    // vertex so the shadow follows the thumb, even on the opposite side of a seam.
    static final int GRID=22, STRIDE=GRID*GRID;
    static final float UNIT=1f/26;
    static final int[] head=new int[GRID*STRIDE];
    static final float[] samples=new float[18000*3];
    static final int[] next=new int[samples.length/3];
    static int count;
    static int cell(float x,float y,float z){
        return (int)(11+x*UNIT)+GRID*(int)(11+y*UNIT)+STRIDE*(int)(11+z*UNIT);
    }
    static void add(KnoxPlushSoftForm f,float x,float y,float z){
        float xx=f.u.x*x+f.v.x*y+f.w.x*z;
        float yy=f.u.y*x+f.v.y*y+f.w.y*z;
        float zz=f.u.z*x+f.v.z*y+f.w.z*z;
        if(abs(xx)>188||abs(yy)>220||abs(zz)>210||KnoxPlushSoftForm.sample(xx,yy,zz,null)>30)return;
        int k=cell(xx,yy,zz);
        next[count]=head[k];head[k]=count;
        samples[3*count]=xx;samples[3*count+1]=yy;samples[3*count+2]=zz;
        count++;
    }
    static void occlusion(){
        if(pinch<.75f)return;
        Arrays.fill(head,-1);count=0;
        for(KnoxPlushHands hand:KnoxPlushHands.meshes){
            float[] a=hand.stream;
            KnoxPlushSoftForm form=hand.sign<0?KnoxPlushSoftForm.left:KnoxPlushSoftForm.right;
            for(int i=0;i<a.length;i+=12)add(form,hand.sign*a[i],a[i+1],a[i+2]);
            for(int i=0;i<hand.faces.length;i+=3){
                int j=hand.faces[i]*12,k=hand.faces[i+1]*12,l=hand.faces[i+2]*12;
                add(form,hand.sign*(a[j]+a[k]+a[l])/3,(a[j+1]+a[k+1]+a[l+1])/3,(a[j+2]+a[k+2]+a[l+2])/3);
            }
        }
        if(count==0)return;
        float scale=S*1000;
        for(int i=0;i<posed.length;){
            float x=(posed[i]-localPivot.x)*scale,y=(posed[i+1]-localPivot.y)*scale,z=(posed[i+2]-localPivot.z)*scale;
            int k=cell(x,y,z);
            float near=26*26;
            for(int a=-STRIDE;a<=STRIDE;a+=STRIDE)for(int b=-GRID;b<=GRID;b+=GRID)for(int c=-1;c<=1;c++)
                for(int p=head[k+a+b+c];p!=-1;p=next[p]){
                    int j=p*3;
                    float dx=samples[j]-x,dy=samples[j+1]-y,dz=samples[j+2]-z;
                    near=min(near,dx*dx+dy*dy+dz*dz);
                }
            float shade=1-.55f*(1-smooth(0,26,(float)sqrt(near)));
            int first=i;
            do{
                posed[i+8]*=shade;posed[i+9]*=shade;posed[i+10]*=shade;
                i+=12;
            }while(i<posed.length&&posed[first]==posed[i]&&posed[first+1]==posed[i+1]&&posed[first+2]==posed[i+2]);
        }
    }
}
