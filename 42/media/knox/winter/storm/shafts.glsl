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
    float t=start+pixelNoise(gl_FragCoord.xy)*stride;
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
        vec3 flow=p*2.35+vec3(-uTime*.13-.064*uWeather.w,uTime*.05,-uTime*.21);
        float n=noise(flow)*.78+.22*noise(flow*2.34+vec3(0.,uTime*.15,0.));
        float veil=shaftPower(metres);
        float distanceFade=exp(-along*.397);
        float energy=(.24+1.84*n*n)*mix(1.10,1.79,smoothstep(.15,1.9,along));
        // Board openings cut a more legible pattern than the broad, clear pane.
        if(x<uSplit.x)energy*=1.29;
        sun+=power*distanceFade*energy*veil;
    }
    vec3 air=(sun*scatter*uAirColor*vec3(.88,1.02,1.11)*(1.+.42*uGust)+other)*stride;
    fragColor=vec4(air,1.);
}
