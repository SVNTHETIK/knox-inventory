#version 330 core
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uScene,uDepth,uMotion;
uniform vec2 uRange,uPixel,uShift,uShutter;
float distanceKey(vec2 p){
    return mix(uRange.x,uRange.y,textureLod(uDepth,p+uShift,0).r);
}
void main(){
    vec4 base=textureLod(uScene,vUv,0);
    vec2 motion=textureLod(uMotion,vUv+uShift,0).rg*uShutter.x;
    float span=length(motion/uPixel);
    if(span<.75){fragColor=base;return;}
    // Soft limit on fast spins. No colour history, so a stopped camera clears
    // immediately. Sample around the current pose, never trail the prior frame.
    float lengthPx=span*inversesqrt(1.+pow(span/uShutter.y,2.));
    motion*=lengthPx/span;
    float z=distanceKey(vUv);
    vec3 rgb=base.rgb;
    float total=1.;
    int taps=int(clamp(ceil(lengthPx*.5),2.,12.));
    for(int i=1;i<=taps;i++){
        float t=float(i)/float(taps);
        for(int s=-1;s<=1;s+=2){
            vec2 uv=vUv+motion*(.5*t*float(s));
            float layer=abs(distanceKey(uv)-z)/max(.05,z);
            // A pan carries the wall and a silhouette together. Only separate
            // depth layers where their projected motion actually disagrees.
            vec2 other=textureLod(uMotion,uv+uShift,0).rg*uShutter.x;
            float drift=length((other-motion*(span/lengthPx))/uPixel);
            float separate=smoothstep(.06,.38,layer)*smoothstep(.8,3.8,drift);
            float weight=(1.-separate)*(1.-.46*t*t);
            rgb+=weight*textureLod(uScene,uv,0).rgb;
            total+=weight;
        }
    }
    fragColor=vec4(mix(base.rgb,rgb/total,smoothstep(.75,2.,span)),base.a);
}
