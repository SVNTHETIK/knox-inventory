package knox.java;

import static java.lang.Math.*;
import static knox.java.KnoxPlushInspection.*;
import org.joml.Vector3f;

// 13 Dec, author's request. Only the reach and the set-down in the bar study.
// The player's neutral view and free inspection still use the same poses.
final class KnoxPlushReach {
    // Smooth acceleration and braking, with a cruise between the two ramps.
    static float glide(float u,float start,float end){
        if(u<=0)return 0;
        if(u>=1)return 1;
        float speed=1/(1-.5f*(start+end));
        if(u<start)return speed*start*ramp(u/start);
        if(u>1-end)return 1-speed*end*ramp((1-u)/end);
        return (u-.5f*start)*speed;
    }
    static float ramp(float u){return u*u*u*(1-.5f*u);}

    static float approach(){
        // Spend a little more time near the counter. Equal world steps near
        // the eye otherwise pull the whole front of the bar past the viewer.
        float u=glide(take*2,.36f,.42f);
        return u/(.62f+.38f*u);
    }
    static float elevation(){
        return glide(2*take-1,.37f,.33f);
    }
    static final float START=.11f,TOUCH=.478f;
    static float close(){
        return glide((take-START)/(TOUCH-START),.36f,.48f);
    }
    static float cradle(int sign){
        float offset=held?0:.044f*smooth(0,.27f,KnoxPlushFraming.lowering);
        float start=sign<0?.552f:.601f;
        float end=sign<0?.90f:.976f;
        return glide((take-start-offset)/(end-start-offset*.78f),.34f,.41f);
    }

    static final Vector3f opening=v(-3.4f,1.95f,3.9f);
    static final Vector3f bar=v(-1,1.25f,-5).sub(opening).normalize();
    static final Vector3f aim=new Vector3f(),bias=new Vector3f(),line=new Vector3f();
    static Vector3f gaze(Vector3f seat,float arc){
        // Follow a point on the *neutral* lift. Leave manual pan, wheel,
        // inspection rotation and breathing independent from this line.
        line.set(0,0,-1).rotate(viewRot);
        if(take>=1)return aim.set(eye).add(line);
        if(take<=0)return aim.set(opening).add(bar);
        bias.set(seat).sub(opening).normalize().negate().add(bar);
        aim.set(seat).sub(eye).lerp(line.mul(.812f),lift);
        aim.y+=arc*.94f;
        float look=glide(take*2,.36f,.46f);
        aim.normalize().fma(1-look,bias);
        aim.y+=.031f*look*(1-lift);
        return aim.normalize().add(eye);
    }

    // Wrist position in mm, roll, bank, tilt, thumb flexion, opposition and
    // finger curl in degrees. Guide each wrist in an arc around the paw.
    // These are cubic spline controls. The skin still settles on the fabric.
    static final float[][] LEFT={
        {144.6f,-68.6f,101.1f,-0.5f,13.9f,2.1f,55.1f,37.9f,37.1f},
        {146.8f,-85.1f,105,-4.3f,12.7f,2.9f,64.9f,36.5f,34.1f},
        {140,-115.2f,96.2f,5.1f,12.3f,4.5f,67.1f,35.2f,33.2f},
        {130.3f,-138,99.1f,26.9f,19.3f,2.3f,56,39.7f,37.1f},
        {108.4f,-157,98,46.9f,19.3f,3.2f,48.9f,43.8f,31.1f},
        {86.8f,-160.8f,94.4f,59.4f,18.5f,4.9f,42.1f,47.8f,24.6f},
        {75,-166.5f,96.7f,67.3f,20.4f,3.1f,38.6f,51.7f,21.9f},
        {72.1f,-173.6f,89.1f,69.1f,17.1f,1,38.9f,51.1f,29.9f}
    };
    static final float[][] RIGHT={
        {100.1f,-56.9f,86.1f,4.9f,21.1f,5.1f,47.9f,40.9f,29.9f},
        {98.6f,-72.7f,79,-0.3f,17.6f,8.3f,55.2f,41.9f,27.7f},
        {103.4f,-81.6f,85.3f,6.5f,22.4f,5.7f,64.8f,39.7f,36.7f},
        {118.6f,-100.3f,84.7f,-1.2f,31.5f,8.6f,73,36.3f,28.3f},
        {136,-122.8f,66,2,34.8f,20,73,32.1f,5},
        {118.5f,-143.6f,59.3f,12,14.5f,20,73,33.5f,1},
        {107.9f,-159.4f,66.5f,39.3f,13.6f,11.3f,64.5f,34.9f,1.6f},
        {93.6f,-169.6f,66.8f,48.3f,12.4f,9.1f,59.4f,36,2.7f},
        {82.9f,-176.9f,70.9f,53.1f,14.9f,8.1f,56.1f,37.9f,5.9f}
    };

    static float guide(int sign,float[] pose){
        if(take<=.51f||take>=1||KnoxPlushGrasp.moving!=0)return 0;
        float weight=smooth(.558f,.641f,take)*(1-smooth(.94f,1,take));
        weight*=smooth(.990f,.99985f,abs(turn.w));
        if(!held){
            float after=KnoxPlushFraming.lowering-KnoxPlushFraming.turnDuration;
            if(KnoxPlushFraming.turnDuration>0)
                weight*=mix(1,smooth(-.12f,.275f,after),smooth(.005f,.075f,KnoxPlushFraming.arc));
            if(KnoxPlushFraming.freeAt>0)weight*=smooth(0,.15f,KnoxPlushFraming.lowering-KnoxPlushFraming.freeAt);
        }
        if(weight<=0)return 0;
        float shift=held?0:.018f*smooth(0,.27f,KnoxPlushFraming.lowering);
        float start=(sign<0?.533f:.59f)+shift, end=sign<0?.923f:.985f;
        float[][] path=sign<0?LEFT:RIGHT;
        int n=path.length-1;
        float u=clamp((take-start)/(end-start),0,1)*(n+2);
        int i=(int)u;
        float f=u-i,g=1-f;
        float a=g*g*g/6,b=(4-6*f*f+3*f*f*f)/6,c=(4-6*g*g+3*g*g*g)/6,d=f*f*f/6;
        float[] p=path[max(0,i-2)],q=path[min(n,max(0,i-1))],r=path[min(n,i)],s=path[min(n,i+1)];
        for(int j=0;j<pose.length;j++){
            float v=a*p[j]+b*q[j]+c*r[j]+d*s[j];
            if(j>=3)v=rad(v)*KnoxPlushHandRig.SCALE[j];
            pose[j]=mix(pose[j],v,weight);
        }
        return weight;
    }
}
