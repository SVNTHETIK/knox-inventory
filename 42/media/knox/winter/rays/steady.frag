#version 330 core
// Keep the exposure, optical depth and heat haze in separate stages. Blend only a
// reprojected surface which is still inside the live camera and visible this frame.
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uNow,uPrevious,uDepth;
uniform mat4 uInverse,uOld;
uniform vec2 uStep;
uniform float uBlend;
float lum(vec3 c){return dot(c,vec3(.2126,.7152,.0722));}
void main(){
    float z=textureLod(uDepth,vUv,0.).x;
    float depth=20./(200.-z*199.9);
    vec3 now=textureLod(uNow,vUv,0.).rgb;
    vec3 a=textureLod(uNow,vUv-vec2(uStep.x,0.),0.).rgb;
    vec3 b=textureLod(uNow,vUv+vec2(uStep.x,0.),0.).rgb;
    vec3 c=textureLod(uNow,vUv-vec2(0.,uStep.y),0.).rgb;
    vec3 d=textureLod(uNow,vUv+vec2(0.,uStep.y),0.).rgb;
    vec3 lo=min(now,min(min(a,b),min(c,d))),hi=max(now,max(max(a,b),max(c,d)));
    vec3 avg=.25*(a+b+c+d);
    float bright=lum(now);
    float diff=abs(bright-lum(avg));
    // Suppress isolated hot samples, without widening the contour of a wire.
    float sparkle=smoothstep(.029,.213,diff)*smoothstep(.15,.43,bright);
    vec3 centre=mix(now,avg,.118*sparkle);
    fragColor=vec4(centre,depth);
    if(uBlend<.001||z>=1.)return;
    vec4 world=uInverse*vec4(vUv*2.-1.,z*2.-1.,1.);
    vec4 old=uOld*(world/world.w);
    if(old.w<.1)return;
    vec2 uv=old.xy/old.w*.5+.5;
    if(min(uv.x,uv.y)<.001||max(uv.x,uv.y)>.999)return;
    vec4 previous=textureLod(uPrevious,uv,0.);
    float error=abs(old.w-previous.w);
    float tolerance=.0017+old.w*.009;
    if(error>tolerance*3.)return;
    float confidence=1.-smoothstep(tolerance,tolerance*3.,error);
    vec3 width=.78*abs(now-avg)+.23*(hi-lo)+.0041;
    vec3 bounded=clamp(previous.rgb,max(now-width,lo-.0027),min(now+width,hi+.0027));
    float movement=length((uv-vUv)/uStep);
    float change=abs(lum(previous.rgb)-bright);
    confidence*=1.-smoothstep(.017,.168,change);
    confidence*=1.-.82*smoothstep(1.7,23.,movement);
    fragColor.rgb=mix(centre,bounded,clamp(confidence*uBlend,.0,.86));
}
