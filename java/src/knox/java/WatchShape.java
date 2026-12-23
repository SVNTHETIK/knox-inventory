package knox.java;

import java.util.ArrayList;
import org.joml.Vector3f;
import static java.lang.Math.*;
import static org.lwjgl.opengl.GL33.*;

// Only the watch is generated. The four arm parts retain their original UVs.
final class WatchShape {
    final ArrayList<float[]> verts=new ArrayList<>();
    final ArrayList<Integer> indices=new ArrayList<>();
    final Vector3f a=new Vector3f(),b=new Vector3f(),normal=new Vector3f();
    int vao,vbo,ebo,n;
    void point(double x,double y,double z){
        verts.add(new float[]{(float)x,(float)y,(float)z,0,0,0});
    }
    void tri(int i,int j,int k){
        indices.add(i);indices.add(j);indices.add(k);
        float[] p=verts.get(i);
        a.set(verts.get(j)).sub(p[0],p[1],p[2]);
        b.set(verts.get(k)).sub(p[0],p[1],p[2]);
        a.cross(b,normal);
        if(normal.lengthSquared()<1e-14)return;
        normal.normalize();
        add(p);add(verts.get(j));add(verts.get(k));
    }
    void add(float[] p){p[3]+=normal.x;p[4]+=normal.y;p[5]+=normal.z;}
    void ring(int n,boolean reverse){
        int base=verts.size()-2*n;
        for(int i=0;i<n;i++){
            int u=base+i,v=base+(i+1)%n;
            if(reverse){tri(u,v,u+n);tri(v,v+n,u+n);}
            else {tri(u,u+n,v);tri(v,u+n,v+n);}
        }
    }
    // 18 Dec, author. The dial now uses the room's ordinary texture channel.
    private boolean printed;
    float wallTop;
    private int rails,rings;
    WatchShape dial(){
        printed=true;
        return box(37,32,1,2.1,.38);
    }
    WatchShape box(double width,double height,double depth,double rad,double bevel){
        wallTop=(float)(depth*.5-bevel);
        for(int k=0;k<3;k++){
            double z=depth*.5-(k==0?depth:k==1?bevel:0);
            double r=rad-(k==2?bevel:0);
            for(int j=0;j<4;j++)for(int i=0;i<2;i++){
                double angle=(j+i)*PI/2;
                point((j==1||j==2?-1:1)*(width*.5-rad)+r*cos(angle),
                    (j>=2?-1:1)*(height*.5-rad)+r*sin(angle),z);
            }
            if(k>0)ring(8,true);
        }
        for(int i=1;i<7;i++){tri(0,i+1,i);tri(16,16+i,17+i);}
        return upload();
    }
    // Angular shoulders, recessed key seats and flared strap mounts.
    WatchShape housing(){
        double[][] outline={{25,4},{22.6,6.6},{22.6,15},{16.5,20.8},{14.5,20.8},
            {12,23},{-12,23},{-14.5,20.8},{-17.5,20.8},{-24,14.3},
            {-24,7},{-22.8,5.5},{-22.8,-5.5},{-24,-7},{-24,-14.3},
            {-17.5,-20.8},{-14.5,-20.8},{-12,-23},{12,-23},{14.5,-20.8},
            {16.5,-20.8},{22.6,-15},{22.6,-6.6},{25,-4}};
        wallTop=25;
        int n=outline.length;
        for(int k=0;k<3;k++){
            double scale=k==2?.91:1;
            for(double[] q:outline)point(q[0]*scale,q[1]*scale,k==0?17:k==1?25:28);
            if(k!=0)ring(n,true);
        }
        point(0,0,17);point(0,0,28);
        for(int i=0;i<n;i++){
            int next=(i+1)%n;
            tri(3*n,next,i);tri(3*n+1,2*n+i,2*n+next);
        }
        return upload();
    }
    WatchShape band(){
        // Follow the wrist taper continuously through the two bends. Each
        // raised tread is moulded into the strap and dies into the edge rails.
        double[][] section={{-12,-2},{-12,-.45},{-11.4,0},{-10.4,0},{-9.6,1},
            {0,1},{9.6,1},{10.4,0},{11.4,0},{12,-.45},{12,-2}};
        double[][] path={{0,21.6,0},{22,21.6,0},{23.1,21.6,0},{23.6,21.6,1},
            {24.9,21.6,1},{25.4,21.6,0},{26.4,21.6,0},{26.9,21.55,1},
            {28.2,21.35,1},{28.7,21.2,0},{29.55,20.9,0},{30,20.65,1},
            {31,19.8,1},{31.3,19.4,0},{31.8,18.55,0},{32,18,1},
            {32.3,16.75,1},{32.36,16.2,0},{32.45,14,0},{32.45,-9,0},
            {31,-14,0},{27,-18,0},{21,-21,0},{12,-22.8,0},{0,-23.4,0}};
        int n=section.length;
        rails=n;rings=path.length-1;
        for(int side=1;side>=-1;side-=2){
            // Travel down one side and back up the other. Each centre
            // occurs once, with a horizontal tangent on the symmetry plane.
            for(int step=0;step<rings;step++){
                int i=side>0?step:rings-step;
                double[] q=path[i],before=path[max(0,i-1)],after=path[min(rings,i+1)];
                double dy=after[0]-before[0],dz=after[1]-before[1],d=hypot(dy,dz);
                if(i==rings){dy=-1;dz=0;d=1;}
                for(double[] rail:section){
                    double x=rail[0],u=x/12;
                    double relief=rail[1]==1?.72*q[2]:rail[1];
                    // Keep the first bars square to the lugs. The taper starts
                    // at the shoulder and reaches full width around the wrist.
                    double taper=min(1,max(0,(q[0]-26)/6.45));
                    double y=side*(q[0]-1.56*u*taper-relief*dz/d);
                    double z=q[1]*(1-.052*u)+relief*dy/d;
                    point(x,y,z);
                }
                if(verts.size()>n)ring(n,true);
            }
        }
        // Share the first rail so the closure shares its normals too.
        int last=verts.size()-n;
        for(int j=0;j<n;j++){
            int next=(j+1)%n;
            tri(last+j,last+next,j);
            tri(last+next,next,j);
        }
        return upload();
    }
    WatchShape upload(){
        int stride=8;
        float[] raw=new float[verts.size()*stride];int o=0;
        for(float[] p:verts){
            System.arraycopy(p,0,raw,o,6);
            if(printed){
                raw[o+6]=.5f+p[0]/37;
                raw[o+7]=.5f-p[1]/32;
            }else if(rails!=0){
                // Keep dirt in the moulded grooves as the strap bends.
                int ring=o/stride/rails;
                raw[o+6]=.5f+p[0]/24;
                raw[o+7]=abs(ring-rings)/(2f*rings);
            }else{
                // 19 Dec, author. Unfold the vertical walls outwards from
                // the shoulder so a chipped texel cannot span the full depth.
                float scale=1+max(0,wallTop-p[2])/22f;
                raw[o+6]=.5f+p[0]*scale/WatchWear.CASE_W;
                raw[o+7]=.5f-p[1]*scale/WatchWear.CASE_H;
            }
            o+=stride;
        }
        int[] ix=indices.stream().mapToInt(Integer::intValue).toArray();
        return upload(raw,ix,stride);
    }
    WatchShape upload(float[] raw,int[] ix,int stride){
        n=ix.length;
        vao=glGenVertexArrays();vbo=glGenBuffers();ebo=glGenBuffers();
        glBindVertexArray(vao);glBindBuffer(GL_ARRAY_BUFFER,vbo);
        glBufferData(GL_ARRAY_BUFFER,raw,GL_STATIC_DRAW);
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER,ebo);glBufferData(GL_ELEMENT_ARRAY_BUFFER,ix,GL_STATIC_DRAW);
        glEnableVertexAttribArray(0);glVertexAttribPointer(0,3,GL_FLOAT,false,4*stride,0L);
        glEnableVertexAttribArray(1);glVertexAttribPointer(1,3,GL_FLOAT,false,4*stride,12L);
        if(stride>=8){
            glEnableVertexAttribArray(2);glVertexAttribPointer(2,2,GL_FLOAT,false,4*stride,24L);
        }
        glBindVertexArray(0);glBindBuffer(GL_ARRAY_BUFFER,0);
        verts.clear();indices.clear();return this;
    }
    void close(){glDeleteBuffers(vbo);glDeleteBuffers(ebo);glDeleteVertexArrays(vao);}
}
