// Blend the dusty cold shafts with much shorter volumes around the wick and string.
// Each ray stops at the first visible surface. Scattering uses the blockers of the solids.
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
    float stride=(stop-start)/float(uSteps);
    float t=start+pixelNoise(gl_FragCoord.xy)*stride;
    vec3 sun=vec3(0.),other=vec3(0.);
    for(int k=0;k<uSteps;k++,t+=stride){
        vec3 p=uEye+dir*t;
        vec3 metres=1.22*p;
        if(uCount>0&&metres.z>2.05)other+=.026*warmMist(metres,0,dir,3.8);
        if(uCount>1&&metres.y>1.5&&metres.z< -6.68){
            int nearX=int(clamp((metres.x+5.8)*2.4,0.,19.));
            for(int i=max(1,nearX);i<=min(24,nearX+(nearX>16?6:3));i++)
                other+=.008*warmMist(metres,i,dir,.86);
        }
        vec3 s=(uLightViewProj*vec4(p,1.)).xyz*.5+.5;
        if(min(s.x,s.y)<0.||max(s.x,s.y)>1.||s.z>=1.||textureLod(uShadow,s.xy,0.).x<s.z-.00014)continue;
        float along=(p.z-uWallZ)/uLightDir.z;
        float x=p.x-uLightDir.x*along;
        float power=x<uSplit.x?uAirPower.x:(x<uSplit.y?uAirPower.y:uAirPower.z);
        vec3 flow=p*2.7+vec3(-uTime*.13,uTime*.05,-uTime*.28);
        float n=noise(flow)*.78+.22*noise(flow*2.34+vec3(0.,uTime*.15,0.));
        float scatter=.74+.48*pow(max(0.,dot(-dir,uLightDir)),3.);
        sun+=power*exp(-along*.39)*(.32+1.23*n*n)*scatter;
    }
    vec3 air=(sun*uAirColor*(1.+.45*uGust)+other)*stride;
    fragColor=vec4(air,1.);
}
