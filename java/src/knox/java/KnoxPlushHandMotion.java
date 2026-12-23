package knox.java;

import org.joml.Vector3f;
import static java.lang.Math.*;
import static knox.java.KnoxPlushHandRig.*;
import static knox.java.KnoxPlushInspection.*;

// 13 Dec, bar prototype. A change of pressure patch (paw to belly, tail to
// hip) should not come through as a one-frame flick of the wrist. Follow
// the solved wrist and the actual joint angles with a short velocity memory.
// Keep this independent of live regrips. Synchronize only during pickup.
final class KnoxPlushHandMotion {
    final float[] pose=new float[DOF],speed=new float[DOF],target=new float[DOF];
    final float[] placing=new float[DOF];
    final KnoxPlushHandRig rig=new KnoxPlushHandRig();
    KnoxPlushContact touch;

    void follow(KnoxPlushGrasp grip,float dt,KnoxPlushHands hand,KnoxPlushHands coat){
        KnoxPlushHandRig src=grip.fit.rig;
        Vector3f wrist=grip.origin;
        target[0]=wrist.x;target[1]=wrist.y;target[2]=wrist.z;
        for(int i=ROLL;i<=TILT;i++)target[i]=grip.fit.pose[i];
        target[GRIP]=src.flex*SCALE[GRIP];
        target[SPREAD]=src.spread*SCALE[SPREAD];
        target[CURL]=src.curl*SCALE[CURL];
        if(dt<=0||lift<.01f){
            for(int i=0;i<DOF;i++){pose[i]=target[i];speed[i]=0;}
            return;
        }
        float rate=KnoxPlushGrasp.spin.length()/dt;
        float gain=smooth(.02f,.23f,lift)*(1-smooth(3.2f,5.7f,rate));
        float returning=KnoxPlushFraming.righting();
        gain=mix(gain,1,returning);
        float p=(float)exp(-dt*mix(16+2*rate,21,returning)),beta=(1-p)*(1-p);
        float change=0;
        for(int i=0;i<DOF;i++){
            float error=target[i]-pose[i]-speed[i]*dt;
            speed[i]+=beta*error/dt;
            float limit=i<3?7+returning:4+.75f*returning;
            float raw=error*p*p/limit;
            float offset=limit*raw/(float)sqrt(1+raw*raw)*gain;
            pose[i]=target[i]-offset;
            change=max(change,abs(offset));
        }
        float guided=0;
        float[] applied=pose;
        if(take<1&&take>.51f){
            System.arraycopy(pose,0,placing,0,DOF);
            guided=KnoxPlushReach.guide(grip.sign,placing);
            applied=placing;
        }
        if(change<.01f&&guided==0)return;
        rig.set(applied);
        rig.origin.set(applied[0],applied[1],applied[2]);
        wrist.set(rig.origin);
        rig.elbow(grip.sign,guided);
        rig.skin(hand);rig.skin(coat);
        if(touch==null)touch=new KnoxPlushContact(grip.fit.form);
        touch.press(hand,coat,wrist,grip.release,smooth(0,2,change)*(1-guided));
        if(held&&take>=.641f&&guided>0)seat(grip,wrist,smooth(0,.82f,guided));
    }

    // Before inspection takes over, give the contact solver the pose on
    // screen. At high refresh rates it can otherwise catch a different
    // fold of the tail while following the lift behind the scenes.
    void seat(KnoxPlushGrasp grip,Vector3f wrist,float weight){
        KnoxPlushGripFit fit=grip.fit;
        grip.control.lerp(wrist,weight);
        grip.velocity.mul(1-weight);
        rig.centre.set(wrist).fma(PALM_X,rig.f).fma(PALM_Y,rig.b);
        for(int i=0;i<DOF;i++){
            fit.pose[i]=mix(fit.pose[i],i<3?rig.centre.get(i):placing[i],weight);
            pose[i]=mix(pose[i],i<3?wrist.get(i):placing[i],weight);
            speed[i]*=1-weight;
            fit.velocity[i]*=1-weight;
        }
    }
}
