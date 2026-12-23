#version 330 core
// A small, antialiased footprint per aperture tap keeps snow and fine strands from
// breaking up into pinpricks. Reject mixed-depth footprints in the lens pass.
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uSource;
uniform bool uLinearize;
void main(){
    vec2 h=.5/vec2(textureSize(uSource,0));
    vec3 a=textureLod(uSource,vUv+h,0.).rgb;
    vec3 b=textureLod(uSource,vUv-h,0.).rgb;
    vec3 c=textureLod(uSource,vUv+vec2(h.x,-h.y),0.).rgb;
    vec3 d=textureLod(uSource,vUv-vec2(h.x,-h.y),0.).rgb;
    fragColor=vec4(.25*(uLinearize?(a*a+b*b+c*c+d*d):(a+b+c+d)),1.);
}
