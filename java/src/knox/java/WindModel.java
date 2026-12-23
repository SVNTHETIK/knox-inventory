package knox.java;

import static knox.java.WindLitter.*;
import static java.lang.Math.*;
import static knox.java.KnoxBarFrame.U;
import static knox.java.Blizzard.sine;
import java.nio.FloatBuffer;
import org.lwjgl.BufferUtils;

/** One indexed mesh, stable vertex identities for deformation vectors.
 * Only positions and normals change. The bag has two stitched panels, a
 * hollow mouth and two separate soft handles. Author 15 Dec 2026. */
final class WindModel {
    static final String PRINT="knox.blizzard.paper";
    static final int MOVE=13;
    private static final float PI=(float)Math.PI;
    private static final int STRIDE=12;
    private static final int VERTICES=2992;
    private final float[] data=new float[VERTICES*STRIDE];
    private final int[] index=new int[VERTICES*6];
    private final byte[] finish=new byte[VERTICES];
    final int[] first=new int[COUNT+1],start=new int[COUNT+1];
    private final boolean[] drawn=new boolean[COUNT];
    final KnoxBarFrame.Part part=new KnoxBarFrame.Part();
    final FloatBuffer upload;
    private int vertex,element;
    private Body q;
    private boolean layout,inkChanged;
    private final int[] printed=new int[COUNT];
    private float bagX,bagZ;
    private float r,g,b,gloss;
    WindModel(WindLitter litter){
        java.util.Arrays.fill(printed,-1);
        layout=true;
        for(int i=0;i<COUNT;i++){
            first[i]=vertex;start[i]=element;
            q=litter.pieces[i];shape();
        }
        layout=false;
        first[COUNT]=vertex;start[COUNT]=element;
        part.moves=MOVE;part.hidden=true;part.texture=PRINT;
        part.data=data;part.size=vertex*STRIDE;part.indices=index;part.indexCount=element;part.finish=finish;
        upload=BufferUtils.createFloatBuffer(part.size);
    }
    private void colour(float red,float green,float blue,float coat){
        r=red;g=green;b=blue;gloss=coat;
    }
    private void point(float x,float y,float z,float u,float v,int tile,int material,float tint){
        int at=vertex*STRIDE;
        if(layout||inkChanged){
            // Slot 7 is plain metal on the ends of the rolling can.
            if(tile==7)v=.83f+.14f*v;
            else if(q.print>=0)tile=q.print;
            data[at+6]=(tile%8+(u*.943f+.0285f))*.125f;
            data[at+7]=(tile/8+(v*.945f+.0275f))/4.5f;
            data[at+8]=r*tint;data[at+9]=g*tint;data[at+10]=b*tint;data[at+11]=gloss;
            finish[vertex]=(byte)material;
        }
        if(!layout){
            if(q.kind==BAG){x*=bagX;z*=bagZ;}
            float px=q.x+q.basis.m00()*x+q.basis.m10()*y+q.basis.m20()*z;
            float py=q.y+q.basis.m01()*x+q.basis.m11()*y+q.basis.m21()*z;
            float pz=q.z+q.basis.m02()*x+q.basis.m12()*y+q.basis.m22()*z;
            // Use the rounded draw coordinates for both lookups: exactly on
            // a cell edge the float converted to scene units can round across.
            data[at]=U*px;data[at+2]=U*pz;
            float plane=-1;
            if(py<.73f&&!q.incoming){
                float floor=lattice.floorAt(data[at]*1.22f,data[at+2]*1.22f);
                plane=floor+.00165f;
                if(q.kind!=CAN&&q.crease>0)py+=(floor-q.restFloor)*q.crease;
                if(q.kind==BAG)plane+=abs(q.basis.m11())*film;
            }
            data[at+1]=U*max(plane,py);
            data[at+3]=data[at+4]=data[at+5]=0;
        }
        vertex++;
    }
    private BarShelter lattice;
    private void tri(int a,int b,int c){
        index[element++]=a;index[element++]=b;index[element++]=c;
    }
    private void grid(int base,int cols,int rows,boolean reverse){
        if(!layout)return;
        for(int j=0;j<rows;j++)for(int i=0;i<cols;i++){
            int a=base+(cols+1)*j+i,b=a+1,c=a+cols+1,d=c+1;
            if(reverse){tri(a,b,c);tri(b,d,c);}
            else{tri(a,c,b);tri(c,d,b);}
        }
    }
    private void normals(int k){
        for(int i=start[k];i<start[k+1];i+=3){
            int a=index[i]*STRIDE,b=index[i+1]*STRIDE,c=index[i+2]*STRIDE;
            float x=data[b]-data[a],y=data[b+1]-data[a+1],z=data[b+2]-data[a+2];
            float dx=data[c]-data[a],dy=data[c+1]-data[a+1],dz=data[c+2]-data[a+2];
            float nx=y*dz-z*dy,ny=z*dx-x*dz,nz=x*dy-y*dx;
            data[a+3]+=nx;data[b+3]+=nx;data[c+3]+=nx;
            data[a+4]+=ny;data[b+4]+=ny;data[c+4]+=ny;
            data[a+5]+=nz;data[b+5]+=nz;data[c+5]+=nz;
        }
        for(int i=first[k];i<first[k+1];i++){
            int at=i*STRIDE+3;
            float x=data[at],y=data[at+1],z=data[at+2],len=x*x+y*y+z*z;
            if(len<1.e-21f){data[at]=0;data[at+1]=1;data[at+2]=0;}
            else{float inv=1/(float)sqrt(len);data[at]*=inv;data[at+1]*=inv;data[at+2]*=inv;}
        }
    }
    private void shape(){
        switch(q.kind){
            case BAG -> bag();
            case CAN -> can();
            default -> sheet();
        }
    }
    private void sheet(){
        boolean foil=q.kind==FOIL,slip=q.kind==TICKET;
        int cols=slip?3:foil?5:8;
        int design=q.print;
        // Keep every silhouette within its original swept radius.
        float sx=switch(design){
            case 4,21 -> .73f;case 12,15,19,24,27 -> .85f;
            case 23,30 -> .61f;default -> 1;
        };
        float sz=switch(design){
            case 16 -> .47f;case 17,18,28 -> .72f;case 20,22 -> .48f;
            case 4,11,13,14,19,21,24,29 -> .82f;case 23 -> .61f;default -> 1;
        };
        float stiffness=switch(design){
            case 16,17,20,22,28,31 -> .25f;case 14,21,24 -> .54f;default -> 1;
        };
        // Author 16 Dec. The ridge follows the bleached line baked on the print.
        // On landing keep the bent lip above the floor on either face.
        float face=1+q.crease*((q.basis.m11()<0?-1:1)-1);
        float spine=.5f+(design%3-1)*(30f/256),cross=(104+(design%4)*19)/256f;
        int base=vertex;
        if(foil&&design!=31)colour(.95f,.97f,.92f,.78f);
        else colour(.97f,.94f,.87f,.027f);
        for(int j=0;j<=10;j++){
            float v=j*.1f;
            for(int i=0;i<=cols;i++){
                float u=i/(float)cols,x=(u-.5f)*q.width,z=(v-.5f)*q.length;
                float fold=abs(u-.47f)*2;
                float ripple=q.kind==NEWS?.0063f:.0025f;
                float bend=fold*(.67f+.28f*sine(q.flutter+v*4.2f))*ripple;
                if(j==0||j==10)z+=ripple*sine(i*4.73f+q.slot);
                if(foil){
                    bend+=.009f*sine(v*20+u*5.24f)*(.52f+.48f*sine(u*13+v*6));
                    bend+=.0036f*sine(u*9+v*38);
                }else if(slip){
                    z-=v*v*v*v*.014f;
                    bend+=.009f*(1-v)*(1-v);
                }else{
                    // Dog-eared corners, a tear out of one side and a centre fold.
                    if(j==0&&i==0&&(design&1)==0){bend+=.017f;x+=.014f;z+=.016f;}
                    if(j==3&&i==cols&&(design==2||design==13))x-=.023f;
                    if(j==8&&i==0&&(design==1||design==19))x+=.014f;
                    if(design==19&&j==10)bend+=.006f*sine(i*4.37f);
                    if(design==15&&j==0&&i>5)z+=(i-5)*.013f;
                    if(design==11&&j==10&&i<3)z-=(3-i)*.008f;
                    bend+=ripple*(.56f*sine(u*12.56f+v*.8f)+abs(v-.54f)*1.2f);
                }
                float twist=.029f*sine(q.flutter-v*3.1f)*x*(q.grounded?.37f:2);
                x*=sx;z*=sz;
                float y=(q.flex[j]+bend+twist)*stiffness;
                switch(design){
                    case 4,27,29,30 -> {
                        if(j==0||j==10)z*=.89f+.11f*(i%2);
                        if(design==4){
                            x*=.82f+.15f*sine(14*v+3*u);
                            y+=.005f*sine(v*21+u*5);
                        }
                    }
                    case 11,13,14 -> {
                        // Folded paper and an unevenly torn outer edge.
                        float ridge=1-abs(2*u-1);
                        y+=.008f*ridge-.004f*abs(2*v-1);
                        if(design==13&&i==cols)x-=.006f+.023f*(.5f+.5f*sine(18*v));
                        if(design==14)y+=.0045f*sine(v*15.71f);
                    }
                    case 16,17 -> {
                        x=(u-.5f)*q.width;z=(v-.5f)*q.length*sz;
                        if(design==16)y+=.004f*max(0,1-abs(v-.42f)*6);
                    }
                    case 20,22,24 -> {
                        if(j==7&&(i==0||i==cols))x*=.71f;
                        if(j==0)z+=.0045f*(i%2);
                    }
                    case 31 -> {
                        // A round pulp coaster using the same continuous grid.
                        float a=2*u-1,b=2*v-1;
                        x=.047f*a*(float)sqrt(1-.5f*b*b);
                        z=.047f*b*(float)sqrt(1-.5f*a*a);
                        u=.5f+x*10;v=.5f+z*10;
                        y=.09f*q.flex[j]+.0017f*(a*a+b*b);
                    }
                }
                if(!foil){
                    float crease=max(0,1-abs(v-cross)*7.4f);
                    if(!slip&&design%5!=1)crease+=max(0,1-abs(u-spine)*6.8f)*.85f;
                    float corner=((design&1)==0?1-u:u)+((design&2)==0?v:1-v);
                    float curl=max(0,1-corner*3.65f);
                    y+=face*((slip?.0036f:.0085f)*crease+curl*curl*(slip?.006f:.021f));
                    float pinch=1-(slip?.041f:.053f)*curl;
                    x*=pinch;z*=pinch;
                }
                point(x,y,z,u,v,q.kind,foil?34:30,1-.133f*fold);
            }
        }
        grid(base,cols,10,false);
    }
    private final float[] lip=new float[19*3];
    private final float[] anchors=new float[19];
    private float film;
    private void bag(){
        colour(.88f,.95f,.94f,.75f);
        int cols=18;
        bagX=q.print==8?.76f:q.print==10?.89f:1;
        bagZ=q.print==9?.74f:q.print==10?.9f:1;
        float lay=q.crease,air=q.inflation*(1-.82f*lay),phase=q.flutter;
        // Hold the creases in material space as the last air escapes. Either
        // face can land on the floor. Keep the two films a few mm apart until
        // their common weld; do not flatten them both onto the depth buffer.
        float up=q.basis.m11()<0?-1:1;
        float bottom=q.bottom();
        for(int side=1;side>=-1;side-=2){
            int base=vertex;
            for(int j=0;j<=10;j++){
                float v=j*.1f;
                float taper=(float)sqrt(max(.0f,sine(PI*(.231f+.769f*v))));
                for(int i=0;i<=cols;i++){
                    float u=(float)i/cols,s=u*2-1;
                    float seam=max(.0f,1-s*s),gusset=abs(s);
                    float x=s*q.width*.5f*(.945f-.11f*air+.068f*sine(v*2.7f));
                    float crinkled=(.66f*sine(41*u+3.4f*v)+.49f*sine(26*u-3.1f*v)+.36f*sine(58*u+v*3.2f))*seam;
                    float pleat=1-.56f*max(0,1-abs(gusset-.77f)*14);
                    float rib=(float)sqrt(seam)*taper*pleat;
                    if(i==0||i==cols||j==10)rib=0;
                    float lift=(.012f+air*.078f)*(.86f+.14f*sine(v*9+phase*.85f));
                    float curve=rib*max(.0047f,lift+.0067f*crinkled);
                    float ripple=.007f*sine(v*8+u*11);
                    float mid=.005f*crinkled+ripple+q.flex[j];
                    // Cinched bottom edge. Use the same offset for both sides.
                    x*=1-.071f*v*v*max(0,1-abs(u-.73f+.23f*v)*9);
                    if(j==10)x*=.974f+.024f*sine(i*4.83f+q.print);
                    float z=(v-.5f)*q.length+.006f*sine(u*16.36f+v*3.1f);
                    z+=.032f*seam*(1-v)*(1-v);
                    z-=.023f*gusset*gusset*v*v;
                    float fold=.5f+.5f*sine(q.seed+u*29.7f+v*4.8f+2.7f*sine(v*4+u*8));
                    float pocket=rib*(.0058f+.0028f*crinkled+.006f*fold*fold+.003f*(1-v));
                    float lower=.0027f+.0037f*fold+.0022f*sine(v*9+u*13);
                    mid+=lay*(up*(lower+pocket-bottom)-mid);
                    curve+=lay*(pocket-curve);
                    float y=mid+side*curve;
                    if(j==0){lip[3*i]=x;lip[3*i+1]=y;lip[3*i+2]=z;}
                    film=up*side>0?curve*1.78f:0;
                    if(j==0)anchors[i]=film;
                    point(x,y,z,side>0?u:1-u,v,BAG,31,.91f+.10f*crinkled);
                }
            }
            grid(base,cols,10,side<0);
            // Join both ends to the exact four lip samples. One continuous
            // arch for each side; its height is relative to the same seam.
            int handle=vertex;
            for(int j=0;j<=20;j++){
                float theta=PI*j/20f,c=(float)cos(theta),s=(float)sin(theta);
                float blend=BarWind.ease(min(j,20-j)*.181f);
                for(int i=0;i<=3;i++){
                    float f=i/3f;
                    int at=3*(j<10?14+i:4-i);
                    float x=c*(.088f+.036f*f)+s*(.019f*sine(phase*.56f+side)*(1-lay)+lay*(.008f*side+.015f*sine(q.seed)));
                    float z=-.148f-s*(.11f+.039f*f)+s*(.018f*sine(phase*.76f)*(1-lay)+lay*(.006f*side+.006f*sine(5*theta)));
                    float rib=.5f+.5f*sine(f*5.8f+theta+.6f);
                    float gap=(.009f+.054f*air+.004f*rib)*(1-lay)+lay*(.0045f+.0036f*rib);
                    float ripple=.008f*sine(theta*4+q.seed)+q.flex[0]+s*.049f*sine(phase*.82f);
                    float center=ripple*(1-lay)+lay*up*(.0045f+.0017f*sine(theta*7)+gap-bottom);
                    float y=center+side*gap;
                    float a=lip[at],b=lip[at+1],d=lip[at+2];
                    float lead=1-blend;
                    x=a+(x-a)*blend;
                    y=b+(y-b)*blend;
                    z=d+((z+s*(.11f+.039f*f))-d)*blend-s*(.11f+.039f*f);
                    if(j==0||j==20){x=a;y=b;z=d;}
                    film=up*side>0?1.78f*gap*blend+lead*anchors[at/3]:0;
                    // Identical floor correction on the panel and handle weld.
                    if(j==0||j==20)film=anchors[at/3];
                    point(x,y,z,.11f+.79f*f,.018f+.0033f*j,BAG,31,.91f+.075f*sine(i*2.37f));
                }
            }
            grid(handle,3,20,side<0);
        }
        film=0;
    }
    private static final float[] LENGTHS={-.063f,-.066f,-.066f,-.062f,-.056f,.053f,.059f,.062f,.064f,.066f,.065f,.062f};
    private static final float[] RADII={.001f,.024f,.027f,.027f,.033f,.033f,.029f,.027f,.028f,.028f,.026f,.001f};
    private void can(){
        int cols=24;
        for(int j=1;j<LENGTHS.length;j++){
            int base=vertex;boolean print=j==5;
            if(print)colour(1,1,1,.47f);else colour(.66f,.69f,.68f,.93f);
            for(int m=j-1;m<=j;m++)for(int i=0;i<=cols;i++){
                float u=i/(float)cols,a=u*2*PI;
                float dent=max(0,sine(3*a+.4f))*(m==4||m==5?.0026f:.0001f);
                if(m==4||m==5){
                    float strike=max(0,(sine(a+q.print*1.9f+(m==4?.43f:0))-.66f)*2.94f);
                    dent+=strike*strike*(m==4?.009f:.003f);
                }
                float r=RADII[m]-dent;
                point(LENGTHS[m],r*sine(a+PI/2),r*sine(a),u,m==j?0:1,print?5:7,32,1);
            }
            grid(base,cols,1,true);
        }
        // Open mouth, with the pull tab still attached to its rivet.
        for(int k=0;k<2;k++){
            int base=vertex;
            if(k==0)colour(.044f,.037f,.031f,.09f);else colour(.72f,.73f,.71f,.8f);
            for(int j=0;j<2;j++)for(int i=0;i<=16;i++){
                float a=i*PI/8;
                float r=j==1?.009f:k==0?.0001f:.0046f;
                point(.064f+k*.0023f,(k==0?.0126f:-.0049f)+r*sine(a)*1.11f,r*sine(a+PI/2)*.73f,.5f,.5f,7,32,1);
            }
            grid(base,16,1,true);
        }
    }
    void pack(WindLitter air){
        lattice=air.map;
        float l=7,h=-7,f=5,t=-9,low=4,top=-1;
        int active=0;
        for(int k=0;k<air.count;k++){
            q=air.pieces[k];vertex=first[k];
            if(!q.present){
                if(drawn[k])for(int j=first[k]*STRIDE;j<first[k+1]*STRIDE;j+=STRIDE)data[j]=data[j+1]=data[j+2]=0;
                drawn[k]=false;continue;
            }
            active++;
            float r=q.reach;
            l=min(l,q.x-r);h=max(h,q.x+r);f=min(f,q.z-r);t=max(t,q.z+r);
            low=min(low,q.y-r);top=max(top,q.y+r);
            if(!q.asleep||!drawn[k]||q.modified){
                q.modified=false;
                inkChanged=printed[k]!=q.print;
                shape();normals(k);
                printed[k]=q.print;
            }
            drawn[k]=true;
        }
        part.hidden=active==0;
        part.indexCount=start[air.count];
        if(active!=0){
            part.bounds.set((l+h)*.5f*U,(low+top)*.5f*U,(f+t)*.5f*U);
            part.extent=.5f*U*(float)sqrt((h-l)*(h-l)+(t-f)*(t-f)+(top-low)*(top-low));
            upload.clear();upload.put(data,0,first[air.count]*STRIDE).flip();
        }
        air.dirty=false;
    }
}
