// Author, Dec 16. The ice has fixed roots on the wet side of each joint.
// Nothing is anchored to the window's screen-space bounding rectangle.
uniform float uDriftBias;
float frameIce6(inout Surface f,inout vec3 colour,vec3 p,vec3 n,float pixel){
    if(p.z> -7.863||p.z< -8.294||uRime6<.009)return 0.;
    bool boarded=p.x<0.;
    vec2 d=p.xy-vec2(boarded?-1.45:1.5,1.675);
    vec2 rim=vec2(boarded?.75:.9,.825)-abs(d);
    if(any(lessThan(rim,vec2(-.155,-.104))))return 0.;
    float edge,along,supply,depth;
    bool slat=boarded&&p.z> -7.951;
    if(slat){
        // Each plank has its own tilt. Start at its exposed top, never the
        // imaginary vertical line drawn over it by the old perimeter mask.
        float a=p.x+2.38;
        // Upper edges measured from the actual mesh in metres (the pivot
        // has an extra .007 scene units). Follow the higher side of each
        // angled face all the way to the end of the board.
        float y;int j;
        if(p.z> -7.9145){j=6;y=1.340146+a*.424476;}
        else if(p.y<=1.072115-a*.061163){j=0;y=1.068115-a*.061163;}
        else if(p.y<=1.255095+a*.073435){j=1;y=1.251095+a*.073435;}
        else if(p.y<=1.611309-a*.027933){j=2;y=1.607309-a*.027933;}
        else if(p.y<=2.046639-a*.091007){j=3;y=2.042639-a*.091007;}
        else if(p.y<=2.230381+a*.045410){j=4;y=2.226381+a*.045410;}
        else {j=5;y=2.537385-a*.038417;}
        edge=max(0.,y-p.y);
        if(edge>.138||y<p.y-.016)return 0.;
        along=p.x+float(j)*2.1;
        supply=.19+.36*smoothstep(.15,.83,abs(d.x))+.33*max(.0,n.y);
        depth=.049;
    }else{
        bool across=rim.x>rim.y;
        bool low=across&&d.y<0.;
        float corner=1.-smoothstep(.0,.37,max(rim.x,rim.y));
        along=across?p.x+sign(d.y)*3.11:p.y+sign(d.x)*1.751+(boarded?12.42:6.14);
        float bite=abs(n.z)<.55?abs(p.z+7.976)*.58:0.;
        float wet=1.-smoothstep(.08,.51,p.y-.85);
        supply=across?(low?.75:.12):.165+.59*wet+.16*(.5+uDriftBias*sign(d.x));
        supply+=corner*.51;
        if(boarded)supply*=.78;
        supply*=mix(.48,1.,1.-smoothstep(-7.981,-7.93,p.z));
        edge=max(abs(min(rim.x,rim.y)),bite);
        if(edge>.152)return 0.;
        depth=low?.145:.128;
    }
    // A long-wave moisture map with dry gaps, streaks of damp wood and grain.
    float clump=tableIV(vec2(4.21*along,p.z*3.1+9.16));
    float tooth=tableIV(p.xy*18.6+clump*2.7);
    float salt=tableIV(p.xy*77.+tooth*3.);
    float shift=clump*.69+.22*tooth+.09*salt;
    float fed=clamp((supply+1.6*shift-.94)*(.39+1.11*uRime6),.0,1.23);
    if(fed<.038)return 0.;
    float radial=max(0.,edge+.016*(tooth-.56)+.008*(salt-.55));
    float span=radial/max(.012,depth*fed);
    if(span>1.16)return 0.;
    float source=along+.021*tooth+.003*salt;
    vec2 uv=vec2(1.+min(236.,edge*1510.),240.5+fract(source*1.075+edge*(d.x*.12-.13))*1023.);
    vec4 fern=textureLod(uLayer6,uv/vec2(textureSize(uLayer6,0)),0.);
    float relief=mix(fern.r,fern.b,smoothstep(.00054,.0037,pixel));
    float crust=(1.-smoothstep(.0,.46,span))*smoothstep(.26,.87,shift+.21*fed);
    float tips=clamp(.68*relief+.24*fern.g+.36*fern.b+.11*salt,0.,1.);
    float film=clamp((.55*crust+.86*tips)*(1.-smoothstep(.33,1.12,span))
                 *smoothstep(.035,.65,fed)*smoothstep(.028,.38,uRime6),0.,.9);
    vec3 ivory=mix(vec3(.41,.6,.72),vec3(.86,.95,1.),.29+fern.a*.33+tips*.38);
    // On rough sawn planks the thin rime breaks up before covering the grain.
    if(slat) film*=.58;
    colour=mix(colour,ivory,film);
    f.rough=mix(f.rough,slat ? .78 : .52,film);
    f.metal*=1.-film;
    f.coat=mix(f.coat,slat ? .09 : .36,film);
    f.n=normalize(f.n+(fern.a-.5)*vec3(.26,-.16,.19)*film);
    return film;
}
