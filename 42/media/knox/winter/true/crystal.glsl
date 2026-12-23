// Glass pulled into a mould varies a little in thickness. Sample the inner
// Fresnel return at a different point and normal from the reflection on top.
vec3 passGlass(vec3 p,vec3 v,vec3 n,vec3 axis,vec3 origin,float lod,int layer,float eta,float wall){
    if(!iv(64))return throughIV(p,v,n,axis,origin,lod,layer,eta,wall,1.507);
    vec3 loc=p-origin;
    vec3 radial=loc-axis*dot(loc,axis);
    float h=dot(loc,axis);
    vec3 ring=radial/max(.0001,length(radial));
    float wave=sin(dot(ring,vec3(3.9,.43,9.3))+h*33.)*.49+
               sin(dot(ring,vec3(-12.2,0.,6.1))+h*64.)*.31;
    float base=layer==1?1.-smoothstep(.007,.033,h):1.-smoothstep(-.012,.013,h);
    float width=wall*(1.+.179*wave+.63*base);
    vec3 slope=normalize(n+axis*(.0181*wave+.013*sin(81.*h+5.*ring.z)));
    float at=clamp(dot(v,slope),.0,1.);
    float edge=pow(1.-at,3.);
    vec3 trans=throughIV(p,v,slope,axis,origin,lod,layer,eta,width,1.516);
    if(edge>.033||base>.18){
        // Wavelength-dependent wall and interior with a restrained edge fringe.
        vec3 red=throughIV(p,v,slope,axis,origin,lod,layer,max(1.0001,eta-.0016),width,1.509);
        vec3 blue=throughIV(p,v,slope,axis,origin,lod,layer,eta+.0029,width,1.525);
        trans=mix(trans,vec3(red.r,trans.g,blue.b),min(.74,.37+.41*edge));
    }
    vec3 dir=refract(-v,slope,1./1.516);
    vec3 start=p+dir*(width/max(.18,-dot(dir,slope)));
    vec3 second=normalize(mix(slope,ring,.54)+axis*.016*wave);
    vec3 bounce=reflect(dir,second);
    vec3 escape=refract(bounce,-slope,1.516);
    if(dot(escape,escape)<.0001)escape=reflect(-v,second);
    vec3 returned=environment(start,normalize(escape),layer,lod+.7);
    float printThrough=layer==1?smoothstep(.145,.159,h)+(1.-smoothstep(.024,.04,h)):1.;
    return trans*exp(-width*vec3(6.6,4.1,2.1))+min(vec3(.54),returned)*(.063+.18*edge)*printThrough;
}
vec3 agedBottle(vec3 glaze,vec3 p,vec3 n,vec3 v,float h,float rim){
    vec2 uv=vec2(dot(p-uBottle.xyz,vec3(1.,.51,.67)),h);
    float pock=fibreNoise(uv*vec2(243.,326.));
    float chalk=fibreNoise(uv*vec2(37.,22.));
    float fine=1.-smoothstep(.00057,.0039,length(fwidth(p)));
    float bloom=smoothstep(.724,.98,pock+.19*chalk)*(.29+.71*rim)*(.076+.79*fine);
    float bead=exp(-abs(h-.163)*173.);
    float ring=exp(-abs(h-.242)*630.);
    vec3 returnRay=reflect(-v,normalize(n+vec3(.037*chalk,.017,.007*pock)));
    vec3 rear=environment(p-n*.006,returnRay,1,1.86);
    return glaze*(.89-.24*bloom)+.081*rear+vec3(.009,.013,.017)*bloom+
        vec3(.068,.042,.016)*bead+ring*(.037+.18*rim);
}
vec3 chimneyIV(vec3 base,vec3 q,vec3 n,vec3 view,vec3 glint){
    float angle=atan(q.x,q.z);
    vec2 uv=vec2(angle*.063,q.y);
    float streak=fibreNoise(uv*vec2(162.,34.));
    float soot=smoothstep(.061,.151,q.y+.013*streak)*(.26+.43*streak+.16*sin(angle*6.));
    float speck=fibreNoise(uv*768.);
    float ash=smoothstep(.757,.972,speck)*(.21+.39*streak)*(1.-smoothstep(.0006,.0027,length(fwidth(q))));
    float heat=smoothstep(.046,.131,q.y);
    float edge=1.-sat(dot(view,n));
    float reflection=pow(abs(sin(angle*3.47+q.y*2.35)),69.);
    vec3 flare=vec3(.174,.132,.093)*(1.-soot)*(.47*reflection+.23*edge);
    float dusty=ash*(.22+.78*edge);
    vec3 shade=vec3(1.)-soot*vec3(.43,.58,.67)-.26*dusty;
    return base*shade+(.045+.12*heat)*glint+flare+
        vec3(.18,.157,.126)*dusty*(.56+.44*uFire);
}
