// Fine surface response. Lengths are metres. Fade the frequencies at the pixel
// footprint so the effect survives walking and does not sparkle in the menu.
const int WIND=64,MIRROR=128,THIN=256,DEEP=512,BEAMS=1024,FLAME=2048,ADAPT=4096,MICRO=8192;
in vec3 beadNormal;
uniform vec4 uBottle;
uniform vec3 uStopper;
bool onToyPatch(float cell){
    return vFinish==8 && abs(vUv.y*4096.-1878.)<56. && abs(vUv.x*2048.-(1490.+cell*100.))<50.;
}
uniform mat4 uModel;
uniform mat3 uNormalMat;
vec3 toyPoint23(){
    return transpose(uNormalMat)*(vWorld-uModel[3].xyz)*1000.;
}
float toyNoise23(vec3 P);
float grit(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float fibreNoise(vec2 p){
    vec2 i=floor(p),f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(grit(i),grit(i+vec2(1,0)),f.x),
               mix(grit(i+vec2(0,1)),grit(i+1.),f.x),f.y);
}
void relief(inout Surface f, inout vec3 paint,vec3 p,vec3 n,vec3 v, float footprint){
    int m=vFinish;
    bool wood=m==1||m==12;
    bool sheet=m==6;
    bool fur=m==8;
    bool textile=m==7||m==11||fur;
    bool metal=m==2||m==3||m==4||m==13;
    if(!(wood||sheet||textile||metal))return;
    if(onToyPatch(0.)||onToyPatch(1.))return;
    vec3 t=normalize(cross(abs(n.z)<.83?vec3(0,0,1):vec3(0,1,0),n));
    vec3 b=cross(n,t);
    vec3 an=abs(n);
    vec2 q=an.y>max(an.x,an.z)?p.xz:(an.x>an.z?p.zy:p.xy);
    float close=1.-smoothstep(.00045,.0023,footprint);
    float nearDetail=1.-smoothstep(.0012,.0061,footprint);
    float w=sat(dot(v,n)*4.5);
    if(wood){
        float band=q.y+.0021*sin(q.x*24.+q.y*18.)+.00064*sin(49.*q.x-18.*q.y);
        float grain=fibreNoise(vec2(q.x*26.,band*490.))-.5;
        float worn=fibreNoise(q*vec2(3.8,11.9)+23.5);
        float streaks=nearDetail*grain+.26*close*(fibreNoise(q*vec2(73.,1320.))-.5);
        float varnish=smoothstep(.18,.86,worn+.069*streaks);
        f.rough=clamp(f.rough+.124*(varnish-.36)+.11*streaks,.218,.76);
        f.coat*=1.22-.62*varnish-.33*streaks;
        paint*=1.+.118*streaks-.042*(worn-.5);
        f.n=normalize(f.n+w*(.087*b*streaks+t*(.004*grain)));
    }else if(metal){
        vec2 st=q*vec2(90.,1480.);
        float scratches=close*smoothstep(.69,.98,fibreNoise(vec2(st.x+.15*st.y,st.y)));
        float patina=fibreNoise(q*vec2(51.,75.));
        float bare=smoothstep(.65,.97,patina)*nearDetail;
        float edge=pow(1.-sat(dot(v,n)),3.);
        f.rough=clamp(f.rough+.13*bare+.21*scratches-.047*edge,.085,.73);
        f.coat*=1.+.27*edge-.27*scratches;
        paint*=1.+.08*bare+.15*scratches;
        f.n=normalize(f.n+w*(b*(.108*scratches)+t*.022*(patina-.5)*nearDetail));
    }else if(textile){
        float fuzz=0.;
        float weft=0.;
        if(fur){
            vec3 mm=toyPoint23();
            float grain=toyNoise23(mm*.27)-.5;
            float fine=1.-smoothstep(.00019,.00085,footprint);
            if(onToyPatch(2.)||onToyPatch(3.)){
                float pebble=(toyNoise23(mm*4.2)-.5)*fine;
                f.velvet=.075; f.coat=.31; f.rough=.38+.07*pebble;
                f.n=normalize(f.n+.105*pebble*(t+.43*b));
                paint*=1.+.085*pebble;
                return;
            }
            fuzz=(toyNoise23(mm*1.35)-.5)*nearDetail;
            float nap=(toyNoise23(mm*vec3(3.1,1.44,2.8)+grain*1.3)-.5)*fine;
            weft=nap+.55*grain*nearDetail;
            float rim=pow(1.-sat(dot(v,n)),1.54);
            paint*=1.+.29*weft;
            f.n=normalize(f.n+w*(.16*nap*t+.08*grain*b*nearDetail));
            f.velvet*=1.08+.54*nap+.11*rim;
        }else{
            fuzz=(fibreNoise(vUv*1024.*vec2(.66,.62))-.5)*nearDetail;
            vec2 phase=q*vec2(4380.,4620.)+vec2(.54,-.54)*fuzz;
            weft=close*sin(phase.x)*cos(phase.y);
            paint*=1.+.128*weft;
        }
        f.n=normalize(f.n+w*(.115*fuzz*t+.055*weft*b));
        f.velvet*=1.+.76*fuzz+.13*weft;
        paint*=1.+.18*fuzz;
        // The nose, the stitches, and the pads keep the material of the sewn part.
        if(onToyPatch(2.)){f.velvet=.075;f.coat=.31;f.rough=.358;}
        if(onToyPatch(4.)||onToyPatch(5.)){f.coat=.18;f.velvet=.51;}
    }else{
        float grain=(fibreNoise(q*vec2(503.,870.))-.5)*close;
        float fleck=(fibreNoise(q*vec2(186.,280.))-.5)*nearDetail;
        f.n=normalize(f.n+w*(.042*grain*b+.012*fleck*t));
        f.rough=.76+.13*grain;
        paint*=1.+.092*grain+.064*fleck;
    }
}
// Interpolate adjacent, independently shifted slices of the shared noise tile.
float toyNoise23(vec3 P){
    float z=floor(P.z), a=fract(P.z);
    vec2 shift=vec2(37.,113.);
    vec2 q=P.xy+z*shift;
    return mix(fibreNoise(q),fibreNoise(q+shift),a*a*(3.-2.*a));
}
// Bidirectional scattering in thin fabric and paper. Back-face light comes from
// the same openings as the rest of the room. Gate it by the local visibility.
vec3 transmission(vec3 p,vec3 n,vec3 paint,vec3 v,float open,float wind) {
    bool ear=vFinish==8&&vUv.x*2048.>1440.&&vUv.y*4096.<500.;
    bool gauze=vFinish==7;
    bool paper=vFinish==6&&abs(n.y)>.16&&p.y>.69;
    if(!(ear||gauze||paper))return vec3(0.);
    vec3 toward=normalize(vec3(.78,2.1,-8.)-p);
    vec3 warm=uAt[0].xyz-p;
    float back=smoothstep(-.2,.89,-dot(n,toward));
    float thin=pow(1.-sat(dot(v,n)),1.44);
    float through=ear?(.20+.8*thin):gauze?(.31+.69*thin):(.14+.55*thin);
    // On the lifted leaf the whole page can transmit light. On the flat
    // stack it is mostly the thin curved edges which catch it.
    if(paper)through*=.67+1.1*(1.-abs(n.y))+.6*thin;
    if(gauze)through*=mix(.32,1.,smoothstep(1.107,1.135,p.y));
    vec3 kd=ear?vec3(.73,.41,.26):gauze?vec3(.83,.86,.92):vec3(.98,.79,.53);
    vec3 cold=uSky*(.06+.024*thin)*(back+.065*thin)*wind;
    vec3 lamp=uTint[0]*max(0.,-dot(n,normalize(warm)))*.32/(.19+dot(warm,warm));
    float visibility=smoothstep(.04,.71,open);
    vec3 pigment=sqrt(max(paint,vec3(0.)));
    return (cold+lamp)*kd*(pigment+.066)*through*visibility*(ear?5.0:gauze?2.16:1.74);
}
