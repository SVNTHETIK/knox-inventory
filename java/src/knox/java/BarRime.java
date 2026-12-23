package knox.java;

import static java.lang.Math.*;
import java.nio.ByteBuffer;
import java.util.Random;
import org.lwjgl.BufferUtils;

/** Branching rime on the original jambs and boards. One tile per viewer,
 * periodic along the frame. The threshold channel separates growth from
 * coverage so crystals emerge from the wet edge. Author, 15 Dec 2026. */
final class BarRime {
    static final int W=BarShelter.W,H=1024;
    private final Random random=new Random(12261993);
    private final float[] ice=new float[W*H],spine=new float[W*H];
    private float r(){return random.nextFloat();}
    private void point(double x,double y,double size,float value){
        int w=(int)ceil(size+.75);
        for(int j=(int)y-w;j<=(int)y+w;j++)for(int i=max(0,(int)x-w);i<=min(W-1,(int)x+w);i++){
            int k=(j&(H-1))*W+i;
            double dx=x-i,dy=y-j;
            float a=(float)max(0,min(1,size+.55-sqrt(dx*dx+dy*dy)));
            ice[k]=max(ice[k],a*value);
            if(size>.86)spine[k]=max(spine[k],a*value);
        }
    }
    private void spray(double x,double y,double angle,double length,double thick,int depth){
        double bend=(r()-.53)*.0046;
        int gap=depth==2?7:4;
        for(int step=0;step<length;step++){
            double t=step/length;
            x+=cos(angle);y+=sin(angle);
            angle+=bend+(r()-.5)*.043;
            point(x,y,.23+thick*(1-t),.81f+.19f*r());
            if(depth>0&&step%gap==2&&t<.87){
                double spread=.74+.29*r();
                for(int sign=-1;sign<=1;sign+=2){
                    if(r()<.14)continue;
                    spray(x,y,angle+spread*sign,length*min(.42,(.14+.26*r())*(1.-t)+.026),thick*.48,depth-1);
                }
            }
        }
    }
    static ByteBuffer grow(){
        BarRime tile=new BarRime();
        for(int j=0;j<93;j++){
            float y=H*tile.r();
            float reach=(float)(.65+.24*cos(y*.03068)+.11*sin(y*.09817));
            tile.spray(0,y,(tile.r()-.5)*1.76,reach*(31+166*tile.r()),.87+1.23*tile.r(),2);
        }
        for(int i=0;i<8110;i++){
            double x=W*pow(tile.r(),2.9),y=H*tile.r();
            tile.point(x,y,.32+1.23*tile.r(),.45f+.55f*tile.r());
        }
        ByteBuffer data=BufferUtils.createByteBuffer(W*H*4);
        for(int i=0;i<W*H;i++){
            float dense=0;
            for(int j=-2;j<=2;j++)for(int k=-2;k<=2;k++){
                if(i%W+k>=0&&i%W+k<W)dense+=tile.ice[(i+W*j+k+W*H)%(W*H)];
            }
            data.put((byte)(tile.ice[i]*255)).put((byte)(tile.spine[i]*255))
                .put((byte)(dense*10.1f)).put((byte)(tile.r()*255));
        }
        data.flip();return data;
    }
}
