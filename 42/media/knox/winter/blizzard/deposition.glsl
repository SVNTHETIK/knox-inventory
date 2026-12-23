// World-space, attached to actual horizontal faces. Avoid a uniform white
// paint over vertical sides, the ceiling or the silhouettes of drifting paper.
uniform sampler2D uLayer6;
uniform bool uCanSettle6;
uniform float uBank6;
uniform float uRime6;
// Frost creeps out of the lip of an opening. It is actually attached to
// the timber. Neither the empty sash nor the storm outside is painted over.
float frameIce6(inout Surface f,inout vec3 colour,vec3 p,vec3 n,float pixel){
    if(p.z> -7.792||p.z< -8.294||uRime6<.009)return 0.;
    bool boarded=p.x<0.;
    vec2 d=p.xy-vec2(boarded?-1.45:1.5,1.675);
    vec2 rim=vec2(boarded?.75:.9,.825)-abs(d);
    if(any(lessThan(rim,vec2(-.103,-.096))))return 0.;
    float dist=min(rim.x,rim.y);
    float along=rim.x<rim.y?p.y+sign(d.x)*.413:p.x+sign(d.y)*.276;
    if(dist>.16)return 0.;
    float indent=abs(n.z)<.68?abs(p.z+7.961)*.92:max(0.,-8.-p.z)*.81;
    float edge=max(abs(dist),indent);
    // Vary the length slowly along the frame. Use a filtered footprint
    // for the wide menu camera instead of aliasing the smallest needles.
    float wind=tableIV(vec2(along*6.,8.*p.z))+tableIV(vec2(along*13.7,1.+d.x))*.43;
    float reach=uRime6*(.071+.18*wind)*(boarded?.86:1.);
    float t=edge/max(.0001,reach);
    if(t>1.3)return 0.;
    vec2 uv=vec2(.5+clamp(edge*1600.,0.,238.),241.+fract(along*1.54+p.z*.879)*1022.);
    vec4 fern=textureLod(uLayer6,uv/vec2(textureSize(uLayer6,0)),0.);
    float body=1.-smoothstep(.0,.48,t+.087*wind);
    float lacy=mix(fern.r,fern.b,smoothstep(.00087,.0044,pixel));
    float crisp=.46*body+.48*lacy+.12*fern.g+.142*fern.b;
    float film=clamp(crisp*(1.-smoothstep(.57,1.29,t))*smoothstep(.018,.39,uRime6),0.,.94);
    film*=.73+.27*abs(n.z);
    vec3 ivory=vec3(.69,.85,.98)*(.73+.24*fern.a+.19*fern.g);
    colour=mix(colour,ivory,film);
    f.rough=mix(f.rough,.56,film);
    f.metal*=1.-film;
    f.coat=mix(f.coat,.36,film);
    f.n=normalize(f.n+(fern.a-.5)*vec3(.22,-.13,.14)*film);
    return film;
}
float deposit6(inout Surface f,inout vec3 colour,vec3 p,vec3 n,float pixel){
    if(!uCanSettle6||uBank6<.001||p.z>3.97)return 0.;
    if(p.z< -7.792&&p.y>.735&&p.y<2.596&&abs(p.x)<2.51)
        return frameIce6(f,colour,p,n,pixel);
    if(p.y>1.91||p.z< -8.001||n.y<.46)return 0.;
    vec2 uv=clamp((p.xz+vec2(6.,8.))*20.,vec2(.5),vec2(239.5))/vec2(textureSize(uLayer6,0));
    vec4 cover=textureLod(uLayer6,uv,0.);
    bool drift=vFinish==10&&p.z< -5.32&&p.y<.65;
    bool floor6=p.y<.072||drift;
    float layer=floor6?cover.r:cover.g;
    if(layer+cover.b<.002)return 0.;
    vec2 wind=p.xz*mat2(1.,-.12,.31,1.);
    float dunes=tableIV(wind*vec2(4.5,2.1));
    float lichen=tableIV(wind*vec2(21.,10.)+dunes);
    float crystal=mix(.5,tableIV(wind*104.),1.-smoothstep(.007,.026,pixel));
    float channel=tableIV(wind*vec2(64.,4.7)+lichen*1.3);
    float mask=(.39*dunes+.25*lichen+.19*crystal+.17*channel);
    float amount=layer*mix(1.46,1.18,float(floor6));
    float density=smoothstep(.0,.21,layer)*smoothstep(.14,.46,amount+.7*(mask-.425));
    density=max(density,amount*(.07+.42*crystal*crystal));
    density=min(1.,density)*smoothstep(.74,.98,n.y);
    // The map and the playing cards sit in the lee of the curled paper.
    // The wet, darker centre keeps the printed trail legible.
    if(abs(p.y-.823)<.054){
        vec2 d=p.xz-vec2(2.2,-4.3);
        float distance6=min(length(d*vec2(.88,1.)),length(p.xz-vec2(-1.25,-5.)));
        density*=.093+.72*smoothstep(.259,.456,distance6+.055*lichen);
    }
    float damp=cover.b*(1.-density)*smoothstep(.12,.79,mask);
    float frost=drift?max(.32,density):density;
    f.rough=mix(f.rough,.114,damp);
    f.coat=mix(f.coat,.51,damp);
    f.rough=mix(f.rough,.82,frost);
    f.coat=mix(f.coat,.063,frost);
    f.metal*=1.-frost;
    f.velvet=mix(f.velvet,.35,frost);
    f.n=normalize(f.n+vec3(crystal-.5,.015,channel-.5)*(.142*frost));
    vec3 ice=vec3(.69,.79,.85)*(.77+.21*dunes+.19*crystal);
    ice*=.9+.068*channel+.089*crystal;
    colour=mix(colour*(1.-.366*damp),ice,frost);
    return frost;
}
