#version 330 core
uniform sampler2D uDepth;
uniform vec2 uTexel;
in vec3 vEnergy;
in vec2 vDisc;
flat in float vDepth;
out vec4 fragColor;
void main(){
    float d=length(vDisc);
    if(d>=1.)discard;
    float here=20./(200.-199.9*texelFetch(uDepth,ivec2(gl_FragCoord.xy),0).x);
    if(here+.092<vDepth)discard;
    float rim=exp(-186.*(d-.78)*(d-.78));
    float t=.69+.39*rim+.18*(1.-d);
    fragColor=vec4(vEnergy*t*(1.-smoothstep(.76,1.,d)),0.);
}
