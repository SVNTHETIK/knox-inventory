#version 330 core
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uPicture,uBloom,uMeter,uDepth;
uniform float uBloomPower,uTime,uOnFoot,uHeat,uLens;
uniform vec2 uSize;
uniform mat4 uVP;
uniform vec4 uWeather;
uniform bool uAdjust;
float grain(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
vec2 heat(vec2 st){
    if(uHeat<.09)return st;
    // The projected hot column starts at the real top cap, and must be behind
    // both the camera's near plane and any foreground glass, book or shelf.
    vec4 dst=uVP*vec4(vec3(-1.52,1.352,4.03)/1.22,1.);
    if(dst.w<.04)return st;
    vec2 delta=(st*2.-1.-dst.xy/dst.w)*vec2(uSize.x/uSize.y,1.)*dst.w*1.22/uLens;
    if(abs(delta.x)>.15||delta.y<-.035||delta.y>.27)return st;
    float behind=dst.z/dst.w*.5+.4998;
    if(textureLod(uDepth,st,0.).r<behind)return st;
    float t=uTime;
    float x=delta.x-.019*sin(40.*delta.y-3.1*t)*delta.y*4.-uWeather.y*delta.y*.12;
    float w=exp(-x*x*485.)*smoothstep(-.025,.049,delta.y)*(1.-smoothstep(.055,.242,delta.y));
    vec2 wave=vec2(sin(delta.y*112.-t*6.8+1.4*sin(73.*x+3.1*t)),sin(delta.y*81.-t*5.+sin(x*60.)));
    vec2 shift=st+wave*vec2(.00052,.00024)*w*uHeat*clamp(.83*uLens/dst.w,.34,2.4);
    return textureLod(uDepth,shift,0.).r<behind?st:shift;
}
void main(){
    vec2 st=heat(vUv);
    vec3 direct=texture(uPicture,st).rgb;
    vec3 bloom=texture(uBloom,st).rgb;
    vec3 c=direct+bloom*uBloomPower*.84;
    float y=dot(c,vec3(.2126,.7152,.0722));
    float low=1.-smoothstep(.044,.478,y);
    float black=1.-smoothstep(.026,.174,y);
    c*=1.+(.135+.235*uOnFoot)*low;
    c*=mix(vec3(1.),vec3(.946,.997,1.071),low);
    c+=vec3(.0051,.0076,.0114)*black;
    if(uAdjust){
        float sensitivity=texelFetch(uMeter,ivec2(0),0).r;
        c*=1.+(sensitivity-1.)*(1.-.78*smoothstep(.35,.91,y));
    }
    float brightness=dot(c,vec3(.2126,.7152,.0722));
    float warm=smoothstep(.024,.23,c.r-c.b);
    c=mix(vec3(brightness),c,.927+.069*warm);
    c*=1.+.055*smoothstep(.10,.31,y)-.036*low;
    c+=vec3(.008,.003,.001)*warm*smoothstep(.12,.42,y);
    float x=max(c.r,max(c.g,c.b));
    float excess=max(.0,x-.758);
    c*=(min(x,.758)+.242*(1.-exp(-4.132*excess)))/max(x,.0001);
    vec2 q=(vUv-.5)*vec2(1.11,1.);
    c*=1.-smoothstep(.012,.69,dot(q,q))*mix(.54,.34,uOnFoot);
    // Stationary, zero-mean grain below the high-frequency details of the scene.
    c+=(grain(floor(vUv*uSize)+.5)-.5)*(.0092-.003*black);
    fragColor=vec4(clamp(c,0.,1.),1.);
}
