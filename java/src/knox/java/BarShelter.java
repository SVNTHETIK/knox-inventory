package knox.java;

import static java.lang.Math.*;

/** Collision lattice built once from the actual furniture and walls. One long
 * per 5 cm column. No walk boxes (snow may pass under tables and chairs).
 * Wind through a cell is reduced in the lee of upstream faces. 15 Dec 2026. */
final class BarShelter {
    static final int W=240,D=240,S=W*D;
    static final float UNIT=.05f;
    private static final int HEIGHT=64;
    final long[] solid=new long[S];
    private WinterSeats seats;
    void actors(float[] pose, int[] count, float[] items) {
        if (seats != null) seats.update(pose, count, items);
    }
    long bits(int k) { return seats == null ? solid[k] : solid[k] | seats.solid[k]; }
    boolean actor(int k) { return seats != null && seats.solid[k] != 0; }
    boolean reserved(int k) { return keep[k] || actor(k); }
    final float[] drift=new float[S];
    final float[] extra=new float[S];
    final float[] foot=new float[S];
    private final byte[] wind=new byte[S*16];
    private static int clamp(int x){return min(239,max(0,x));}
    static int cell(float x,float z){
        return clamp((int)(x*20+120))+W*clamp((int)(z*20+160));
    }
    static float midX(int k){return (k%W-119.5f)*UNIT;}
    static float midZ(int k){return (k/W-159.5f)*UNIT;}
    boolean hit(int c,float y){
        return y<drift[c]+extra[c]||y<=0||y>=3.18f||(bits(c)&(1L<<(int)(y*20)))!=0;
    }
    boolean hit(float x,float y,float z){
        return x< -5.965f||x>5.965f||z< -8.001f||z>3.957f||hit(cell(x,z),y);
    }
    float lee(int cell,float height){
        return (wind[(cell<<4)+min(15,max(0,(int)(height*5)))]&255)*(1f/255);
    }
    void include(KnoxBarFrame.Part p){
        if(p.moves!=KnoxBarFrame.STILL||p.outside||p.glass||p.texture==null||p.finish==null)return;
        float[] v=p.data;
        for(int i=0;i<p.indexCount;i+=3){
            int a=p.indices[i]*12,b=p.indices[i+1]*12,c=p.indices[i+2]*12;
            float ax=v[a]*1.22f,ay=v[a+1]*1.22f,az=v[a+2]*1.22f;
            float bx=v[b]*1.22f,by=v[b+1]*1.22f,bz=v[b+2]*1.22f;
            float cx=v[c]*1.22f,cy=v[c+1]*1.22f,cz=v[c+2]*1.22f;
            if(min(ay,min(by,cy))>3.14f||max(ay,max(by,cy))<.001f||max(az,max(bz,cz))< -7.94f)continue;
            // Span the triangle using its shortest side for the inner loop.
            float ab=max(abs(ax-bx),max(abs(ay-by),abs(az-bz)));
            float ac=max(abs(ax-cx),max(abs(ay-cy),abs(az-cz)));
            float bc=max(abs(bx-cx),max(abs(by-cy),abs(bz-cz)));
            boolean snow=p.finish[a/12]==10;
            if(ab<=ac&&ab<=bc)fill(cx,cy,cz,ax,ay,az,bx,by,bz,max(ac,bc),ab,snow);
            else if(ac<=bc)fill(bx,by,bz,ax,ay,az,cx,cy,cz,max(ab,bc),ac,snow);
            else fill(ax,ay,az,bx,by,bz,cx,cy,cz,max(ac,ab),bc,snow);
        }
    }
    private void fill(float ax,float ay,float az,float bx,float by,float bz,float cx,float cy,float cz,
                      float len,float base,boolean snow){
        int steps=1+(int)(len*40);
        for(int i=0;i<=steps;i++){
            float t=(float)i/steps;
            float u=ax+(bx-ax)*t,v=ay+(by-ay)*t,w=az+(bz-az)*t;
            int edge=1+(int)(base*t*40);
            for(int j=0;j<=edge;j++){
                float s=t*j/edge;
                float y=v+(cy-by)*s, z=w+(cz-bz)*s;
                if(y<=.001f||y>3.15f||z< -7.948f||z>3.97f)continue;
                int k=cell(u+(cx-bx)*s,z);
                if(!snow&&y<.051f)liner[k]=max(y,liner[k]);
                if(y<=.021f)continue;
                if(snow&&y<.65f&&z< -5.32f)drift[k]=max(y,drift[k]);
                else solid[k]|=1L<<(int)(y*20);
            }
        }
    }
    void finish(){finish(false);}
    void finish(boolean live){
        // Diffuse the shadow of each obstacle downwind. Air also spills round
        // both sides into the wake, even if a whole column is blocked.
        for(int k=0;k<S;k++){
            long bits=solid[k];
            for(int y=0;y<16;y++){
                int at=k*16+y;
                int prior=at-16*W;
                float open=1;
                if(k>=W&&k%W!=0&&k%W<W-1){
                    int a=wind[prior]&255,b=wind[prior-16]&255,c=wind[prior+16]&255;
                    open=min(1,(a*.67f+(b+c)*.165f+5.6f)/255);
                }
                int hits=Long.bitCount((bits>>>(4*y))&15);
                if(drift[k]>.2f*y+.085f)hits=4;
                if(hits>0)open*=hits>2?.1f:.54f;
                wind[at]=(byte)(open*255);
            }
            if(k>=W&&k<S-W&&k%W>0&&k%W<W-1){
                long n=solid[k-1]|solid[k+1]|solid[k-W]|solid[k+W];
                foot[k]=(n&15)!=0?1:0;
            }
        }
        // The bare viewer keeps its three posed stand-ins. In the live
        // menu an empty seat never stops flakes on an invisible body.
        if (live) seats = new WinterSeats();
        else {
            person(2.7f,-6.95f,1.77f);
            person(-2.31f,-5f,1.37f);
            person(-1.75f,.05f,1.39f);
        }
        markPassages();
    }
    private void person(float x,float z,float tall){
        for(int k=0;k<S;k++){
            float dx=x-midX(k),dz=z-midZ(k);
            if(dx*dx+dz*dz<.044f)solid[k]|=(1L<<(int)(tall*20))-1;
        }
    }
    float ground(int k){return drift[k]+extra[k];}

// Author 16 Dec. One 2D transform per room, shared by every size of litter.
    // The full height of scenery matters: chairs and the underside of a shelf
    // are not valid supports. Fine snow still uses the original 3D grid.
    private final float[] lane=new float[S],flight=new float[S];
    final float[] liner=new float[S];
    final boolean[] keep=new boolean[S];
    private static boolean circle(float x,float z,float r){return x*x+z*z<r*r;}
    // Actor envelopes include outstretched hands, the slumped pose,
    // the smoker's table, radio, raccoon, map and first aid kit.
    boolean protectedArea(float x,float z,float pad){
        return seats!=null&&seats.clearance(x,z,pad+UNIT)<=pad
            ||circle(x+1.81f,z-.21f,.865f+pad)||circle(x+2.32f,z+5,.67f+pad)
            ||circle(x-2.70f,z+6.95f,.48f+pad)||circle(x+1.25f,z+5,.69f+pad)
            ||circle(x-2.25f,z+4.3f,.69f+pad)||(z>.24f-pad&&x> -3.72f-pad&&x<4.08f+pad)
            ||(z>-.035f-pad&&x> -3.47f-pad&&x< -.95f+pad);
    }
    private void markPassages(){
        for(int k=0;k<S;k++){
            float x=midX(k),z=midZ(k);
            boolean guard=protectedArea(x,z,0);
            keep[k]=guard;
            boolean post=(solid[k]&0x7fffffffffffeL)!=0;
            // Cut the sill out of the approach above it, not out of the snow grid.
            if(z< -7.71f&&x>.77f&&x<2.32f)post=false;
            boolean avoid=guard||z>.26f||abs(x)>5.89f;
            lane[k]=avoid||post?0:4;
            flight[k]=avoid||(post&&(solid[k]&0x7fffffffffff0L)!=0)?0:4;
        }
        transform(lane);transform(flight);
    }
    private void transform(float[] lane){
        // Two chamfer scans. Divide out the worst octile overestimate and
        // allow half a cell at each end of the swept circle.
        for(int dir=1;dir>=-1;dir-=2){
            for(int i=0;i<S;i++){
                int k=dir==1?i:S-1-i,prev=k-dir*W;
                if(lane[k]==0)continue;
                float d=lane[k-dir]+UNIT;
                if(prev>=0&&prev<S)d=min(d,min(lane[prev]+UNIT,
                        min(lane[prev-1],lane[prev+1])+.07071f));
                lane[k]=min(d,lane[k]);
            }
        }
        for(int i=0;i<S;i++)lane[i]=max(0,lane[i]*.9238f-.071f);
    }
    float free(int k){return seats==null?lane[k]:seats.clearance(midX(k),midZ(k),lane[k]);}
    float air(int k){return seats==null?flight[k]:seats.clearance(midX(k),midZ(k),flight[k]);}
    float floorAt(float x,float z){
        int k=cell(x,z);
        return max(liner[k],ground(k));
    }
    private org.joml.Matrix4f sight;
    private float ex=-2.7f,ey=1.6f,ez=3.12f;
    void sight(org.joml.Matrix4f projection,org.joml.Vector3f eye){
        sight=projection;ex=eye.x*1.22f;ey=eye.y*1.22f;ez=eye.z*1.22f;
    }
    // A solid wall can hide a launch even when the camera frustum includes
    // the whole porch. Project the entire swept cube onto the three openings.
    // Use the nearest and furthest face; linear extrema are at the corners.
    boolean hidden(float x,float y,float z,float r){
        if(sight!=null&&!sight.testSphere(x/1.22f,y/1.22f,z/1.22f,r/1.22f))return true;
        if(ez<=-7.98f||z+r>=-8.05f)return false;
        float a=(ez+8)/(ez-z+r),b=(ez+8)/(ez-z-r);
        float lo=ex+min((x-r-ex)*a,(x-r-ex)*b);
        float hi=ex+max((x+r-ex)*a,(x+r-ex)*b);
        float low=ey+min((y-r-ey)*a,(y-r-ey)*b);
        float top=ey+max((y+r-ey)*a,(y+r-ey)*b);
        return (lo>2.43f||hi<.57f||low>2.54f||top<.81f)
            &&(lo>-.66f||hi< -2.24f||low>2.54f||top<.81f)
            &&(lo>4.44f||hi<3.28f||low>2.19f);
    }

}
