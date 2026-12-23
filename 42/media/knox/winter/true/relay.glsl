// One extra, *live* diffuse bounce. Each 3D sample seeks the lit side of its
// visible surfaces and multiplies incoming energy by their linear reflectance.
uniform sampler2D uPaths,uFirst;
vec4 fieldAt(vec3 q,vec3 size,float top){
    vec3 at=clamp(q,vec3(0.),size-1.);
    vec2 uv=vec2(.5+at.x,.5+top+floor(at.z)*size.y+at.y)/vec2(64.,576.);
    return mix(textureLod(uFirst,uv,0.),textureLod(uFirst,uv+vec2(0.,size.y/576.),0.),fract(at.z));
}
vec4 readAt(vec3 hit,vec3 n){
    vec3 cell=(hit-vec3(-3.835,1.113,.255))/.05;
    if(all(greaterThan(cell,vec3(0.,-1.,0.)))&&all(lessThan(cell,vec3(63.,11.,23.))))
        return fieldAt(cell+.61*n,vec3(64.,12.,24.),288.);
    return fieldAt((hit-vec3(-6.2,.078,-8.05))/vec3(.4,.38,.4)+.48*n,vec3(32.,9.,32.),0.);
}
void main(){
    ivec2 at=ivec2(gl_FragCoord.xy);
    bool top=at.y>=288;
    if(!top&&at.x>=32){fragColor=vec4(0.);return;}
    int s=top?at.y-288:at.y;
    int index=top?9216+s*64+at.x:s*32+at.x;
    vec3 p=top?vec3(-3.835,1.113,.255)+vec3(at.x,s%12,s/12)*.05
                 :vec3(-6.2,.078,-8.05)+vec3(at.x,s%9,s/9)*vec3(.4,.38,.4);
    vec4 initial=texelFetch(uFirst,at,0);
    ivec2 start=ivec2((index&31)*48,index/32);
    vec3 second=vec3(0.);
    for(int k=0;k<24;k++){
        vec4 a=texelFetch(uPaths,start+ivec2(k*2,0),0);
        if(a.w<0.)continue;
        vec3 n=texelFetch(uPaths,start+ivec2(k*2+1,0),0).xyz;
        vec3 q=p+a.xyz;
        vec4 incoming=readAt(q,n);
        int rgb=int(a.w);
        vec3 pigment=vec3(rgb&255,(rgb>>8)&255,(rgb>>16)&255)/255.;
        pigment*=pigment;
        float falloff=1./(1.+dot(a.xyz,a.xyz)*(top?.43:.068));
        second+=(incoming.rgb*3.77+skyReturnIV(q,n)*.29)*pigment*falloff*(1.-.81*incoming.w);
    }
    vec3 add=min(vec3(.035),second*(1.72/24.))*(1.-.91*initial.w);
    fragColor=vec4(initial.rgb+add,initial.w);
}
