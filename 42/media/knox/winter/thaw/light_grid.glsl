// 20 Dec, author. Reconstruct only incident light and gloss, never the material.
// Reject taps on another face or beyond the local depth slope.
vec4 cached6(vec3 normal,out vec3 gloss){
    vec2 p=(gl_FragCoord.xy-center6)*shadeScale6-.5;
    ivec2 limit=textureSize(illum6,0).xy-1;
    float key=group6(normal),depth=1./gl_FragCoord.w;
    float slope=min(depth*.017,.002+abs(dFdx(depth))+abs(dFdy(depth)));
    float ok=depth*.0016+slope/shadeScale6.y;
    vec2 f=fract(p);
    vec3 energy=vec3(0.);
    gloss=vec3(0.);
    float total=0.;
    for(int k=0;k<4;k++){
        ivec2 d=ivec2(k&1,k>>1);
        ivec2 tap=clamp(ivec2(floor(p))+d,ivec2(0),limit);
        vec4 lo=texelFetch(illum6,ivec3(tap,0),0);
        vec4 hi=texelFetch(illum6,ivec3(tap,1),0);
        vec2 w=mix(1.-f,f,vec2(d));
        float trust=hi.w==key?1.-smoothstep(ok,1.65*ok,abs(lo.w-depth)):0.;
        float weight=w.x*w.y*trust;
        energy+=lo.rgb*weight;
        gloss+=hi.rgb*weight;
        total+=weight;
    }
    float inv=1./max(total,.0001);
    gloss*=inv;
    return vec4(energy*inv,total);
}