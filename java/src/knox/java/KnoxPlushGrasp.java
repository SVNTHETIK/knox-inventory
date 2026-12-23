package knox.java;

import java.util.Arrays;
import org.joml.Quaternionf;
import org.joml.Vector3f;
import static java.lang.Math.*;
import static knox.java.KnoxPlushInspection.*;
import static knox.java.KnoxPlushHandRig.*;

// Bar study, 13 Dec. Work in millimetres, relative to the plush pivot.
// A hand closes along its own surface normal. For each point on the toy find
// the first piece of the palm, thumb, fingers or cuff that would touch it.
final class KnoxPlushGrasp {
    static final KnoxPlushGrasp left=new KnoxPlushGrasp(-1),right=new KnoxPlushGrasp(1);
    static final Quaternionf prior=q(),start=q(),change=q(),intermediate=q();
    static final Vector3f spin=new Vector3f(),point=new Vector3f();
    static float clock=-1,phase=1,duration,unload;
    static int moving,last;
    static float[] cloud,world;
    final int sign;
    float release,along,toward;
    final Vector3f trail=new Vector3f(),old=new Vector3f(),velocity=new Vector3f();
    final Vector3f origin=new Vector3f(),control=new Vector3f();
    final KnoxPlushHandMotion motion=new KnoxPlushHandMotion();
    KnoxPlushGripFit fit;
    KnoxPlushContact contact;
    KnoxPlushGrasp(int sign){this.sign=sign;}

    static void init(float[] data,int[] indices){
        KnoxPlushSoftForm.bake(data,indices);
        int n=0;
        float[] points=new float[indices.length*3];
        for(int i=0;i<indices.length;i+=3){
            Vector3f a=vec(data,indices[i]*12).sub(localPivot).mul(S*1000);
            Vector3f b=vec(data,indices[i+1]*12).sub(localPivot).mul(S*1000);
            Vector3f c=vec(data,indices[i+2]*12).sub(localPivot).mul(S*1000);
            int steps=max(1,(int)ceil(max(a.distance(b),max(b.distance(c),c.distance(a)))/6));
            b.sub(a);c.sub(a);
            for(int j=0;j<steps;j++)for(int k=0;k<steps-j;k++){
                if(n+3>points.length)points=Arrays.copyOf(points,points.length*2);
                float u=(float)j/steps,v=(float)k/steps;
                points[n++]=a.x+b.x*u+c.x*v;points[n++]=a.y+b.y*u+c.y*v;points[n++]=a.z+b.z*u+c.z*v;
            }
        }
        cloud=Arrays.copyOf(points,n);world=new float[n];
    }
    static void reset(){
        clock=-1;moving=last=0;phase=1;
    }
    static void solve(Quaternionf rot){
        // Resolve the swept surface, including low frame rates and fast flicks.
        // Narrow features such as a foot or the tail must not cross a thumb
        // between two samples and trap it on the wrong side of the fabric.
        if(clock>=0&&lift>0&&pinch==1&&t>clock){
            float angle=2*(float)acos(clamp(abs(prior.dot(rot)),0,1));
            int steps=min(6,max((int)ceil(angle/.064f),(int)ceil((t-clock)*58)));
            for(int i=steps;i>1;i--){
                intermediate.set(prior).slerp(rot,1f/i).normalize();
                advance(intermediate,clock+(t-clock)/i);
            }
        }
        advance(rot,t);
    }
    static void advance(Quaternionf rot,float now){
        Vector3f b=point;
        for(int i=0;i<cloud.length;i+=3){
            b.set(cloud[i],cloud[i+1],cloud[i+2]).rotate(rot);
            world[i]=b.x;world[i+1]=b.y;world[i+2]=b.z;
        }
        KnoxPlushSoftForm.left.rotate(rot);KnoxPlushSoftForm.right.rotate(rot);
        float dt=clock<0?0:clamp(now-clock,0,.06f);
        clock=now;
        if(dt<=0||lift==0){
            phase=1;moving=last=0;spin.zero();start.set(rot);
        }else{
            change.set(prior).conjugate().premul(rot).normalize();
            spin.set(change.x,change.y,change.z).mul(change.w<0?-2:2);
            float amount=spin.length();
            if(amount>.30f)spin.mul(.30f/amount);
            // Net angular excursion, not cumulative mouse mileage. Rocking around
            // one detail shouldn't make him let go, nor should idle breathing.
            if(lift<=.45f){
                phase=1;moving=last=0;start.set(rot);
            }else if(moving==0){
                float excursion=abs(start.dot(rot));
                // Around a foot or the outer curve of the tail a thumb can
                // run out of reach early. Let go before dragging the wrist
                // around it, only if the other hand has a firm hold.
                boolean stretched=excursion<.962f&&
                    ((right.slipping()&&left.ready())||(left.slipping()&&right.ready()));
                if(held&&lift>.9f&&(excursion<.871f||stretched)&&amount>.10f*dt){
                    float dominant=abs(spin.z)>abs(spin.y)?spin.z:spin.y;
                    if(abs(spin.x)>abs(dominant))dominant=spin.x;
                    moving=last!=0?-last:(dominant>=0?1:-1);
                    // Favour alternating hands. If a thumb has slipped or the
                    // wrist is at the end of its reach, move that hand first.
                    float risk=right.strain()-left.strain();
                    if(abs(risk)>3.6f){
                        KnoxPlushGrasp weaker=risk>0?right:left;
                        if(last!=weaker.sign||!weaker.braced())moving=weaker.sign;
                    }
                    (moving<0?left:right).exchange();
                    phase=0;unload=.04f;duration=mix(.43f,.31f,smooth(1,5,amount/dt));
                    start.set(rot);
                }
            }else{
                float prev=phase;
                phase=min(1,phase+dt/duration);
                if(prev<.44f&&phase>=.44f)start.set(rot);
                if(phase==1){last=moving;moving=0;}
            }
        }
        prior.set(rot);
        if(moving==0){
            left.fit(dt);right.fit(dt);
        }else{
            // Transfer weight first. At a narrow patch keep the second hand
            // closed for the start of the arc, until two pressure zones seat.
            KnoxPlushGrasp support=moving<0?right:left,other=moving<0?left:right;
            support.fit(dt);
            KnoxPlushContact c=support.contact;
            int pads=(c.thumb<=3?1:0)+(c.pad<=3?1:0)+(c.fingers<=3?1:0);
            if(phase<.23f&&pads<2&&other.release<.025f)unload=max(unload,phase);
            other.fit(dt);
        }
    }

    // A thumb can ride briefly over a paw while both the pad and fingers
    // are still planted. Don't lift the same hand again for that alone.
    boolean slipping(){
        return contact.thumb>13&&(last!=sign||max(contact.pad,contact.fingers)>3||contact.thumb>23);
    }
    boolean braced(){
        return contact.thumb<8&&max(contact.pad,contact.fingers)<3&&fit.stretch<18&&contact.delta.lengthSquared()<36;
    }
    boolean ready(){
        return contact.thumb<4&&min(contact.pad,contact.fingers)<3;
    }
    float strain(){
        float gap=max(contact.thumb,max(contact.pad,contact.fingers));
        return max(0,gap)+max(0,fit.stretch-10)*.39f+.45f*contact.delta.length();
    }
    void exchange(){
        // Follow the fabric briefly as the thumb opens, then reach back across
        // its motion. Freeze that tangent for this arc, even on a mouse reversal.
        KnoxPlushHandRig r=fit.rig;
        trail.set(spin.x,spin.y*sign,spin.z*sign).cross(r.centre);
        float scale=1/max(trail.length(),spin.length()*85);
        along=(r.sr*trail.x+r.cr*trail.y)*scale;
        toward=trail.z*scale;
    }
    void fit(float dt){
        int id=sign<0?0:1;
        KnoxPlushHands palm=KnoxPlushHands.meshes[id],sleeve=KnoxPlushHands.meshes[id+2];
        if(fit==null){fit=new KnoxPlushGripFit(palm,sleeve);contact=new KnoxPlushContact(fit.form);}
        KnoxPlushSoftForm form=fit.form;
        float[] seed=fit.seed;
        // The hand under the left foot takes the weight while the other
        // still braces the side. Reverse the transfer on the descent.
        float raised=KnoxPlushReach.cradle(sign);
        float free=smooth(.46f,.92f,lift)*smooth(unload,.47f,phase)*(1-smooth(.47f,.985f,phase));
        release=moving==sign?free:0;
        float prepare=smooth(.46f,.92f,lift)*smooth(0,.35f,phase)*(1-smooth(.52f,1,phase));
        float load=moving==-sign?prepare:0;
        float side=form.up.x*form.up.x,pitch=form.up.z*form.up.z;
        float slant=form.up.x*form.up.y;
        float head=side*max(0,form.up.x);
        // Under a seated toy the left hand carries more weight, the right
        // steadies its side. With the toy horizontal, cradle both ends instead.
        float cradle=raised*smooth(-.16f,.98f,form.up.y);
        float roll=rad(mix(8,24+40*side+14*pitch-28*slant,raised)+(sign<0?42:27)*cradle+5*load);
        float co=(float)cos(roll),si=(float)sin(roll);
        float targetX=91+10*side-7*head-5*load-(sign<0?44:25)*cradle;
        float targetY=mix(-39,-58+slant*52-27*side+pitch*9+form.up.y*6,raised)+sign*3-9*load-(sign<0?43:32)*cradle;
        float tangent=targetX*si+targetY*co;
        float depth=25+form.balance.z*.57f+form.up.x*form.up.z*74*raised+(sign<0?24:22)*cradle;
        float support=-150;
        // A broad patch at the side of the torso, or under the head and rump.
        for(int i=0;i<world.length;i+=3){
            float x=world[i]*sign,y=world[i+1];
            float a=x*si+y*co-tangent,b=world[i+2]-depth;
            support=max(support,x*co-y*si-.013f*(a*a+b*b));
        }
        seed[0]=co*support+si*tangent;
        seed[1]=-si*support+co*tangent;
        seed[2]=depth;
        seed[ROLL]=roll*SCALE[ROLL];
        seed[BANK]=rad(mix(20,38-15*side,raised)-14*cradle+sign*2)*SCALE[BANK];
        seed[TILT]=rad(4-8*cradle+3*side)*SCALE[TILT];
        seed[GRIP]=rad(46)*SCALE[GRIP];
        seed[SPREAD]=rad(42+4*cradle)*SCALE[SPREAD];
        seed[CURL]=rad(38)*SCALE[CURL];
        fit.track(dt,spin,release,load);

        // Start the reach with a slightly open thumb. The supporting hand
        // closes sooner. Both settle into the original pose before lift-off.
        float reach=pinch*(1-pinch);
        float close=pinch+(sign<0?.30f:-.26f)*reach;
        float open=1-close;
        KnoxPlushHandRig rig=fit.rig;
        float transfer=release*(1-2*smooth(.17f,.86f,phase));
        float sweep=transfer*along*12;
        float extend=(float)sin(phase*PI)*release*20+transfer*toward*16;
        // The thumb gives way first. The fingers start to close as the palm
        // settles, before the thumb pins the new patch.
        float thumb=moving==sign?smooth(.46f,.92f,lift)*smooth(unload-.04f,.37f,phase)*(1-smooth(.52f,1,phase)):0;
        rig.flex*=(close-.55f*reach)*(1-thumb*.49f);
        rig.curl*=close*(1-release*.67f);
        rig.spread+=rad(7)*thumb;
        // The supporting hand squeezes lightly before the other palm lifts.
        // Settle back to the fitted pose as the second hand takes weight.
        if(load>0){
            float squeeze=rad(2.4f)*load;
            rig.flex=min(rig.flex+squeeze,KnoxPlushGripFit.HI[GRIP]/SCALE[GRIP]);
            rig.curl=min(rig.curl+squeeze,KnoxPlushGripFit.HI[CURL]/SCALE[CURL]);
        }
        rig.digits();
        float away=20*release+6*thumb;
        rig.origin.add(130*open+co*away+si*sweep+8*thumb,
            (7-44*open)*open-(sign*85-25)*reach-si*away+co*sweep,42*open+extend);

        old.set(control);
        if(dt>0&&release>0){
            trail.set(old).fma(dt*.72f,velocity);
            rig.origin.lerp(trail,(float)exp(-dt*31)*smooth(.02f,.72f,release));
        }
        // Apply the wrist limit to the complete motion, including a change
        // in finger pressure or an ongoing exchange during a fast reversal.
        if(dt>0&&lift>.84f){
            float rate=min(7,spin.length()/dt);
            float maxStep=(720+rate*87+release*150)*dt;
            float distance=rig.origin.distance(old);
            if(distance>.85f*maxStep){
                float excess=(distance/maxStep-.85f)/.15f;
                float allowed=maxStep*(.85f+.15f*excess/(1+excess));
                rig.origin.lerp(old,1-allowed/distance);
            }
        }
        origin.set(rig.origin);
        rig.elbow(sign);
        rig.skin(palm);rig.skin(sleeve);
        if(pinch>.72f){
            contact.press(palm,sleeve,origin,release);
            if(pinch==1){
                float k=(1-release)*.86f;
                fit.pose[0]+=k*contact.delta.x;
                fit.pose[1]+=k*contact.delta.y;
                fit.pose[2]+=k*contact.delta.z;
            }
        }
        control.set(origin);
        if(dt>0)velocity.set(origin).sub(old).mul(1/dt);else velocity.zero();
        motion.follow(this,dt,palm,sleeve);
    }
}
