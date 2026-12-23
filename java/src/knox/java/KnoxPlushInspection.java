package knox.java;

import static java.lang.Math.*;
import static knox.java.KnoxBarFrame.U;
import knox.java.KnoxBarFrame.Part;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.joml.Quaternionf;
import java.io.File;
import java.util.Arrays;
import java.util.concurrent.CompletableFuture;

// 13 Dec, author. One bar at a time. Input and posing belong to the menu thread.
// Only the immutable mesh goes to the worker, only the queued pose goes to GL.
final class KnoxPlushInspection {
    static int w,h,button=-1,previous;
    static boolean held,spun;
    static double mouseX,mouseY,lastDown=-2;
    static float t,lift,take,zoom=1,zoomGoal=1,panX,panY,panGX,panGY;
    static final Quaternionf turn=new Quaternionf(),want=new Quaternionf(),orient=new Quaternionf(),viewRot=new Quaternionf();
    static final Matrix4f model=new Matrix4f(),pv=new Matrix4f();
    static final Vector3f center=new Vector3f(),localPivot=new Vector3f(.012f,.148f,.002f),eye=new Vector3f();
    static final Vector3f home=new Vector3f();
    static final float S=.82f/U;
    static float restYaw, pinch, light, distance;
    static float[] data,posed;
    static int[] indices;
    static Part toy;
    static float rad(float d){return d*.01745329252f;}
    static float clamp(float a,float l,float h){return max(l,min(h,a));}
    static float mix(float a,float b,float s){return a+(b-a)*s;}
    static float smooth(float a,float b,float x){float v=clamp((x-a)/(b-a),0,1);return v*v*(3-2*v);}
    static Vector3f v(float x,float y,float z){return new Vector3f(x,y,z);}
    static Quaternionf q(){return new Quaternionf();}
    static Vector3f copy(Vector3f a){return new Vector3f(a);}
    static Vector3f vec(float[] a,int i){return v(a[i],a[i+1],a[i+2]);}

    private static CompletableFuture<Void> work = CompletableFuture.completedFuture(null);
    private static float[] cached;
    private static int[] triangles;
    static boolean active;

    static void prepare(KnoxBarFrame room, File rig) {
        Part p=room.plush();
        if(p==null)return;
        try {
            float[] vertices=Arrays.copyOf(p.data,p.size);
            int[] faces=Arrays.copyOf(p.indices,p.indexCount);
            room.dress(KnoxPlushHands.create(rig),vertices);
            if(!Arrays.equals(vertices,cached)||!Arrays.equals(faces,triangles)){
                cached=vertices;
                triangles=faces;
                // Serialise even a quick Tab out and back while the contact fields are baking.
                work=work.handleAsync((unused,error)->{
                    KnoxPlushGrasp.init(vertices,faces);
                    return null;
                });
            }
            data=vertices;
            posed=data.clone();
            indices=faces;
            p.base.getTranslation(home).div(U);
            restYaw=(float)atan2(p.base.m20(),p.base.m00());
            toy=p;
        }catch(Exception e){
            System.out.println("[Knox] raccoon inspection unavailable: "+e);
            stop();
        }
    }

    static void stop(){
        if(button==2)KnoxCursor.hide(false);
        toy=null;data=posed=null;indices=null;
        active=held=false;button=-1;previous=0;lastDown=-2;
        lift=pinch=take=t=panX=panY=panGX=panGY=0;
        zoom=zoomGoal=1;want.identity();turn.identity();angular.zero();
        KnoxPlushFraming.duration=KnoxPlushFraming.turnDuration=KnoxPlushFraming.lowering=0;
        KnoxPlushFraming.scale.speed=KnoxPlushFraming.horizontal.speed=KnoxPlushFraming.vertical.speed=0;
        KnoxPlushGrasp.reset();
    }

    static void forget(){
        stop();
        if(cached==null)return;
        cached=null;triangles=null;
        work=work.handle((unused,error)->{
            KnoxPlushSoftForm.phi=KnoxPlushSoftForm.shell=KnoxPlushGrasp.cloud=KnoxPlushGrasp.world=null;
            return null;
        });
    }

    static void capture(KnoxBarFrame.Grip grip,float[] focus){
        grip.toy.set(model);
        grip.copy(0,posed);
        grip.visible=pinch>0;
        if(grip.visible){
            grip.arms.set(KnoxPlushHands.placement);
            for(int i=0;i<4;i++)grip.copy(i+1,KnoxPlushHands.meshes[i].stream);
        }
        focus[0]=focus[1]=.5f;
        focus[2]=KnoxPlushReach.approach();focus[3]=.39f;focus[4]=distance;
    }

    // 0 misses, 1 points at the plush, 2 owns the view through the last set-down frame.
    static int step(float[] c,int width,int height,double x,double y,boolean start,
                    int buttons,int keys,int wheel,float dt){
        if(toy==null||!work.isDone())return 0;
        if(c==null||width<1||height<1)return active?2:0;
        w=width;h=height;
        if(work.isCompletedExceptionally())work.join();
        if(!active){
            pv.setPerspective(rad(c[0]),w/(float)h,.1f,200)
                .lookAt(c[1],c[2],c[3],c[4],c[5],c[6],0,1,0);
            model.set(toy.base);
            if(!hit(x,y))return 0;
            if(!start)return 1;
            mouseX=x;mouseY=y;previous=buttons;
            toggle();active=true;
        }else if(held){
            move(x,y);
            for(int i=0;i<3;i++){
                int bit=1<<i;
                if(((previous^buttons)&bit)!=0)click(i,(buttons&bit)!=0);
            }
            if(held&&(keys&64)!=0)toggle();
            if(held&&(keys&128)!=0&&(previous&128)==0)reset();
            previous=buttons|(keys&128);
            scroll(wheel);
        }
        tick(clamp(dt,0,.05f),keys);
        if(!held&&take<=0){
            active=false;KnoxPlushGrasp.reset();
            return 0;
        }
        scene(c);
        KnoxPlushHands.solve();
        return 2;
    }
    static void reset(){
        KnoxPlushFraming.center();
        want.identity();zoomGoal=1;panGX=panGY=0;
    }
    static void toggle(){
        held=!held;button=-1;if(held)angular.zero();KnoxPlushFraming.travel();reset();
    }
    static void click(int key,boolean down){
        if(!down){
            if(button==key){if(key==1&&!spun&&held)toggle();button=-1;}
            return;
        }
        if(!held)return;
        if(key==0&&t-lastDown<.29&&take>=.99f){reset();lastDown=-2;return;}
        if(key==0)lastDown=t;
        button=key;spun=false;
    }
    static void move(double x,double y){
        float dx=(float)(x-mouseX),dy=(float)(y-mouseY);mouseX=x;mouseY=y;
        if(!held||button<0||take<.65f||(dx==0&&dy==0))return;
        if(button==0)KnoxPlushFraming.resumeTurn();
        if(button==1){if(abs(dx)+abs(dy)>.3f)spun=true;return;}
        float k=3.9f/h/zoom;
        if(abs(dx)+abs(dy)>.3f)spun=true;
        if(button==0){if(spun)lastDown=-2;want.rotateLocalY(dx*k).rotateLocalX(dy*k).normalize();}
        else if(button==2){
            // Angle offsets belong to the camera only. The toy and elbows stay put.
            panGX=clamp(panGX+dx*.42f/h,-rad(6),rad(6));
            panGY=clamp(panGY-dy*.42f/h,-rad(4),rad(4));
        }
    }
    static void scroll(double y){
        if(!held||y==0||(y<0&&zoomGoal<=1f))return;
        KnoxPlushFraming.resumeView();
        zoomGoal=clamp(zoomGoal*(float)pow(1.13,y),1f,2.1f);
    }
    private static final Matrix4f inv=new Matrix4f();
    private static final Vector3f o=new Vector3f(),d=new Vector3f(),cross=new Vector3f(),rel=new Vector3f();
    private static final Vector3f a=new Vector3f(),b=new Vector3f(),c=new Vector3f();
    static boolean hit(double x,double y){
        inv.set(pv).mul(model).invert();
        inv.transformProject(o.set((float)(2*x/w-1),(float)(1-2*y/h),-1));
        inv.transformProject(d.set((float)(2*x/w-1),(float)(1-2*y/h),.5f)).sub(o).normalize();
        if(rel.set(localPivot).sub(o).cross(d).lengthSquared()>.24f*.24f)return false;
        for(int i=0;i<indices.length;i+=3){
            int j=indices[i]*12,k=indices[i+1]*12,l=indices[i+2]*12;
            a.set(data[j],data[j+1],data[j+2]);b.set(data[k],data[k+1],data[k+2]);c.set(data[l],data[l+1],data[l+2]);
            b.sub(a);c.sub(a);cross.set(d).cross(c);
            float det=b.dot(cross);
            if(abs(det)<1e-10f)continue;
            float u=rel.set(o).sub(a).dot(cross)/det;
            if(u<0||u>1)continue;
            float v=rel.cross(b).dot(d)/det;
            if(v>=0&&u+v<=1&&rel.dot(c)/det>0)return true;
        }
        return false;
    }
    static final Vector3f angular=new Vector3f(),desired=new Vector3f();
    static final Quaternionf difference=q();
    static void rotate(float dt,float blend){
        // Keep the full input target. Very fast swipes and a reset from
        // upside down need a short braking distance before changing direction.
        difference.set(turn).conjugate().premul(want).normalize();
        desired.set(difference.x,difference.y,difference.z);
        float len=desired.length();
        if(dt<=0)return;
        float rate=6.1f*(held?smooth(.66f,.84f,take):1);
        float angle=2*(float)atan2(len,abs(difference.w));
        float velocity=min(rate,angle*blend/dt);
        if(len>1e-8f)desired.mul(copySign(velocity/len,difference.w));else desired.zero();
        desired.sub(angular);
        float acceleration=116*dt;
        if(desired.lengthSquared()>acceleration*acceleration)desired.normalize(acceleration);
        angular.add(desired);
        float speed=angular.length();
        if(speed>1e-7f)
            turn.premul(difference.rotationAxis(speed*dt,angular.x/speed,angular.y/speed,angular.z/speed)).normalize();
    }
    static void tick(float dt,int keys){
        float blend=1-(float)exp(-dt*17);
        if(dt<=0)return;
        KnoxPlushFraming.approach(dt);
        if(held){
            int dx=(keys&1)-((keys>>1)&1);
            int dy=((keys>>2)&1)-((keys>>3)&1);
            int dz=((keys>>4)&1)-((keys>>5)&1);
            if(dx!=0||dy!=0||dz!=0)KnoxPlushFraming.resumeTurn();
            want.rotateLocalY(dx*dt*2).rotateLocalX(dy*dt*2).rotateLocalZ(dz*dt*2).normalize();
        }
        if(!held&&take<=.5f){turn.identity();angular.zero();}
        else if(!KnoxPlushFraming.returning(dt))rotate(dt,blend);
        KnoxPlushFraming.advance(dt);
        t+=dt;
    }

    private static final Quaternionf sit=q(),look=q(),rotation=q(),inverse=q();
    private static final Quaternionf neutral=q().rotateX(rad(9)).rotateY(rad(-23));
    private static final Vector3f seat=new Vector3f(),near=new Vector3f(),close=new Vector3f(),hold=new Vector3f();
    static void scene(float[] camera){
        KnoxPlushReach.opening.set(camera[1],camera[2],camera[3]).div(U);
        KnoxPlushReach.bar.set(camera[4],camera[5],camera[6]).div(U).sub(KnoxPlushReach.opening).normalize();
        float walk=KnoxPlushReach.approach();
        lift=KnoxPlushReach.elevation();
        pinch=KnoxPlushReach.close();

        float sway=(float)sin(t*1.52)*.0035f;
        sit.rotationY(restYaw);
        seat.set(localPivot).mul(S).rotate(sit).add(home);
        // The eye leans toward the counter, then the wrists bring the plush into focus.
        float yaw=rad(-17.2f+lift*4), pitch=rad(-26f+lift*12);
        viewRot.rotationY(yaw).rotateX(pitch);
        // Interpolate the pickup in a fixed reference orientation. Interpolating
        // directly to a moving target flips at the half turn during the lift.
        look.set(viewRot).mul(neutral).rotateZ(sway*.85f);
        orient.set(sit).slerp(look,lift);
        if(lift>0)orient.premul(rotation.set(viewRot).mul(turn).mul(inverse.set(viewRot).conjugate())).normalize();
        near.set(0,0,.895f).rotate(viewRot).add(home.x,home.y+.148f,home.z);
        close.set(-2.78f,1.708f+sway,2.07f);
        near.lerp(close,lift);
        eye.set(KnoxPlushReach.opening).lerp(near,walk);
        float z=KnoxPlushFraming.distanceFor(zoom);
        hold.set(0,.013f+sway*.7f,-z).rotate(viewRot).add(eye);
        center.set(seat).lerp(hold,lift);
        // Keep the cuff above the counter as the hands rotate out from
        // under the plush. Fade in the clearance on an interrupted pickup.
        float clearance=held?0:.016f*smooth(0,.22f,KnoxPlushFraming.lowering);

        float arc=(.038f+clearance)*(float)sin(lift*PI);
        center.y+=arc;
        Vector3f target=KnoxPlushReach.gaze(seat,arc);
        model.translation(center.x*U,center.y*U,center.z*U).rotate(orient).scale(.82f).translate(-localPivot.x,-localPivot.y,-localPivot.z);
        float fov=mix(32,32/zoom,lift);
        if(w<h)fov=mix(camera[0],(float)toDegrees(2*atan(tan(rad(fov)*.5)*h/w)),walk);
        camera[0]=fov;
        camera[1]=eye.x*U;camera[2]=eye.y*U;camera[3]=eye.z*U;
        // Leave the reach solver's aim and the wrist frame unchanged.
        if(lift>0&&(panX!=0||panY!=0)){
            // Extend the view to the edges of the plush as the lens narrows.
            float amount=smooth(.65f,1f,lift)*mix(1f,1.75f,smooth(1f,2.1f,zoom));
            target=near.set((float)tan(panX*amount),(float)tan(panY*amount),0)
                .rotate(viewRot).add(target);
        }
        camera[4]=target.x*U;camera[5]=target.y*U;camera[6]=target.z*U;
        pv.setPerspective(rad(fov),w/(float)h,.1f,200)
            .lookAt(camera[1],camera[2],camera[3],camera[4],camera[5],camera[6],0,1,0);
        distance=center.distance(eye)*U;
        light=smooth(.22f,.91f,take);
        // 19 Dec, author. Gently lift the plush tint before finger contact shadows.
        float gain=1f+2f*light;
        for(int i=0;i<posed.length;i+=12){
            posed[i+8]=data[i+8]*gain;posed[i+9]=data[i+9]*gain;posed[i+10]=data[i+10]*gain;
        }
    }

    static void check(boolean ok,String what){if(!ok)throw new IllegalStateException(what);}
}
