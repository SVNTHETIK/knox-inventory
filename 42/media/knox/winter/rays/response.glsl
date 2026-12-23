// Third study, 15 Dec. Sources common to the bar, the gallery and the moving camera.
const int TRANSFER=16384,AREA=32768,REALTIME=65536,OPTICS=131072,PILE=524288,PRINT=1048576,STEADY=2097152;
uniform sampler2D uLiveLight,uMirror3,uDiskDepth,uCaustic;
uniform vec3 uOrigins[3];
uniform int uSeen3;
uniform bool uArea3;
uniform sampler2DShadow uPenumbra;
vec4 readBounce(vec3 i,vec3 dims,float offset){
    i=clamp(i,vec3(0.),dims-1.);
    vec2 uv=vec2(.5+i.x,.5+offset+floor(i.z)*dims.y+i.y)/vec2(64,576);
    return mix(textureLod(uLiveLight,uv,0.),textureLod(uLiveLight,uv+vec2(0.,dims.y/576.),0.),fract(i.z));
}
vec4 bounceHere(vec3 p,vec3 n){
    vec3 wide=(p-vec3(-6.2,.078,-8.05))/vec3(.4,.38,.4);
    vec4 irradiance=readBounce(wide+.45*n,vec3(32,9,32),0.);
    vec3 nearBar=(p-vec3(-3.835,1.113,.255))/.05;
    vec3 dim=vec3(64,12,24);
    vec3 rim=min(nearBar+vec3(0.,3.,0.),dim-1.-nearBar);
    float weight=smoothstep(.0,2.4,min(rim.x,min(rim.y,rim.z)));
    if(weight>0.)irradiance=mix(irradiance,readBounce(nearBar+.47*n,dim,288.),weight);
    return irradiance;
}
// Each stratum sees a different silhouette cast by the burner, handle and cage.
// Bias is in metres; the remaining blur scales with the distance behind a blocker.
float areaDepth(vec2 uv){
    float z=texelFetch(uDiskDepth,ivec2(uv),0).r;
    return .022*5.65/(5.65-z*(5.65-.022));
}
float stratum(vec3 p,vec3 n,int j){
    const vec3 wick[4]=vec3[](vec3(-.011,.023,.002),vec3(.012,.008,.009),
                               vec3(-.005,-.020,.010),vec3(.006,-.012,-.013));
    vec3 d=p-uAt[0].xyz-wick[j];
    float nl=max(0.,dot(n,normalize(-d)));
    vec2 lo,hi;float s;
    vec3 q=cubeTile(0,d,lo,hi,s);
    vec2 base=vec2(0.,320.*float(j));
    vec2 uv=base+q.xy*.625;
    lo=base+(lo-.51)*.625+.51;
    hi=lo+318.98;
    float pitch=max(.00001,q.z/160.);
    float plane=q.z-max(.00062,pitch*(.34+1.24*(1.-nl)));
    float blocker=areaDepth(clamp(uv,lo,hi));
    float size=clamp(.015/pitch,1.,19.);
    float nblock=step(blocker,plane),delta=max(.0,plane-blocker);
    mat2 rotation=turn(float(j)*1.14+.863);
    for(int k=0;k<3;k++){
        vec2 shift=rotation*disk[k*4+5]*size;
        float z=areaDepth(clamp(uv+shift,lo,hi));
        if(z<plane-pitch*length(shift)*(1.-nl)){
            nblock+=1.;
            delta+=plane-z;
        }
    }
    if(nblock<.5)return 1.;
    float gap=delta/nblock;
    float radius=clamp(.012*gap/max(.022,plane-gap)/pitch,.91,18.);
    float lit=0.;
    int limit=q.z<.58?8:4;
    for(int k=0;k<limit;k++){
        vec2 shift=rotation*disk[k*(16/limit)+1]*radius;
        float depth=max(.022,plane-pitch*length(shift)*(1.-nl)*.94);
        float ref=5.65*(depth-.022)/(depth*(5.65-.022));
        lit+=textureLod(uPenumbra,vec3(clamp(uv+shift,lo,hi)/vec2(1920.,1280.),ref),0.);
    }
    return lit/float(limit);
}
// 20 Dec, author. Distant oil shadows. Do not switch a whole receiver
// texel between a sharp edge and a broad penumbra on a single depth hit.
float oilShade(vec3 p,float nl){
    vec2 lo,hi;float s;
    vec3 q=cubeTile(0,p-uAt[0].xyz,lo,hi,s);
    float pitch=max(.00001,2.*q.z/s);
    float bias=max(.00065,pitch*(.36+1.12*(1.-nl)));
    float plane=max(.022,q.z-bias);
    float far=uAt[0].w;
    vec2 scale=1./vec2(textureSize(uPointMap,0));
    // Integrate over the filament. A stable core avoids a discontinuity
    // when the first blocker enters the search disc at a grazing angle.
    float radius=clamp(.023/pitch,1.9,5.5);
    float lit=0.;
    for(int k=0;k<32;k++){
        vec2 shift=(k<16?disk[k]:turn(1.71)*disk[k-16])*radius;
        float z=max(.022,plane-pitch*length(shift)*(1.-nl)*.93);
        float ref=far*(z-.022)/(z*(far-.022));
        lit+=textureLod(uPointCmp,vec3(clamp(q.xy+shift,lo,hi)*scale,ref),0.);
    }
    return lit/32.;
}
float visibilityIII(vec3 p,vec3 n,int i,float nl,float d2){
    vec3 pt=p+n*.00052;
    if(i>0){
        if(!enabled(AREA)||d2>1.3)return bulbVisibility(pt,i,nl);
        // Close to a bulb sample the source in both axes. Preserve wire contacts.
        vec3 r=normalize(pt-uAt[i].xyz);
        vec3 a=normalize(cross(r,abs(r.z)>.94?vec3(1.,0.,0.):vec3(0.,0.,1.)));
        vec3 b=cross(r,a);
        float span=min(.0045,.006*sqrt(d2));
        return .25*(bulbVisibility(pt+a*span,i,nl)+bulbVisibility(pt-a*span,i,nl)
                   +bulbVisibility(pt+b*span,i,nl)+bulbVisibility(pt-b*span,i,nl));
    }
    if(!uArea3||!enabled(AREA)||d2>5.76)return oilShade(pt,nl);
    float energy=0.;
    for(int j=0;j<4;j++)energy+=stratum(pt,n,j);
    float shadow=energy*.25;
    if(d2<3.12)return shadow;
    return mix(shadow,oilShade(pt,nl),smoothstep(3.12,5.76,d2));
}
vec3 glassPool(vec3 p,vec3 n){
    if(n.y<.46)return vec3(0.);
    bool shelf=abs(p.y-.96)<.018&&p.z>3.32;
    if(!shelf&&(uBottle.w<.5||abs(p.y-1.1031)>.014))return vec3(0.);
    vec2 local=shelf?(p.xz-vec2(-1.52,4.03))/1.2:(p.xz-uBottle.xz)/.80;
    float edge=max(abs(local.x),abs(local.y));
    if(edge>=.5)return vec3(0.);
    vec2 coord=vec2((local.x+(shelf?1.5:.5))*.5,local.y+.5);
    vec3 hits=textureLod(uCaustic,coord,0.).rgb;
    float contrast=shelf?.094:.079;
    return (1.-exp(-hits/contrast))*contrast*(1.-smoothstep(.41,.498,edge))*n.y;
}
// Fibre response is directional, in the sewn UVs on the toy and along the
// grain on furniture. Broad and narrow components lose detail independently.
vec3 nap(Surface f,vec3 p,vec3 n,vec3 v,vec3 paint,vec3 light,float footprint){
    int m=vFinish;
    bool fur=m==8;
    bool weave=m==7||m==11||fur;
    bool wood=m==1||m==12;
    bool steel=m==2||m==3||m==4||m==13;
    if(!weave&&!wood&&!steel)return vec3(0.);
    float close=1.-smoothstep(.00052,.0031,footprint);
    float fade=1.-smoothstep(.004,.023,footprint);
    vec3 ray=uAt[0].xyz-p;
    vec3 l=normalize(ray);
    vec3 sky=normalize(vec3(.82,2.32,-8.)-p);
    float nv=sat(dot(v,n));
    vec3 illumination=sqrt(max(vec3(.0),light))+.022;
    float rim=1.-nv;
    if(weave){
        if(fur&&(onToyPatch(2.)||onToyPatch(3.)))return vec3(0.);
        vec2 st=vUv*vec2(2048,4096);
        float clump=fibreNoise(st*vec2(.073,.057));
        float thread=fibreNoise(vec2(st.x*1.63+.32*st.y+4.4*clump,.19*st.y));
        float tip=smoothstep(.65,.97,thread)*close;
        float glancing=pow(rim,2.15);
        float sheen=(.057+.078*clump)*glancing+.028*tip*(.51+rim);
        vec3 forward=vec3(.48,.65,.82)*pow(sat(dot(-v,sky)),3.)+
                     vec3(1.,.51,.19)*uFire*pow(sat(dot(-v,l)),3.6);
        vec3 strand=fur?max(light,vec3(0.))*(1.+.29*forward):illumination+.29*forward;
        return strand*(.22+sqrt(paint))*f.velvet*(fur?1.4:.9)*sheen*fade;
    }
    vec3 t=normalize(cross(abs(n.z)<.83?vec3(0,0,1):vec3(0,1,0),n));
    vec3 b=cross(n,t);
    vec3 an=abs(n);
    vec2 q=an.y>max(an.x,an.z)?p.xz:(an.x>an.z?p.zy:p.xy);
    float grain=fibreNoise(vec2(q.x*35.,q.y*(wood?588.:1050.)+sin(q.x*33.)*.69));
    float a=mix(.22,.47,f.rough),h=mix(.041,.15,f.rough);
    vec3 skyHalf=normalize(sky+v);
    vec3 halfLamp=normalize(l+v);
    vec2 slope=vec2(dot(t,skyHalf)/h,dot(b,skyHalf)/a);
    vec2 warm=vec2(dot(t,halfLamp)/h,dot(b,halfLamp)/a);
    float diffuse=.076*pow(rim,2.8);
    float streak=(1.+close*(grain-.5)*1.47)*(steel?1.39:.53)*fade;
    vec3 glint=vec3(.61,.76,1.)*exp(-dot(slope,slope))*sat(dot(n,sky))+
               vec3(1.,.54,.21)*exp(-dot(warm,warm))*sat(dot(n,l))*uFire;
    return illumination*f.coat*streak*(.32*glint+diffuse)*(.27+.91*rim);
}

float bfHash(vec2 q){
 vec3 v=fract(q.xyx*vec3(.1031,.11369,.13787));
 v+=dot(v,v.yzx+19.19);
 return fract((v.x+v.y)*v.z);
}
float bfStroke(vec2 p){
 vec2 i=floor(p);
 vec2 a=fract(p)-.5;
 float m=bfHash(i);
 return (m-.5)*smoothstep(.0,.06,.47-abs(a.x)-.36*abs(a.y))*smoothstep(.0,.07,.35-abs(a.y+.29*a.x*(m-.58)));
}
vec3 bfOak(vec2 q){
 float plank=floor(q.y/.17);
 float y=mod(q.y,.17);
 float seed=bfHash(vec2(plank,2.));
 float x=q.x+seed*3.;
 vec2 k=vec2(mod(x,1.79)-.78,y-.057-seed*.044);
 float r=length(k*vec2(.34,1.));
 float warp=.005*sin(4.5*x+plank)+.002*abs(sin(13.*x+y*14.))+.72*k.y*exp(-r*36.)+.002*sin(x*3.+71.*y);
 float f=y+warp;
 float a=bfStroke(vec2(x*1.6,f*23.));
 float b=bfStroke(vec2(x*3.2,f*47.));
 float c=bfStroke(vec2(x*5.7,f*95.));
 float strokes=.78+seed*.29+.28*a+.28*b+.13*c+.045*sin(f*173.);
 float key=step(.73,bfHash(vec2(floor(f*57.),floor(x*1.9))));
 strokes-=key*.24*(1.-smoothstep(.0,.18,abs(fract(f*57.)-.46)));
 float knot=(1.-smoothstep(.014,.034,r))*(.36+.19*sin(506.*r+sin(k.x*37.)));
 strokes-=knot;
 float seam=smoothstep(.0005,.0039,min(y,.17-y));
 strokes*=.51+.49*seam;
 strokes+=.24*(1.-smoothstep(.0004,.002,abs(y-.004)));
 return mix(vec3(.22,.077,.046),vec3(.47,.242,.11),smoothstep(.36,1.32,strokes))*strokes;
}

// 20 Dec. The worktop has one continuous cutting direction per plank.
// Offset each brush by its own row and feather both tips before the cell boundary.
float oakFleck(vec2 p){
    float row=floor(p.y);
    float t=p.x+bfHash(vec2(row,14.7));
    float h=bfHash(vec2(floor(t),row));
    float x=fract(t)-.5;
    float y=fract(p.y)-.5+(h-.5)*(.16+.27*x);
    float span=.48-abs(x);
    float width=(.23+.14*h)*smoothstep(0.,.31,span);
    return (h-.5)*smoothstep(0.,.14,span)*smoothstep(-.075,.075,width-abs(y));
}
vec3 workOak(vec2 q,float pixel,out float depth){
    float board=clamp(floor(q.y/.17),0.,3.);
    float y=q.y-board*.17;
    float seed=bfHash(vec2(board,2.));
    float x=q.x+seed*3.;
    float id=floor((x+.86)/1.82);
    vec2 knotUV=vec2(x-1.82*id,y-.042-.084*bfHash(vec2(board,id+8.)));
    float r=length(knotUV*vec2(.34,1.));
    float curl=exp(-r*36.);
    float f=y+.005*sin(4.5*x+board)+.002*sin(11.*x+y*14.)+.78*knotUV.y*curl
             +.002*sin(x*3.+71.*y);
    float a=oakFleck(vec2(x*1.6,f*23.));
    float b=oakFleck(vec2(x*3.2,f*47.));
    float c=oakFleck(vec2(x*5.7,f*95.));
    float broad=fibreNoise(vec2(x*2.7,f*32.))-.5;
    float line=fibreNoise(vec2(x*3.3,f*126.));
    float fine=1.-smoothstep(.0012,.005,pixel);
    float pore=smoothstep(.57,.94,line)*fine;
    float knot=(1.-smoothstep(.011,.036,r))*(.32+.14*sin(415.*r+sin(knotUV.x*33.))*fine);
    float tone=.776+seed*.29+.255*a+.22*b+.125*c* fine+.18*broad+.041*sin(f*173.)-.154*pore-knot;
    float edge=min(y,.17-y);
    tone*=.72+.28*smoothstep(.0,.0036,edge);
    // The shallow depressions follow the same fibres as the paint. No raised props.
    depth=(.00083*broad+.00029*a+.00017*b-.00051*pore-.00088*knot)
             *smoothstep(.001,.008,edge);
    vec2 glass=q-vec2(-1.41,.26);
    float ring=abs(length(glass)-.043);
    tone-=.36*(1.-smoothstep(.0006,.0028,ring))*(.6+.4*sin(130.*glass.x));
    tone+=.18*max(0.,1.-q.y*9.);
    return mix(vec3(.22,.077,.046),vec3(.47,.242,.11),smoothstep(.36,1.32,tone))*tone;
}
