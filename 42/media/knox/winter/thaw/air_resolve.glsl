// Match each full-resolution sample to fog integrated up to the same surface.
// Keep depth in the air texture so a silhouette cannot borrow a dark foreground ray.
vec3 airAtDepth(float d){
    float z=uNear*uFar/(uFar-d*(uFar-uNear));
    ivec2 size=textureSize(uAir,0);
    vec2 grid=vUv*vec2(size)-.5;
    ivec2 base=ivec2(floor(grid));
    vec2 f=fract(grid);
    vec3 sum=vec3(0.);
    float weight=0.;
    for(int i=0;i<4;i++){
        ivec2 off=ivec2(i&1,i>>1);
        vec4 tap=texelFetch(uAir,clamp(base+off,ivec2(0),size-1),0);
        vec2 w=mix(1.-f,f,vec2(off));
        float dz=(tap.a-z)/(.035+.021*z);
        float a=w.x*w.y/(1.+dz*dz*dz*dz);
        sum+=tap.rgb*a;
        weight+=a;
    }
    return weight>.00001?sum/weight:textureLod(uAir,vUv,0.).rgb;
}
