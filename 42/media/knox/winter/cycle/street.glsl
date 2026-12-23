vec3 street(vec3 p,vec3 n,vec3 base,float dist){
    float far=max(0.,-p.z-8.);
    float shelter=smoothstep(.04,1.86,far);
    float diffuse=.28+.38*max(.0,n.y);
    vec3 pavement=sky5.rgb*(diffuse+.077*shelter);
    float sun=max(.0,dot(n,axis5.xyz));
    vec3 direct=beam5.rgb*sun*(.16+.42*shelter);
    vec3 c=base*(pavement+direct);
    if(base.b>.64){
        float scud=sin(29.*p.z-1.8*p.x+2.5*sin(p.x+p.z));
        float ice=sin(4.*p.z-p.x+.9*sin(p.z*7.));
        c*=.93+.055*ice+.022*scud;
        c*=mix(.48,1.,shelter);
        c+=beam5.rgb*.022*pow(max(0.,ice*scud),9.);
    }
    // Extinction grows on the street side of the glass, never in front of it.
    float wind=sin(.56*p.x+.81*p.z-1.7*seconds5+.4*sin(p.x+p.z-seconds5));
    float opacity=1.-exp(-far*(.024+storm5*(.078+.024*wind)));
    float toward=pow(max(0.,dot(normalize(p-uEye*1.22),axis5.xyz)),4.);
    vec3 fog=mix(sky5.rgb,horizon5.rgb,.21+.58*toward)*(.61+.24*storm5);
    c=mix(c,fog,opacity);
    float along=p.x+1.54;
    float spill=filament5/(1.+.117*along*along+.63*far*far);
    return c+vec3(.092,.042,.018)*spill*max(0.,n.y*.5+n.z);
}
