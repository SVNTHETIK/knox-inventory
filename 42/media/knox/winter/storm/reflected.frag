#version 330 core
// Planar capture of actual moving and stationary counter props. The ceiling and
// distant walls have a separate, rougher contribution in the main material.
in vec3 vWorld,vNormal;
in vec2 vUv;
in vec4 vTint;
flat in int vFinish;
uniform sampler2D uTexture;
uniform float uFire,uLights;
out vec4 fragColor;
// @wind
void main(){
    vec3 p=vWorld*1.22;
    if(p.y<1.104||p.y>2.18||p.z<.22||p.z>1.49||abs(p.x)>4.4||vFinish==12)discard;
    vec4 tex=texture(uTexture,vUv);
    if(tex.a<.5)discard;
    vec3 n=normalize(vNormal);
    vec3 sky=vec3(.195,.238,.29)*(.64+.17*n.y-.19*n.z)*(.53+.47*shaftPower(p));
    vec3 d=vec3(-1.52,1.166,4.03)-p;
    vec3 warm=vec3(.41,.172,.051)*uFire*(.5+.5*n.z)/(.1+dot(d,d));
    vec3 result=tex.rgb*vTint.rgb*(sky+warm+vec3(.014,.007,.004)*uLights);
    if(vFinish==5||vFinish==2)result+=vec3(.015,.021,.025)*pow(abs(n.z),8.);
    fragColor=vec4(result,1.);
}
