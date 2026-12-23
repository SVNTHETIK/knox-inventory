// All ray and probe coordinates are in metres in this pass.
uniform vec3 uOrigins[3],uHead,uBody,uBase3,uTip3,uDoor3;
uniform vec4 uActors[3];
uniform int uPresent,uFlags3;
uniform float uFlame3,uFest3;
uniform sampler2D uShadow3;
uniform mat4 uLight3;
float clearSky(vec3 p){
    vec3 q=(uLight3*vec4(p/1.22,1.)).xyz*.5+.5;
    if(min(q.x,q.y)<0.||max(q.x,q.y)>1.||q.z>1.)return 0.;
    return step(q.z-.0004,textureLod(uShadow3,q.xy,0.).x);
}
vec3 skyAt(vec3 p){
    vec3 sky=vec3(.535,.72,.92)*shaftPower(p);
    return sky*(1.+.26*uWeather.y);
}
vec3 localLight(vec3 p,vec3 n,int i){
    vec3 d=uAt[i].xyz-p;
    float d2=dot(d,d);
    float nd=dot(d,n);
    if(nd<=0.||d2>uAt[i].w*uAt[i].w)return vec3(0.);
    float edge=inverseFalloff(i,d2);
    return uTint[i]*(nd*inversesqrt(max(d2,.001))*edge*lineOfSight(p+n*.013,i));
}
vec3 fromWire(vec3 p,vec3 n){
    if(uCount<2||p.z> -3.72)return vec3(0.);
    int hook=int(clamp((p.x+5.8)*2.46+1.5,1.,20.));
    vec3 sum=vec3(0.);
    for(int i=max(1,hook-2);i<=min(24,hook+(hook>=18?6:2));i++)sum+=localLight(p,n,i);
    return sum;
}
