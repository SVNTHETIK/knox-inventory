// Joint reconstruction of low-frequency radiance at full resolution. Only
// neighbours on the same surface contribute. The thin ink/contact pass reads
// the unblurred depth at the display resolution, including paper and gauze.
uniform sampler2D uScreenZ,uSurfaceLit,uSurfaceGuide;
uniform vec2 uGrid4;
uniform int uPlan;
uniform float uLens4;
float depth4(vec2 st){
    return 20./(200.-199.9*textureLod(uScreenZ,st,0.).x);
}
float groove(float z,vec2 span,float radius){
    vec2 h=(z-vec2(depth4(vUv+span),depth4(vUv-span)))/radius;
    // A tilted board gives equal/opposite slopes. A protruding lip on one side
    // will instead see the floor on the other side at its own depth.
    vec2 near4=smoothstep(vec2(.044),vec2(.77),h)*(1.-smoothstep(vec2(1.7),vec2(8.6),h));
    float coplanar=1.-smoothstep(.064,.42,abs(h.x+h.y));
    return max(near4.x,near4.y)*(1.-coplanar);
}
void add4(ivec2 cell,int tag,float z,float k,inout vec4 glare,inout float sum){
    ivec2 at=clamp(cell,ivec2(0),ivec2(uGrid4)-1);
    vec4 g=texelFetch(uSurfaceGuide,at,0);
    if(g.a<.5||int(g.a)/64!=tag)return;
    float dz=abs(g.z-z)/(.003+.017*z);
    float weight=k/(1.+dz*dz*1.67);
    glare+=texelFetch(uSurfaceLit,at,0)*weight;
    sum+=weight;
}
vec3 resolveIV(vec3 base){
    int tag=int(round(texelFetch(uHdr,ivec2(gl_FragCoord.xy),0).a*128.));
    float z=depth4(vUv);
    if(tag==0||tag>13||tag==9||tag==5||z>19.)return base;
    float micro=0.;
    // A snow drift already gets its contact from the world rays. Reading tiny
    // slope changes as edges here would outline every strip of the snow mesh.
    if((uPlan&2)!=0&&tag!=10&&z<10.){
        vec2 st=1./vec2(textureSize(uScreenZ,0));
        float pixel=max(.00001,z*2./uLens4);
        float nearRadius=clamp(.0042/pixel,1.25,4.8);
        float farRadius=clamp(.021/pixel,3.8,11.);
        float r=nearRadius*pixel,s=farRadius*pixel;
        micro=groove(z,vec2(nearRadius*st.x,0.),r)+groove(z,vec2(0.,st.y*nearRadius),r);
        micro+=.67*(groove(z,st*vec2(.707,.707)*farRadius,s)+groove(z,st*vec2(.707,-.707)*farRadius,s));
        micro=min(.226,.082*micro)*(1.-smoothstep(6.,10.,z));
    }
    vec2 coord=vUv*uGrid4-.5;
    ivec2 origin=ivec2(floor(coord));
    vec4 energy=vec4(0.);
    float weight=.0;
    vec2 f=fract(coord);
    add4(origin,tag,z,(1.-f.x)*(1.-f.y),energy,weight);
    add4(origin+ivec2(1,0),tag,z,f.x*(1.-f.y),energy,weight);
    add4(origin+ivec2(0,1),tag,z,(1.-f.x)*f.y,energy,weight);
    add4(origin+ivec2(1,1),tag,z,f.x*f.y,energy,weight);
    energy/=max(.41,weight);
    float shadow=clamp(1.-micro-.53*energy.a,.51,1.);
    vec3 shine=energy.rgb*(1.-.81*min(vec3(1.),base));
    // The main tone pass has already converted linear samples to display light.
    vec3 c=base*shadow;
    return sqrt(max(c*c+shine*.62,vec3(0.)));
}
