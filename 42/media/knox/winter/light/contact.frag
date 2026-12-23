#version 330 core
// Two scales of contact shading. Work from actual depth samples, no centimetre-sized dead zone.
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uDepth;
uniform mat4 uProj,uInvProj;
uniform vec2 uTexel;

vec3 positionAt(ivec2 pixel) {
    ivec2 grid=textureSize(uDepth,0);
    pixel=clamp(pixel,ivec2(0),grid-1);
    vec2 p=(vec2(pixel)+.5)/vec2(grid);
    vec4 q=uInvProj*vec4(p*2.-1.,texelFetch(uDepth,pixel,0).x*2.-1.,1.);
    return q.xyz/q.w;
}
float horizon(vec3 p,vec3 n,vec2 v,float scale,float bias) {
    ivec2 grid=textureSize(uDepth,0);
    vec3 d=positionAt(ivec2((vUv+v)*vec2(grid)))-p;
    float len=length(d);
    float into=max(0.,dot(n,d)-bias-.035*len);
    return min(.93,into/max(len,.00001))*(1.-smoothstep(.15*scale,scale,len));
}
void main() {
    ivec2 grid=textureSize(uDepth,0);
    ivec2 center=clamp(ivec2((gl_FragCoord.xy*uTexel)*vec2(grid)+.0005),ivec2(0),grid-1);
    if(texelFetch(uDepth,center,0).r>=1.){fragColor=vec4(1.);return;}
    vec3 p=positionAt(center);
    vec3 r=positionAt(center+ivec2(1,0))-p,l=p-positionAt(center-ivec2(1,0));
    vec3 t=positionAt(center+ivec2(0,1))-p,b=p-positionAt(center-ivec2(0,1));
    vec3 n=cross(abs(r.z)<abs(l.z)?r:l,abs(t.z)<abs(b.z)?t:b);
    n*=inversesqrt(max(dot(n,n),1e-22));
    if(dot(n,p)>0.)n=-n;
    vec2 projection=.5*vec2(uProj[0][0],uProj[1][1])/max(.04,-p.z);
    float noise=fract(52.9829189*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))));
    float ang=noise*6.2831853;
    vec2 d=vec2(cos(ang),sin(ang));
    const mat2 rotor=mat2(-.737368879,.67549029,-.67549029,-.737368879);
    float small=0.,large=0.;
    float size=clamp(-p.z*.013,.023,.082);
    float bias=max(.00019,-p.z*.00023);
    for(int i=0;i<14;i++){
        float k=(float(i)+.6)/14.;
        vec2 dir=d*projection;
        small+=horizon(p,n,dir*(size*(.043+.84*k*k)),size,bias);
        large+=horizon(p,n,-dir*(.022+.285*k*k),.345,max(.001,bias*2.7));
        d=rotor*d;
    }
    float strength=1.36*small+1.01*large;
    fragColor=vec4(clamp(exp(-strength/14.),.37,1.));
}
