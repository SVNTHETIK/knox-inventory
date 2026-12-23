#version 330 core
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uPicture,uBloom;
uniform float uBloomPower,uTime,uOnFoot;
uniform vec2 uSize;
float grain(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
void main(){
    vec3 c=texture(uPicture,vUv).rgb+texture(uBloom,vUv).rgb*uBloomPower*.94;
    float y=dot(c,vec3(.2126,.7152,.0722));
    float low=1.-smoothstep(.045,.5,y);
    c*=1.+(.135+.245*uOnFoot)*low;
    c=mix(vec3(dot(c,vec3(.2126,.7152,.0722))),c,.89);
    c*=mix(vec3(1.),vec3(.927,.992,1.066),low);
    c+=vec3(.005,.007,.011)*(1.-y);
    vec2 q=(vUv-.5)*vec2(1.11,1.);
    c*=1.-smoothstep(.012,.69,dot(q,q))*mix(.56,.36,uOnFoot);
    c+=(grain(vUv*uSize+fract(uTime*7.13)*91.)-.5)*.021;
    fragColor=vec4(c,1.);
}
