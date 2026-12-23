package knox.java;

import static knox.java.KnoxPlushInspection.*;
import static java.lang.Math.*;
import org.joml.Vector3f;

// Anatomical axes in a mirrored arm space: +X out to the side, +Z to the eye.
// F points to the knuckles, B through the back of the hand, C to the little finger.
final class KnoxPlushHandRig {
    static final int ROLL=3, BANK=4, TILT=5, GRIP=6, SPREAD=7, CURL=8, DOF=9;
    static final float PALM_X=69, PALM_Y=-18;
    static final float[] SCALE={1,1,1,70,72,78,50,48,50};
    static final float CO=(float)cos(rad(19)), SI=(float)sin(rad(19));
    final Vector3f f=new Vector3f(),b=new Vector3f(),c=new Vector3f();
    final Vector3f fore=new Vector3f(),back=new Vector3f(),pinky=new Vector3f();
    final Vector3f arm=new Vector3f(),upperB=new Vector3f(),upperC=new Vector3f();
    final Vector3f joint=new Vector3f(),prox=new Vector3f();
    static final float FORE_LENGTH=250.82f;
    final Vector3f origin=new Vector3f(),centre=new Vector3f(),normal=new Vector3f();
    final Vector3f temp=new Vector3f(),extra=new Vector3f();
    final Point work=new Point();
    static final float AB=rad(24), CB=(float)cos(AB), SB=(float)sin(AB);
    final float[] sine=new float[4],cosine=new float[4],yawS=new float[4],yawC=new float[4];
    float cr,sr,flex,spread,curl;
    static final class Point {
        float x,y,z,dX,dY,dZ,sX,sZ,cX,cY;
    }
    void set(float[] pose){
        centre.set(pose[0],pose[1],pose[2]);
        float r=pose[ROLL]/SCALE[ROLL],s=pose[BANK]/SCALE[BANK],a=pose[TILT]/SCALE[TILT];
        cr=(float)cos(r);sr=(float)sin(r);
        float cs=(float)cos(s),ss=(float)sin(s),ca=(float)cos(a),sa=(float)sin(a);
        normal.set(cr,-sr,0);
        temp.set(ss*sr,ss*cr,-cs);
        f.set(temp).mul(ca).fma(sa,normal);
        b.set(normal).mul(ca).fma(-sa,temp);
        c.set(f).cross(b);
        flex=pose[GRIP]/SCALE[GRIP];spread=pose[SPREAD]/SCALE[SPREAD];curl=pose[CURL]/SCALE[CURL];
        origin.set(centre).fma(-PALM_X,f).fma(-PALM_Y,b);
        digits();
    }
    void digits(){
        for(int i=0;i<4;i++){
            float w=.25f*(i+1);
            sine[i]=(float)sin(flex*w);cosine[i]=(float)cos(flex*w);
            yawS[i]=(float)sin(AB+spread*w);yawC[i]=(float)cos(AB+spread*w);
        }
    }

    // Articulate the game's two digit groups about the base of the thumb and
    // knuckle line. Oppose the thumb across the front, curl the fingers behind.
    void bend(Point p,float x,float y,float z,float thumb,float fingers,boolean vector,float[] web,int off){
        p.dX=p.dY=p.dZ=p.sX=p.sZ=p.cX=p.cY=0;
        if(!vector&&web!=null){
            // Pose the web in differential coordinates. The same rotations give
            // the exact contact derivatives used by the thumb fit.
            for(int i=0;i<4;i++){
                float dx=web[off++],dy=web[off++],dz=web[off++];
                if(dx==0&&dy==0&&dz==0)continue;
                float ax=dx*cosine[i]+dy*sine[i],ay=dy*cosine[i]-dx*sine[i];
                float xx=ax*yawC[i]+dz*yawS[i],zz=dz*yawC[i]-ax*yawS[i];
                x+=xx-(dx*CB+dz*SB);y+=ay-dy;z+=zz-(dz*CB-dx*SB);
                float w=.25f*(i+1);
                p.dX+=w*ay*yawC[i];p.dY-=w*ax;p.dZ-=w*ay*yawS[i];
                p.sX+=w*zz;p.sZ-=w*xx;
            }
        }else if(thumb>0){
            int i=round(4*thumb)-1;
            float dx=x*CB-z*SB,dz=x*SB+z*CB;
            float ax=dx*cosine[i]+y*sine[i];
            y=y*cosine[i]-dx*sine[i];x=ax*yawC[i]+dz*yawS[i];z=dz*yawC[i]-ax*yawS[i];
        }
        if(fingers>0){
            float a=fingers*curl,co=(float)cos(a),si=(float)sin(a);
            float px=vector?0:99,py=vector?0:-9;
            float dx=x-px,dy=y-py;
            x=px+co*dx+si*dy;y=py+co*dy-si*dx;
            p.cX=fingers*(y-py);p.cY=-fingers*(x-px);
        }
        p.x=x;p.y=y;p.z=z;
    }
    void point(Point p,Vector3f out){
        out.set(origin).fma(p.x,f).fma(p.y,b).fma(p.z,c);
    }

    // The elbow trails below the lifted wrist. Limit flexion and side bending
    // separately; transport the wrist's twist along the forearm to the cuff.
    void elbow(int sign){elbow(sign,0);}
    // Round the last few degrees near a joint limit during the transfer.
    // The elbow has a long lever arm, even a small kink shows at the cuff.
    static float ceiling(float v,float high,float tolerance){
        if(tolerance==0)return min(v,high);
        float width=tolerance-abs(high-v);
        return min(v,high)-(width>0?.25f*width*width/tolerance:0);
    }
    static float limit(float v,float a,float b,float tolerance){
        if(tolerance==0)return clamp(v,a,b);
        return -ceiling(-ceiling(v,b,tolerance),-a,tolerance);
    }
    void elbow(int sign,float motion){
        float up=smooth(.03f,.8f,lift);
        float out=limit(209-origin.x,23,145,16*motion);
        float down=mix(38,limit(287+origin.y,85,200,16*motion),up);
        fore.set(-out,down,-190).normalize();
        float k=-ceiling(-fore.dot(f),-.32f,.11f*motion);
        float extension=limit(fore.dot(b)/k,-.69f,.57f,.155f*motion);
        float sideways=limit(fore.dot(c)/k,-.38f,.46f,.125f*motion);
        fore.set(f).fma(extension,b).fma(sideways,c).normalize();
        // A little lateral clearance at the elbow keeps the sleeve away from
        // the other arm. The shoulder sits behind the elbow, below the camera.
        fore.x=ceiling(fore.x,-.10f,.13f*motion);
        fore.y=-ceiling(-fore.y,-mix(.08f,.35f,up),.13f*motion);
        fore.z=ceiling(fore.z,-.37f,.13f*motion);
        // Keep the forearm level until the cuff clears the counter edge.
        fore.y=mix(min(fore.y,.045f),fore.y,smooth(.20f,.46f,lift));
        fore.normalize();
        back.set(b).fma(-fore.dot(b)/(1+fore.dot(f)),temp.set(f).add(fore)).normalize();
        pinky.set(fore).cross(back);
        joint.set(origin).fma(-FORE_LENGTH,fore);
        // From shoulder to elbow. The shoulder can advance with a long reach.
        float sx=213, sy=-310, sz=425-(zoom-1)*56;
        arm.set(joint.x-sx,max(38,joint.y-sy),min(-80,joint.z-sz)).normalize();
        upperB.set(back).fma(-arm.dot(back)/(1+arm.dot(fore)),temp.set(arm).add(fore)).normalize();
        upperC.set(arm).cross(upperB);
    }
    void skin(KnoxPlushHands m){skin(m,m.stream);}

    // 18 Dec, author. The wrist on the render thread has its own vertex stream.
    void skin(KnoxPlushHands m,float[] a){
        float exposure=1.14f+.84f*light;
        float[] bind=m.bind;
        for(int i=0,k=0;i<bind.length;i+=11,k+=12){
            a[k+8]=exposure*(m.skin?1.13f:.30f);
            a[k+9]=exposure*(m.skin?.87f:.020f);
            a[k+10]=exposure*(m.skin?.80f:.033f);
            float weight=bind[i+8],digit=bind[i+10],thumb=bind[i+9];
            for(int j=0;j<=3;j+=3){
                int off=i+j;
                float scale=j==0?KnoxPlushHands.UNIT:1;
                float x=bind[off]*scale,y=bind[off+1]*scale,z=bind[off+2]*scale;
                int offArm=k/2+j;
                temp.set(fore).mul(m.shaft[offArm]).fma(m.shaft[offArm+1],back).fma(m.shaft[offArm+2],pinky);
                float upper=m.upper[k/12];
                if(upper>0){
                    float ax=x,ay=y,az=z;
                    if(j==0){ax+=247.3203f;ay-=32.3332f;az-=26.4398f;}
                    // Transform the actual jacket about Bip01_Forearm.
                    float ux=.9939f*ax-.11026f*ay,uy=.11026f*ax+.9939f*ay;
                    prox.set(arm).mul(.9952f*ux+.0976f*az).fma(uy,upperB).fma(-.0976f*ux+.9952f*az,upperC);
                    if(j==0)prox.fma(-FORE_LENGTH,fore);
                    temp.lerp(prox,upper);
                }
                if(weight>0){
                    float size=j==0?KnoxPlushHands.HAND:1;
                    bend(work,(CO*x-SI*y)*size,(SI*x+CO*y)*size,z*size,thumb,digit,j!=0,m.web,k);
                    extra.set(f).mul(work.x).fma(work.y,b).fma(work.z,c);
                    temp.lerp(extra,weight);
                }
                if(j==0)temp.add(origin);else temp.normalize();
                a[k+j]=temp.x*m.sign;a[k+j+1]=temp.y;a[k+j+2]=temp.z;
            }
        }
    }
}
