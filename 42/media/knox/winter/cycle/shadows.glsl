// The depth atlas is shared with the six faces of each lamp. Match its actual
// far plane; the classic room used 3.85m here even on a different projection.
float bulbVisibility(vec3 p,int i,float nl){
    vec2 lo,hi;float s;
    vec3 q=cubeTile(i,p-uAt[i].xyz,lo,hi,s);
    float far=uAt[i].w;
    float depth=max(.046,q.z-max(.00067,q.z*(.0041+.014*(1.-nl))));
    float ref=far*(depth-.046)/(depth*(far-.046));
    vec2 scale=vec2(1./3456.,1./2048.);
    // The projected filament eventually fits one hardware PCF footprint.
    // Keep the 24 separate tests even at the opposite end of the bar.
    vec2 uv=clamp(q.xy,lo,hi);
    float base=textureLod(uPointCmp,vec3(uv*scale,ref),0.);
    if(q.z>=3.46)return base;
    float blocker=hitDistance(uv,i);
    // The frosted wall of the lamp is the extended light source.
    float softness=2.42*max(0.,1./max(.071,blocker)-1./depth);
    float support=1.18*(1.-smoothstep(.72,1.3,depth));
    float spread=min(4.7,max(support,softness))*(1.-smoothstep(2.58,3.46,q.z));
    if(spread<.42)return base;
    float total=0.;
    for(int k=0;k<8;k++){
        vec2 st=clamp(q.xy+disk[k+3]*spread,lo,hi);
        total+=textureLod(uPointCmp,vec3(st*scale,ref),0.);
    }
    return mix(base,(total+base)/9.,smoothstep(.42,.71,spread));
}
