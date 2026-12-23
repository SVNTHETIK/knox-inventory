// 20 Dec, author. Attached ice, spatially filtered at the footprint of a pixel.
// R and A store the ground cover and depth, the two extra tiles store ledges.
float chalk6(vec2 q,float px){
    // Rotate, jitter and filter the two grain sizes independently.
    vec2 grid=mat2(.817,.577,-.577,.817)*q*144.;
    vec2 id=floor(grid);
    vec2 jitter=vec2(tableIV(id),tableIV(id+vec2(147.,56.)));
    vec2 d=fract(grid)-.5+.49*(jitter-.5);
    float rad=.105+.129*tableIV(id+vec2(141.,94.));
    float soft=clamp(px*68.,.042,.26);
    float salt=1.-smoothstep(rad-soft,rad+soft,length(d));
    float fine=tableIV(mat2(.62,-.785,.785,.62)*q*242.+jitter*.34);
    return mix(.094,salt,1.-smoothstep(.0022,.007,px))* .85+
           mix(.071,smoothstep(.761,.93,fine),1.-smoothstep(.0012,.0045,px))*.54;
}
// 20 Dec, author. Sparse settled flakes on the oak. Fixed centres, with
// separate arrival thresholds so the spaces between streaks fill gradually.
float oakFlakes6(vec2 q,float loadOak,float px){
    vec2 grid=mat2(.932,.362,-.362,.932)*q*32.;
    vec2 id=floor(grid);
    vec2 shift=vec2(tableIV(id+vec2(71.,23.)),tableIV(id+vec2(17.,139.)));
    vec2 d=fract(grid)-.5+.48*(shift-.5);
    float seed=tableIV(id+vec2(93.,61.));
    float arrival=smoothstep(.018,.36,loadOak);
    float live=smoothstep(seed,seed+.075,.36*arrival);
    float radius=.082+.076*tableIV(id+vec2(41.,84.));
    float edge=clamp(px*16.,.022,.19);
    float shape=max(max(abs(d.x),abs(d.y)),.72*(abs(d.x)+abs(d.y)));
    return live*(1.-smoothstep(radius-edge,radius+edge,shape))*(1.-smoothstep(.013,.029,px));
}
float snowOn6(vec3 p,vec2 uv){
    if(p.y<.073)return textureLod(uLayer6,uv,0.).r;
    int tier=p.y<.64?0:p.y<1.01?1:p.y<1.56?2:3;
    vec2 dim=vec2(textureSize(uLayer6,0));
    // 20 Dec, author. Blend the shelter of props across the oak with a
    // quadratic spline. Test each height before mixing, never average heights.
    if(vFinish==12&&tier==2){
        vec2 cell=uv*dim;
        vec2 d=fract(cell)-.5;
        vec2 lo=.5*(.5-d)*(.5-d),hi=.5*(.5+d)*(.5+d);
        vec3 wx=vec3(lo.x,1.-lo.x-hi.x,hi.x);
        vec3 wz=vec3(lo.y,1.-lo.y-hi.y,hi.y);
        ivec2 base=ivec2(cell)+ivec2(-1,int(dim.y)-241);
        float dust=0.;
        for(int z=0;z<3;z++)for(int x=0;x<3;x++){
            vec2 hit=texelFetch(uLayer6,base+ivec2(x,z),0).rg;
            float openOak=1.-smoothstep(.032,.085,abs(hit.y*3.2-p.y));
            dust+=wx[x]*wz[z]*hit.x*openOak;
        }
        return dust;
    }
    vec4 pair=textureLod(uLayer6,uv+vec2(0.,dim.y-(tier<2?480.:240.))/dim,0.);
    vec2 v=(tier==0||tier==2)?pair.rg:pair.ba;
    // 20 Dec, author. Filter mass, but keep the contact height of this cell.
    if(tier==2&&abs(p.z-.82)<.35&&abs(p.x-.2)<3.61){
        vec2 hit=texelFetch(uLayer6,ivec2(uv*dim)+ivec2(0,int(dim.y)-240),0).rg;
        return min(v.x,hit.x*1.35)*(1.-smoothstep(.033,.063,abs(hit.y*3.2-p.y)));
    }
    return v.x*(1.-smoothstep(.045,.105,abs(v.y*3.2-p.y)));
}
// Exposed face, reverse, absorbed water, turning flag.
uniform vec4 uSheet6;
in vec4 vNap6;
uniform float uNapSnow6;
uniform bool uNapGrain6;
float deposit6(inout Surface f,inout vec3 colour,vec3 p,vec3 n,float pixel){
    // 20 Dec, author. Diffuse frost clings to the short fibres, including
    // the belly and flanks. Sample the undeformed toy even while held.
    if(uNapSnow6>0.&&vNap6.w>0.){
        vec2 fur=vNap6.xy+vNap6.z*vec2(.62,-.48);
        float tuft=tableIV(fur*47.)*.61+tableIV(fur*95.)*.39;
        float frost=uNapSnow6*vNap6.w*(.035+.13*smoothstep(.22,.81,tuft));
        colour=mix(colour,vec3(.54,.65,.76),frost);
        f.rough=mix(f.rough,.9,frost);
        return 0.;
    }
    if(!uCanSettle6||p.z>3.97||p.z< -8.31)return 0.;
    bool bank=vFinish==10&&p.z< -5.32&&p.y<.65;
    if(!bank&&uBank6<.001&&p.y>.073)return 0.;
    // Both meshes share the two halves of the same printed spread.
    // Use the print coordinates even at the crest of the bent page.
    if(uSheet6.w>.5||(vFinish==6&&abs(p.x+2.86)<.26&&abs(p.z-.68)<.22&&p.y>1.099&&p.y<1.16)){
        vec2 sheet=(vUv-vec2(.875,.3755))*vec2(1.68,2.18);
        float massSheet=vUv.x>=.875?uSheet6.x:uSheet6.y;
        vec2 grid=mat2(.91,.414,-.414,.91)*sheet*36.;
        vec2 id=floor(grid);
        vec2 jitter=vec2(tableIV(id),tableIV(id+vec2(31.,97.)));
        float seed=tableIV(id+vec2(56.,13.));
        float wet=smoothstep(.025,.16,uSheet6.z)*smoothstep(seed,seed+.14,uSheet6.z*1.65);
        float d=length((fract(grid)-.5+.43*(jitter-.5))*vec2(.89,1.12));
        d+=.075*(tableIV(sheet*320.)-.5);
        float radius=(.09+.16*jitter.y)*(.65+.35*wet);
        float edge=clamp(pixel*23.,.027,.14);
        float spot=wet*(1.-smoothstep(radius-edge,radius+edge,d));
        colour*=1.-spot*vec3(.29,.32,.34);
        f.rough=mix(f.rough,.52,spot*(1.-smoothstep(.04,.18,d)));
        float clumps=smoothstep(.57,.82,tableIV(sheet*41.)*.65+tableIV(sheet*87.)*.35);
        float flecks=oakFlakes6(sheet*1.35,massSheet*1.42,pixel);
        float snowSheet=max(.68*flecks,.39*clumps*smoothstep(.02,.30,massSheet));
        colour=mix(colour,vec3(.62,.72,.81),snowSheet);
        f.rough=mix(f.rough,.86,snowSheet);
        return snowSheet;
    }
    bool frame=p.z< -7.792&&p.y>.735&&p.y<2.596&&abs(p.x)<2.51;
    float fern=frame?frameIce6(f,colour,p,n,pixel):0.;
    vec2 uv=clamp((p.xz+vec2(6.,8.))*20.,vec2(.5),vec2(239.5))/vec2(textureSize(uLayer6,0));
    vec4 cover=textureLod(uLayer6,uv,0.);
    float settled=bank?cover.r:n.y>.53&&p.z>=-8.?snowOn6(p,uv):0.;
    // 20 Dec, author. The 5 cm grid knows only one height per column.
    // Use local snowfall for fine ledges and the plush missing from that grid.
    bool propOak=vFinish!=12&&abs(p.z-.82)<.39&&abs(p.x-.2)<3.67&&p.y>1.099&&p.y<1.59;
    if(propOak&&n.y>.22){
        vec2 dim=vec2(textureSize(uLayer6,0));
        vec2 ledgeUV=uv+vec2(0.,dim.y-240.+20.*(clamp(p.z,.53,1.10)-p.z))/dim;
        float supply=textureLod(uLayer6,ledgeUV,0.).r;
        settled=max(settled,supply);
    }
    // The broken sash and the missing door are cold bridges, even between gusts.
    float fromWall=max(0.,p.z+7.82);
    vec3 reach=vec3(1.)-smoothstep(vec3(.48,.62,.49),vec3(1.79,1.81,1.60),abs(p.xxx-vec3(-1.43,1.52,3.8)));
    float draft=max(max(reach.x*.87,reach.y),reach.z);
    float cold=draft*(1.-smoothstep(.0,3.72,fromWall));
    float high=1.-smoothstep(2.94,3.31,p.y);
    float rime=(.24*uBank6+.94*uRime6)*high*(cold+.16*(1.-smoothstep(.0,4.35,fromWall)));
    if(!bank&&settled<.0005&&rime<.005&&(p.y>.073||p.z> -4.98))return fern;
    vec2 q=abs(n.y)>.57?p.xz:abs(n.x)>.65?p.zy:p.xy;
    vec2 wind=vec2(q.x+.29*q.y,q.y-.13*q.x);
    float broad=tableIV(wind*vec2(2.9,1.54));
    float swath=tableIV(wind*vec2(8.7,3.4)+broad*1.52);
    float chalk=chalk6(q,pixel);
    float chips=tableIV(q*vec2(29.,39.)+swath*1.51);
    chips=mix(chips,.5,smoothstep(.009,.028,pixel));
    float tooth=.41*broad+.34*swath+.25*chips;
    float crust=0.;
    if(!bank){
        // Closed, cold joints catch a denser dust. Leave dry wood and glass visible.
        float exposed=frame?1.09:(p.y<.08?.32:n.y<-.4?.11:.43);
        float frozen6=smoothstep(.24,.74,tooth+.09*fern);
        float grains=.022+1.36*chalk+.12*smoothstep(.65,.94,chips);
        // 20 Dec, author. Preserve the near crystals. Resolve distant frost as
        // sparse, fixed clusters instead of a uniform average over the timber.
        if(p.y>.08&&fromWall<2.6){
            float zone=1.-smoothstep(.42,2.6,fromWall);
            float away=smoothstep(.0016,.0048,pixel);
            float fleck=tableIV(mat2(.79,.613,-.613,.79)*q*47.+swath*.43);
            float cluster=smoothstep(.69,.86,fleck)*(1.-smoothstep(.008,.022,pixel));
            grains=mix(grains,.013+.34*cluster,zone*away);
            float gaps=smoothstep(.38,.63,tooth+.08*fern);
            float rim=frame?.82:.61;
            exposed*=mix(1.,rim*mix(.24,1.,gaps),zone);
        }
        crust=clamp(rime*exposed*frozen6*grains,0.,.77);
        if(p.y<.073&&n.y>.65){
            float edge6=textureLod(uLayer6,uv+vec2(0.,1264.)/vec2(textureSize(uLayer6,0)),0.).r;
            float torn6=smoothstep(.14,1.01,edge6+.26*(swath-.54)+.27*(chips-.48));
            settled=max(settled,torn6*(.83+.17*uBank6)*smoothstep(.0,.14,edge6));
        }
    }
    float powder=smoothstep(.02,.86,settled+.55*(tooth-.54))*smoothstep(.015,.38,settled);
    powder=max(powder,min(1.,settled*(.17+2.25*chalk)));
    powder*=smoothstep(.51,.89,n.y);
    if(vFinish==12&&p.y>1.07){
        // 20 Dec, author. Centimetre-scale broken streaks survive the grazing
        // view across the counter even when individual crystals filter away.
        float dust=smoothstep(.018,.39,settled);
        float streak=tableIV(wind*vec2(12.,23.)+vec2(.73*broad,.46*swath));
        float ridge=.42*streak+.26*swath+.18*chips+.14*broad;
        float patchOak=smoothstep(.635-.085*dust,.735-.085*dust,ridge);
        float grain=tableIV(mat2(.83,.558,-.558,.83)*q*137.+chips*.46);
        float grit=smoothstep(.57,.81,grain)*(1.-smoothstep(.004,.012,pixel));
        float salt=smoothstep(.20,.83,chalk);
        powder=dust*(.009+patchOak*(.12+.14*chips)+(.052+.19*patchOak)*grit+.18*salt)*smoothstep(.55,.9,n.y);
        powder=max(powder,.69*oakFlakes6(q,settled,pixel)*smoothstep(.55,.9,n.y));
    }else if(propOak){
        float caught=smoothstep(.018,.31,settled);
        float slope=smoothstep(.32,.79,n.y);
        vec2 surfaceOak=p.xz+vec2(.31,-.23)*p.y;
        float clusterOak=tableIV(surfaceOak*vec2(45.,58.)+chips*.36);
        float snowOak=smoothstep(.60-.18*caught,.81-.18*caught,.54*clusterOak+.32*chips+.14*swath);
        float grainsOak=oakFlakes6(surfaceOak*1.35,settled*1.42,pixel);
        float coatOak=.15+.53*snowOak;
        powder=slope*max(caught*coatOak,.79*grainsOak);
    }else if(abs(p.z-.82)<.35&&abs(p.x-.2)<3.61&&p.y>1.07&&p.y<1.56){
        float flecks=smoothstep(.63,.84,.68*chips+.32*swath);
        powder=min(.78,powder*1.45+flecks*smoothstep(.04,.31,settled)*.53*smoothstep(.55,.9,n.y));
    }
    float amount=bank?1.:clamp(max(crust,powder),0.,1.);
    float brush=tableIV(wind*vec2(18.,4.7)+vec2(swath*.77,broad*.61));
    float cut=smoothstep(.43,.50,.53*brush+.47*swath);
    vec3 ice=mix(vec3(.41,.553,.702),vec3(.85,.905,.94),clamp(.19+.45*n.y+.37*(broad-.5)+.22*(swath-.5),0.,1.));
    ice*=.831+.101*cut+.091*brush+.074*chips;
    if(bank){
        ice*=1.+.065*smoothstep(.06,.27,p.y);
        ice+=vec3(.039,.042,.044)*smoothstep(.62,.85,tooth)*smoothstep(.01,.08,p.y);
    }
    vec3 facets=vec3((swath-.5)*.23+(brush-.5)*.12,.0,(broad-.5)*.15+(chips-.5)*.091);
    f.n=normalize(mix(f.n,normalize(n+facets),amount));
    f.rough=mix(f.rough,.86,amount);
    f.metal*=1.-amount;
    f.coat=mix(f.coat,.028,amount);
    f.velvet=mix(f.velvet,.16,amount);
    float damp=(p.y<.073?cover.b:0.)*(1.-amount);
    colour=mix(colour*(1.-.28*damp),ice,amount);
    return max(fern,amount);
}
