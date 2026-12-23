package knox.java;

// 18 Dec, author. Small wrist shifts, a strap adjustment and a closer look.
// The same tracks drive the live preview and the recorded frames.
final class WatchIdle {
    private static final double[] DELAY={8,10.5,12.5};
    private int next;
    private double rest,age=-1;
    float tilt,strap,tug,near,shake;
    private static float pulse(double t,double a,double b,double c,double d){
        return (float)(Watch.ease(a,b,t)*(1-Watch.ease(c,d,t)));
    }
    void advance(double dt,boolean waiting){
        if(!waiting||(age<0&&tilt+strap+tug+near+Math.abs(shake)>0)){
            // Get the fingers clear before a new button stroke.
            rest=0;age=-1;
            float step=(float)(dt/.17);
            tilt=Math.max(0,tilt-step);
            strap=Math.max(0,strap-step);
            tug=Math.max(0,tug-step);
            near=Math.max(0,near-step);
            shake=Math.copySign(Math.max(0,Math.abs(shake)-step),shake);
            return;
        }
        if(age<0){
            rest+=dt;
            if(rest<DELAY[next])return;
            rest=0;age=0;
        }
        age+=dt;
        switch(next){
            case 0 -> tilt=pulse(age,0,.68,.94,1.96);
            case 1 -> {
                strap=pulse(age,0,.76,1.43,2.24);
                tug=pulse(age,.78,1.14,1.26,1.65);
                // 18 Dec, author. Seat the strap once the fingertips clear it.
                shake=pulse(age,1.97,2.09,2.10,2.22)-.48f*pulse(age,2.18,2.29,2.30,2.49);
            }
            case 2 -> near=pulse(age,0,.86,1.42,2.5);
        }
        if(age>=2.5){age=-1;next=(next+1)%DELAY.length;}
    }
}
