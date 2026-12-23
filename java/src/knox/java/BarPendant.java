package knox.java;

import java.util.Arrays;
import static java.lang.Math.*;

/** The three unpowered factory pendants in the V study. Author, 15 Dec 2026.
 * The profiles below are (drop from the pivot, radius) in mm. Each material
 * has its own profile, so the rolled iron edge separates both enamel coats. */
final class BarPendant {
    private static final int CABLE=20, RUBBER=21, BRASS=22, GREEN=23, LIP=24,
        IVORY=25, MILK=26, BLACK=27, LINE=28, SOCKET=29;
    private static final float[][] PAINT={
        {.024f,.018f,.012f}, {.035f,.023f,.015f}, {.39f,.21f,.068f},
        {.022f,.133f,.092f}, {.11f,.075f,.041f}, {.62f,.536f,.39f},
        {.58f,.514f,.402f}, {.009f,.009f,.008f}, {.42f,.286f,.116f}, {.41f,.342f,.247f}
    };
    private final KnoxBarFrame.Part mesh=new KnoxBarFrame.Part();
    static KnoxBarFrame.Part from(KnoxBarFrame.Part original){
        BarPendant shape=new BarPendant();
        KnoxBarFrame.Part m=shape.mesh;
        m.base.set(original.base);
        m.moves=original.moves;
        m.texture=original.texture;
        m.seed=original.seed;
        m.hidden=true;
        shape.turn();
        return m;
    }
    private void turn(){
        // Woven flex, tapered strain relief and nut.
        spin(CABLE,12, 0,4, 867,4);
        spin(RUBBER,20, 851,4, 852,7, 867,10, 870,10, 871,8, 874,8, 875,12, 880,12);
        spin(BRASS,6, 878,9, 879,15, 886,15, 887,11);
        spin(BLACK,28, 886,11, 889,19, 894,25, 900,28, 931,28, 937,32, 952,33);
        // Cast flutes on the Bakelite cap, separated by a turned brass band.
        spin(RUBBER,64, 892,23, 898,29, 901,31, 922,31, 925,29, 928,27);
        spin(BRASS,36, 926,27, 927,32, 929,33, 936,33, 938,31, 939,28);
        spin(LIP,36, 930,33, 931,33.6, 933,33.6, 934,33);
        spin(RUBBER,40, 938,28, 940,35, 944,39, 949,39, 951,35, 956,35);
        spin(BRASS,48, 950,35, 951,43, 954,44, 958,44, 960,42);
        // Spun crown and skirt. Two small pressed beads break up the reflection.
        spin(GREEN,80, 957,35, 958,51, 960,57, 965,60, 968,60, 970,58,
            975,59, 979,65, 983,75, 988,87, 996,98, 1006,105, 1019,111,
            1022,115, 1024,118, 1027,119, 1030,118, 1032,117, 1035,119,
            1046,132, 1060,153, 1075,182, 1093,214, 1099,222, 1104,227,
            1109,230, 1114,232, 1122,233, 1125,235);
        spin(LINE,80, 1109,230.45, 1111,231.3);
        spin(LIP,80, 1121,233, 1121,237, 1122.5,239.5, 1125,240, 1128,239,
            1130,236, 1129,232, 1127,230, 1124,230);
        spin(IVORY,80, 1125,231, 1115,229, 1108,226, 1101,220, 1096,214,
            1078,181, 1063,151, 1049,130, 1036,116, 1028,114, 1020,108,
            1007,102, 998,95, 991,86, 985,74, 978,57, 968,50, 966,26);
        // Ceramic holder, retaining nut, screw base and a sealed, frosted bulb.
        spin(BLACK,40, 962,26, 966,49, 971,45, 975,31, 982,30);
        spin(BRASS,36, 974,30, 976,36, 981,36, 984,31, 985,25);
        spin(SOCKET,32, 983,26, 987,27, 1001,25, 1004,26, 1007,25, 1010,22,
            1023,21, 1026,24, 1030,24, 1032,22, 1032,14);
        spin(BLACK,32, 1029,14, 1033,19, 1035,14, 1037,12);
        spin(BRASS,32, 1032,13, 1036,14, 1038,14, 1040,12, 1042,14, 1044,13);
        spin(MILK,40, 1043,12, 1045,15, 1054,16, 1064,18, 1073,22, 1085,29,
            1092,31, 1100,31.5, 1108,30, 1116,26, 1122,20, 1127,11, 1129,4, 1129.4,0);
    }
    private void spin(int material,int sides,double... profile){
        int count=profile.length/2,ring=sides+1;
        mesh.grow(count*ring*12);
        mesh.growIndex((count-1)*sides*6);
        if(mesh.finish==null)mesh.finish=new byte[mesh.data.length/12];
        else if(mesh.finish.length<mesh.data.length/12)mesh.finish=Arrays.copyOf(mesh.finish,mesh.data.length/12);
        float[] colour=PAINT[material-CABLE],data=mesh.data;
        float unit=KnoxBarFrame.U*.001f;
        for(int i=0;i<count;i++){
            int lower=2*max(0,i-1),upper=2*min(count-1,i+1);
            double dh=profile[upper]-profile[lower],dr=profile[upper+1]-profile[lower+1];
            double h=profile[2*i],r=profile[2*i+1];
            for(int j=0;j<=sides;j++){
                double a=2*PI*j/sides,x=cos(a),z=sin(a);
                double rib=sides==64&&material==RUBBER?1.05:0;
                double radius=r+rib*cos(16*a);
                double slope=16*rib*sin(16*a)/max(1,radius);
                double scale=1/sqrt(dh*dh*(1+slope*slope)+dr*dr);
                int k=mesh.size/12;
                mesh.finish[k]=(byte)material;
                data[mesh.size++]=(float)(radius*x)*unit;
                data[mesh.size++]=-(float)h*unit;
                data[mesh.size++]=(float)(radius*z)*unit;
                data[mesh.size++]=(float)(dh*(x-z*slope)*scale);
                data[mesh.size++]=(float)(dr*scale);
                data[mesh.size++]=(float)(dh*(z+x*slope)*scale);
                data[mesh.size++]=(float)j/sides;
                data[mesh.size++]=(float)h*.001f;
                for(float c:colour)data[mesh.size++]=c;
                data[mesh.size++]=.25f+.13f*(float)sin(mesh.seed);
                if(i==0||j==0)continue;
                int a0=k-ring-1;
                mesh.indices[mesh.indexCount++]=a0;
                mesh.indices[mesh.indexCount++]=a0+1;
                mesh.indices[mesh.indexCount++]=k-1;
                if(r==0)continue;
                mesh.indices[mesh.indexCount++]=k-1;
                mesh.indices[mesh.indexCount++]=a0+1;
                mesh.indices[mesh.indexCount++]=k;
            }
        }
    }
}
