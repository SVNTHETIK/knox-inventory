// R = short-range visibility, G = edge response, B = water, A = loose dust.
// Relief on paper, wood and cloth follows the authored albedo, never the camera.
// A second, printed newspaper is built into the floor litter. The wood
// behind the wick uses another patch of the shared atlas, without a tag.
int mediumIV(int original,vec3 p,vec3 n){
    if(original!=0)return original;
    if(p.y<.034&&p.x>2.91&&p.x<3.49&&p.z> -5.47&&p.z< -4.92&&n.y>.65)return 6;
    if(p.z>3.905&&p.x> -2.31&&p.x<-.27&&p.y>.77&&p.y<2.1&&
       ((n.z<-.83&&p.z>4.165)||(n.y>.76&&abs(p.y-1.002)<.007)))return 1;
    return original;
}
vec4 finishIV(inout Surface f,inout vec3 paint,vec3 p,vec3 n,vec3 view,float footprint){
    int m=mediumIV(vFinish,p,n);
    vec4 wear=vec4(1.,0.,0.,0.);
    float close=1.-smoothstep(.0007,.0053,footprint);
    float detail=1.-smoothstep(.0012,.0152,footprint);
    vec3 absN=abs(n);
    vec3 tx=normalize(cross(abs(n.z)<.87?vec3(0,0,1):vec3(0,1,0),n));
    vec3 ty=cross(n,tx);
    vec2 st=absN.y>max(absN.x,absN.z)?p.xz:absN.z>absN.x?p.xy:p.zy;
    vec2 resolution=vec2(textureSize(uTexture,0));
    vec2 uvRes=max(vec2(1.),resolution);
    vec2 scale=1./uvRes;
    float rim=1.-sat(dot(view,n));
    bool timber=m==1||m==12;
    bool metal=m==2||m==3||m==4||m==13;
    bool cloth=m==7||m==11;
    bool plush=m==8;
    float ridge=0.;
    if(iv(2)&&detail>.012&&(timber||metal||cloth||m==6)){
        // Recesses in actual planks and raised thread. An offset towards the light
        // samples the lip of the same weave, so the dark side stays next to it.
        float lod=clamp(log2(max(.99,footprint*(timber?182.:692.))),0.,3.);
        vec2 du=scale*exp2(lod);
        vec2 axis=timber?vec2(0.,1.):vec2(.65,.76);
        vec3 a=textureLod(uTexture,vUv+du*axis*1.41,lod).rgb;
        vec3 b=textureLod(uTexture,vUv-du*axis*1.41,lod).rgb;
        float actual=sqrt(max(.0,luma(textureLod(uTexture,vUv,lod).rgb)));
        float left=sqrt(luma(a)),right=sqrt(luma(b));
        float low=clamp((.55*left+.45*right-actual)/(.042+actual),0.,1.);
        ridge=clamp((left-right)/(.081+actual),-.66,.66);
        wear.r*=1.-detail*low*(m==6?.12:timber?.44:.37);
        f.n=normalize(f.n+ty*detail*ridge*(timber?.26:.14));
    }
    if(iv(2)&&m==6){
        float press=1.-smoothstep(.043,.16,luma(paint));
        vec2 scale4=st*vec2(176.,208.);
        float paper=field4(scale4)+.47*field4(scale4*2.7)-.735;
        wear.r*=1.-.034*press*detail;
        paint*=1.+paper*.088*detail;
        f.n=normalize(f.n+ty*.031*paper*detail);
        f.rough=clamp(f.rough+.081*paper,.33,.92);
    }
    if(iv(2)&&cloth){
        vec2 weave=vUv*uvRes*vec2(2.07,1.77);
        float warp=sin(weave.x*.91+.36*sin(weave.y*.39));
        float weft=cos(weave.y+.31*warp);
        float twist=warp*weft;
        vec2 inc=vec2(.82,-.63);
        float prior=sin(weave.x*.91+inc.x)*cos(weave.y+inc.y);
        float lip=max(.0,prior-twist)*close;
        wear.r*=1.-.19*lip;
        f.n=normalize(f.n+close*.076*(tx*warp+ty*weft));
        wear.y=.18*max(.0,twist)*close;
    }
    if(plush&&iv(16)&&!onToyPatch(0.)&&!onToyPatch(1.)&&!onToyPatch(2.)&&!onToyPatch(3.)){
        vec3 clothPoint=toyPoint23();
        float clump=toyNoise23(clothPoint*.146);
        float bevel=toyNoise23(clothPoint*.68+clump*1.4);
        vec3 hair=clothPoint*vec3(2.35,1.15,2.09)+clump*1.34;
        float fine23=1.-smoothstep(.00024,.0011,footprint);
        float root=mix(.5,toyNoise23(hair),fine23);
        float tip=mix(.5,toyNoise23(hair+vec3(.86,.61,.32)),fine23);
        float density=clamp(.19+.57*clump+.28*bevel,.18,1.);
        float buried=close*max(.0,tip-root)*density;
        // The soft layer between stitches scatters warm light. Thread stays tighter.
        float sewn=(onToyPatch(4.)||onToyPatch(5.))?.27:1.;
        wear.x*=1.-sewn*(.46*buried+.114*(1.-bevel)*detail);
        wear.y=sewn*density*(.28+.58*rim+.26*close*tip);
        vec3 tangent=normalize(tx*(.36+.58*clump)-ty);
        f.n=normalize(f.n+(.132*(close*(root-tip)+.66*(bevel-.5)))*tangent);
        f.velvet*=.45+.23*density;
        paint*=.98+.15*(clump-.36)+.18*close*(bevel-.54);
        if(onToyPatch(5.)||onToyPatch(4.))f.rough=.52+.17*tip;
    }
    if(!iv(32))return wear;
    if(timber){
        // Suppress enlarged square flecks on the coarse timber backing, leaving
        // the colour variations and adding close grain along the real boards.
        if(vFinish==0){
            vec3 soft=textureLod(uTexture,vUv,1.96).rgb*vTint.rgb;
            float peak=max(.001,luma(paint));
            float avg=max(.001,luma(soft));
            float limit=clamp((avg*1.04)/peak,.47,1.24);
            paint*=mix(1.,limit,.88);
            vec2 along=n.y>.72?st:st.yx;
            float fibre=field4(along*vec2(22.,274.)+field4(st*5.)*2.);
            float variation=field4(along*vec2(3.6,33.)+fibre*.19);
            paint*=1.+(.16*fibre+.22*variation-.19)*detail;
            f.rough=.52+.19*(variation-.49);
            f.coat=.28-.12*(variation-.49);
        }
        float worn=fibreNoise(st*vec2(3.4,8.7)+vec2(1.7,-9.));
        float chipped=fibreNoise(st*24.6+.88*worn);
        float grain=fibreNoise(st*vec2(19.,381.)+vec2(.0,3.8*worn));
        float scratch=0.;
        if(detail>.005){
            vec2 cut=st*mat2(.93,.367,-.367,.93);
            float line=abs(fract(cut.y*41.+.06*sin(31.*cut.x)+.41*floor(cut.y*41.))-.5);
            scratch=(1.-smoothstep(.006,.061,line))*smoothstep(.63,.91,fibreNoise(cut*vec2(11.,66.)))*close;
        }
        float lack=smoothstep(.55,.829,.61*worn+.31*chipped+.08*grain);
        float film=(1.-lack)*smoothstep(.08,.72,worn+.23*grain);
        f.rough=clamp(f.rough+.12*lack-.107*film+scratch*.183,.144,.826);
        f.coat*=.82+.57*film-.32*lack;
        wear.a=sat((n.y-.6)*2.5)*(.08+.27*chipped+.48*lack);
        wear.r*=1.-.26*scratch;
        wear.g+=scratch*(.092+.28*rim);
        f.n=normalize(f.n+ty*(.077*(grain-.5)*detail+.097*scratch));
        paint*=1.+.094*(worn-.53)+.13*detail*(grain-.5)+.095*scratch;
        if(p.y<.03&&n.y>.65&&p.z< -4.55){
            float wet=waterIV(p);
            wear.b=wet;
            wear.a*=1.-wet;
            f.rough=mix(f.rough,.086,wet);
            f.coat=mix(f.coat,.71,wet);
            paint*=1.-wet*.39;
            f.n=normalize(mix(f.n,n,.94*wet));
        }
    }
    if(metal){
        vec2 st2=st*mat2(.88,.475,-.475,.88);
        float patina=.56*fibreNoise(st2*32.)+.27*fibreNoise(st2*107.)+.17*fibreNoise(st2*451.);
        // The atlas also assigns enamel to the book boards, avoid metal bloom there.
        float oxide=smoothstep(.697,.915,patina)*detail*(m==4?.31:.72);
        if(p.z>3.64&&p.y<1.17&&p.x>-1.27)oxide=0.;
        vec3 rust=m==3?vec3(.039,.108,.077):vec3(.147,.044,.01);
        float bevel=clamp(.46+ridge,.0,1.);
        float abrasion=smoothstep(.78,.97,fibreNoise(st2*vec2(27.,1212.)))*close*.39;
        paint=mix(paint,rust,oxide*.62);
        f.rough=clamp(f.rough+.279*oxide-.061*abrasion,.072,.77);
        f.coat*=1.-.61*oxide+.23*bevel;
        f.n=normalize(f.n+(.087*abrasion+.105*oxide)*tx);
        wear.a=.59*oxide;
        wear.y+=.59*abrasion;
    }
    if(m==10&&p.z< -5.45&&p.y<.69){
        // Wind packs a soft crust on the drifts. Short streaks catch the door.
        vec2 drift=p.xz+vec2(.153,.237)*p.y;
        float flake=field4(drift*vec2(284.,342.));
        float bank=field4(drift*vec2(5.,11.)+.57*field4(drift*vec2(24.,41.)));
        float ridge4=field4(drift*vec2(55.,144.)+bank*5.2);
        float micro=(.26*flake+.74*ridge4-.5)*detail;
        f.n=normalize(mix(f.n,vec3(0.,1.,0.),.23*max(.0,n.y))+micro*vec3(.134,.0,.118));
        f.rough=.53+.19*bank-.13*micro;
        paint*=.972+.058*bank+.19*micro;
        wear.r*=.86+.14*smoothstep(.018,.09,p.y);
        wear.g+=.156*max(.0,bank-.32)+.37*smoothstep(.78,.97,flake)*close;
    }
    float pane=min(min(abs(p.x+1.45)-.712,abs(p.x-1.5)-.864),abs(p.x-3.85)-.51);
    float bounds=max(pane,abs(p.y-1.69)-.766);
    if((p.z< -7.65&&bounds<.113||m==10)&&p.y<2.77&&(m==10||metal||timber)){
        float cold=smoothstep(7.65,7.94,-p.z)*(1.-smoothstep(.0,.11,abs(bounds)));
        vec2 q=st*vec2(36.,44.);
        float crystal=fibreNoise(q)+.26*fibreNoise(q*3.4)+.153*fibreNoise(q*11.);
        float ice=cold*(.061+smoothstep(.63,1.05,crystal)*(.37+.39*abs(n.y))*detail);
        if(m==10)ice=.21+.49*ice;
        paint=mix(paint,vec3(.42,.506,.622),ice*(m==10?.43:.12));
        wear.y+=ice*(.33+.67*close);
        f.rough=mix(f.rough,.42,ice);
    }
    return wear;
}
