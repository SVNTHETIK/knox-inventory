// Shading of a real bar sample. All world-space constants below are in metres.
flat in int vFinish;
uniform int uMode;
uniform sampler3D uRoom,uClose;
uniform sampler2D uTouch,uSills;
uniform sampler2DShadow uPointCmp;
uniform float uFestoon,uFire;
uniform mat4 uSillA,uSillB;
const int CONTACT=1,SKYMAP=2,BOUNCE=4,LOCAL=8,FINISH=16,AIR=32;
bool enabled(int bit) { return (uMode&bit)!=0; }
float luma(vec3 x){return dot(x,vec3(.2126,.7152,.0722));}
float sat(float v){return clamp(v,0.,1.);}

// Hardware comparisons for the tiny glass bulbs. One filtered sample is enough for
// a sub-texel penumbra, four for a distant, softened blocker.
float bulbVisibility(vec3 p,int i,float nl){
    vec2 lo,hi;float s;
    vec3 q=cubeTile(i,p-uAt[i].xyz,lo,hi,s);
    float blocker=hitDistance(clamp(q.xy,lo,hi),i);
    float depth=max(.046,q.z-max(.0006,q.z*(.004+.014*(1.-nl))));
    float ref=3.85*(depth-.046)/(depth*(3.85-.046));
    float diskWidth=clamp(1.11*(1./max(.07,blocker)-1./depth),0.,3.8);
    vec2 scale=vec2(1./3456.,1./2048.);
    if(diskWidth<.62)return textureLod(uPointCmp,vec3(clamp(q.xy,lo,hi)*scale,ref),0.);
    float total=0.;
    for(int k=0;k<4;k++){
        vec2 st=clamp(q.xy+disk[k+3]*diskWidth,lo,hi);
        total+=textureLod(uPointCmp,vec3(st*scale,ref),0.);
    }
    return total*.25;
}

vec4 coeff(sampler3D vol,vec3 uv,float slot){
    return textureLod(vol,vec3(uv.xy,(slot+uv.z)/6.),0.);
}
vec4 readLight(sampler3D vol,vec3 index,vec3 dims,vec3 n) {
    vec3 uv=(clamp(index+n*.46,vec3(0.),dims-1.)+.5)/dims;
    vec4 base=coeff(vol,uv,0.);
    vec4 gradient=coeff(vol,uv,1.)*n.x+coeff(vol,uv,2.)*n.y+coeff(vol,uv,3.)*n.z;
    vec4 field=base+max(-.89*base,gradient);
    field.rgb+=coeff(vol,uv,4.).rgb*uFire+coeff(vol,uv,5.).rgb*uFestoon;
    field.a=sat(field.a);
    return field;
}
vec4 reflectedLight(vec3 p,vec3 n){
    vec4 mainField=readLight(uRoom,(p-vec3(-5.98,.055,-7.95))/.2,vec3(61,16,63),n);
    vec3 ijk=(p-vec3(-3.76,1.105,.304))/.02;
    vec3 dim=vec3(140,24,54);
    vec3 border=min(ijk+vec3(0.,2.8,0.),dim-1.-ijk);
    float weight=smoothstep(.15,2.4,min(border.x,min(border.y,border.z)));
    if(weight>0.)mainField=mix(mainField,readLight(uClose,ijk,dim,n),weight);
    return mainField;
}

// The nearest overhead height on a supporting surface. Not screen-space, so the heel
// of a bottle or a chair beside the camera continues to shade the surface.
vec4 softenContact(vec2 at,float lod,vec2 span){
    vec2 scale=vec2(1./3072.,1./2816.);
    // The displacement is physical, independent of screen zoom. Blend neighbouring
    // texels across mip boundaries to avoid a stair-step on angled surfaces.
    vec2 r=span*scale;
    return .25*(textureLod(uTouch,at+r,lod)+textureLod(uTouch,at-r,lod)
        +textureLod(uTouch,at+vec2(r.x,-r.y),lod)+textureLod(uTouch,at-vec2(r.x,-r.y),lod));
}
float level(vec2 point,vec2 origin,vec2 span,vec4 rect,float z,float r) {
    vec2 uv=(point-origin)/span;
    if(any(lessThan(uv,vec2(0)))||any(greaterThan(uv,vec2(1))))return 1.;
    vec2 at=(rect.xy+uv*rect.zw)/vec2(3072.,2816.);
    float k=rect.z/span.x;
    float base=log2(max(.6,k*r*.036));
    vec4 close=textureLod(uTouch,at,max(0.,base));
    vec4 small=softenContact(at,clamp(base+1.55,0.,6.),vec2(k*r*.036));
    vec4 medium=softenContact(at,clamp(base+3.1,0.,6.),vec2(k*r*.114));
    vec4 large=softenContact(at,clamp(base+4.4,0.,6.),vec2(k*r*.367));
    float strength=.62*close.r+.77*small.g+.96*medium.b+.80*large.a;
    return .098+.902*exp(-strength);
}
float contactAt(vec3 p,vec3 n) {
    if(n.y<.89)return 1.;
    if(vFinish==12 && abs(p.y-1.10)<.006){
        if(p.x<-.86)return level(p.xz,vec2(-3.74,.334),vec2(2.88,.99),vec4(0,0,3072,1024),.344,.067);
        return level(p.xz,vec2(-.86,.334),vec2(5.04,.99),vec4(2304,2160,768,224),.344,.076);
    }
    if(abs(p.y-1.107)<.00034&&vFinish==4)
        return level(p.xz,vec2(-3.48,.735),vec2(.40,.29),vec4(1536,2160,768,552),.138,.023);
    if(p.y<.0063&&p.y>-.005)
        return level(p.xz,vec2(-6.1,-8.12),vec2(12.2,12.62),vec4(0,1024,1536,1664),.72,.224);
    if(abs(p.y-.815)<.0009){
        if(p.x<0.)return level(p.xz,vec2(-1.88,-5.63),vec2(1.26),vec4(1536,1024,768,768),.32,.066);
        return level(p.xz,vec2(1.62,-4.93),vec2(1.26),vec4(2304,1024,768,768),.32,.066);
    }
    if(abs(p.y-.96)<.0009&&p.z>3.64)
        return level(p.xz,vec2(-3.16,3.64),vec2(3.94,.82),vec4(1536,1792,1536,368),.4,.064);
    return 1.;
}

// Receiver-plane correction keeps the almost horizontal light along the counter from
// stamping the counter's own grain into the shadow map.
vec2 planeTerm(mat4 m,vec3 n) {
    vec3 x=vec3(m[0].x,m[1].x,m[2].x)*.82;
    vec3 y=vec3(m[0].y,m[1].y,m[2].y)*.82;
    return 2.*vec2(dot(x,n)/dot(x,x),dot(y,n)/dot(y,y));
}
float windowShade(mat4 m,vec3 center,vec3 p,vec3 n,float slot){
    vec4 v=m*vec4((p+n*.003)/1.22,1.);
    vec3 uv=v.xyz/max(v.w,.0001)*.5+.5;
    float border=min(min(uv.x,1.-uv.x),min(uv.y,1.-uv.y));
    if(v.w<=0.||border<0.||uv.z>=1.)return 0.;
    float along=v.w*1.22;
    float bias=.035*max(.0017,.0011*along)/(along*along);
    vec2 slope=.03507*planeTerm(m,n)/max(.04,dot(n,center-p));
    vec2 size=vec2(.59,1.18)*clamp(.13/along,.004,.048);
    float gap=0.,blockers=0.;
    for(int i=0;i<6;i++){
        vec2 d=disk[i]*size;
        vec2 xy=clamp(uv.xy+d,vec2(.0003),vec2(.9997));
        float z=textureLod(uSills,vec2((xy.x+slot)*.5,xy.y),0.).r;
        float distance=uv.z-bias+dot(d,slope)-z;
        if(distance>0.){blockers++;gap+=distance;}
    }
    float kernel=clamp(.31*gap/(.03507*max(blockers,1.)),.0014,.029);
    size=vec2(.59,1.18)*kernel;
    mat2 rotate=turn(pixelNoise(gl_FragCoord.xy)*.78);
    float lit=0.;
    for(int i=0;i<16;i++){
        vec2 d=(rotate*disk[i])*size;
        vec2 xy=clamp(uv.xy+d,vec2(.0003),vec2(.9997));
        float z=textureLod(uSills,vec2((xy.x+slot)*.5,xy.y),0.).r;
        lit+=smoothstep(-.4,.4,(z-uv.z-dot(d,slope))/bias+1.);
    }
    return lit/16.*smoothstep(0.,.094,border);
}
float stormShade(vec3 world,vec3 n,float nl){
    vec3 q=(uLightViewProj*vec4(world+n*(.0007+.00155*(1.-nl)),1.)).xyz*.5+.5;
    if(min(min(q.x,q.y),min(1.-q.x,1.-q.y))<=.0||q.z>1.)return 0.;
    float bias=(.00137+.0039*(1.-nl))/uShadowScale.z;
    // Orthographic UV offsets, converted to displacements in the plane of this surface.
    vec2 slope=planeTerm(uLightViewProj,n)*.82/max(nl,.09)/uShadowScale.z;
    float sum=0.,weight=0.;
    for(int i=0;i<10;i++){
        vec2 offset=disk[i]*uShadowScale.xy*.046;
        float compare=q.z+dot(slope,offset)-bias;
        float delta=compare-textureLod(uShadow,q.xy+offset,0.).x;
        if(delta>0.){weight+=1.;sum+=delta;}
    }
    if(weight<.1&&textureLod(uShadow,q.xy,0.).r>=q.z-bias)return 1.;
    float penumbra=clamp(sum/max(1.,weight)*uShadowScale.z*.031,.0014,.095);
    float lit=0.;
    mat2 spin=turn(pixelNoise(gl_FragCoord.xy)*1.6);
    for(int k=0;k<16;k++){
        vec2 o=(spin*disk[k])*uShadowScale.xy*penumbra;
        float z=textureLod(uShadow,q.xy+o,0.).x;
        lit+=smoothstep(-.4,.4,(z-q.z-dot(slope,o))/bias+.94);
    }
    return lit/16.;
}

// Broad reflections are projected onto the actual openings, including the seven boards.
float boxWeight(vec2 q,vec4 rect,float blur) {
    vec2 gap=min(q-rect.xy,rect.zw-q);
    return smoothstep(-blur,blur,min(gap.x,gap.y));
}
float environmentWindow(vec3 p,vec3 r,float rough){
    if(r.z>-.01)return 0.;
    float t=(-8.-p.z)/r.z;
    if(t<0.)return 0.;
    vec2 q=p.xy+t*r.xy;
    float w=.022+t*rough*rough*.54;
    float clear=boxWeight(q,vec4(.60,.85,2.4,2.50),w);
    float slats=boxWeight(q,vec4(-2.20,.85,-.7,2.5),w);
    if(slats>0.){
        const vec4 boards[7]=vec4[](
            vec4(-1.49,.93,.075,-.061),vec4(-1.39,1.22,.095,.073),vec4(-1.53,1.51,.065,-.028),
            vec4(-1.46,1.86,.09,-.091),vec4(-1.56,2.18,.075,.045),vec4(-1.37,2.43,.06,-.038),
            vec4(-1.44,1.66,.065,.424));
        float block=0.;
        for(int i=0;i<7;i++){
            vec4 b=boards[i];
            float edge=abs(q.y-b.y-(q.x-b.x)*b.w)-b.z;
            block=max(block,1.-smoothstep(-w,w,edge));
        }
        slats*=mix(1.-block,.31,smoothstep(.04,.33,w));
    }
    return (slats*.86+clear)/(1.+t*rough*rough*.47);
}
struct Surface {
    float rough,metal,coat,velvet,glass;
    vec3 n,tint;
};

Surface finishOf(vec3 p,vec3 n,vec3 paint,vec3 view) {
    int m=vFinish;
    bool wood=m==1||m==12;
    bool steel=m==2||m==3||m==13;
    bool glass=m==5||m==9||m==14;
    bool fabric=m==7||m==8||m==11;
    Surface f;
    f.glass=glass?1.:0.;
    f.metal=steel?.83:(m==4?.15:0.);
    f.velvet=m==8?1.:(m==7?.72:(m==11?.35:0.));
    f.rough=glass?.114:(steel?(m==13?.4:.211):m==4?.34:wood?(m==12?.34:.53):.68);
    f.coat=glass?1.:(steel?(m==13?.41:.83):m==4?.41:wood?(m==12?.39:.149):m==6?.027:.08+.29*vTint.a);
    if(fabric)f.coat=.025;
    // Use real texture derivatives for the thread ridges, fur, labels and scratches.
    float h=luma(paint);
    vec3 dx=dFdx(p),dy=dFdy(p);
    vec3 crossX=cross(dy,n),crossY=cross(n,dx);
    float det=dot(dx,crossX);
    vec3 slope=sign(det)*(dFdx(h)*crossX+dFdy(h)*crossY)/max(abs(det),1e-10);
    vec3 bump=clamp(slope*(fabric?.00065:wood?.0015:.0002),vec3(-.087),vec3(.087));
    vec2 st=vUv;
    vec2 grain=wood?vec2(p.x+p.z*.035,p.z+p.y):st;
    float threads=grain.y+(wood?.004:.002)*sin(grain.x*39.+grain.y*21.)+.003*sin(grain.y*110.);
    float scratches=sin(threads*(wood?620.:3180.)+sin(grain.x*91.));
    float high=1.-smoothstep(.6,3.,fwidth(threads)*(wood?620.:3180.));
    float detail=high*scratches;
    if(wood || steel || m==4){
        f.rough=clamp(f.rough+.049*detail+.061*(.24-sqrt(h)),.115,.77);
        f.coat*=1.+detail*.22;
        if(wood)bump+=vec3(.004,0,.019)*detail;
    }
    f.n=unit(n-bump*sat(dot(view,n)*5.));
    f.tint=m==3?vec3(1.,.72,.38):mix(vec3(1.),.45+sqrt(paint),f.metal*.51);
    return f;
}
vec3 sparkle(Surface f,vec3 v,vec3 l,vec3 incoming) {
    vec3 h=unit(l+v);
    float nv=sat(dot(f.n,v)),nl=sat(dot(f.n,l)),nh=sat(dot(f.n,h));
    float r=f.rough*f.rough;
    float exponent=clamp(2./(r*r+.0018)-2.,5.,740.);
    float fresnel=.036+.29*f.metal+.69*pow(1.-sat(dot(v,h)),5.);
    float d=pow(nh,exponent)*(exponent+2.)*.030;
    float g=nl/(.34+.66*mix(nv,1.,r));
    return incoming*f.tint*(f.coat*d*g*fresnel);
}
vec3 sheen(Surface f,vec3 p,vec3 v,float open){
    vec3 ray=reflect(-v,f.n);
    float fres=pow(1.-sat(dot(f.n,v)),4.);
    float win=environmentWindow(p,ray,f.rough);
    vec3 window=vec3(.52,.72,.89)*win*(.082+.33*f.metal+.28*fres+.12*f.glass);
    float broad=.004+.018*fres+.027*f.metal;
    vec3 spec=vec3(.51,.68,.77)*broad*sat(ray.y+.54);
    if(f.glass>.5 || f.metal>.3){
        // A broad lobe from the bright snow on the ground, below the sharp window image.
        // It remains visible in a standing bottle from a higher viewpoint.
        float horizon=1.-smoothstep(.08,.98,abs(ray.y));
        float sliver=environmentWindow(p,normalize(vec3(ray.x,.032,ray.z)),.15+.81*f.rough);
        float strip=pow(max(0.,dot(ray,normalize(vec3(.39,.84,-.38)))),9.);
        spec+=vec3(.55,.78,.97)*((.062+.158*fres)*horizon*sliver+(.018+.072*f.metal)*strip);
        spec+=vec3(.051,.055,.064)*fres;
    }
    vec3 result=(window+spec)*f.coat*f.tint*open;
    return result;
}

// Integrate light through the existing lamp chimney. The flame is rooted at the wick
// in the room, so it remains inside the glass from the aisle and from the side.
vec3 lanternGlass(vec3 p,vec3 toEye,vec3 n) {
    vec3 wick=vec3(-1.52,1.104,4.03);
    vec3 flame=uAt[0].xyz-wick;
    float height=(.119+.007*sin(uClock*6.7)+.004*sin(12.1*uClock))*(1.-.73*uWickDown);
    vec3 q=p-wick;
    float core=0.,glow=0.;
    for(int k=0;k<36;k++){
        vec3 a=q-toEye*((float(k)+.5)*.004);
        float y=a.y/height;
        if(y<-.06||y>1.08)continue;
        vec2 shift=flame.xz*(.28+1.74*y)+vec2(.004*sin(6.3*uClock-4.1*y),.002*sin(8.7*uClock-3.*y))*y*y;
        float radius=.016*(.33+.67*smoothstep(-.02,.16,y))*(1.-.87*smoothstep(.19,1.,y));
        float d2=dot(a.xz-shift,a.xz-shift);
        float inside=smoothstep(-.06,.08,y)*(1.-smoothstep(.88,1.08,y));
        core+=.4*inside*exp(-d2/(radius*radius));
        glow+=.4*inside*exp(-d2/.00078);
    }
    float side=pow(1.-sat(dot(n,toEye)),2.);
    float halo=exp(-pow(abs(q.y-.048)/.061,2.));
    float soot=1.-.78*smoothstep(.069,.147,q.y);
    float reach=max(0.,dot(q.xz,toEye.xz)/max(.0001,dot(toEye.xz,toEye.xz)));
    vec3 nearest=q-reach*toEye;
    float fibre=(1.-smoothstep(.004,.006,length(nearest.xz)))*(1.-smoothstep(-.002,.007,nearest.y));
    vec3 warm=vec3(.159,.033,.004)*(1.+2.65*halo+.64*side)*soot*(1.-.89*fibre);
    warm+=vec3(.65,.146,.011)*glow+vec3(3.2,1.52,.38)*core;
    warm*=1.-.48*side;
    return warm*mix(uFire,sqrt(uFire),.37)+vec3(.016,.006,.003)*fibre;
}
