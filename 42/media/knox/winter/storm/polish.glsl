uniform sampler2DArray uRooms;
uniform sampler2D uVarnish;
uniform vec2 uVarnishUV;
uniform bool uVarnishOn;

// Sample the actual room from the nearest of the three capture positions.
// Use the stored hit distance to correct the reflection as the eye moves.
vec3 captureUV(vec3 r,int layer){
    vec3 a=abs(r);
    float face;
    vec2 st;
    if(a.x>=a.y && a.x>=a.z){face=r.x>0.?0.:1.;st=r.zy/max(.0001,a.x);}
    else if(a.y>=a.z){face=r.y>0.?2.:3.;st=r.xz/max(.0001,a.y);}
    else {face=r.z>0.?4.:5.;st=r.xy/max(.0001,a.z);}
    return vec3(.5+.5*st,float(6*layer)+face);
}
vec3 environment(vec3 p,vec3 r,int layer,float lod){
    vec3 here=layer==0?vec3(-2.50,1.338,.987):layer==1?vec3(-1.795,1.26,.825):vec3(-1.52,1.178,4.03);
    vec3 uv=captureUV(r,layer);
    vec4 guess=textureLod(uRooms,uv,lod);
    vec3 offset=p-here;
    float depth=max(.18,guess.a-dot(offset,r));
    uv=captureUV(r*depth+offset,layer);
    vec4 room=textureLod(uRooms,uv,lod);
    vec4 emit=textureLod(uRooms,uv+vec3(0.,0.,18.),lod);
    float weather=mix(1.,shaftPower(p+r*min(room.a,9.)),smoothstep(.0,.42,room.b));
    return room.rgb*weather+emit.rgb*uFestoon+vec3(.11,.043,.013)*min(3.,emit.a)*uFire;
}
// The flame and intact bulbs are much smaller than a texel of the distant room.
// Re-project their positions analytically to keep the highlights when walking.
vec3 pointsInGlass(vec3 p,vec3 ray,float focus){
    vec3 accents=vec3(0.);
    for(int i=0;i<uCount;i++){
        vec3 toward=uAt[i].xyz-p;
        float len2=max(.00001,dot(toward,toward));
        float a=dot(toward,ray)*inversesqrt(len2);
        if(a<.963||len2<.014)continue;
        float pin=exp2((a-1.)*focus);
        accents+=uTint[i]*(pin*(i==0?1.32:.74)+.056*pow(a,110.))/(1.+len2*.019);
    }
    return accents;
}
vec3 button(vec3 p,vec3 v,vec3 n,vec3 paint){
    vec3 r=reflect(-v,n);
    float edge=pow(1.-sat(dot(v,n)),3.);
    vec3 sky=vec3(.43,.64,.87)*environmentWindow(p,r,.074)*shaftPower(p);
    vec3 reflected=environment(p,r,0,2.31);
    vec3 sparkle=pointsInGlass(p,r,280.);
    // The bright aperture is broadened by the fabric around the bead. Keep a
    // catch-light even when a window occupies less than one menu pixel.
    vec3 halfWindow=normalize(v+normalize(vec3(1.48,2.27,-8.)-p));
    float small=exp2((sat(dot(n,halfWindow))-1.)*180.);
    vec3 bounced=normalize(v+normalize(vec3(-1.52,1.21,4.03)-p));
    float pin=exp2((sat(dot(n,bounced))-1.)*222.);
    sparkle+=vec3(.34,.58,.81)*small*shaftPower(p)+vec3(.58,.366,.138)*pin*uFire;
    sparkle+=vec3(.81,.645,.38)*pow(pin,3.8)*uFire;
    vec3 dome=vec3(.014,.022,.03)*smoothstep(.28,.92,r.y);
    return paint*.073 + (reflected*.46+sky*.86+sparkle+dome)*(.81+.24*edge)+edge*vec3(.028,.039,.046);
}
vec4 polishedWood(vec3 n,vec3 v,float roughness,float finish){
    if(!uVarnishOn)return vec4(0.);
    vec2 st=gl_FragCoord.xy*uVarnishUV;
    float cosV=sat(dot(v,n));
    float stretch=1.-cosV;
    vec2 warp=n.xz*vec2(.044,.109)*(.86+stretch);
    float lod=clamp(1.25+5.7*roughness-1.38*stretch,1.4,5.1);
    vec2 spread=vec2(0.,.004+roughness*.014);
    vec4 source=.46*textureLod(uVarnish,st+warp,lod)
        +.27*(textureLod(uVarnish,st+warp+spread,lod+.4)+textureLod(uVarnish,st+warp-spread,lod+.4));
    float edge=smoothstep(.0,.032,min(min(st.x,st.y),min(1.-st.x,1.-st.y)));
    float reflectance=finish*(.33+1.61*pow(stretch,2.4))*(1.12-roughness);
    // Alpha in the planar buffer is coverage. It suppresses the broad sky glint
    // under dark objects, avoiding white haloes under the toy and its feet.
    return vec4(source.rgb*edge*reflectance,edge*source.a);
}
vec3 glassSurface(vec3 p,vec3 v,vec3 n,float roughness,float clarity,bool thin){
    vec3 r=reflect(-v,n);
    float nv=sat(dot(v,n));
    float rim=pow(1.-nv,3.);
    float lod=clamp(.65+roughness*9.,.75,4.8);
    int layer=p.z>2.65?2:p.x< -2.22?0:1;
    vec3 glaze=vec3(0.);
    if(enabled(MIRROR)){
        glaze=environment(p,r,layer,lod)*(.245+.68*rim);
        glaze+=pointsInGlass(p,r,824.)*(.25+.49*rim);
        glaze+=vec3(.23,.36,.53)*rim*.036;
    }
    if(!thin)return glaze;
    vec3 inner=refract(-v,n,.659);
    vec3 background=environment(p+inner*.053,normalize(mix(-v,inner,.48)),layer,lod+.76);
    vec3 transmittance=exp(-vec3(1.02,2.52,4.10)*(.65+.83*(1.-nv)));
    vec3 back=background*transmittance;
    float sun=smoothstep(.27,.96,dot(-v,normalize(vec3(.8,2.07,-8.)-p)));
    back+=vec3(.034,.012,.002)*transmittance*(.26+.74*sun)*shaftPower(p);
    return glaze+clarity*back*(1.-rim);
}
// Distance and height of a ray across the real, moving bottle's axis. The paper
// label intercepts it, the lower and upper glass walls transmit a coloured band.
float acrossBottle(vec3 p,vec3 light,vec3 axis,float len){
    vec3 ray=normalize(light-p);
    vec3 s=uBottle.xyz-p;
    float k=dot(axis,ray),det=max(.002,1.-k*k);
    float t=(dot(s,ray)-k*dot(s,axis))/det;
    float y=t*k-dot(s,axis);
    if(t<0.||y<0.||y>len)return 0.;
    float d=length(ray*t-axis*y-s);
    float r=mix(.042,.015,smoothstep(.18,.22,y));
    float thickness=sqrt(max(0.,1.-d*d/(r*r)));
    float paper=smoothstep(.036,.043,y)*(1.-smoothstep(.146,.153,y));
    float spread=t*.086;
    return (1.-.96*paper)*(1.-smoothstep(.21*r,r+spread,d))*(.31+.86*thickness)*r/(r+spread);
}
vec3 amber(vec3 p,vec3 n,float open){
    if(uBottle.w<.5||n.y<.68||distance(p,uBottle.xyz)>.55)return vec3(0.);
    vec3 axis=uStopper-uBottle.xyz;
    float len=length(axis);
    if(len<.08)return vec3(0.);
    axis/=len;
    float sun=acrossBottle(p,vec3(.98,2.31,-8.),axis,len);
    float oil=acrossBottle(p,uAt[0].xyz,axis,len);
    float range=length(p-uBottle.xyz);
    float soften=1.-smoothstep(.044,.27,range);
    float pool=exp(-dot(p.xz-uBottle.xz,p.xz-uBottle.xz)/.0051);
    float incoming=shaftPower(p)*(.36+.64*open);
    return vec3(1.,.295,.044)*(.024*sun*incoming+.017*oil*uFire+.0067*pool*incoming)*soften;
}
