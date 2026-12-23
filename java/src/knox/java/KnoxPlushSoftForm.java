package knox.java;

import java.util.Arrays;
import org.joml.Quaternionf;
import org.joml.Vector3f;
import static java.lang.Math.*;
import static knox.java.KnoxPlushInspection.*;

// 13 Dec, author's inspection study. Signed distance in the toy's own
// space, in mm. Winding counts combine the sewn parts: a hand cannot slip into
// a hidden seam. No per-frame voxelization, readback, or changes to the asset.
final class KnoxPlushSoftForm {
    static final int N=176, NN=N*N;
    static final float H=2.5f, INV=1/H;
    static final float X=87.7131f, Y=87.2741f, Z=87.4317f;
    static float[] phi,shell;
    static final Vector3f mass=new Vector3f();
    static final KnoxPlushSoftForm left=new KnoxPlushSoftForm(-1),right=new KnoxPlushSoftForm(1);
    final int sign;
    // From one mirrored arm frame to local toy space.
    final Vector3f u=new Vector3f(),v=new Vector3f(),w=new Vector3f();
    final Vector3f balance=new Vector3f(),up=new Vector3f();
    KnoxPlushSoftForm(int s){sign=s;}
    final Quaternionf inverse=q();
    void rotate(Quaternionf rot){
        inverse.set(rot).conjugate();
        u.set(sign,0,0).rotate(inverse);
        v.set(0,1,0).rotate(inverse);
        w.set(0,0,1).rotate(inverse);
        balance.set(mass.dot(u),mass.dot(v),mass.dot(w));
        up.set(u.y,v.y,w.y);
    }
    float at(float x,float y,float z,Vector3f grad){
        return at(phi,x,y,z,grad);
    }
    float at(float[] field,float x,float y,float z,Vector3f grad){
        float px=u.x*x+v.x*y+w.x*z;
        float py=u.y*x+v.y*y+w.y*z;
        float pz=u.z*x+v.z*y+w.z*z;
        float d=sample(field,px,py,pz,grad);
        if(grad!=null)grad.set(u.dot(grad),v.dot(grad),w.dot(grad));
        return d;
    }
    static float sample(float x,float y,float z,Vector3f normal){
        return sample(phi,x,y,z,normal);
    }
    static float sample(float[] phi,float x,float y,float z,Vector3f normal){
        float ix=x*INV+X,iy=y*INV+Y,iz=z*INV+Z;
        float a=clamp(ix,0,N-1.001f), b=clamp(iy,0,N-1.001f), c=clamp(iz,0,N-1.001f);
        int i=(int)a,j=(int)b,k=(int)c, p=i+j*N+k*NN;
        float r=a-i,s=b-j,t=c-k;
        float b00=phi[p],b01=phi[p+N],b10=phi[p+NN],b11=phi[p+NN+N];
        float x00=phi[p+1]-b00,x01=phi[p+N+1]-b01,x10=phi[p+NN+1]-b10,x11=phi[p+NN+N+1]-b11;
        float y00=b00+x00*r,y01=b01+x01*r,y10=b10+x10*r,y11=b11+x11*r;
        float near=mix(y00,y01,s),far=mix(y10,y11,s);
        float d=mix(near,far,t);
        if(normal!=null)normal.set(mix(mix(x00,x01,s),mix(x10,x11,s),t),mix(y01-y00,y11-y10,t),far-near).mul(INV);
        if(a!=ix||b!=iy||c!=iz){
            float dx=ix-a,dy=iy-b,dz=iz-c;
            if(normal!=null)normal.set(dx,dy,dz).normalize();
            d+=H*(float)sqrt(dx*dx+dy*dy+dz*dz);
        }
        return d;
    }

    static void bake(float[] data,int[] indices){
        if(phi==null){phi=new float[NN*N];shell=new float[NN*N];}
        float[] xyz=new float[data.length/4];
        for(int i=0,k=0;i<data.length;i+=12,k+=3){
            xyz[k]=(data[i]-localPivot.x)*S*1000*INV+X;
            xyz[k+1]=(data[i+1]-localPivot.y)*S*1000*INV+Y;
            xyz[k+2]=(data[i+2]-localPivot.z)*S*1000*INV+Z;
        }
        byte[] inside=new byte[phi.length];
        Arrays.fill(phi,1e8f);
        // Off-centre grid avoids rays coincident with an axis-aligned stitch.
        rays(indices,xyz,0,1,2,inside,true);
        for(int cell=0;cell<NN;cell++){
            int count=0;
            for(int i=cell;i<phi.length;i+=NN){
                count+=inside[i];
                inside[i]=(byte)(count!=0?1:0);
            }
            check(count==0,"open plush surface");
        }
        // Seed subvoxel distances only at the union boundary, not the interior seams.
        rays(indices,xyz,0,1,2,inside,false);
        rays(indices,xyz,1,2,0,inside,false);
        rays(indices,xyz,2,0,1,inside,false);
        transform(phi);
        double sx=0,sy=0,sz=0,volume=0;
        for(int i=0;i<phi.length;i++){
            boolean in=inside[i]!=0;
            phi[i]=(in?-H:H)*(float)sqrt(phi[i]);
            if(in){volume++;sx+=i%N;sy+=i/N%N;sz+=i/NN;}
        }
        check(volume>0,"empty toy");
        mass.set((float)(sx/volume-X),(float)(sy/volume-Y),(float)(sz/volume-Z)).mul(H);
        // Soften the gradient over a few millimetres of fabric.
        smoothAxis(phi,1);smoothAxis(phi,N);smoothAxis(phi,NN);
        // Roll a 22 mm ball over the toy. A second, closed field keeps the
        // heel of the hand out of tight gaps. Only the original surface may
        // attract a pad or cast a contact shadow.
        float radius=22;
        for(int i=0;i<phi.length;i++)shell[i]=phi[i]>=radius?0:1e8f;
        transform(shell);
        for(int i=0;i<phi.length;i++)
            shell[i]=phi[i]>=radius?phi[i]:min(phi[i],radius+.75f-H*(float)sqrt(shell[i]));
        smoothAxis(shell,1);smoothAxis(shell,N);smoothAxis(shell,NN);
    }
    static void transform(float[] field){
        float[] f=new float[N],cut=new float[N+1];
        int[] site=new int[N];
        for(int i=0;i<NN;i++)distance(field,i*N,1,f,cut,site);
        for(int i=0;i<NN;i++)distance(field,i%N+(i/N)*NN,N,f,cut,site);
        for(int i=0;i<NN;i++)distance(field,i,NN,f,cut,site);
    }
    static void smoothAxis(float[] phi,int step){
        for(int base=0;base<phi.length;base+=step*N)for(int start=base;start<base+step;start++){
            float prev=phi[start];
            for(int j=start+step,end=start+step*(N-1);j<end;j+=step){
                float here=phi[j];
                phi[j]=here*.6f+(prev+phi[j+step])*.2f;
                prev=here;
            }
        }
    }
    private static void rays(int[] indices,float[] a,int u,int v,int w,byte[] mask,boolean winding){
        int si=u==0?1:u==1?N:NN,sj=v==0?1:v==1?N:NN,sk=w==0?1:w==1?N:NN;
        for(int i=0;i<indices.length;i+=3){
            int p=indices[i]*3,q=indices[i+1]*3,r=indices[i+2]*3;
            double x=a[p+u],y=a[p+v],z=a[p+w];
            double ux=a[q+u]-x,uy=a[q+v]-y,uz=a[q+w]-z,vx=a[r+u]-x,vy=a[r+v]-y,vz=a[r+w]-z;
            double det=ux*vy-uy*vx;
            if(abs(det)<1e-10)continue;
            int x0=(int)ceil(min(x,min(a[q+u],a[r+u]))),x1=(int)max(x,max(a[q+u],a[r+u]));
            int y0=(int)ceil(min(y,min(a[q+v],a[r+v]))),y1=(int)max(y,max(a[q+v],a[r+v]));
            for(int yy=y0;yy<=y1;yy++)for(int xx=x0;xx<=x1;xx++){
                double s=((xx-x)*vy-(yy-y)*vx)/det,t=(ux*(yy-y)-uy*(xx-x))/det;
                if(s<0||t<0||s+t>1)continue;
                double hit=z+uz*s+vz*t;
                int k=(int)ceil(hit),h=xx*si+yy*sj+k*sk;
                if(winding){mask[h]+=det>0?-1:1;continue;}
                if(mask[h]==mask[h-sk])continue;
                float b=(float)(k-hit);
                phi[h]=min(phi[h],b*b);phi[h-sk]=min(phi[h-sk],(1-b)*(1-b));
            }
        }
    }
    // Lower envelope of squared 1-D distances, separable over the three axes.
    static void distance(float[] phi,int start,int step,float[] f,float[] cut,int[] site){
        int last=-1;
        for(int i=0,j=start;i<N;i++,j+=step){
            float x=phi[j];
            if(x>=1e8f)continue;
            float bound=-1e8f;
            while(last>=0){
                int s=site[last];
                bound=(x-f[s])/(2*(i-s))+(s+i)*.5f;
                if(bound>cut[last])break;
                last--;
            }
            f[i]=x;site[++last]=i;cut[last]=last==0?-1e8f:bound;
        }
        if(last<0)return;
        for(int i=0,j=start,k=0;i<N;i++,j+=step){
            while(k<last&&cut[k+1]<i)k++;
            int s=site[k];phi[j]=f[s]+(i-s)*(i-s);
        }
    }
}
