#version 330 core
// 20 Dec, author. Reconstruct the sparse glossy contribution before
// enlargement. Keep the raw history intact and do not filter paint or depth.
uniform sampler2D uRays,uGuide;
uniform ivec2 uAxis;
out vec4 fragColor;
void main(){
    ivec2 p=ivec2(gl_FragCoord.xy),size=textureSize(uGuide,0);
    vec4 g=texelFetch(uGuide,p,0);
    vec4 center=texelFetch(uRays,p,0);
    int tag=int(round(g.w))/64;
    fragColor=center;
    if(tag==0)return;
    vec4 sum=center,weights=vec4(1.);
    for(int side=-1;side<=1;side+=2){
        vec4 prev=g;
        for(int i=1;i<=6;i++){
            ivec2 at=p+uAxis*(i*side);
            if(any(lessThan(at,ivec2(0)))||any(greaterThanEqual(at,size)))break;
            vec4 h=texelFetch(uGuide,at,0);
            if(int(round(h.w))/64!=tag)break;
            vec2 dn=h.xy-g.xy;
            float dz=abs(h.z-prev.z)/(.004+.045*prev.z);
            if(dot(dn,dn)>.012||dz>1.5)break;
            float f=float(i*i);
            float weight=exp2(-.085*f-92.*dot(dn,dn)-.7*dz*dz);
            vec4 w=weight*vec4(1.,1.,1.,exp2(-.63*f));
            sum+=texelFetch(uRays,at,0)*w;
            weights+=w;
            prev=h;
        }
    }
    fragColor=sum/weights;
}