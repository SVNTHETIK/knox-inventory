// Author, 15 Dec 2026. A tumbler sees its own shelf, not the probe inside the oil flame.
// Reuse the resolved scene. Offset a few mm in world space so the refraction
// shrinks with distance. Each pane transmits once, including broken double walls.
uniform bool uService5;
vec3 serviceGlass5(vec3 p,vec3 n,vec3 eye){
    if(dot(n,eye)<0.)n=-n;
    float nv=sat(dot(n,eye)),edge=pow(1.-nv,3.);
    vec2 patchUV=vUv*2048.;
    int id=int(patchUV.x/32.)+24*int(min(patchUV.y,2047.-patchUV.y)/32.);
    bool amber=id==7||id==36||id==8;
    bool green=id==6||id==35;
    vec3 absorb=amber?vec3(.39,1.14,2.52):green?vec3(1.46,.51,1.08):vec3(.086,.042,.049);
    float wall=amber||green?.0046:.0026;
    vec3 inside=refract(-eye,n,1./1.515);
    vec4 projected=uLensVP5*vec4((p+inside*wall*2./max(.5,-dot(inside,n)))/1.22,1.);
    vec2 pixel=1./vec2(textureSize(uTexture,0));
    vec2 uv=gl_FragCoord.xy*pixel;
    vec2 delta=.5+.5*projected.xy/max(.01,projected.w)-uv;
    vec2 bent=clamp(uv+clamp(delta,-pixel*8.,pixel*8.),pixel,1.-pixel);
    vec3 through=textureLod(uTexture,bent,0.).rgb*exp(-absorb*(.89+edge));
    vec3 r=reflect(-eye,n);
    float sky=environmentWindow(p,r,.054);
    float slit=environmentWindow(p,normalize(vec3(r.x,.01,r.z)),.18);
    float rim=.042+.87*edge;
    vec3 light=diffuse5()*vec3(.51,.71,.88);
    vec3 reflection=light*(.128*sky+.042*slit+.015+rim*(.42*sky+.115)+.037*edge);
    vec3 bounce=reflectedLight(p,n).rgb;
    // A broad glancing reflection on the bevel survives even when the pin
    // reflection is narrower than one pixel at the far end of the room.
    vec3 surfaceTint=mix(vec3(1.),exp(-absorb),.61);
    reflection+=sqrt(max(vec3(0.),uHemiSky))*surfaceTint*(.005+.136*edge+.011*abs(n.y));
    reflection+=bounce*(.096+.44*edge);
    // Counter tumblers are sheltered from the sky. Keep directional
    // window glints and add actual local light after this attenuation.
    if(cup){
        float exposureCup=smoothstep(.04,.48,dim5());
        reflection*=mix(.085+.31*sky,1.,exposureCup);
    }
    if(enabled(LOCAL))for(int i=0;i<uCount;i++){
        vec3 ray=uAt[i].xyz-p;
        float d2=dot(ray,ray);
        if(d2<.0002||d2>uAt[i].w*uAt[i].w)continue;
        vec3 l=ray*inversesqrt(d2);
        float nl=dot(n,l);
        if(nl<=0.)continue;
        float point=exp2((sat(dot(r,l))-1.)*295.);
        float visibility=visibilityIII(p,n,i,nl,d2);
        vec3 incident=uTint[i]*(inverseFalloff(i,d2)*visibility);
        reflection+=incident*(.018*nl+.061*edge+point*(.36+.56*rim));
    }
    return through*(1.-rim)+reflection;
}
// A sleeve of baked enamel, darker on the return inside the shade. Unwrap
// around the stem, using the local profile drop so wear follows the swing.
void pendant5(inout Surface f,inout vec3 paint,vec3 n,float foot){
    int m=vFinish;
    float a=6.2831853*vUv.x, h=vUv.y;
    vec2 polar=vec2(cos(a),sin(a));
    vec2 st=polar*(h-.909)*1.13+vec2(1.38,1.96)*vTint.a;
    float near=1.-smoothstep(.0012,.006,foot);
    float dust=field4(st*34.+8.7);
    float pit=field4(st*158.);
    float grain=field4(st*560.);
    float wear=.48*dust+.32*pit+.2*grain;
    f.n=n;
    f.tint=vec3(1.);
    f.metal=.09;
    f.rough=.52;
    f.coat=.09;
    if(m==20){
        float braid=sin(a*4.+h*591.)*sin(a*6.-h*516.);
        paint*=1.+.33*near*braid;
        f.coat=.028;
    }else if(m==21||m==27){
        paint*=.71+.48*wear;
        f.coat=m==27?.023:.19;
        f.rough=.29;
    }else if(m==22||m==24||m==28){
        float patina=smoothstep(.55,.86,wear);
        f.metal=.81;
        f.tint=vec3(1.,.68,.37);
        f.rough=.26+.36*patina;
        f.coat=m==24?.34:.53;
        paint=mix(paint,vec3(.029,.072,.054),patina*.89);
        paint*=.76+.47*pit;
    }else if(m==29){
        paint*=.86+.25*wear;
        f.coat=.15;
    }else if(m==26){
        // Frosted incandescent glass. No filament emission or light source.
        f.coat=.33; f.rough=.36;
        paint*=.57+.42*smoothstep(1.055,1.121,h);
    }else{
        float lip=smoothstep(1.095,1.124,h);
        float edge=1.-smoothstep(.002,.008,abs(h-1.026));
        float scar=wear+.079*lip+.036*edge-(m==25?.073:0.);
        float exposed=smoothstep(.785,.84,scar)*(.62+.38*near);
        float chip=smoothstep(.747,.815,scar)*(.62+.38*near);
        float soot=smoothstep(.54,.84,wear)*.49;
        vec3 rust=mix(vec3(.24,.09,.024),vec3(.036,.024,.016),exposed);
        float roll=sin(h*1407.+.92*pit)*near;
        paint*=.84+.27*dust+.085*pit+.025*roll-soot;
        paint=mix(paint,rust,chip*(m==25?.63:1.));
        f.coat=(m==23?.57:.21)*(1.-.78*chip-.31*soot);
        f.rough=.235+.21*wear+.17*chip;
        f.n=normalize(n+vec3(polar.x,0.,polar.y)*(.065*(pit-.5)+.013*roll));
        if(m==25){
            float open=smoothstep(.984,1.136,h);
            paint*=.23+.72*open;
            f.coat*=.44+.56*open;
        }else paint*=1.-.36*exp(-abs(h-1.031)*227.);
    }
}
void fittings5(inout Surface f,inout vec3 paint,vec3 p,vec3 n,float foot,inout vec4 wear){
    int m=vFinish;
    if(m>=20&&m<=29){pendant5(f,paint,n,foot);return;}
    if(m!=2&&m!=13)return;
    bool pipe=p.x> -4.9&&p.x< -4.62&&abs(p.y-2.85)<.057;
    bool duct=abs(p.x-4.76)<.251&&abs(p.y-2.765)<.226;
    bool wall=(p.x< -5.84&&((abs(p.z+.456)<.39&&abs(p.y-2.85)<.19)||
        (abs(p.z+.53)<.119&&p.y>1.82&&p.y<3.)||(abs(p.z+6.88)<.38&&abs(p.y-2.45)<.183)))
        ||(p.x>5.85&&abs(p.z-2.82)<.38&&abs(p.y-2.45)<.183);
    bool strap=m==13&&p.y>2.91&&p.y<3.21&&abs(fract((p.z+6.2)/2.6+.5)-.5)<.05;
    if(!(pipe||duct||wall||strap))return;
    bool copper=pipe&&p.x< -4.75;
    vec2 st=wall||strap?p.zy:vec2(p.z,abs(n.x)>.7?p.y:p.x);
    float near=1.-smoothstep(.0014,.011,foot);
    float mottling=field4(st*8.9);
    float stain=field4(st*vec2(65.,10.4)+mottling);
    float zinc=field4(st*56.);
    float grit=field4(st*310.);
    float flake=.41*mottling+.32*stain+.18*zinc+.09*grit;
    float joint=0.,dirt=0.,bevel=0.;
    vec3 tangent=vec3(0.,0.,1.);
    f.n=n;
    f.tint=vec3(.95,.937,.892);
    wear=vec4(1.,0.,0.,0.);
    if(pipe){
        float axis=copper?-4.84:-4.67;
        vec3 radial=unit(vec3(p.x-axis,p.y-2.85,0.));
        float radius=length(p.xy-vec2(axis,2.85));
        bool collar=radius>(copper?.039:.027);
        float z=abs(fract((p.z+6.2)/2.6+.5)-.5)*2.6;
        if(abs(n.z)<.1)f.n=normalize(mix(n,radial,collar?.21:.87));
        joint=1.-smoothstep(.033,.128,z);
        bevel=near*(1.-smoothstep(.001,.004,abs(z-.026)));
        dirt=.23*max(.0,n.y)+.27*joint;
        paint=collar?vec3(.076,.063,.045):copper?vec3(.263,.093,.037):vec3(.164,.176,.17);
        if(copper&&!collar)f.tint=vec3(1.,.59,.316);
        if(!collar)paint*=1.-.27*(1.-smoothstep(.001,.006,abs(z-.044)));
    }else if(duct){
        // A shallow cross break stiffens each folded sheet. Slope changes
        // across the diagonals. The edge seams and rivets are in panel space.
        float z=fract((p.z+7.63)/1.28);
        bool side=abs(n.x)>.8;
        float y=side?(p.y-2.765)/.332:(p.x-4.76)/.435;
        float margin=(.5-abs(y))*(side?.332:.435);
        float end=min(z,1.-z)*1.28;
        joint=1.-smoothstep(.014,.088,end);
        float sheet=step(.0176,end)*step(-.0002,margin)*step(2.598,p.y)*step(abs(p.x-4.76),.2177)*step(p.y,2.932);
        float fold=abs(z-.5)-abs(y);
        float edge=smoothstep(-.024,.024,fold);
        float crease=1.-smoothstep(.0,.043,abs(fold));
        vec3 up=side?vec3(0.,1.,0.):vec3(1.,0.,0.);
        float slope=1.-smoothstep(.001,.007,abs(margin-.012));
        vec2 bolt=vec2(end-.037,margin-.034);
        float head=(1.-smoothstep(.004,.009,length(bolt)))*near;
        bevel=(slope*.52+head)*sheet;
        vec3 tilt=up*(1.-edge)*sign(y)*.069+tangent*edge*sign(z-.5)*.032;
        tilt+=head*(up*bolt.y+tangent*bolt.x)*88.+up*slope*.21;
        f.n=normalize(n+tilt*sheet);
        float wash=field4(vec2(floor((p.z+7.63)/1.28),12.));
        paint=mix(vec3(.067,.067,.058),vec3(.21,.223,.201)*(.81+.26*wash),sheet);
        paint*=1.-sheet*(.077*crease+.10*edge+.11*sign(y)*(1.-edge)+.24*slope);
        dirt=.49*joint+.19*(1.-smoothstep(.002,.042,margin))+.15*stain;
        if(sheet<.5&&m==2)paint*=1.08;
    }else{
        paint=m==13?vec3(.056,.05,.043):vec3(.165,.173,.162);
        dirt=.26*stain+.23*max(0.,n.y);
    }
    float rust=smoothstep(.665,.846,flake+.099*joint+.062*dirt);
    paint*=max(.22,.62+.42*mottling+.27*zinc+.18*near*(grit-.5)-dirt);
    vec3 oxide=copper?vec3(.039,.109,.081):vec3(.113,.041,.013);
    paint=mix(paint,oxide*(.58+.49*grit),rust*.85);
    paint+=vec3(.12,.106,.08)*bevel;
    f.n=normalize(f.n+tangent*(.048*(zinc-.5)+near*.037*(grit-.5)));
    f.rough=clamp(.318+.23*flake+.16*rust+.08*dirt-.13*bevel,.20,.79);
    f.metal=.71-.44*rust;
    f.coat=(pipe?.28:duct?.168:.147)*(.91+.22*grit-.61*rust)+.13*bevel;
    // Exposed metal under the beams and the grille beside the flag.
    // Keep the collars and folds legible without a bright unbroken reflection.
    bool flagGrille=wall && p.x< -5.84 && abs(p.z+6.88)<.38;
    if(duct || pipe || flagGrille){
        float underside=max(0.,-n.y);
        float diffuseGain=duct ? .32+.1*underside : pipe ? .46 : .38;
        paint*=diffuseGain;
        f.coat*=duct ? .31 : pipe ? .40 : .34;
        f.rough=min(.87,f.rough+.135);
    }
    wear.x=1.-.28*joint;
}

