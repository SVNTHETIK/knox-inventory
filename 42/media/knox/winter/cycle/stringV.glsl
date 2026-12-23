// Secondary rays use the same capture positions as the direct shadow pass.
// Compare before interpolation so a texel crossing does not switch a whole ray.
uniform vec4 uWireOrigins[25];
float wireVisibility5(vec3 p,int i){
    vec2 lo,hi;
    float size;
    vec4 origin=uWireOrigins[i];
    vec3 q=cubeTile(i,p-(origin.w>0.?origin.xyz:uAt[i].xyz),lo,hi,size);
    vec2 uv=clamp(q.xy,lo,hi)-.5;
    vec2 a=floor(uv);
    vec2 f=fract(uv);
    float ref=q.z-max(.002,q.z*.001);
    float a0=step(ref,hitDistance(a,i));
    float a1=step(ref,hitDistance(a+vec2(1.,0.),i));
    float b0=step(ref,hitDistance(a+vec2(0.,1.),i));
    float b1=step(ref,hitDistance(a+vec2(1.),i));
    return mix(mix(a0,a1,f.x),mix(b0,b1,f.x),f.y);
}
vec3 fromWire(vec3 p,vec3 n){
    vec3 sum=vec3(0.);
    for(int i=1;i<uCount;i++){
        vec3 delta=uAt[i].xyz-p;
        float nl=dot(delta,n);
        if(nl<=0.)continue;
        float d2=dot(delta,delta);
        float shade=wireVisibility5(p+n*(.011+.0028*sqrt(d2)),i);
        if(shade>.0)sum+=uTint[i]*shade*(nl*inversesqrt(max(d2,.001))*inverseFalloff(i,d2));
    }
    return sum;
}
