#version 330 core
layout(location=0) out float clipDepth;
layout(location=1) out vec2 velocity;
in vec2 vUv;
in vec4 historyClip;
uniform vec2 uTexel, uShift;
uniform sampler2D uTexture;
uniform bool uCut;
void main(){
    if(texture(uTexture,vUv).a<.5)discard;
    vec2 uv=(gl_FragCoord.xy-uShift)*uTexel;
    clipDepth=gl_FragCoord.z;
    velocity=uCut||historyClip.w<=.00001 ? vec2(0.) :
        clamp(historyClip.xy*(.5/historyClip.w)+.5-uv,-1.,1.);
}
