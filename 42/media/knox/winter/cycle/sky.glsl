// The winter bar is on the shadow side of a road facing south. Snow and
// trees use the same metre-space intersections as study IV. The two skies
// and the cloud shadow move independently of the observer.
float patchSky5(vec2 p){
    mat2 m=mat2(1.59,-1.23,1.23,1.59);
    float v=.56*noise(p);
    p=m*p+vec2(4.21,.36);
    v+=.26*noise(p);p=m*p+4.13;
    v+=.12*noise(p);p=m*p+6.78;
    return v+.06*noise(p);
}
vec3 skyDome5(vec3 ray){
    vec3 n=normalize(ray);
    float above=max(.0,n.y);
    float margin=smoothstep(-.075,.046,n.y);
    float proximity=max(.0,dot(n,sun5.xyz));
    float luna=max(.0,dot(n,moon5.xyz));
    float reddening=dusk5*clear5;
    float along=mix(.18,1.,pow(proximity,4.));
    vec3 roof=mix(zenith5.rgb,horizon5.rgb*.84,haze5*.62);
    vec3 horizon=mix(horizon5.rgb,sky5.rgb,.69*reddening*(1.-along));
    vec3 sky=mix(horizon,roof,smoothstep(.03,.81,sqrt(above)));
    // Two cloud decks, each with a sloping underside lit by the last sun.
    vec2 p=n.xz*(2.5/(.24+above));
    float t=.013*seconds5;
    vec2 adv=vec2(t,.18*t);
    float a=patchSky5(p*.61-adv+vec2(23.,5.));
    float b=patchSky5(p*1.41-adv*2.7+a*.67);
    float density=mix(a,b,.38);
    float cover=smoothstep(.78,.993,density+.71*haze5);
    float scud=smoothstep(.54,.91,b+.31*haze5)*(.13+.57*haze5);
    float cel=smoothstep(-.086,.034,sun5.y);
    float halo=pow(proximity,38.);
    vec3 lit=mix(sky5.rgb,horizon5.rgb,.43+.36*along);
    vec3 fresh=lit*(.64+.48*b);
    fresh+=vec3(.476,.124,.038)*reddening*along*(.48+.92*(1.-b));
    fresh+=vec3(.26,.39,.61)*pow(luna,17.)*moon5.w*.24;
    float rim=smoothstep(.0,.11,cover)*(1.-smoothstep(.24,.71,cover));
    float detail=1.-.73*cover;
    sky+=vec3(1.,.452,.19)*reddening*along*(.09+.78*halo);
    sky+=mix(vec3(1.36,.96,.53),vec3(1.08,1.17,1.21),day5)*cel*halo*.22;
    sky+=vec3(.123,.22,.45)*moon5.w*pow(luna,33.);
    // A restrained star field in angular space. Never projects onto the yard mesh.
    vec2 star=n.xy*377.+n.z*13.;
    vec2 tile=floor(star);
    float id=hash(tile);
    vec2 delta=fract(star)-.17-.66*vec2(hash(tile+.15),hash(tile+4.1));
    float area=max(.043,.39*length(fwidth(star)));
    float starPower=exp(-dot(delta,delta)/(area*area))*.045/area;
    sky+=vec3(.71,.836,1.)*smoothstep(.969,1.,id)*starPower*
        smoothstep(.012,.19,n.y)*(1.-day5)*(1.-.87*haze5)*(.57+.11*sin(id*231.+t*7.));
    float sd=length(n-sun5.xyz),md=length(n-moon5.xyz);
    float pixel=max(.0004,.56*length(fwidth(n)));
    float solar=1.-smoothstep(.0095-pixel,.0095+pixel,sd);
    vec3 ring=mix(vec3(1.,.493,.158),vec3(1.,.926,.672),smoothstep(.0,.29,sun5.y));
    sky+=cel*ring*(.69*exp(-sd*21.)+1.91*exp(-sd*62.)+8.1*solar)*detail;
    float moon=1.-smoothstep(.0131-pixel,.0131+pixel,md);
    vec2 face=(n.xy-moon5.xy)*77.;
    float lunar=.834-.26*patchSky5(face*4.)+.18*sqrt(max(.0,1.-dot(face,face)));
    sky+=vec3(.72,.86,1.)*moon5.w*(.41*exp(-md*39.)+1.17*lunar*moon);
    sky=mix(sky,fresh,cover*(.8+.2*haze5));
    sky+=rim*ring*cel*halo*.46;
    sky=mix(sky,lit*(.6+.37*a),scud);
    return mix(horizon*.77,sky,margin);
}
void main(){
    vec4 far=uInvViewProj*vec4(vUv*2.-1.,1.,1.);
    vec3 ray=normalize(far.xyz/far.w-uEye);
    vec3 origin=uEye*1.22;
    vec2 ridge=planeAt(origin,ray,-45.);
    vec2 farP=planeAt(origin,ray,-32.);
    vec2 home=planeAt(origin,ray,-24.);
    vec2 closeP=planeAt(origin,ray,-15.6);
    float front=curtain(closeP,.69);
    float mid=curtain(home,.42);
    float bank=curtain(farP,.34);
    float ridgeLine=2.2+1.86*noise(vec2(.077*ridge.x,5.));
    float distant=edgeAt(ridge.y-ridgeLine,1.6);
    float tree1=spruce(farP+vec2(1.,-.51),3.79,4.7);
    float tree2=spruce(home-vec2(1.1,.04),2.64,4.2)*(1.-smoothstep(-4.2,1.5,home.x));
    float copse=spruce(farP-vec2(.82,.64),3.23,6.8);
    float bough=spruce(closeP+vec2(1.5,0.),2.57,6.1)*smoothstep(3.6,6.2,abs(closeP.x-1.6));
    float pale=.47+.32*day5;
    float glow=pow(max(.0,dot(sun5.xyz,ray)),4.);
    vec3 sky=skyDome5(ray);
    vec3 snow=mix(sky5.rgb,horizon5.rgb,.21+.52*glow)*(.68+.19*clarityIV());
    vec3 trees=sky5.rgb*vec3(.118,.15,.154)+beam5.rgb*.022;
    sky=mix(sky,snow*.62,distant);
    sky=mix(sky,trees*1.57,.82*tree1);
    sky=mix(sky,snow*(.89+.12*bank),storm5*(.17+.54*bank));
    sky=mix(sky,trees,max(copse*.85,tree2*.81));
    sky=mix(sky,snow*(.76+.41*mid),storm5*(.12+.6*mid));
    sky=mix(sky,trees*.85,.81*bough);
    float drift=spindrift(home,1.8)*.081+spindrift(closeP,3.8)*.104;
    sky+=horizon5.rgb*drift*storm5;
    sky=mix(sky,snow,storm5*(.03+.54*front));
    fragColor=vec4(bankIV(origin,ray,sky,45.),0.);
}
