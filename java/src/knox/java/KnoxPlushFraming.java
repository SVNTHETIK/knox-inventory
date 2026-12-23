package knox.java;

import org.joml.Quaternionf;
import org.joml.Vector3f;
import static java.lang.Math.*;
import static knox.java.KnoxPlushInspection.*;

// 13 Dec, bar inspection. Preserve direct mouse control. Carry the motion
// between wheel ticks and recenter a magnified detail in screen space.
final class KnoxPlushFraming {
    static final Axis scale=new Axis(),horizontal=new Axis(),vertical=new Axis();
    static float elapsed,duration,initialScale;
    static final class Axis {
        float speed,start,tangent;
        void begin(float offset,float time,float velocity){
            start=offset;
            float limit=abs(offset);
            tangent=clamp(velocity*time,-2*limit,2*limit);
            if(tangent*offset>0)tangent*=.15f;
        }
        float follow(float current,float target,float dt,float frequency,float low,float high){
            // Closed form of a critically damped spring, including uneven frames.
            float error=current-target;
            float k=speed+frequency*error;
            float attenuation=(float)exp(-frequency*dt);
            float next=target+(error+k*dt)*attenuation;
            speed=(speed-frequency*k*dt)*attenuation;
            if(next<=low||next>=high){speed=0;return clamp(next,low,high);}
            if(abs(next-target)<.000003f&&abs(speed)<.00012f){speed=0;return target;}
            return next;
        }
        float home(float current,float fraction,float slope,float dt,float factor,float base,float low,float high){
            float next=clamp(base+(start*fraction+tangent*slope)*factor,low,high);
            speed=elapsed>=duration?0:(next-current)/dt;
            return next;
        }
    }
    static float magnification(float zoom){
        return 1/(distanceFor(zoom)*(float)tan(rad(16)/zoom));
    }
    static float distanceFor(float zoom){return .812f-(zoom-1)*.056f;}
    static final Vector3f axis=new Vector3f(),drift=new Vector3f();
    static final Quaternionf next=q(),rotation=q();
    static float turnTime,turnDuration,arc,brake,brakeTime,lowering;
    static float slowdown,freeAt;
    static final float PICKUP=2.12f,RETURN=2.32f,MAX_RETURN=RETURN+.4f;
    static float righting(){
        return held||turnDuration<=0?0:smooth(.52f,.77f,take)*smooth(0,.14f,lowering)
            *(1-smooth(turnDuration-.04f,turnDuration+.20f,lowering));
    }
    static void travel(){
        // If the player interrupts a reach, brake before withdrawing.
        brake=0;brakeTime=0;lowering=0;slowdown=0;
        freeAt=KnoxPlushGrasp.moving==0?0:KnoxPlushGrasp.duration*(1-KnoxPlushGrasp.phase);
        if(!held&&take>0&&take<1){
            float room=(take<.5f?.5f:1)-take;
            brake=min(.16f,min(2.9f*room,1.6f*take));
        }
    }
    static void approach(float dt){
        if(held){take=min(1,take+dt/PICKUP);return;}
        if(take==0)return;
        float last=lowering;
        lowering+=dt;
        float coast=0;
        if(brakeTime<brake){
            float a=brakeTime/brake;
            brakeTime=min(brake,brakeTime+dt);
            float b=brakeTime/brake;
            coast=brake*(1/PICKUP+1/RETURN)*(integral(b)-integral(a));
        }
        // A turned toy needs time to right itself before the wrists can
        // move to the sides. Keep lowering it gently during the unwind.
        float delay=slowdown>0?slowdown*(slowTime(lowering)-slowTime(last)):0;
        take=clamp(take+coast-(dt-delay)/RETURN,0,1);
    }
    static float slowTime(float time){
        float full=turnDuration*.72f;
        if(time<=full)return time;
        float len=turnDuration-full;
        return full+len*integral(min(1,(time-full)/len));
    }
    // Integral of 1 - smoothstep.
    static float integral(float u){return u*(1-u*u*(1-.5f*u));}

    // On manual input during reset, start from the detail actually on screen.
    // A turn and a zoom can be resumed independently.
    static void resumeTurn(){
        if(turnTime>=turnDuration)return;
        want.set(turn);turnDuration=0;
    }
    static void resumeView(){
        if(elapsed>=duration)return;
        zoomGoal=zoom;panGX=panGY=0;
        scale.speed=horizontal.speed=vertical.speed=0;
        duration=0;
    }
    static void turnBack(){
        turnTime=turnDuration=0;
        if(take<=.5f)return;
        axis.set(turn.x,turn.y,turn.z);
        float len=axis.length();
        if(len<.00001f)return;
        if(turn.w<0)axis.negate();
        axis.div(len);
        arc=2*(float)atan2(len,abs(turn.w));
        drift.set(angular);
        // Near a half turn, continue an active spin rather than reverse it
        // to save a couple of degrees. Select the path once, before braking.
        if(arc>rad(173)&&drift.dot(axis)>1.7f){
            axis.negate();arc=rad(360)-arc;
        }
        turnDuration=.19f+.535f*(float)pow(arc/PI,.75);
        if(!held){
            turnDuration=min(1.56f*turnDuration,(take-.5f)*RETURN*.965f);
            slowdown=.18f*smooth(.035f,1.10f,arc)*smooth(.55f,.92f,take);
        }
    }
    static boolean returning(float dt){
        if(turnTime>=turnDuration)return false;
        if(want.x!=0||want.y!=0||want.z!=0){
            turnDuration=0;
            return false;
        }
        turnTime=min(turnDuration,turnTime+dt);
        float u=turnTime/turnDuration;
        // A short acceleration and braking ramp with a constant-speed middle.
        // Leave the last part of the descent for seating the toy on the bar.
        float a=min(u,1-u),edge=.25f;
        float r=a/edge;
        float x=(a<edge?edge*r*r*r*(1-.5f*r):a-.5f*edge)/(1-edge);
        float remaining=u<.5f?1-x:x;
        next.rotationAxis(arc*remaining,axis);
        float carry=drift.length();
        if(carry>.0001f){
            float lag=turnTime*(float)exp(-20*turnTime)*remaining;
            next.premul(rotation.rotationAxis(carry*lag,drift.x/carry,drift.y/carry,drift.z/carry));
        }
        // Keep the correct instantaneous velocity if the mouse takes over.
        rotation.set(turn).conjugate().premul(next);
        angular.set(rotation.x,rotation.y,rotation.z).mul((rotation.w<0?-2:2)/dt);
        if(turnTime==turnDuration)angular.zero();
        turn.set(next);
        return true;
    }

    static void center(){
        turnBack();
        float size=abs(zoom-1);
        float shift=(float)sqrt(panX*panX+panY*panY);
        if(take==0||size+shift<.0001f){
            duration=elapsed=0;
            scale.speed=horizontal.speed=vertical.speed=0;
            return;
        }
        if(elapsed<duration&&zoomGoal==1&&panGX==0&&panGY==0)return;
        elapsed=0;
        initialScale=magnification(zoom);
        duration=.18f+.27f*(float)sqrt(min(1,size*.72f+shift*initialScale*.44f));
        if(!held)duration*=1.32f+.58f*smooth(.08f,.96f,size+.8f*shift);
        scale.begin(zoom-1,duration,scale.speed);
        float rate=scale.speed*(magnification(zoom+.001f)/initialScale-1)*1000;
        horizontal.begin(panX,duration,horizontal.speed+panX*rate);
        vertical.begin(panY,duration,vertical.speed+panY*rate);
    }
    static void advance(float dt){
        // Let go of the wheel (or lose focus) to ease the view back to centre.
        if(!held||button!=2)panGX=panGY=0;
        zoomGoal=max(1f,zoomGoal);
        if(dt<=0)return;
        if(elapsed<duration&&zoomGoal==1&&panGX==0&&panGY==0){
            elapsed=min(duration,elapsed+dt);
            float u=elapsed/duration,v=1-u;
            float remain=v*v*v*(1+3*u+6*u*u);
            float slope=u*v*v*v*(1+3*u);
            zoom=scale.home(zoom,remain,slope,dt,1,1,1f,2.1f);
            // Zoom and pan multiply in projection. Compensate to keep the
            // inspected patch from racing across the screen on the first frame.
            float factor=initialScale/magnification(zoom);
            panX=horizontal.home(panX,remain,slope,dt,factor,0,-.15f,.15f);
            panY=vertical.home(panY,remain,slope,dt,factor,0,-.16f,.16f);
            return;
        }
        duration=0;
        float rate=34-19*smooth(.17f,1,abs(zoom-zoomGoal));
        zoom=scale.follow(zoom,zoomGoal,dt,rate,1f,2.1f);
        panX=horizontal.follow(panX,panGX,dt,24,-rad(6),rad(6));
        panY=vertical.follow(panY,panGY,dt,24,-rad(4),rad(4));
    }
}
