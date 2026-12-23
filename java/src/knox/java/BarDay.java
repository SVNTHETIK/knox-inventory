package knox.java;

import java.time.ZoneId;
import java.time.zone.ZoneRules;
import static java.lang.Math.*;

/** Local to the winter viewer (author, 15 Dec 2026).
 * A clock in hours; both movable and fixed clocks feed the same continuous sky.
 * The view from the bar faces the southern winter sky. Nothing here changes
 * the system clock or the game clock. */
public final class BarDay {
    public static final int HOLD=0, RUN=1, WALL=2;
    public static final int[] SPEEDS={1,30,120,360,720,1440,3600};
    private static final ZoneRules zone=ZoneId.systemDefault().getRules();
    private double hours=18.25;
    private int drive=HOLD,speed=3;
    private double previous=Double.NaN;
    private long zoneMinute=Long.MIN_VALUE;
    private int offset;
    private int snow=60,cloud=48;
    private int string=100,oil=100;

    private static double wrap(double t){return t-24.*floor(t/24.);}
    private static int bounded(int v,int cap){return Math.max(0,Math.min(v,cap));}
    private static float smooth(float a,float b,float v){
        float x=max(0,min(1,(v-a)/(b-a)));
        return x*x*(3-2*x);
    }
    public double hour(){return hours;}
    public int minute(){return Math.min(1439,(int)floor(hours*60.+1.e-7));}
    public int drive(){return drive;}
    public int speed(){return speed;}
    public int snow(){return snow;}
    public int cloud(){return cloud;}
    public int string(){return string;}
    public int oil(){return oil;}
    public void snow(int value){snow=bounded(value,100);}
    public void cloud(int value){cloud=bounded(value,100);}
    public void string(int value){string=bounded(value,200);}
    public void oil(int value){oil=bounded(value,200);}
    public void speed(int value){speed=bounded(value,SPEEDS.length-1);}
    public void drive(int value){drive=bounded(value,WALL);previous=Double.NaN;}
    public void hour(double value){
        if(!Double.isFinite(value))throw new IllegalArgumentException("Invalid time");
        hours=wrap(value);drive(HOLD);
    }
    public void tick(double elapsed,long wall){
        if(drive==WALL){
            long m=Math.floorDiv(wall,60000);
            if(m!=zoneMinute){
                offset=zone.getOffset(java.time.Instant.ofEpochMilli(wall)).getTotalSeconds();
                zoneMinute=m;
            }
            hours=Math.floorMod(wall+offset*1000L,86400000L)/3600000.;
        }else if(drive==RUN&&Double.isFinite(previous)&&elapsed>previous){
            hours=wrap(hours+(elapsed-previous)*SPEEDS[speed]/3600.);
        }
        previous=elapsed;
    }

    // Direction to the luminary, not the direction of propagation.
    final float[] sun=new float[3],moon=new float[3],axis=new float[3],sky=new float[3],
                  beam=new float[3],horizon=new float[3],zenith=new float[3];
    float day,dusk,lunar,haze,weather,clear,wireGain,oilGain;
    private static void orbit(float[] p,double h,double phase,double high,double low,double swing){
        double angle=(h-phase)*PI/12.;
        double altitude=(high+low)*.5+(high-low)*.5*cos(angle);
        double azimuth=swing*sin(angle);
        p[0]=(float)(sin(azimuth)*cos(altitude));
        p[1]=(float)sin(altitude);
        p[2]=(float)(-cos(azimuth)*cos(altitude));
    }
    void evaluate(float gust){
        orbit(sun,hours,12.43,.524,-.956,1.076);
        orbit(moon,hours,.42,.711,-1.002,-.89);
        day=smooth(-.162f,.193f,sun[1]);
        float sunrise=1f-smooth(-.03f,.03f,sun[0]);
        float low=1f-smooth(.026f,.293f,sun[1]);
        dusk=low*smooth(-.212f,-.062f,sun[1]);
        lunar=smooth(-.026f,.186f,moon[1]);
        weather=snow*.01f;
        haze=cloud*.01f;
        float veil=weather*(.76f+.24f*gust);
        clear=(1f-.93f*haze*haze)*(1f-.75f*veil);
        float ember=dusk*(1-.83f*haze)*(.9f-.23f*veil);
        float warm=ember*(1.46f-.58f*sunrise);
        float evening=smooth(-.611f,-.226f,sun[1])*(1-smooth(-.198f,.023f,sun[1]));
        float pink=ember*sunrise;
        float night=(.026f+.094f*lunar)*(.97f-.52f*haze)*(1f-day);
        float diffuse=day*(.80f+.21f*haze+.09f*veil)*(.64f+.36f*smooth(.0f,.35f,sun[1]));
        // Diffuse sky + cool snow return, independent of the direct beam.
        sky[0]=.56f*diffuse+.184f*night+.075f*evening+.422f*warm+.026f*pink;
        sky[1]=.719f*diffuse+.512f*night+.213f*evening+.102f*warm;
        sky[2]=.899f*diffuse+.98f*night+.49f*evening-.074f*warm+.062f*pink;
        float edge=smooth(-.24f,.08f,sun[1]);
        horizon[0]=.68f*diffuse+.229f*night+.121f*evening+1.52f*warm;
        horizon[1]=.81f*diffuse+.56f*night+.237f*evening+.379f*warm;
        horizon[2]=.94f*diffuse+night+.474f*evening-.138f*warm+.064f*pink;
        zenith[0]=.21f*diffuse+.048f*night+.044f*evening+.14f*warm;
        zenith[1]=.42f*diffuse+.13f*night+.068f*evening+.08f*edge;
        zenith[2]=.73f*diffuse+.32f*night+.22f*evening+.03f*edge;
        float strength=smooth(-.009f,.079f,sun[1])*clear*(1.55f+.51f*(1-haze));
        float lunarBeam=.119f*lunar*clear;
        beam[0]=strength*(.775f+.63f*low)+.344f*lunarBeam;
        beam[1]=strength*(.835f-(.488f-.098f*sunrise)*low)+.686f*lunarBeam;
        beam[2]=strength*(.91f-(.793f-.104f*sunrise)*low)+1.19f*lunarBeam;
        // Rotate the basis during twilight, while both discs are below
        // the horizon. This also keeps the wind projection continuous.
        float blend=smooth(-.148f,.148f,sun[1]-moon[1]);
        float x=moon[0]+(sun[0]-moon[0])*blend;
        float z=moon[2]+(sun[2]-moon[2])*blend;
        float up=max(.036f,max(moon[1],sun[1]));
        float r=(float)(1./sqrt(up*up+x*x+z*z));
        axis[0]=x*r;axis[1]=up*r;axis[2]=z*r;
        wireGain=string*.01f;
        oilGain=oil*.01f;
    }
}
