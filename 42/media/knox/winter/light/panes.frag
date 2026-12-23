#version 330 core
in vec3 vWorld,vNormal;
in vec2 vUv;
in vec4 vTint;
out vec4 fragColor;
uniform vec3 uEye;
uniform sampler2D uTexture;
// @lights
void main(){
    vec4 tex=texture(uTexture,vUv);
    if(tex.a<.02)discard;
    vec3 v=normalize(uEye-vWorld);
    vec3 n=normalize(vNormal);
    vec3 r=reflect(-v,n);
    float shiny=pow(1.-clamp(abs(dot(n,v)),0.,1.),4.);
    vec3 glint=vec3(.31,.44,.55)*(.04+.27*shiny);
    for(int i=0;i<uCount;i++){
        vec3 d=uAt[i].xyz-vWorld*1.22;
        float a=dot(normalize(d),r);
        if(a>.89)glint+=uTint[i]*pow(a,160.)*lineOfSight(vWorld*1.22,i);
    }
    fragColor=vec4(tex.rgb*vTint.rgb+glint,min(1.,tex.a+.12*shiny));
}
