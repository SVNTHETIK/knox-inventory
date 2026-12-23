out vec3 vLit;
vec3 gleam(vec3 p,int id,float r2){
    vec3 d=uAt[id].xyz-p;
    float s=dot(d,d);
    if(s>=r2)return vec3(0.);
    return uTint[id]*(.92*(1.-s/r2)/(.32+s))*lineOfSight(p,id);
}
void main(){
    float id=float(gl_VertexID);
    vec3 base=vec3(hash(id*1.17+.3),hash(id*2.31+1.7),hash(id*3.73+2.9));
    vec3 flow=vec3(.012,-.006,.03)*(.5+hash(id*4.19));
    vec3 sway=vec3(sin(uTime*(.21+base.x*.2)+id),sin(uTime*(.17+base.y*.2)+id*1.7),sin(uTime*(.13+base.z*.2)+id*2.3));
    vec3 uvw=fract(base+flow*uWind+sway*.012*(1.+2.*uGust));
    vec3 p=uBoxMin+uvw*uBoxSize;
    if(id>=2840.)p=(vec3(-6.,1.53,-8.)+vec3(8.7,1.52,1.64)*uvw)/1.22;
    if(id>=3072.)p=(vec3(-2.87,.76,2.4)+vec3(2.62,1.79,1.9)*uvw)/1.22;
    gl_Position=uViewProj*vec4(p,1.);
    gl_PointSize=(1.2+1.4*hash(id*5.1))*uPixel;
    vec3 s=(uLightViewProj*vec4(p,1.)).xyz*.5+.5;
    float transmission=0.;
    if(s.x>.0&&s.x<1.&&s.y>0.&&s.y<1.&&s.z<1.&&textureLod(uShadow,s.xy,0.).x>=s.z-.00016)transmission=1.;
    vLit=vec3(transmission);
    if(uCount>0&&p.z>1.8)vLit+=gleam(p*1.22,0,1.95);
    if(uCount>1&&p.z< -5.2)for(int i=1;i<uCount;i++)vLit+=gleam(p*1.22,i,1.32)*.46;
    vBright=.55+.45*sin(uTime*(.7+2.*base.y)+id*3.);
    if(max(vLit.x,max(vLit.y,vLit.z))<.035)gl_Position=vec4(2.,2.,2.,1.);
}
