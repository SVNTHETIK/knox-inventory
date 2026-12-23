#version 330 core
// Surface depths are already normalized. Motion points from the unjittered
// current sample to the same point in the previous camera, in UV units.
layout(location=0) out float clipDepth;
layout(location=1) out vec2 velocity;
uniform sampler2D uSceneZ;
uniform mat4 uToPrevious;
uniform vec2 uTexel, uShift;
uniform bool uCut;
void main(){
    ivec2 pixel=ivec2(gl_FragCoord.xy);
    clipDepth=texelFetch(uSceneZ,pixel,0).r;
    vec2 sampleUV=(gl_FragCoord.xy-uShift)*uTexel;
    vec4 old=uToPrevious*vec4(sampleUV*2.-1.,clipDepth,1.);
    velocity=uCut||old.w<=.00001 ? vec2(0.) : clamp(old.xy*(.5/old.w)+.5-sampleUV,-1.,1.);
}
