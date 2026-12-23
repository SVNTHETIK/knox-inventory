package knox.java;

import static java.lang.Math.*;

// 20 Dec, author. One wind-carved mantle across the sill and porch, in metres.
// The low fringe sinks through the planks. No intersecting caps or flat skirts.
final class SnowBanks {
    static float dune(double x,double z,double width,double depth){
        double t=max(0,1-x*x/(width*width)-z*z/(depth*depth));
        return (float)(t*t*(2-t));
    }
    static double height(double x,double z){
        double d=z+7.86;
        double u=x+.29*d+.045*sin(8*d+x)+.032*sin(13*x-6*d);
        double v=d+.071*sin(x*5.4-d*2.7)+.043*sin(11*x+4*d);
        double a=u-3.98, b=u-1.6;
        double ridge=v-.24-.28*a+.13*sin(3.75*a+.8);
        double bank=.245*dune(a,v-.16,1.42,1.46)
                    +.141*dune(a-.13,ridge,1.04,ridge<0?.245:.53)
                    +.069*dune(a+.36,v-.94,.66,1.13)
                    +.086*dune(a-.54,v-.75,.56,.78)
                    +.017*dune(a-.22,v-1.21,.26,.61)
                    +.031*dune(a-.92,v-.33,.64,.97);
        double sill=.123*dune(b,v-.13,1.13,.77)+.056*dune(b-.27,v-.16-.29*b,.67,.29)
                    +.033*dune(b+.22,v-.46,.48,.96)+.018*dune(b+.61,v-.39,.34,.39);
        double lip=.031*dune(u-2.67,v-.075,2.4,.51);
        double h=bank+sill+lip;
        double curl=sin(9*u+4*v+sin(11*v))*.006+sin(16*v-5*u)*.004+sin(27*u+11*v)*.0019;
        // A trampled hollow at the guard's feet.
        h*=1-.96*dune(x-2.7,d-.91,.54,.58);
        return h+min(h*23,1)*curl-.005;
    }
    // Distance from the real toe, including both sides of the hollow.
    static java.nio.ByteBuffer fringe(BarShelter map){
        int w=BarShelter.W;
        float[] d=new float[BarShelter.S];
        for(int k=0;k<d.length;k++)d[k]=map.drift[k]>.001f?0:20;
        for(int step : new int[]{1,-1}){
            for(int k=step>0?0:d.length-1;k>=0&&k<d.length;k+=step){
                int up=k-step*w,col=k%w;
                if(col>0&&col<w-1){
                    d[k]=min(d[k],d[k-step]+1);
                    if(up>=0&&up<d.length)
                        d[k]=min(d[k],min(d[up]+1,min(d[up-1],d[up+1])+1.414f));
                }
            }
        }
        java.nio.ByteBuffer pad=org.lwjgl.BufferUtils.createByteBuffer(d.length);
        for(float dist:d)pad.put((byte)(255*max(0,1-dist/9)));
        return pad.flip();
    }
    // Author, 21 Dec. Feet and mesh use the same triangles. Keep the 240 Hz
    // walk out of the noise functions, including after a trip to the camp.
    private static final int COLS=145, ROWS=72;
    private static final double X0=.17, Z0=-8.12, STEP=.04;
    private static final float[] surface=sample();
    private static float[] sample(){
        float[] y=new float[COLS*ROWS];
        for(int j=0;j<ROWS;j++)for(int i=0;i<COLS;i++)
            y[j*COLS+i]=(float)height(X0+i*STEP,Z0+j*STEP);
        return y;
    }
    static float ground(float x,float z){
        if(z>Z0+(ROWS-1)*STEP||x<X0||x>X0+(COLS-1)*STEP||z<Z0)return 0;
        double u=(x-X0)/STEP,v=(z-Z0)/STEP;
        int i=min(COLS-2,(int)u),j=min(ROWS-2,(int)v);
        int a=j*COLS+i,b=a+1,c=a+COLS,d=c+1;
        float tx=(float)(u-i),tz=(float)(v-j);
        // Same b-c diagonal as the index buffer. Low edges lie under the planks.
        float y=tx+tz<=1 ? surface[a]*(1-tx-tz)+surface[b]*tx+surface[c]*tz
                         : surface[d]*(tx+tz-1)+surface[b]*(1-tz)+surface[c]*(1-tx);
        return max(0,y);
    }
    static KnoxBarMesh mesh(){
        int w=COLS,h=ROWS;
        float[] v=new float[w*h*8];
        int[] f=new int[(w-1)*(h-1)*6];
        int count=0;
        for(int j=0;j<h;j++)for(int i=0;i<w;i++){
            int k=j*w+i,o=k*8;
            double x=X0+STEP*i,z=Z0+STEP*j;
            float y=surface[k];
            double dx=height(x-.036,z)-height(x+.036,z),dz=height(x,z-.036)-height(x,z+.036);
            double inv=1/sqrt(dx*dx+.072*.072+dz*dz);
            v[o]=(float)x*KnoxBarFrame.U;v[o+1]=y*KnoxBarFrame.U;v[o+2]=(float)z*KnoxBarFrame.U;
            v[o+3]=(float)(dx*inv);v[o+4]=(float)(.072*inv);v[o+5]=(float)(dz*inv);
            v[o+6]=.31543f;v[o+7]=.012695f;
            if(i==0||j==0||max(max(y,v[o-7]),max(v[o-8*w+1],v[o-8*w-7]))<=0)continue;
            int a=k-w-1,b=k-w,c=k-1;
            f[count++]=a;f[count++]=c;f[count++]=b;
            f[count++]=c;f[count++]=k;f[count++]=b;
        }
        return new KnoxBarMesh(v,java.util.Arrays.copyOf(f,count));
    }
}