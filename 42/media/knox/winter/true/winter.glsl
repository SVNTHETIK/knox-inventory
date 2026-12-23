// Several optical depths behind the existing mesh of the street. Every layer
// is intersected in metres, so the treeline, rooftops and snow have parallax.
vec2 planeAt(vec3 p,vec3 ray,float z){return p.xy+ray.xy*(z-p.z)/min(ray.z,-.047);}
float edgeAt(float plane,float width){return 1.-smoothstep(-width,width,plane);}
float spruce(vec2 q,float stride,float salt){
    float cell=floor(q.x/stride);
    float seed=hash(vec2(cell,salt));
    float stem=abs(mod(q.x,stride)-stride*(.25+.5*seed));
    float ground=-.54+.48*sin(.59*q.x+seed);
    float h=(q.y-ground)/(stride*(1.38+1.79*seed));
    if(h>1.02||h<0.)return 0.;
    float branch=fract(h*(9.+3.*seed)+.057*sin(14.*q.x));
    float snow=1.27-.32*branch+.24*(noise(q*vec2(4.,15.))-.5);
    float spread=(1.-h)*stride*(.34+.16*seed)*snow;
    return edgeAt(stem-max(.038,spread),.052)*smoothstep(.0,.08,h);
}
float curtain(vec2 q,float k){
    float advection=uWeather.w*.86+uWeather.x*.5;
    q*=vec2(.6,1.52);
    q+=vec2(-advection*k,.46*uWeather.x*k);
    return .66*noise(q*.78)+.23*noise(q*1.98+3.1)+.11*noise(q*6.23+19.2);
}
float spindrift(vec2 p,float seed){
    vec2 grid=p*vec2(3.2,9.3);
    grid.x-=uWeather.w*(3.28+seed);
    grid.y+=uTime*4.33;
    grid.y+=.73*grid.x;
    vec2 base=floor(grid);
    float id=hash(base+seed);
    vec2 d=fract(grid)-vec2(.34+.32*id,.15+.7*hash(base.yx+seed*.8));
    return exp(-dot(d*d,vec2(33.,290.)))*smoothstep(.6,.94,id);
}
void main(){
    vec4 far=uInvViewProj*vec4(vUv*2.-1.,1.,1.);
    vec3 ray=normalize(far.xyz/far.w-uEye);
    vec3 origin=uEye*1.22;
    vec2 ridge=planeAt(origin,ray,-45.);
    vec2 farP=planeAt(origin,ray,-32.);
    vec2 home=planeAt(origin,ray,-24.);
    vec2 closeP=planeAt(origin,ray,-15.6);
    float clear=clarityIV();
    float front=curtain(closeP,.69);
    float mid=curtain(home,.42);
    float bank=curtain(farP,.34);
    float clarity=(.39+.61*clear)*(.26+.74*(1.-smoothstep(.23,.82,front)));
    float ridgeLine=2.2+1.86*noise(vec2(.077*ridge.x,5.));
    float distant=edgeAt(ridge.y-ridgeLine,1.6);
    float tree1=spruce(farP+vec2(1.,-.51),3.79,4.7);
    float tree2=spruce(home-vec2(1.1,.04),2.64,4.2)*(1.-smoothstep(-4.2,1.5,home.x));
    float copse=spruce(farP-vec2(.82,.64),3.23,6.8);
    float bough=spruce(closeP+vec2(1.5,0.),2.57,6.1)*smoothstep(3.6,6.2,abs(closeP.x-1.6));
    vec3 sky=mix(vec3(.524,.678,.755),vec3(.178,.279,.388),smoothstep(.0,.53,ray.y));
    sky+=vec3(.017,.014,.011)*(5.*bank-2.);
    sky*=1.-distant*.18;
    vec3 snow=vec3(.572,.699,.773);
    sky=mix(sky,vec3(.157,.218,.268),.54*tree1);
    sky=mix(snow,sky,(.36+.5*(1.-bank))*clarity);
    sky=mix(sky,vec3(.124,.192,.216),max(copse*.63,tree2*.68));
    sky=mix(snow*(.87+.28*mid),sky,clarity*(.57+.32*(1.-mid)));
    sky=mix(sky,vec3(.189,.239,.271),.53*bough*clarity);
    float drift=spindrift(home,1.8)*.081+spindrift(closeP,3.8)*.104;
    float eddy=.87+.26*front+.06*bank;
    sky=sky*eddy+vec3(.82,.91,1.)*drift;
    sky+=.11*vec3(.79,.86,1.)*(1.-smoothstep(-.12,.08,ray.y));
    fragColor=vec4(bankIV(origin,ray,sky*mix(.84,1.03,clear),45.),0.);
}
