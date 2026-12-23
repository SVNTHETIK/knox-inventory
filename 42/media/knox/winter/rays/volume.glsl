uniform vec4 uEmber3;
uniform float uOpen3;
// Advect in world space with the integrated blizzard clock. Air entering at the
// floor and the plume rising off the ember are independent of screen position.
float plume(vec3 p){
    if(uEmber3.w<0.)return 0.;
    vec3 a=p-uEmber3.xyz;
    if(a.y<0.||a.y>1.41||abs(a.x)+abs(a.z)>1.65)return 0.;
    float t=uTime-2.94*a.y;
    float w=.035+.17*a.y;
    vec2 shift=vec2(.084*(sin(4.1*a.y-1.6*t)+.47*cos(9.4*a.y+1.52*t)),.145+.063*sin(t*1.67));
    a.xz-=a.y*(shift+vec2(.124,.186)*uGust);
    float core=exp(-dot(a.xz,a.xz)/(w*w));
    float whorl=noise(a*vec3(7.,4.,8.)-vec3(.11,.88,.13)*uTime);
    return core*smoothstep(.12,.87,whorl)*smoothstep(.0,.11,a.y)*(1.-smoothstep(.29,1.4,a.y));
}
vec3 drift(vec3 p,float gust){
    float advance=uWeather.w*.67+uTime*.24;
    vec3 q=p;
    q.z-=advance;
    q.x+=.18*sin(2.06*p.y+.61*p.z-.66*uTime)-.42*advance;
    q.y+=.16*sin(p.x*1.45+p.z*.96-.87*uTime)+.12*sin(2.81*p.x-.135*advance);
    q.y+=.053*gust*sin(p.x*3.04-1.17*uTime+2.35*p.z);
    return q;
}
// Use a single visible interval per eye ray. Keep the fine laths coherent as
// the eye passes the window, and integrate the emissive sources in the same air.
vec3 warmMist(vec3 p,int i,vec3 dir,float reach){
    vec3 ray=uAt[i].xyz-p;
    float d2=dot(ray,ray);
    if(d2>=reach)return vec3(0.);
    float phase=pow(max(0.,dot(dir,ray)*inversesqrt(max(d2,.00001))),4.);
    float cone=(1.-d2/reach)*(.26+phase);
    return uTint[i]*lineOfSight(p,i)*cone*cone/(.042+d2);
}
void main() {
    float depth=texture(uDepth,vUv).x;
    vec4 end=uInvViewProj*vec4(vUv*2.-1.,depth*2.-1.,1.);
    vec3 ray=end.xyz/end.w-uEye;
    float len=length(ray);
    vec3 dir=ray/max(.0001,len);
    float start=0.,stop=len;
    if(dir.z<-.0001)stop=min(stop,(uWallZ-uEye.z)/dir.z);
    if(dir.z>.0001)start=max(start,(uWallZ-uEye.z)/dir.z);
    stop=min(stop,14.);
    if(stop<=start || (uEye.z<uWallZ && dir.z<=0.)){fragColor=vec4(0.);return;}
    float span=stop-start;
    int count=int(clamp(7.+span*6.8,10.,float(uSteps+18)));
    float stride=span/float(count);
    float t=start+(.12+.76*pixelNoise(gl_FragCoord.xy))*stride;
    float trans=1.;
    float sun=0.;
    vec3 other=vec3(0.);
    // Forward scattering dominates the cold shafts. Looking away from the
    // opening, the same airborne particles should barely veil the back wall.
    float facing=dot(-dir,uLightDir);
    float scatter=mix(.113,.68,smoothstep(-.84,.18,facing))+.71*pow(max(0.,facing),4.);
    vec3 stepLs=mat3(uLightViewProj)*dir*stride*.5;
    vec3 ls=(uLightViewProj*vec4(uEye+dir*t,1.)).xyz*.5+.5;
    for(int k=0;k<count;k++,t+=stride,ls+=stepLs){
        vec3 p=uEye+dir*t;
        vec3 metres=1.22*p;
        float smoke=plume(metres);
        if(smoke>.0001){
            float lit=step(ls.z-.00014,textureLod(uShadow,ls.xy,0.).x);
            other+=vec3(.191,.298,.411)*smoke*(1.+.8*max(0.,uEmber3.w))*(.21+lit*shaftPower(metres))*(.54+.61*scatter);
            trans*=exp(-smoke*stride*.23);
        }
        if(uCount>0&&metres.z>2.05)other+=.026*warmMist(metres,0,dir,3.8);
        if(uCount>1&&metres.y>1.5&&metres.z< -6.68){
            int nearX=int(clamp((metres.x+5.8)*2.4,0.,19.));
            for(int i=max(1,nearX);i<=min(24,nearX+(nearX>16?6:3));i++)
                other+=.008*warmMist(metres,i,dir,.86);
        }
        // Real silhouettes, including the people, door and boards, block the volume.
        if(min(ls.x,ls.y)<0.||max(ls.x,ls.y)>1.||ls.z>=1.||textureLod(uShadow,ls.xy,0.).x<ls.z-.00014)continue;
        float along=(p.z-uWallZ)/uLightDir.z;
        float x=p.x-uLightDir.x*along;
        float power=x<uSplit.x?uAirPower.x:(x<uSplit.y?uAirPower.y:uAirPower.z);
        float incoming=exp(-.38*max(.0,metres.z+8.));
        float low=exp(-max(.0,metres.y)*2.)*smoothstep(2.36,3.39,metres.x)*uOpen3;
        vec3 flow=drift(metres,uGust);
        float curl=noise(flow*vec3(.94,1.95,.79));
        float n=noise(flow*1.85+curl*.74)*.69+.31*noise(flow*4.12-vec3(.0,uTime*.15,.0));
        float sheet=smoothstep(.18,.84,curl+.11*n);
        float caught=1.+incoming*((sheet-.55)*1.13+.92*low+.17*uGust);
        float veil=shaftPower(metres);
        float distanceFade=exp(-along*.397);
        float energy=(.24+1.84*n*n)*mix(1.10,1.79,smoothstep(.15,1.9,along));
        // Board openings cut a more legible pattern than the broad, clear pane.
        if(x<uSplit.x)energy*=1.29;
        sun+=power*distanceFade*energy*veil*trans*caught*(1.+smoke*5.4);
        trans*=exp(-(.013+.021*sheet*incoming)*stride);
    }
    vec3 air=(sun*scatter*uAirColor*vec3(.88,1.02,1.11)*(1.+.42*uGust)+other)*stride;
    fragColor=vec4(air,1.);
}
