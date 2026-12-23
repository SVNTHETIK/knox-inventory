// Delayed samples of the door pressure in the last four seconds. The timing,
// direction, decay and width of this front are shared by all indoor media.
uniform int uPlan;
uniform float uWave[16],uDraftOil;
uniform vec2 uEntry;
bool iv(int flag){return (uPlan&flag)!=0;}
vec3 windIV(vec3 p){
    if(!iv(8))return vec3(0.);
    vec3 dp=p-vec3(3.83,.56,-7.95);
    float dist=length(dp),at=clamp(dist/.92-uEntry.x,-1.,14.998);
    int slot=int(floor(max(at,0.)));
    float lag=at<0.?mix(uEntry.y,uWave[0],clamp(1.+at/max(.001,uEntry.x),0.,1.)):
        mix(uWave[slot],uWave[slot+1],fract(at));
    float cone=smoothstep(-.4,.52,dp.z/max(.01,dist));
    float force=cone*(.15+.85*exp(-.073*dist))*(.45+.55*exp(-.93*max(0.,p.y)))*lag;
    float phase=uWeather.x-dist/3.68;
    float eddy=sin(2.6*phase+dp.z*1.72+sin(dp.x*3.1-p.y*1.3));
    return vec3(-.27+.16*eddy,.041+.23*eddy+.2*exp(-max(.0,p.y)*2.1),.93+.18*eddy)*force;
}
float grain4(vec2 v){
    vec3 q=fract(v.xyx*vec3(.1031,.103,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float field4(vec2 v){
    vec2 k=floor(v),f=fract(v);
    f=f*f*(3.-2.*f);
    return mix(mix(grain4(k),grain4(k+vec2(1,0)),f.x),
               mix(grain4(k+vec2(0,1)),grain4(k+1.),f.x),f.y);
}
float waterIV(vec3 p){
    vec2 q=p.xz-vec2(3.55,-7.76);
    q.x+=.26*q.y;
    float run=length(q*vec2(.54,.278));
    vec2 m=p.xz+vec2(.13,.027)*sin(p.xz*4.4+p.zx*1.3);
    float h=.58*field4(m*2.9)+.25*field4(m*9.3)+.17*field4(m*vec2(17.,48.));
    float pond=1.-smoothstep(.704,.873,run+.61*(h-.51));
    return pond*smoothstep(.363,.579,h+.14-.11*run);
}
float clarityIV(){
    float front=.5+.5*sin(uWeather.x*.492+.36*sin(uWeather.x*.234)+.2*uWeather.w);
    return clamp((.33+.67*front)*(1.-.84*uWeather.y),.04,1.);
}
vec3 skyReturnIV(vec3 p,vec3 n){
    if(!iv(4))return vec3(0.);
    vec3 opening=vec3(.7,.44,-7.9)-p;
    float incident=max(.0,dot(n,normalize(opening)));
    float cloud=1.-clarityIV();
    float span=1./(1.+.096*dot(opening,opening));
    return vec3(.026,.062,.105)*incident*span*(.57+cloud*.76);
}
