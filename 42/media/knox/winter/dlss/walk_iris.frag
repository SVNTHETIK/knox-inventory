#version 330 core
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uScene,uDepth,uFocus;
uniform vec2 uRange,uShift,uPixel,uLens;
float dioptres(vec2 uv){
    return mix(uRange.x,uRange.y,textureLod(uDepth,uv+uShift,0).r);
}
float circle(float z,float focus){
    float difference=max(0.,abs(z-focus)-(.055+.11*focus)/uLens.y);
    return uLens.x*min(8.5,6.8*uLens.y*difference);
}
void main(){
    vec4 center=textureLod(uScene,vUv,0);
    float focus=texelFetch(uFocus,ivec2(0),0).r;
    float z=dioptres(vUv);
    // Keep a useful sharp band across a small prop. Zoom closes that band.
    float own=circle(z,focus);
    float radius=own;
    // Allow a defocused foreground to spread just beyond its silhouette.
    // A sharp subject must still mask all the background behind it.
    if(own<7.*uLens.x){
        vec2 stepUV=uPixel*max(1.,3.7*uLens.x);
        float front=max(max(dioptres(vUv+stepUV),dioptres(vUv-stepUV)),
                        max(dioptres(vUv+vec2(stepUV.x,-stepUV.y)),
                            dioptres(vUv+vec2(-stepUV.x,stepUV.y))));
        if(front>max(z,focus))radius=max(radius,circle(front,focus));
    }
    if(radius<.42){fragColor=center;return;}
    // A fixed spiral stays still between frames. Suppress leakage between
    // different layers, especially bright windows behind a focused object.
    vec2 ray=vec2(1.,0.);
    vec3 rgb=center.rgb,spill=vec3(0.);
    float total=1.,coverage=0.;
    int taps=radius<2.1?10:radius<4.2?18:32;
    for(int i=0;i<taps;i++){
        float r=sqrt((float(i)+.5)/float(taps));
        vec2 uv=vUv+uPixel*ray*(radius*r);
        ray=mat2(-.7373689,.6754903,-.6754903,-.7373689)*ray;
        float other=dioptres(uv);
        float different=smoothstep(.06,.24,abs(other-z)/max(.08,z));
        vec3 sampleRGB=textureLod(uScene,uv,0).rgb;
        float reach=smoothstep(r*radius-.5,r*radius+.5,circle(other,focus));
        // Gather across distant layers only when both sides are out of focus.
        float accept=other<z&&z>focus ? 1. : mix(1.,reach,different);
        float weight=accept*(1.-.3*r*r);
        rgb+=sampleRGB*weight;
        total+=weight;
        if(other>max(z,focus)){
            spill+=sampleRGB*(reach*different);
            coverage+=reach*different;
        }
    }
    vec3 focused=center.rgb+(spill-center.rgb*coverage)/float(taps);
    fragColor=vec4(mix(focused,rgb/total,smoothstep(.42,1.35,own)),center.a);
}
