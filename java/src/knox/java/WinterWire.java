package knox.java;

import java.util.Arrays;
import org.joml.Vector3f;
import static java.lang.Math.*;

/** Standalone bar V. A twisted cord, stand-offs, strain reliefs, Bakelite,
 * rolled brass, and blown pear-shaped lamps. Author, 15 Dec 2026.
 * The same hanging points feed the lens, the lighting rig and the mesh.
 * Wire-local positions are metres (the renderer swings them in this space). */
final class WinterWire {
    private static final float TAU=(float)(2*PI);
    private static final float[] GREEN={.066f,.108f,.082f}, OLD={.047f,.079f,.062f};
    private static final float[] METAL={.38f,.26f,.129f}, ZINC={.29f,.27f,.237f};
    private static final float[] CLAMP={.065f,.098f,.086f}, RIM={.119f,.151f,.129f};
    private static final float[] RED={1f,.082f,.039f}, GOLD={1f,.534f,.116f},
            JADE={.093f,.875f,.392f}, BLUE={.103f,.31f,1f}, HONEY={1f,.706f,.34f};
    // A few mismatched replacements. Keep the six dark sockets in the original set.
    private static final float[][] PALETTE={
        RED,JADE,GOLD,BLUE,RED,JADE, HONEY,BLUE,RED,GOLD,JADE,RED,
        BLUE,HONEY,RED,JADE,GOLD,BLUE, RED,JADE,GOLD,RED,BLUE,JADE,
        RED,GOLD,BLUE,HONEY,RED,JADE
    };
    static final int CORD=40,PLASTIC=41,BRASS=42,BULB=43,STEEL=44,SEAM=45;
    final float[] centers=new float[72],tints=new float[72];
    // Center, stem and side reference in wire-local metres, including dead bulbs.
    final float[] mounts=new float[30*9];
    final Vector3f switchJoint=new Vector3f();
    private void savePoint(Vector3f p,int off){
        mounts[off]=p.x;mounts[off+1]=p.y;mounts[off+2]=p.z-7.92f;
    }
    final KnoxBarFrame.Part mesh=new KnoxBarFrame.Part();
    private int index,kind;
    private float[] colour;
    private final Vector3f right=new Vector3f(),down=new Vector3f(),front=new Vector3f();
    private final Vector3f axis=new Vector3f(),normal=new Vector3f(),point=new Vector3f(),radial=new Vector3f();
    private final Vector3f pivot=new Vector3f();
    private static float sq(double a){return (float)(a*a);}
    private static float wave(int n,float offset){return (float)sin(n*27.337+offset);}
    private static Vector3f hook(float k) {
        if(k>=24f){
            // The original moving lead hangs at (2.4,1.85,-7.90). Bring the
            // last segment away from the wall so both wires enter that pivot.
            float bend=max(.0f,min(1f,k-28f));
            return new Vector3f(2.2f+.04f*(k-24),2.95f-.22f*(k-24),
                                .009f+.011f*bend*bend*(3f-2f*bend));
        }
        double t=k/6.-floor(k/6.);
        return new Vector3f(-5.8f+k/3,2.95f-(float)(1.12*t*(1.-t)),.009f+(float)(.009*sin(t*PI)));
    }
    private int add(Vector3f x,Vector3f n,float u,float v) {
        int i=mesh.size/12;
        mesh.grow(12);
        if(mesh.finish==null)mesh.finish=new byte[mesh.data.length/12];
        if(mesh.finish.length<=i)mesh.finish=Arrays.copyOf(mesh.finish,mesh.data.length/12);
        mesh.finish[i]=(byte)kind;
        float[] a=mesh.data;
        int j=mesh.size;
        a[j]=x.x;a[j+1]=x.y;a[j+2]=x.z;
        a[j+3]=n.x;a[j+4]=n.y;a[j+5]=n.z;
        a[j+6]=u;a[j+7]=v;
        a[j+8]=colour[0];a[j+9]=colour[1];a[j+10]=colour[2];a[j+11]=index;
        mesh.size+=12;
        return i;
    }
    private void join(int v,int stride){
        mesh.growIndex(6);
        mesh.indices[mesh.indexCount++]=v-stride-1;mesh.indices[mesh.indexCount++]=v-stride;
        mesh.indices[mesh.indexCount++]=v;mesh.indices[mesh.indexCount++]=v;
        mesh.indices[mesh.indexCount++]=v-1;mesh.indices[mesh.indexCount++]=v-stride-1;
    }
    private static void basis(Vector3f tangent,Vector3f right,Vector3f out) {
        if(abs(tangent.z)<.93f)right.set(0,0,1);else right.set(0,1,0);
        tangent.cross(right,out).normalize();
        out.cross(tangent,right).normalize();
    }
    private void tube(Vector3f[] points,float radius,float[] tint,int material,int steps) {
        kind=material;colour=tint;
        Vector3f u=new Vector3f(),v=new Vector3f();
        float length=0;
        for(int p=0;p<points.length;p++){
            Vector3f x=points[p];
            axis.set(points[min(p+1,points.length-1)]).sub(points[max(p-1,0)]).normalize();
            if(p==0)basis(axis,u,v);
            else{
                length+=points[p-1].distance(x);
                axis.cross(u,v).normalize();
                v.cross(axis,u).normalize();
            }
            for(int i=0;i<=steps;i++){
                float s=(float)i/steps;
                normal.set(u).mul((float)cos(s*TAU)).fma((float)sin(s*TAU),v);
                point.set(x).fma(radius,normal);
                int k=add(point,normal,s,length);
                if(p*i>0)join(k,steps+1);
            }
        }
    }
    private void cord() {
        index=-1;
        // The two wires wind round one another, remaining paired through the turn.
        int N=29*36;
        Vector3f[] core=new Vector3f[N+1];
        for(int i=0;i<=N;i++)core[i]=hook(i/36f);
        for(int side=-1;side<=1;side+=2){
            float along=0;
            Vector3f[] twisted=new Vector3f[N+1];
            for(int i=0;i<=N;i++){
                if(i!=0)along+=core[i].distance(core[i-1]);
                Vector3f t=new Vector3f(core[min(N,i+1)]).sub(core[max(i-1,0)]).normalize();
                float a=along*TAU/.094f;
                Vector3f b=new Vector3f(t.y,-t.x,0).normalize();
                twisted[i]=new Vector3f(core[i]).fma(.00284f*side*(float)sin(a),b);
                twisted[i].z+=.00284f*side*(float)cos(a);
            }
            tube(twisted,.00305f,side==1?GREEN:OLD,CORD,7);
        }
        // The soft boot straddles the pivot, leaving the old toggle free to
        // kick on a click. Its inner lip covers the lead at maximum deflection.
        switchJoint.set(core[N]);
        down.set(.079f,-1,0).normalize();
        right.set(-down.y,down.x,0).normalize();down.cross(right,front);
        pivot.set(switchJoint);
        lathe(PLASTIC,OLD,18,0,-.014f,.0047f,-.013f,.007f,-.01f,.008f,.009f,.008f,.014f,.0071f,.015f,.004f);
        lathe(SEAM,METAL,18,0,-.009f,.0076f,-.008f,.0085f,-.005f,.0085f,-.004f,.0076f);
        // Bent galvanized nails, with a small wooden-wall washer at the root.
        for(int i=0;i<5;i++){
            Vector3f p=hook(i*6);
            Vector3f[] metal=new Vector3f[14];
            metal[0]=new Vector3f(p).add(.004f,-.009f,-.115f);
            for(int j=1;j<=13;j++){
                double a=(j-1)*PI*.115;
                metal[j]=new Vector3f(p).add(.004f,-.011f*(float)cos(a),.012f*(float)sin(a));
            }
            tube(metal,.0037f,ZINC,STEEL,9);
            tube(new Vector3f[]{new Vector3f(p).add(.004f,-.009f,-.094f),
                    new Vector3f(p).add(.004f,-.009f,-.082f)},.014f,METAL,BRASS,16);
        }
    }

    private Vector3f at(float drop){
        return new Vector3f(pivot).fma(drop,down);
    }
    // A profile of (down, radius) pairs, revolved around each socket's own axis.
    private void lathe(int material,float[] tint,int slices,float flutes,float... profile){
        kind=material;colour=tint;
        int pairs=profile.length/2;
        for(int j=0;j<pairs;j++){
            float y=profile[2*j],r=profile[2*j+1];
            int i0=2*max(0,j-1),i1=2*min(j+1,pairs-1);
            float slope=(profile[i1+1]-profile[i0+1])/max(.00001f,profile[i1]-profile[i0]);
            for(int i=0;i<=slices;i++){
                float u=(float)i/slices,a=u*TAU;
                radial.set(right).mul((float)cos(a)).fma((float)sin(a),front);
                float ripple=flutes*sq(cos(a*6));
                point.set(pivot).fma(y,down).fma(r+ripple,radial);
                normal.set(radial).fma(-slope,down);
                if(flutes!=0){
                    float t=(float)sin(12*a)*flutes*6/max(.001f,r);
                    normal.fma(-t*(float)sin(a),right).fma(t*(float)cos(a),front);
                }
                normal.normalize();
                int k=add(point,normal,u,(y-.047f)/.077f);
                if(i*j>0)join(k,slices+1);
            }
        }
    }
    private void bulb(int number,int live){
        index=live>0?live:25+number/5;
        Vector3f attach=hook(number);
        boolean tail=number>=24;
        float dx=tail?(number%2==0?-.76f:.54f):.144f*wave(number,1)+.07f*wave(number,4.2f);
        down.set(dx,-1f,(tail?.43f:.139f)+.12f*wave(number,3.8f)).normalize();
        right.set(-down.y,down.x,0).normalize();
        down.cross(right,front).normalize();
        pivot.set(attach).fma(.008f+.007f*(.5f+.5f*wave(number,6.1f)),down);
        tube(new Vector3f[]{attach,at(.006f)},.0057f,GREEN,CORD,10);
        lathe(PLASTIC,CLAMP,18,0,-.006f,.0005f,-.005f,.007f,-.001f,.010f,.006f,.0145f,.031f,.016f,.038f,.015f);
        lathe(PLASTIC,GREEN,48,.00155f,.005f,.014f,.009f,.0156f,.027f,.0167f,.030f,.016f);
        lathe(PLASTIC,RIM,24,0,.027f,.015f,.028f,.018f,.030f,.019f,.035f,.019f,.037f,.0176f,.038f,.013f);
        lathe(BRASS,METAL,24,0,.037f,.0128f,.038f,.0146f,.044f,.0146f,.047f,.0131f,.050f,.0134f);
        for(int i=0;i<2;i++){
            float y=.039f+.0033f*i;
            lathe(SEAM,ZINC,20,0,y,.0141f,y+.00062f,.0151f,y+.00145f,.0141f);
        }
        lathe(BULB,PALETTE[number],32,0,
              .045f,.0125f,.050f,.014f,.056f,.018f,.062f,.0229f,.069f,.0254f,.076f,.026f,.084f,.0249f,
              .092f,.0221f,.103f,.0168f,.112f,.0115f,.119f,.0072f,.123f,.0037f,.124f,.00001f);
        Vector3f core=at(.075f);
        int start=(index-1)*9;
        savePoint(core,start);savePoint(at(.101f),start+3);
        savePoint(new Vector3f(core).fma(.026f,right),start+6);
        if(live>0){
            int k=3*(live-1);
            centers[k]=core.x;centers[k+1]=core.y;centers[k+2]=core.z-7.92f;
            System.arraycopy(PALETTE[number],0,tints,k,3);
        }
    }
    WinterWire(){
        cord();
        int slot=0;
        for(int i=0;i<30;i++)bulb(i,i%5==3?0:++slot);
        if(slot!=24)throw new IllegalStateException("Mismatch in winter string lights");
        mesh.base.translation(0,0,-7.92f*KnoxBarFrame.U).scale(KnoxBarFrame.U);
        mesh.moves=KnoxBarFrame.SWAG;
        mesh.hidden=true;
    }
}
