#version 330 core
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uPicture,uDepth;
uniform vec2 uStep;
uniform float uNear,uFar;
uniform bool uContact;
float z(vec2 uv){
    return uNear*uFar/(uFar-textureLod(uDepth,uv,0).r*(uFar-uNear));
}
void main() {
    float depth=z(vUv);
    float w=1.;
    vec4 sum=texture(uPicture,vUv);
    // Allow perspective on the same board. Block colour from the background at silhouettes.
    float slope=min(abs(z(vUv-uStep)-depth),abs(z(vUv+uStep)-depth));
    float sigma=uContact?(.0017+.007*depth):(.038+.019*depth);
    for(int i=-3;i<=3;i++){
        if(i==0)continue;
        vec2 p=vUv+float(i)*uStep;
        float dz=max(0.,abs(z(p)-depth)-min(.04*depth,slope)*abs(float(i)));
        float weight=exp(-float(i*i)*(uContact?.32:.19)-dz*dz/(sigma*sigma));
        w+=weight;
        sum+=texture(uPicture,p)*weight;
    }
    fragColor=sum/w;
}
