// Filter visibility, not raw depths. The window atlas stores two adjacent views.
vec4 barDepth(sampler2D mapTex,vec2 uv,float slot,out vec4 w){
    ivec2 size=textureSize(mapTex,0);
    if(slot>=0.)size.x/=2;
    vec2 t=clamp(uv*vec2(size)-.5,vec2(0.),vec2(size-1));
    ivec2 ij=min(ivec2(t),size-2);
    vec2 f=t-vec2(ij);
    w=vec4(1.-f.x,f.x,1.-f.x,f.x)*vec4(1.-f.y,1.-f.y,f.y,f.y);
    if(slot>0.)ij.x+=size.x;
    return vec4(texelFetch(mapTex,ij,0).r,texelFetch(mapTex,ij+ivec2(1,0),0).r,
                texelFetch(mapTex,ij+ivec2(0,1),0).r,texelFetch(mapTex,ij+ivec2(1),0).r);
}
float barVisibility(sampler2D mapTex,vec2 uv,float slot,float ref,float bias){
    vec4 w;
    vec4 z=barDepth(mapTex,uv,slot,w);
    return dot(w,smoothstep(vec4(-.55),vec4(.55),(z-ref)/bias));
}
void barBlockers(sampler2D mapTex,vec2 uv,float slot,float ref,float bias,inout float sum,inout float count){
    vec4 w;
    vec4 d=ref-barDepth(mapTex,uv,slot,w);
    w*=smoothstep(vec4(0.),vec4(.55*bias),d);
    sum+=dot(w,d);
    count+=dot(w,vec4(1.));
}
