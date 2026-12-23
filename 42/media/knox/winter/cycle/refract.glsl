// Ray from the front glass, through the actual wire fixture, to the back wall.
// Only the part behind the visible glass needs an intersection. The back half
// of the blown profile is modelled by a prolate ellipsoid. Dimensions in metres.
uniform mat4 uLensVP5;
float pinDist5(vec3 rayStart,vec3 ray,vec3 a,vec3 b){
    vec3 u=b-a,o=rayStart-a;
    vec3 across=u-ray*dot(ray,u);
    float t=clamp(dot(o,across)/max(dot(across,across),1.e-11),.0,1.);
    vec3 q=o-t*u;
    return length(q-ray*dot(ray,q));
}
vec3 glass5(vec3 pos,vec3 n,vec3 view,int index,vec3 lacquer,float rough,out vec4 wire){
    int i=(index-1)*3;
    vec3 core=mount5[i].xyz;
    vec3 down=normalize(mount5[i+1].xyz-core);
    vec3 away=normalize(cross(down,mount5[i+2].xyz-core));
    vec3 side=cross(away,down);
    mat3 frame=mat3(side,down,away);
    // Outer face to the cavity. Clear glass has a thinner wall than the rounded seam.
    float shell=.00073+.00031*rough;
    vec3 inGlass=refract(-view,n,1./1.508);
    vec3 entry=pos+inGlass*(shell/max(.22,-dot(n,inGlass)));
    vec3 innerN=normalize(n+(entry-pos)*37.);
    vec3 inner=refract(inGlass,innerN,1.508);
    bool bounce=dot(inner,inner)<.01;
    if(bounce)inner=-view;
    vec3 p=(entry-core)*frame,d=inner*frame;
    float foot=max(.00001,.48*(length(dFdx(pos))+length(dFdy(pos))));
    // Slightly offset leads, a cooler return and a bent, coiled bridge.
    // The azimuth differs between bulbs but never changes with the camera.
    float seed=float(index)*2.399963;
    vec3 axis=vec3(cos(seed),0.,sin(seed));
    vec3 lift=vec3(0.,-.029,0.);
    vec3 l=-.0052*axis,r=-l;
    float lead=min(pinDist5(p,d,l,lift-.0029*axis),pinDist5(p,d,r,lift+.0029*axis));
    float stem=pinDist5(p,d,lift,vec3(0.,-.014,0.));
    float dist=1.;
    vec3 last=l;
    for(int k=1;k<=8;k++){
        float x=float(k)*.25-1.;
        vec3 next=axis*(x*.0052)+vec3(0.,.0048*(1.-x*x),0.);
        dist=min(dist,pinDist5(p,d,last,next));
        last=next;
    }
    float detail=1.-smoothstep(.00024,.0011,foot);
    float turns=sin(dot(p-d*dot(d,p),axis)*14900.);
    float tube=.00054+.000135*turns*detail;
    float line=clamp((tube-dist+foot*.61)/foot,.0,1.)*min(1.,1.43*tube/foot);
    float nickel=(1.-smoothstep(max(.0,.00036-foot),.00036+foot,lead))*min(1.,.00068/foot);
    float base=1.-smoothstep(max(0.,.0021-foot),.0021+foot,stem);
    float veil=exp2(-dist*dist*15370.);
    wire=vec4(line*(1.-.13*detail*turns),nickel,base,veil);
    // Estimate exit point and rear interface. The film inside the glass
    // selectively absorbs wavelengths over both crossings of the vessel.
    vec3 scale=vec3(1.,.645,1.);
    vec3 a=(p-vec3(0.,.005,.0))*scale,b=d*scale;
    float q=dot(a,b),g=dot(b,b),m=dot(a,a)-.0251*.0251;
    float travel=clamp((-q+sqrt(max(.0,q*q-g*m)))/max(.001,g),.001,.078);
    vec3 outN=normalize(frame*((a+b*travel)*scale));
    vec3 exitGlass=refract(inner,-outN,1./1.508);
    vec3 displaced=exitGlass*(shell/max(.27,dot(outN,exitGlass)));
    vec3 leave=refract(exitGlass,-normalize(outN+displaced*33.),1.508);
    if(dot(leave,leave)<.01){leave=inner;bounce=true;}
    vec3 farAt=entry+inner*travel+displaced;
    float reach=clamp((farAt.z+8.025)/max(.22,-leave.z),.016,.26);
    vec4 projected=uLensVP5*vec4((farAt+reach*leave)/1.22,1.);
    vec2 uv=projected.xy*.5/max(.001,projected.w)+.5;
    vec2 original=gl_FragCoord.xy/vec2(textureSize(uTexture,0));
    float margin=min(min(uv.x,1.-uv.x),min(uv.y,1.-uv.y));
    vec3 backdrop=textureLod(uTexture,mix(original,uv,smoothstep(.0,.042,margin)),0.).rgb;
    float grazing=1.-clamp(dot(n,view),.0,1.);
    float path=1./max(.31,dot(-inGlass,n))+1./max(.31,dot(outN,exitGlass));
    vec3 absorb=exp(-mix(vec3(1.71),vec3(.135),sqrt(lacquer))*path);
    float trans=(bounce?.087:1.)*(1.-.89*pow(grazing,3.8));
    return min(backdrop,vec3(2.))*absorb*trans;
}
