// Ray/triangle intersections on the GPU. Each object's reference-pose mesh
// uses its live inverse transform; open doors and rolling objects stay visible
// even when they are behind the camera. The ray directions need not be unit
// length after transformation. Their parameter still measures world metres.
uniform sampler2D uTree;
uniform sampler2DArray uOriginal;
uniform mat4 uInvObject[8];
uniform vec4 uCaps[72];
uniform int uLayer;
vec4 recordAt(int at){return texelFetch(uTree,ivec2(at&2047,at>>11),0);}
int rootAt(int object){
    return int(recordAt(object/4)[object&3]);
}
float ball(vec3 p,vec3 d,vec3 o,float radius){
    vec3 a=p-o;
    float t=dot(a,d),disc=t*t-dot(a,a)+radius*radius;
    return disc<0.?1e3:-t-sqrt(disc);
}
float bone(vec3 p,vec3 d,vec3 a,vec3 b,float r){
    vec3 k=b-a,q=p-a;
    float k2=dot(k,k);
    float u=dot(k,d),v=dot(k,q);
    float l=k2-u*u;
    float m=k2*dot(d,q)-v*u;
    float w=m*m-l*(k2*(dot(q,q)-r*r)-v*v);
    if(w>=0.&&l>.0000001){
        float t=(-m-sqrt(w))/l,y=v+t*u;
        if(y>0.&&y<k2)return t;
    }
    return min(ball(p,d,a,r),ball(p,d,b,r));
}
void intersectRoom(vec3 origin,vec3 direction,int id,inout float dist,inout vec3 pigment,inout vec3 normal){
    mat4 change=uInvObject[id];
    vec3 p=(change*vec4(origin,1.)).xyz;
    vec3 d=mat3(change)*direction;
    vec3 inv=1./mix(d,vec3(1e-8),lessThan(abs(d),vec3(1e-8)));
    int at=rootAt(id),stop=int(recordAt(at).w);
    vec3 localN=vec3(0.);
    bool touched=false;
    for(int stepIndex=0;stepIndex<896 && at<stop;++stepIndex){
        vec4 lo=recordAt(at),hi=recordAt(at+1);
        vec3 a=(lo.xyz-p)*inv,b=(hi.xyz-p)*inv;
        vec3 near=min(a,b),far=max(a,b);
        float start=max(.001,max(near.x,max(near.y,near.z)));
        if(start>min(dist,min(far.x,min(far.y,far.z)))){at=int(lo.w);continue;}
        at+=2;
        for(int i=0;i<int(hi.w);++i,at+=3){
            vec4 x=recordAt(at),u=recordAt(at+1),v=recordAt(at+2);
            vec3 e=p-x.xyz,h=cross(d,v.xyz);
            float det=dot(h,u.xyz);
            if(x.w<0.||abs(det)<1.e-10)continue;
            float s=dot(e,h)/det;
            if(s<0.||s>1.)continue;
            vec3 k=cross(e,u.xyz);
            float t=dot(k,d)/det;
            if(t<0.||t+s>1.)continue;
            float z=dot(v.xyz,k)/det;
            if(z>.0015&&z<dist){
                dist=z;touched=true;
                pigment=vec3(x.w,u.w,v.w);
                localN=cross(u.xyz,v.xyz);
            }
        }
    }
    if(touched)normal=normalize(transpose(mat3(change))*localN);
}
vec3 oilImage(vec3 p,vec3 d,float dist){
    vec3 q=uAt[0].xyz-p;
    float t=dot(q,d);
    if(t<=0.||t>dist+.05)return vec3(0.);
    vec3 off=t*d-q;
    float y=(off.y+.061)/.115;
    off.x-=.004*sin(7.*uWeather.x-4.*y)*y;
    float w=.018*(1.-.87*smoothstep(.22,1.,y));
    float glow=exp(-dot(off,off)/.0038);
    float core=exp(-dot(off.xz,off.xz)/(w*w))*smoothstep(-.04,.24,y)*(1.-smoothstep(.76,1.08,y));
    return uFlame3*(vec3(.62,.174,.022)*glow+vec3(4.,2.,.49)*core);
}
void main(){
    float x=vUv.x*6.;
    int face=int(x);
    vec2 uv=vec2(fract(x),vUv.y);
    // Small guard around each face to filter rough glass without cross-face contamination.
    vec2 st=(uv*2.-1.)*(80./72.);
    float s=(face&1)==0?1.:-1.;
    vec3 d=normalize(face<2?vec3(s,st.yx):face<4?vec3(st.x,s,st.y):vec3(st,s));
    vec3 p=uOrigins[uLayer];
    vec3 colour=vec3(0.),pigment=vec3(0.),n=vec3(0.);
    vec4 old=textureLod(uOriginal,vec3(clamp(st*.5+.5,.003,.997),float(6*uLayer+face)),1.6);
    float dist=22.;
    bool bvh=(uFlags3&4194304)!=0;
    if(bvh){
        for(int i=7;i>=0;i--){
            if(i==1&&uLayer==0||i==2&&uLayer==1||(uPresent&(1<<i))==0)continue;
            intersectRoom(p,d,i,dist,pigment,n);
        }
    }else dist=max(.03,old.w);
    bool triangle=dist<21.99&&bvh;
    for(int h=0;h<3;h++){
        vec4 cap=uActors[h];
        if(cap.w==0.||ball(p,d,cap.xyz,cap.w)>dist)continue;
        for(int j=0;j<12;j++){
            int k=h*24+j*2;
            vec4 a=uCaps[k],b=uCaps[k+1];
            if(a.w<=0.)break;
            float t=bone(p,d,a.xyz,b.xyz,a.w);
            if(t>.001&&t<dist){
                dist=t;triangle=true;
                vec3 pt=p+d*t,axis=b.xyz-a.xyz;
                n=normalize(pt-a.xyz-axis*clamp(dot(axis,pt-a.xyz)/max(dot(axis,axis),.000001),0.,1.));
                pigment=vec3(.195,.242,.307);
            }
        }
    }
    if(triangle){
        if(dot(n,d)>0.)n=-n;
        vec3 pos=p+d*dist+n*.003;
        float nd=max(0.,dot(n,normalize(vec3(-.17,.42,-1.))));
        vec3 over=skyAt(pos)*(.112+.046*n.y+2.03*nd*clearSky(pos));
        vec3 lamps=localLight(pos,n,0)+fromWire(pos,n);
        colour=pigment*(over+lamps+vec3(.027,.020,.013));
    }else if(!bvh)colour=old.rgb;
    else if(d.z<0.)colour=skyAt(p+d*max(0.,(p.z+8.)/(-d.z)))*1.65;
    else colour=vec3(.015,.019,.023);
    if(uLayer!=2)colour+=oilImage(p,d,dist);
    for(int i=1;i<uCount;i++){
        vec3 l=uAt[i].xyz-p;
        float t=dot(d,l);
        if(t<=0.||t>dist+.14)continue;
        float d2=dot(t*d-l,t*d-l);
        colour+=uTint[i]*exp(-d2/(.00054+.000097*t*t))*2.;
    }
    fragColor=vec4(clamp(colour,vec3(0.),vec3(5.)),min(dist,22.));
}
