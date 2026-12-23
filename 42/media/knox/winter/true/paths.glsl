// Visible surfaces seed extra rays. The hierarchy is a world-space triangle
// index, so a ray can see moving things behind the eye as well as in front.
layout(location=1) out vec4 guideOut;
uniform sampler2DMS uLit4;
uniform sampler2D uScreenZ,uLastGuide,uLastRay;
uniform mat4 uBack4,uPrev4;
uniform vec3 uCamera4,uOldButton;
uniform ivec4 uPass4; // motion budget, sample phase, cut, moving-geometry flags
uniform vec2 uGrid4;
vec2 oct4(vec3 n){
    n/=dot(abs(n),vec3(1.));
    return n.z>=0.?n.xy:(1.-abs(n.yx))*sign(n.xy+1.e-10);
}
vec3 world4(vec2 coord,float z){
    vec4 point=uBack4*vec4(coord*2.-1.,z*2.-1.,1.);
    return point.xyz*(1.22/point.w);
}
vec3 grad4(vec2 st,vec2 offset,float z,vec3 p){
    float a=textureLod(uScreenZ,st-offset,0.).x;
    float b=textureLod(uScreenZ,st+offset,0.).x;
    return abs(a-z)<abs(b-z)?p-world4(st-offset,a):world4(st+offset,b)-p;
}
vec2 sequence(ivec2 cell,int k){
    // Scrambled R2 with a stable spatial seed. Each stationary sample adds a direction.
    vec3 hash=fract(vec3(cell.xyx)*vec3(.1031,.103,.0973));
    hash+=dot(hash,hash.yzx+33.33);
    return fract((hash.xx+hash.yz)*hash.zy+vec2(.75487766,.56984029)*float(k));
}
void objects4(vec3 p,vec3 d,inout float dist,inout vec3 tint,inout vec3 n){
    for(int i=7;i>0;i--){
        if((uPresent&(1<<i))==0)continue;
        intersectRoom(p,d,i,dist,tint,n);
    }
    for(int i=0;i<3;i++){
        vec4 cap=uActors[i];
        if(cap.w==0.||ball(p,d,cap.xyz,cap.w)>dist)continue;
        for(int j=0;j<12;j++){
            int k=i*24+2*j;
            vec4 a=uCaps[k],b=uCaps[k+1];
            if(a.w<=0.)break;
            float hit=bone(p,d,a.xyz,b.xyz,a.w);
            if(hit<.001||hit>=dist)continue;
            dist=hit;
            vec3 q=p+hit*d-a.xyz,axis=b.xyz-a.xyz;
            n=normalize(q-axis*clamp(dot(axis,q)/max(.000001,dot(axis,axis)),0.,1.));
            tint=vec3(.195,.242,.307);
        }
    }
    intersectRoom(p,d,0,dist,tint,n);
}
vec3 illumination4(vec3 p,vec3 d,float distance4,vec3 albedo,vec3 n){
    if(distance4>=21.99){
        if(d.z<-.03&&p.z>=-8.){
            vec3 gate=p+d*((-8.-p.z)/d.z);
            return skyAt(gate)*mix(.87,1.56,clarityIV());
        }
        return vec3(.025,.037,.053);
    }
    if(dot(n,d)>0.)n=-n;
    vec3 q=p+distance4*d+n*.004;
    float nd=max(0.,dot(n,normalize(vec3(-.17,.42,-1.))));
    vec3 incident=skyAt(q)*(.078+.039*n.y+2.25*nd*clearSky(q))+skyReturnIV(q,n);
    if(q.z>-1.64)incident+=localLight(q,n,0)*vec3(1.8,1.47,1.12);
    if(q.z< -3.76)incident+=fromWire(q,n);
    return albedo*(incident+vec3(.021,.016,.009));
}
void main(){
    ivec2 size=textureSize(uScreenZ,0);
    vec2 step4=1./vec2(size);
    ivec2 cell=ivec2(gl_FragCoord.xy);
    ivec2 address=clamp(ivec2(vUv*vec2(size)),ivec2(1),size-2);
    vec2 uv=(vec2(address)+.5)*step4;
    float z=texelFetch(uScreenZ,address,0).x;
    vec4 source=texelFetch(uLit4,address,0);
    int tag=int(round(source.a*128.));
    guideOut=vec4(0.);
    fragColor=vec4(0.);
    if(z>.99998||tag==0||tag>=14||tag==9||tag==5)return;
    vec3 surface=world4(uv,z);
    if(surface.z< -8.16)return;
    vec3 viewDelta=uCamera4-surface;
    float distanceEye=length(viewDelta);
    vec3 v=viewDelta/max(.001,distanceEye);
    vec3 nx=grad4(uv,vec2(step4.x,0.),z,surface);
    vec3 ny=grad4(uv,vec2(0.,step4.y),z,surface);
    vec3 normal=cross(nx,ny);
    if(dot(normal,normal)<1.e-18)return;
    vec3 n=normalize(normal);
    if(dot(n,v)<0.)n=-n;
    bool floor4=surface.y<.027&&n.y>.8;
    bool puddle=floor4&&surface.z< -4.55&&surface.x> -1.3;
    bool varnish=tag==12||(tag==1&&n.y>.77);
    bool metal=tag==2||tag==3||tag==4||tag==13;
    bool reflect4=iv(128)&&(varnish||metal||puddle);
    bool nearObject=distanceEye<3.86;
    if(!reflect4&&!nearObject&&tag!=1&&surface.y<2.6)return;
    vec2 enc=oct4(n);
    float depth=20./(200.-199.9*z); // linear view units
    vec4 prior=vec4(0.);
    int past=0;
    vec4 old=uPrev4*vec4(surface/1.22,1.);
    if(iv(512)&&old.w>.015&&uPass4.z==0){
        vec2 st=old.xy*(.5/old.w)+.5;
        if(all(greaterThan(st,vec2(.0)))&&all(lessThan(st,vec2(1.)))){
            vec4 g=textureLod(uLastGuide,st,0.);
            int key=int(round(g.w));
            if(key/64==tag&&abs(g.z-old.w)<max(.005,.009*old.w)&&length(g.xy-enc)<.072){
                past=key&63;
                if(uPass4.x==2)past=min(past,4);
                prior=texelFetch(uLastRay,clamp(ivec2(st*uGrid4),ivec2(0),ivec2(uGrid4)-1),0);
            }
        }
    }
    // Depth is sufficient at most pixels. The image of a moving prop can also
    // change on a stationary surface. Refresh that local area and shorten the
    // memory of other mirrors without discarding the room's diffuse light.
    if(past>0&&uPass4.w!=0){
        bool fresh=((uPass4.w&2)!=0&&(tag==8||distance(surface,uOldButton)<.63||distance(surface,uHead)<.68))||
          ((uPass4.w&4)!=0&&distance(surface,vec3(-1.6,.89,1.14))<1.46)||
          ((uPass4.w&8)!=0&&distance(surface,vec3(3.83,.56,-7.95))<2.53)||
          ((uPass4.w&16)!=0&&distance(surface,vec3(-2.72,1.103,.94))<.77);
        if(fresh)past=0;
        else if(reflect4)past=min(past,5);
    }
    vec2 off=vUv-.5;
    float centre=1.-smoothstep(.06,.32,dot(off,off));
    int parity=(cell.x+cell.y*3+uPass4.y)&3;
    bool fast=uPass4.x==2;
    // Once a region settles, retain its valid estimates. Sampling is denser in
    // the centre and on polished materials. Moving surfaces cannot pass this gate.
    if(iv(512)&&past>0&&((fast&&centre<.55&&parity!=0)||(past>=12&&parity!=0&&centre<.93)||
                          (past>=22&&(parity&1)!=0))){
        guideOut=vec4(enc,depth,float(64*tag+past));fragColor=prior;return;
    }
    // March through contiguous samples even if this cell was skipped on the
    // last frame. Freeze the first direction on cuts and during disocclusion.
    int ordinal=past<32?past:32+(uPass4.y>>(centre<.93?2:1));
    if((fast&&past>=4)||(reflect4&&uPass4.w!=0&&past>=5))ordinal=4+(uPass4.y&15);
    vec2 seq=sequence(cell,ordinal);
    float phi=6.283185307*seq.x;
    vec3 x=normalize(cross(abs(n.y)>.93?vec3(1.,0.,0.):vec3(0.,1.,0.),n));
    vec3 y=cross(n,x);
    vec3 lateral=cos(phi)*x+sin(phi)*y;
    bool spec=reflect4&&(seq.y<.65||!iv(1));
    float radius=sqrt(spec?fract(seq.y/.65):reflect4?clamp((seq.y-.65)/.35,0.,1.):seq.y);
    vec3 d;
    if(spec){
        float spread=metal?.062:puddle?.069:tag==12?.104:.161;
        d=normalize(reflect(-v,n)+spread*radius*lateral);
        d=normalize(d+n*max(.0,.017-dot(n,d)));
    }else{
        d=normalize(lateral*radius+n*sqrt(max(.0,1.-radius*radius)));
    }
    vec3 p=surface+n*clamp(.00071+distanceEye*.00064,.00082,.006);
    vec3 pigment=vec3(0.),face=vec3(0.);
    float reach=spec?22.:min(2.87,.94+distanceEye*.37);
    float distance4=reach;
    objects4(p,d,distance4,pigment,face);
    vec3 received=vec3(0.);
    if(spec||distance4<reach)received=illumination4(p,d,distance4,pigment,face);
    vec3 extra=vec3(0.);
    float contact=0.;
    if(spec){
        float rim=pow(1.-clamp(dot(n,v),.0,1.),3.);
        float coefficient=metal? .21+.27*rim:puddle?.102+.57*rim:tag==12?.064+.34*rim:.021+.076*rim;
        if(puddle)coefficient*=iv(32)?.09+waterIV(surface):.13;
        vec3 fire=oilImage(p,d,distance4);
        extra=min(vec3(.64),received+fire)*coefficient;
    }else{
        if(iv(1))extra=min(vec3(.24),received)*(.19+.34*sqrt(max(vec3(.0),source.rgb)))*
            (.22/(1.+distance4*distance4*1.33));
        if(iv(2)&&distance4<reach)contact=exp(-distance4/(tag==8?.013:.046))*.39;
    }
    int count=min(32,past+1);
    vec4 now=vec4(extra,contact);
    // Keep broad highlights from flickering during the first few samples.
    if(past<4&&iv(512)){
        now.rgb=min(now.rgb,vec3(mix(.035,.18,.25*float(past))));
        now.w*=.67+.082*float(past);
    }
    // Keep a spark or a single near-black blocker from leaving a long trail.
    if(length(prior.rgb-now.rgb)>.27&&past>0)count=min(7,count);
    fragColor=mix(prior,now,1./float(count));
    guideOut=vec4(enc,depth,float(64*tag+count));
}
