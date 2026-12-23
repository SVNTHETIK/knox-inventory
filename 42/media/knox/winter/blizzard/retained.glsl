uniform sampler2DArray illum6;
uniform bool useTable6;
uniform vec2 center6,shadeScale6;
vec2 oct6(vec3 n){
    n/=dot(abs(n),vec3(1.));
    return n.z>=0.?n.xy:(1.-abs(n.yx))*mix(vec2(-1.),vec2(1.),step(vec2(0.),n.xy));
}
float group6(vec3 n){
    vec2 v=round((oct6(n)+1.)*15.);
    return v.x+v.y*32.;
}
// The map does not move with the temporal subsample. Prefer the sample on the
// same side of an edge. Only the lamp contribution is filtered, never paint.
vec4 cached6(vec3 normal,out vec3 gloss){
    vec2 p=(gl_FragCoord.xy-center6)*shadeScale6;
    ivec2 size6=textureSize(illum6,0).xy;
    ivec2 at=clamp(ivec2(p),ivec2(0),size6-1);
    float key=group6(normal),depth=1./gl_FragCoord.w;
    vec4 lo=texelFetch(illum6,ivec3(at,0),0);
    vec4 hi=texelFetch(illum6,ivec3(at,1),0);
    float slope=min(depth*.017,.002+abs(dFdx(depth))+abs(dFdy(depth)));
    float ok=depth*.0016+slope/shadeScale6.y;
    if(abs(lo.w-depth)>ok||hi.w!=key){
        ivec2 dir=ivec2(mix(vec2(-1.),vec2(1.),step(vec2(.5),fract(p))));
        vec4 a=lo,b=hi;
        float best=abs(lo.w-depth)+(hi.w==key?.0:.07*depth);
        for(int i=1;i<=3;i++){
            ivec2 next=clamp(at+dir*ivec2(i&1,i>>1),ivec2(0),size6-1);
            lo=texelFetch(illum6,ivec3(next,0),0);
            hi=texelFetch(illum6,ivec3(next,1),0);
            if(abs(lo.w-depth)<=ok&&hi.w==key)break;
            float score=abs(lo.w-depth)+(hi.w==key?.0:.07*depth);
            if(score<best){best=score;a=lo;b=hi;}
            if(i==3){
                lo=a;hi=b;
                if(abs(lo.w-depth)>.08*depth||hi.w!=key){hi.rgb*=.054;lo.rgb*=.45;}
            }
        }
    }
    gloss=hi.rgb;
    return vec4(lo.rgb,(abs(lo.w-depth)<=ok&&hi.w==key)?1.:0.);
}
