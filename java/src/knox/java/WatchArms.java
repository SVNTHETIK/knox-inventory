package knox.java;

import java.io.*;
import org.joml.Matrix4f;
import org.joml.Vector3f;

// 18 Dec, author. Same skinning and joined fingers as the inspection actor.
final class WatchArms {
    public final float[][] data=new float[4][];
    public final int[][] indices=new int[4][];
    public final Vector3f pad=new Vector3f();
    public final Matrix4f turn=new Matrix4f();
    public final KnoxBarMesh.Picture skin,cloth;
    private final KnoxPlushHandRig left=new KnoxPlushHandRig(),right=new KnoxPlushHandRig();
    private final KnoxPlushHands hand;
    private final KnoxPlushHands palm;
    private float lastLoose;
    private float last=-1;
    WatchArms(File body, File sleeve) throws IOException {
        skin=KnoxBarMesh.upright(body);
        cloth=KnoxBarMesh.upright(sleeve);
        palm=KnoxPlushHands.meshes[0];
        hand=KnoxPlushHands.meshes[1];
        for(int i=0;i<4;i++){
            KnoxPlushHands mesh=KnoxPlushHands.meshes[i];
            boolean r=(i&1)!=0;
            KnoxPlushHandRig rig=i==0?left:i==1?right:new KnoxPlushHandRig();
            rig.fore.set(-1,0,0);rig.back.set(0,0,1);rig.pinky.set(0,1,0);
            rig.arm.set(rig.fore);rig.upperB.set(rig.back);rig.upperC.set(rig.pinky);
            rig.f.set(rig.fore);rig.b.set(rig.back);rig.c.set(rig.pinky);
            if(!r){
                // Ease the left hand down away from the glass after the wrist.
                rig.f.rotateY(-.21f);rig.b.rotateY(-.21f);
            }
            // 18 Dec, author photo. Let the thumb lie beside the index edge.
            rig.flex=r?-.13f:.22f;rig.spread=r?-.225f:.09f;rig.curl=r?.33f:.68f;
            rig.digits();
            data[i]=mesh.stream.clone();
            rig.skin(mesh,data[i]);
            indices[i]=mesh.faces;
        }
    }
    // 18 Dec, author. Let the hanging fingers follow the forearm turn.
    public boolean relax(float loose){
        if(loose==lastLoose)return false;
        lastLoose=loose;
        float bend=-.21f-.085f*loose;
        left.f.set(left.fore).rotateY(bend);left.b.set(left.back).rotateY(bend);
        left.curl=.68f-.36f*loose;
        left.flex=.22f-.13f*loose;left.spread=.09f+.08f*loose;
        left.digits();
        left.skin(palm,data[0]);
        return true;
    }
    public boolean index(float extension,float angle,float roll){
        turn.rotationZ(angle).rotateY(-.455f).rotateX(roll);
        boolean update=last!=extension;
        if(update){
            right.curl=.365f-.055f*extension;
            right.digits();
            right.skin(hand,data[1]);
            last=extension;
        }
        // The negative Y edge of the joined group neighbours the thumb.
        // Track the leading vertex after bending, before rotating the arm.
        float[] p=data[1];
        pad.set(Float.POSITIVE_INFINITY,0,0);
        for(int i=0,k=0;i<p.length;i+=12,k+=11){
            if(hand.bind[k+10]>.74f && p[i+1]<-14 && p[i]<pad.x)
                pad.set(p[i],p[i+1],p[i+2]);
        }
        if(!pad.isFinite())throw new IllegalStateException("index contact");
        turn.transformPosition(pad);
        return update;
    }
}
