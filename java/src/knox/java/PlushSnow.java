package knox.java;

import static java.lang.Math.*;
import java.util.Arrays;
import java.util.Random;
import org.joml.Vector3f;
import org.joml.Quaternionf;
import java.nio.FloatBuffer;
import org.lwjgl.BufferUtils;

// 20 Dec, author. Loose grains caught in the nap of the 06.8 raccoon.
// Each centre follows its triangle even when the toy is squeezed.
final class PlushSnow {
    static final int CAP=540, SIDES=5, STRIDE=12, GROUP=SIDES*3;
    final KnoxBarFrame.Part shell=new KnoxBarFrame.Part();
    private final Random random;
    private final Vector3f[] sites=new Vector3f[4000];
    private final int[] order=new int[sites.length],draw=new int[CAP*GROUP];
    private int count,visible,nearby;
    private final int[] triangle=new int[sites.length*3];
    private final float[] bary=new float[sites.length*3],scale=new float[CAP];
    private final float[] rest;
    private final FloatBuffer stream=BufferUtils.createFloatBuffer(CAP*(SIDES+1)*STRIDE);
    private final Vector3f a=new Vector3f(),b=new Vector3f(),c=new Vector3f(),anchor=new Vector3f(),tmp=new Vector3f();
    private final Quaternionf turn=new Quaternionf();
    private boolean held;
    // Author, 21 Dec. The settled prefix already sits in the VBO. Growth
    // and melt change its tail. A hand pose or a return moves every anchor.
    private int changed=CAP;
    float frost;

    PlushSnow(KnoxBarFrame.Part toy){
        this(toy,new Random());
    }

    PlushSnow(KnoxBarFrame.Part toy,Random rng){
        random=rng;
        shell.moves=98;
        shell.base.set(toy.base);
        shell.texture="plushSnow";
        shell.hidden=true;
        if(toy.indexCount!=5520*3)throw new IllegalStateException("Unexpected raccoon topology");
        Vector3f[] v={new Vector3f(),new Vector3f(),new Vector3f()};
        for(int i=0;i<toy.indexCount;i+=3){
            int face=i/3;
            // Keep the muzzle, eyes, toes, and ear stitches clean.
            if(!(face<520||face>=1222&&face<1550||face>=2144&&face<3120||face>=3552&&face<4020))continue;
            for(int j=0;j<3;j++){
                int k=toy.indices[i+j]*STRIDE;
                v[j].set(toy.data[k],toy.data[k+1],toy.data[k+2]);
            }
            Vector3f normal=new Vector3f(v[1]).sub(v[0]).cross(new Vector3f(v[2]).sub(v[0]));
            float area=normal.length()*.5f;
            boolean body=face>=2144&&face<2560;
            if(area<=0||normal.normalize().y<(body?-.46f:.24f))continue;
            float projected=area*(body?.21f+.24f*max(0,normal.y):normal.y);
            int samples=(int)(projected*56000+random.nextFloat());
            for(int j=0;j<samples;j++){
                float s=(float)sqrt(random.nextFloat()),t=s*random.nextFloat();
                Vector3f p=new Vector3f(v[0]).mul(1-s).fma(s-t,v[1]).fma(t,v[2]);
                if(face<520&&(p.y<.264f||p.z>.051f))continue;
                if(!free(p))continue;
                int k=count*3;
                for(int h=0;h<3;h++)triangle[k+h]=toy.indices[i+h]*STRIDE;
                bary[k]=1-s;bary[k+1]=s-t;bary[k+2]=t;
                crystal(p,normal);
            }
        }
        if(count<CAP)throw new IllegalStateException("Missing plush surfaces");
        shell.finish=new byte[shell.size/STRIDE];
        Arrays.fill(shell.finish,(byte)10);
        rest=shell.data;
        for(int i=0;i<CAP;i++)for(int j=0;j<SIDES;j++){
            int base=i*(SIDES+1),at=i*GROUP+j*3;
            draw[at]=base;draw[at+1]=base+1+j;draw[at+2]=base+1+(j+1)%SIDES;
        }
        shell.indices=draw;
        shell.indexCount=draw.length; // reserve full capacity at upload
    }

    private boolean free(Vector3f p){
        if(count==sites.length)return false;
        for(int i=0;i<count;i++)if(sites[i].distanceSquared(p)<.0032f*.0032f)return false;
        return true;
    }

    private void crystal(Vector3f p,Vector3f n){
        order[count]=count;
        sites[count++]=p;
        shell.grow(STRIDE*(SIDES+1));
        Vector3f x=new Vector3f(0,abs(n.y)<.8f?1:0,abs(n.y)<.8f?0:1).cross(n).normalize(),y=new Vector3f(n).cross(x);
        float r=.00115f+.00118f*random.nextFloat();
        float light=.75f+.25f*random.nextFloat();
        vertex(new Vector3f(p).fma(.00115f+.36f*r,n),n,light);
        double turn=random.nextDouble()*2*PI;
        for(int i=0;i<SIDES;i++){
            double a=turn+i*(2*PI/SIDES);
            Vector3f d=new Vector3f(x).mul((float)cos(a)).fma(.84f*(float)sin(a),y);
            Vector3f edge=new Vector3f(p).fma(r*(.84f+.32f*random.nextFloat()),d).fma(-.00018f,n);
            vertex(edge,new Vector3f(n).fma(.65f,d).normalize(),light*(.60f+.22f*random.nextFloat()));
        }
    }

    private void vertex(Vector3f p,Vector3f n,float light){
        int i=shell.size;
        float[] s=shell.data;
        s[i]=p.x;s[i+1]=p.y;s[i+2]=p.z;
        s[i+3]=n.x;s[i+4]=n.y;s[i+5]=n.z;
        s[i+6]=p.x*2+.5f;s[i+7]=p.z*2+.5f;
        // Neutral snow at the previous luminance. The room supplies the tint.
        s[i+8]=s[i+9]=s[i+10]=.466f*light;
        shell.size+=STRIDE;
    }

    // Pick a fresh site as snow arrives. Some grains lodge close to a previous
    // one. Never move a settled grain or reuse a fixed pattern after a thaw.
    private void settle(){
        int pick=visible+random.nextInt(count-visible);
        if(nearby>0){
            nearby--;
            Vector3f prev=sites[order[visible-1]];
            for(int i=0;i<96;i++){
                int k=visible+random.nextInt(count-visible);
                if(prev.distanceSquared(sites[order[k]])<.009f*.009f){pick=k;break;}
            }
        }else if(random.nextFloat()<.41f)nearby=1+random.nextInt(3);
        int site=order[pick];
        order[pick]=order[visible];order[visible]=site;
        changed=min(changed,visible);
        scale[visible++]=0;
    }

    private float fresh;
    void update(float load,float flux,float dt){
        fresh=load<=0?0:fresh+(flux-fresh)*min(1,dt*.24f);
        float mass=min(1,max(0,(load-.012f)/.32f))*(.77f+.23f*fresh);
        frost+= (mass-frost)*min(1,dt*1.6f);
        if(load<=0){visible=nearby=0;frost=0;}
        int target=round(CAP*mass);
        while(visible<target)settle();
        for(int i=0;i<visible;i++){
            float was=scale[i];
            scale[i]=i<target?min(1,was+dt*.83f):max(0,was-dt*.63f);
            if(scale[i]!=was)changed=min(changed,i);
        }
        while(visible>target&&scale[visible-1]==0){visible--;nearby=0;}
        shell.indexCount=visible*GROUP;
        shell.hidden=visible==0;
    }

    private static Vector3f point(Vector3f out,float[] v,int i){
        return out.set(v[i],v[i+1],v[i+2]);
    }

    // 20 Dec, author. Follow the actual inspection tint captured with this
    // pose, including the transitions and any future changes to its gain.
    FloatBuffer pose(float[] grip,float[] plushRest){
        int start=held||grip!=null?0:changed;
        if(start>=visible)return null;
        held=grip!=null;
        float gain=held&&plushRest[8]>0?grip[8]/plushRest[8]:1f;
        changed=CAP;
        int offset=start*(SIDES+1)*STRIDE;
        stream.clear().position(offset);
        for(int i=start;i<visible;i++){
            int site=order[i],k=site*3,base=site*(SIDES+1)*STRIDE;
            Vector3f centre=sites[site];
            if(held){
                point(a,grip,triangle[k]);point(b,grip,triangle[k+1]);point(c,grip,triangle[k+2]);
                anchor.set(a).mul(bary[k]).fma(bary[k+1],b).fma(bary[k+2],c);
                b.sub(a).cross(c.sub(a));
                if(b.lengthSquared()>1e-18f)turn.rotationTo(point(tmp,rest,base+3),b.normalize());
                else turn.identity();
            }else anchor.set(centre);
            float growth=BarWind.ease(scale[i]);
            for(int j=base;j<base+(SIDES+1)*STRIDE;j+=STRIDE){
                point(tmp,rest,j).sub(centre).mul(growth);
                if(held)turn.transform(tmp);
                tmp.add(anchor);
                stream.put(tmp.x).put(tmp.y).put(tmp.z);
                point(tmp,rest,j+3);
                if(held)turn.transform(tmp);
                stream.put(tmp.x).put(tmp.y).put(tmp.z).put(rest,j+6,2);
                stream.put(rest[j+8]*gain).put(rest[j+9]*gain).put(rest[j+10]*gain).put(rest[j+11]);
            }
        }
        return stream.flip().position(offset);
    }
}
