#version 330 core
flat in vec3 vPower;
flat in int vPane;
flat in vec3 vLocus;
out vec4 fragColor;
void main(){
    if(int(gl_FragCoord.x>=384.)!=vPane)discard;
    // Compatibility profiles do not necessarily supply gl_PointCoord.
    vec2 d=(gl_FragCoord.xy-vLocus.xy)/vLocus.z;
    float r=dot(d,d);
    if(r>1.)discard;
    fragColor=vec4(vPower*(exp(-r*4.6)-.01005),0.);
}
