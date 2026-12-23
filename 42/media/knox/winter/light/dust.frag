#version 330 core
in float vBright;
in vec3 vLit;
out vec4 fragColor;
uniform vec3 uColor;
void main(){
    vec2 q=gl_PointCoord*2.-1.;
    float soft=max(0.,1.-dot(q,q));
    fragColor=vec4(uColor*vLit*(soft*vBright),1.);
}
