package knox.java;

import java.io.*;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.joml.Quaternionf;
import static java.lang.Math.*;
import static knox.java.KnoxPlushInspection.*;
import knox.java.KnoxBarFrame.Part;
import static knox.java.KnoxBarFrame.U;

// KnoxBite's actor, 13 Dec. Use the actual meshes, UVs and weights, with a pose for this grasp.
final class KnoxPlushHands {
    static final float UNIT=1500/U, HAND=.70f;
    static final Quaternionf axes=q();
    static final KnoxPlushHands[] meshes=new KnoxPlushHands[4];
    static final Part[] parts=new Part[4];
    final boolean skin;
    final int[] faces;
    final int sign;
    final float[] bind, stream, upper, shaft, web;
    KnoxPlushHands(int id,DataInputStream in)throws IOException{
        sign=id%2==0?-1:1;
        Part p=parts[id]=new Part();p.moves=KnoxBarFrame.HAND+id;
        int n=in.readInt();p.indexCount=in.readInt();
        if(n<1||n>16000||p.indexCount<3||p.indexCount>96000||p.indexCount%3!=0)
            throw new IOException("invalid sleeve mesh");
        bind=new float[n*11];stream=p.data=new float[n*12];p.size=stream.length;
        skin=id<2;faces=p.indices=new int[p.indexCount];
        for(int i=0;i<bind.length;i++)bind[i]=in.readFloat();
        for(int i=0;i<p.indexCount;i++){
            int index=in.readInt();
            if(index<0||index>=n)throw new IOException("invalid sleeve index");
            p.indices[i]=index;
        }
        upper=new float[n];shaft=new float[6*n];
        // Bind once in the forearm's anatomical frame. The contact fit and the
        // visible, buttoned cuff must use exactly the same section at the wrist.
        for(int i=0;i<bind.length;i+=11)for(int j=0;j<=3;j+=3){
            float scale=j==0?UNIT:1;
            float x=bind[i+j]*scale,y=bind[i+j+1]*scale,z=bind[i+j+2]*scale;
            int k=(i/11)*6+j;
            float fx=.99157f*x-.12962f*y;
            shaft[k]=.99442f*fx-.10539f*z;
            shaft[k+1]=.12962f*x+.99157f*y;
            shaft[k+2]=.10539f*fx+.99442f*z;
        }
        for(int i=0,k=0;i<n;i++,k+=12){
            upper[i]=in.readFloat();
            stream[k+6]=bind[i*11+6];stream[k+7]=bind[i*11+7];
        }
        web=skin?new float[n*12]:null;
        if(skin)for(int j=0;j<web.length;j++)web[j]=in.readFloat();
    }
    static Part[] create(File rig) throws IOException {
        if(rig==null)throw new FileNotFoundException("media/knox/bar_arms.bin");
        try(var in=new DataInputStream(new BufferedInputStream(new FileInputStream(rig)))){
            for(int i=0;i<4;i++)meshes[i]=new KnoxPlushHands(i,in);
        }
        return parts;
    }
    static final Quaternionf toHand=q();
    static final Matrix4f placement=new Matrix4f(),screen=new Matrix4f();
    static final Vector3f reach=new Vector3f(),forward=new Vector3f(),up=new Vector3f();
    static void frameArms(boolean holdingStill){
        reach.set(center);
        if(pinch<1){
            // KnoxPlushReach from just below the chest. Interpolate in depth as well
            // as distance, so leaning in cannot fling the wrists past the lens.
            forward.set(KnoxPlushReach.aim).sub(eye).normalize();
            up.set(0,1,0).fma(-forward.y,forward).normalize();
            float far=forward.dot(center)-forward.dot(eye),near=.74f;
            // Clear the sides first. Pulling back at full speed while the
            // fingers are still hooked behind a paw can catch it twice.
            float slide=(1-pinch)*(1-pinch*pinch*pinch*pinch);
            float drop=.32f*mix(1,max(1,(float)h/w),slide);
            float weight=slide*far/mix(near,far,slide);
            reach.lerp(forward.mul(near).fma(-drop*near,up).add(eye),weight);
        }
        placement.translation(reach.mul(U)).rotate(axes).scale(.001f*U);
        if(holdingStill)return;
        screen.set(pv).mul(placement);
        // Keep the open shoulder seam below the lower frustum plane even in a
        // narrow window with the toy panned up. Only the upper jacket follows
        // the virtual shoulder. The forearm, wrist and fingers are untouched.
        float x=screen.m01()+1.04f*screen.m03(),y=screen.m11()+1.04f*screen.m13();
        float z=screen.m21()+1.04f*screen.m23(),d=screen.m31()+1.04f*screen.m33();
        for(int k=2;k<4;k++){
            KnoxPlushHands m=meshes[k];
            float[] a=m.stream;
            float margin=0;
            for(int i=0,v=0;i<a.length;i+=12,v++)
                if(m.bind[v*11]<-.25f&&m.upper[v]>.99f)
                    margin=max(margin,x*a[i]+y*a[i+1]+z*a[i+2]+d);
            if(margin<=0||y-.8f*z<=0)continue;
            float down=margin/(y-.8f*z);
            for(int i=0,v=0;i<a.length;i+=12,v++){
                float amount=down*smooth(.145f,.25f,-m.bind[v*11])*m.upper[v];
                a[i+1]-=amount;a[i+2]+=.8f*amount;
            }
        }
    }
    static float lastMotion;
    static final Quaternionf still=q(),before=q();
    static float stillPanX,stillPanY,stillZoom;
    static int stillW,stillH;
    static void solve(){
        if(pinch<=0){KnoxPlushGrasp.reset();lastMotion=t;return;}
        axes.rotationY(rad(-17.2f+lift*4)).rotateX(rad(-15*lift));
        // At rest breathing moves the whole grip together. No resampling,
        // slow drift along a seam, or repeated squeezing after the mouse stops.
        before.difference(turn,still);
        if(KnoxPlushGrasp.clock<0||lift<1||!held||KnoxPlushGrasp.moving!=0||w!=stillW||h!=stillH||
           abs(still.x)+abs(still.y)+abs(still.z)>.00008f||
           abs(stillPanX-panX)+abs(stillPanY-panY)+abs(stillZoom-zoom)>.0003f){
            before.set(turn);stillW=w;stillH=h;stillPanX=panX;stillPanY=panY;stillZoom=zoom;lastMotion=t;
        }
        if(t-lastMotion>.6f){
            axes.set(KnoxPlushGrasp.prior).conjugate().premul(orient).normalize();
            KnoxPlushGrasp.clock=t;
        }else KnoxPlushGrasp.solve(toHand.set(axes).conjugate().mul(orient).normalize());
        frameArms(t-lastMotion>.6f);
        KnoxPlushContact.occlusion();
    }
}
