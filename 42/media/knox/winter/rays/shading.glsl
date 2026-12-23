    float depthOak=0.;
    vec2 oakCoord=vec2(0.);
    bool ceilingTimber=false;
    {
    float paintFoot=max(length(dFdx(metres)),length(dFdy(metres)));
    vec3 pB=metres;
    bool topB=vFinish==12;
    bool frontB=pB.y<1.098 && pB.y>.05 && abs(pB.z-.83)<.405 && abs(pB.x-.2)<3.64;
    if(topB){
       vec2 q=vec2(pB.x,pB.z-.48);
       if(normal.y<.31)q.y=(pB.z>.82?.647:.033)+(1.10-pB.y)*(pB.z>.82?-.76:.76);
       oakCoord=q;
       albedo=workOak(q,paintFoot,depthOak)*.245;
       // An old stain soaked into the board, fading in the direction of the grain.
       vec2 spill=(pB.xz-vec2(-2.8723,1.0617))*1000.;
       if(normal.y>.95 && abs(spill.x)<105. && abs(spill.y)<50.){
           float x=spill.x, y=spill.y-.068*x+1.6*sin(.087*x);
           float fibre=fibreNoise(vec2(.035*x,.45*y));
           float stain=fibreNoise(vec2(.061*x,.146*y));
           float streak=fibreNoise(vec2(.015*x,.23*y));
           float along=(x-6.)/(x>6.?50.:31.);
           float boundary=length(vec2(along,(y+1.)/16.))+.57*(streak-.5)+.28*(fibre-.5);
           float absorb=(1.-smoothstep(.48,1.34,boundary))*(.36+.44*stain+.2*fibre);
           float wick=(1.-smoothstep(.5,1.1,length(vec2((x-17.)/71.,(y-3.)/10.))))
                      *smoothstep(.42,.78,streak)*.53;
           float pigment=max(absorb,wick);
           float core=1.-smoothstep(.08,.84,boundary+.22*(stain-.5));
           vec3 tint=albedo*vec3(2.26,.70,.32)+vec3(.014,.0025,.0003);
           albedo=mix(albedo,tint,pigment)*(1.-.49*core);
       }
       if(normal.y>.19&&normal.y<.95)albedo*=vec3(1.46,1.57,1.65);
    }
    bool fitsC=(frontB || (pB.z>3.18 && pB.z<4.42) ||
         (pB.z>1.085 && pB.z<1.285 && pB.y<1.03 && abs(pB.x-.2)<3.62) ||
         (pB.x>2.21 && pB.x<3.79 && pB.z>.52 && pB.z<1.28 && pB.y<1.55));
    bool fittedD=fitsC && !topB && textureSize(uTexture,0).x==4096;
    if(fittedD){
        vec2 faceC=abs(normal.y)>.62?pB.xz:abs(normal.z)>.57?pB.xy:pB.zy;
        float dabC=bfStroke(faceC*vec2(4.,15.));
        bool boardD=vUv.y>.28125 && vUv.y<.53125;
        bool panelD=pB.z<.61 && pB.y<1.07;
        bool wallD=pB.z>4.35;
        bool insetD=pB.y>.98 && pB.y<2.446 && pB.z>4.293 && pB.z<4.354 && pB.x> -2.35 && pB.x<3.39 && abs(pB.x)>1.104;
        if(boardD){
            vec2 grainD=faceC;
            if(wallD || insetD)grainD=faceC.yx;
            vec3 oldD=bfOak(grainD);
            albedo=mix(albedo,oldD*(panelD?.095:wallD?.074:insetD?.049:.14),panelD?.64:wallD?.37:.25);
            if(insetD)albedo*=vec3(1.13,.91,.76);
            if(wallD)albedo*=vec3(.99,.95,.89);
            if(panelD)albedo*=vec3(.97,.91,.74);
        }
        if(pB.z>4.26 && vUv.y<.28125 && vUv.x<.69){
            vec3 dullD=vec3(dot(albedo,vec3(.24,.65,.11)));
            albedo=mix(albedo,dullD,.23);
        }
        bool trimD=vUv.y>.53125 && vUv.y<.625;
        if(trimD && (panelD||pB.z>4.30)){
            float rubD=bfStroke(faceC*vec2(12.,37.));
            albedo*=vec3(.82,.77,.68)*(.87+.26*rubD);
        }
        if(panelD && vUv.x>.686 && vUv.y<.28){
            albedo=mix(albedo,vec3(.013,.008,.005),.21);
        }
        albedo*=1.+.13*dabC;
    }
    if(vFinish==8){
        vec3 midB=textureLod(uTexture,vUv,2.5).rgb*vTint.rgb;
        albedo=mix(albedo,midB,.34);
    }
    if(pB.x< -2.825 && pB.x> -3.48 && pB.y>=1.10 && pB.y<1.393 && pB.z>.51 && pB.z<1.13){
        if(vFinish==4||vFinish==7||vFinish==8){
            vec3 matteB=textureLod(uTexture,vUv,2.).rgb*vTint.rgb;
            albedo=mix(albedo,matteB,.57);
            float stainB=bfStroke(vec2(pB.x*42.,(pB.y+pB.z)*88.));
            albedo*=1.+.26*stainB;
            if(vFinish==4)albedo*=vec3(.77,1.08,1.11);
        }
    }


    // The ink is sampled from the original book. Dry ochre, folded edge and thumb wear.
    if(pB.y>1.105 && pB.y<1.135 && pB.x< -2.612 && pB.x> -3.105 && abs(pB.z-.68)<.182){
        vec2 leafB=(pB.xz-vec2(-2.86,.68))*mat2(.98481,-.17365,.17365,.98481);
        if(abs(leafB.x)<.225 && abs(leafB.y)<.148){
            float washJ=bfStroke(leafB*vec2(8.,48.)+vec2(.1,leafB.x*9.));
            float tearJ=bfStroke(leafB*vec2(22.,87.));
            float rimJ=step(.88,max(abs(leafB.x)/.212,abs(leafB.y)/.136)+.14*tearJ);
            albedo*=vec3(1.25,1.14,1.04)*(.99+.29*washJ+.15*tearJ);
            albedo*=mix(vec3(1.),vec3(.86,.74,.65),rimJ);
        }
    }
    if(topB){
        float markB=oakFleck(vec2(pB.x*4.,(pB.z+min(.0,pB.y-1.10))*180.));
        float peelB=.55*smoothstep(.16,.33,markB)*smoothstep(.0,.11,abs(pB.z-.82)-.194);
        albedo+=vec3(.052,.031,.012)*peelB;
        if(normal.y>.19&&normal.y<.95){
            albedo*=1.06+.21*smoothstep(.04,.18,markB);
        }
    }
    // Broad paint groups. Original timber supplies the stain and the board layout.
    ivec2 dim12=textureSize(uTexture,0);
    bool side12=abs(abs(pB.x)-6.)<.001;
    bool rear14=abs(pB.z-4.4)<.001 && normal.z<-.96;
    bool wall12=(rear14 || side12 || abs(pB.z+8.)<.001) && dim12==ivec2(2048,1024);
    bool deck12=abs(pB.y-.00488)<.001 && normal.y>.96 && dim12==ivec2(2048,2048);
    bool roof12=abs(pB.y-3.2)<.001 && normal.y<-.96 && dim12==ivec2(1024,1024);
    bool panel12=abs(pB.x)>5.955 && abs(pB.x)<5.99995 && pB.y<.94 && pB.y>.121 &&
        dim12==ivec2(2048,2048) && vUv.x>.378 && vUv.x<.498 && vUv.y>.252 && vUv.y<.489;
    bool beam12=dim12==ivec2(256,256)&&pB.y>2.96&&abs(pB.z+2.3)<4.03;
    ceilingTimber=roof12||beam12;
    if(wall12||deck12||roof12||panel12||beam12){
        bool low=wall12&&pB.y<.965;
        float lateral=vUv.x*(side12?11.5:12.);
        if(side12 && pB.z>3.5)lateral=pB.x<0.?3.5-pB.z:pB.z+8.;
        float depth14=pB.z>3.5?pB.z+8.:vUv.y*23.;
        vec2 st=wall12?(low?vec2(lateral,(3.2-6.4*vUv.y)/.16):vec2(pB.y,lateral/.2)):
                panel12?vec2(pB.y,((pB.x<0.?-pB.z+3.64:pB.z+7.64)/.705)):
                beam12?vec2(pB.x,abs(normal.y)>.9?(pB.z+6.31-2.6*floor((pB.z+7.5)/2.6))/.22:(pB.y-2.967)/.24):
                vec2(pB.x,depth14/(roof12?.25:.15));
        float row=floor(st.y);
        float seed=bfHash(vec2(row+(wall12&&rear14?97.:0.),deck12?41.:roof12?51.:panel12?66.:81.));
        // 19 Dec. Keep the 06.4 palette, give each board its own placement and profile.
        float face13=wall12?(side12?(pB.x>0.?24.:38.):52.):panel12?(pB.x>0.?81.:91.):beam12?121.+floor(pB.z/2.6):deck12?7.:16.;
        if(wall12 && rear14)face13=64.;
        vec2 key13=vec2(row+103.,face13);
        float bias13=bfHash(key13);
        float skew13=bfHash(key13+4.4);
        float x=st.x+seed*12.;
        float v=fract(st.y);
        float a=abs(fract(x*.57+seed)-.5);
        float b=abs(fract(x*2.7+row)-.5);
        float y=v+.045*(a-.25)+.013*(b-.25);
        float edge=min(y,1.-y);
        float aa=clamp(paintFoot*4.,.004,.065);
        vec2 uv=panel12?clamp(vUv,vec2(.391,.277),vec2(.483,.473)):clamp(vUv,vec2(.01,.014),vec2(.99,.486));
        vec3 under=textureLod(uTexture,uv,beam12?2.8:roof12?3.5:4.65).rgb*vTint.rgb;
        float value=dot(under,vec3(.29,.57,.14));
        vec3 hue=mix(under,vec3(value)*vec3(1.64,.85,.46),.42);
        vec3 painted=hue*(.75+.43*seed);
        // Long, calm planes; a lit lip opposite a softly recessed edge.
        float lip=(1.-smoothstep(.0,.019+.026*bias13+aa,abs(y-.064-.052*skew13)))*(.48+.74*skew13);
        float cut=1.-smoothstep(.008,.025+aa,edge);
        float plane=smoothstep(.19,.27,y-.18*a);
        float roll=1.-smoothstep(.72,.99,y);
        float stripe=step(.73,seed)*step(y,.21+.17*a+.04*b);
        painted*=.89+.19*plane+.16*stripe;
        painted*=mix(.67,1.,roll);
        painted+=hue*lip*(.22+.5*a);
        // Sparse irregular dark shapes clipped by one side of a board.
        float coord13=st.x*(.52+.39*skew13)+bias13*23.;
        float id=floor(coord13);
        float r=bfHash(key13+vec2(id*3.,id));
        float local=fract(coord13);
        float flank=bfHash(key13+vec2(4.,id*5.));
        float dx13=local-(.34+.31*flank);
        float t=abs(dx13)*mix(.77,1.58,dx13>0.?skew13:1.-skew13);
        float h=(r-.56)*.58-2.27*max(.0,t-.033-.105*flank)+.16*a+.17*b+.083*abs(fract(x*9.)-.5);
        h+=.09*abs(fract(x*26.+floor(y*14.)*.29)-.5)-.08;
        h*=panel12?.32:deck12?.53:1.;
        float side=bfHash(key13+id+51.)>.5?1.-y:y;
        float patch12=smoothstep(-aa,aa,h-side)*smoothstep(.59,.79,r);
        float streak=smoothstep(-aa,aa,h-.12-side);
        vec3 cool=hue*vec3(.43,.48,.56);
        painted=mix(painted,cool*(1.-.26*streak),patch12*.86);
        // Staggered split ends on the floor. No repeated nail rows.
        float pull=bfStroke(vec2(x*.83,(st.y+.07*a)*3.4));
        painted*=1.+.27*pull;
        float whisker=1.-smoothstep(.002,.011+aa*.35,abs(y-.19-.048*a-.015*b));
        painted+=hue*whisker*.29*smoothstep(.15,.43,local)*smoothstep(.45,.63,seed);
        // One quiet feature or none per length of timber. Coordinates stay fixed in world space.
        vec2 feature=key13+vec2(id*11.7,2.18);
        float kind=bfHash(feature);
        float width13=bfHash(feature+7.13);
        float pos13=bfHash(feature-5.73);
        float u13=(local-.29-.42*width13)*1.48;
        float z13=(v-.21-.58*pos13)*(panel12?3.5:1.);
        float q13=z13+u13*(flank-.5)*.8;
        float fall13=1.-smoothstep(.08,.27,abs(u13));
        if(kind>.84&&!panel12){
            // A small angular knot and one broken sweep around it.
            vec2 k13=vec2(u13/(.022+.062*skew13),q13/(.025+.077*width13));
            float radius=max(max(abs(k13.x),abs(k13.y)),.73*abs(k13.y)+.64*abs(k13.x))+.23*k13.x;
            painted*=1.-.49*(1.-smoothstep(.67,1.04+aa*9.,radius));
            float arc=abs(q13-.018-(.065+.07*width13)*max(0.,1.-abs(u13)*6.));
            painted+=hue*.26*fall13*(1.-smoothstep(.007,.019+aa,arc));
        }else if(kind>.64){
            float d13=abs(q13-.17*abs(u13+.044)+.32*max(0.,u13-.037));
            painted*=1.-.44*fall13*(1.-smoothstep(.003,.013+aa,d13));
        }else if(kind>.44){
            float brush13=abs(q13+.35*abs(u13)-.023);
            painted+=hue*.23*fall13*(1.-smoothstep(.008,.045+aa,brush13+.094*u13));
        }
        if(panel12){
            float patina13=.21+.18*bias13-.37*abs(v-.19-.58*skew13)+.03*b;
            float nick13=abs(v-.5)-.38;
            float stripped13=abs(pB.y-.26-.55*pos13);
            painted+=hue*.26*(1.-smoothstep(.0,.012,abs(nick13+.045*stripped13+.014*b)))*(1.-smoothstep(.01,.22,stripped13));
            painted*=1.-(.09+.2*pos13)*(1.-smoothstep(patina13-.02,patina13+.02,pB.y));
        }
        if(deck12){
            uint j=uint(row)*374761393u+668265263u+313u*1442695041u;
            j=(j^(j>>13u))*1274126177u;
            float offset=float((j^(j>>16u))&16777215u)/16777215.;
            float joint=abs(fract(st.x/3.-offset+.5)-.5);
            float end13=fract(st.x/3.-offset+.5)-.5;
            float drift=bfHash(vec2(row+37.,floor(st.x/3.-offset+.5)));
            float split13=abs(v-.27-.46*drift+.56*abs(end13)+.53*abs(end13-.019));
            if(drift>.61&&end13>0.)painted*=1.-.51*(1.-smoothstep(.0,.011+aa,split13))*(1.-smoothstep(.01,.085*drift,end13));
            cut=max(cut,1.-smoothstep(.0008,.0028+aa*.02,joint));
            painted*=1.-.31*(1.-smoothstep(.0,.017,joint))*step(.58,seed);
        }
        if(!panel12)painted*=1.-cut*(roof12?.68:.54);
        albedo=painted;
    }
    // Irregular exposed tips within the existing broken wall slats.
    if(abs(abs(pB.x)-5.967)<.0008 && abs(normal.x)>.95 && pB.y>.183 && pB.y<.377 && dim12==ivec2(2048,2048)){
        float board13=pB.x<0.?-pB.z+3.64:pB.z+7.64;
        float slot13=floor(board13/.705);
        float dx=mod(board13,.705)-.3525+.138;
        if(dx>=0.&&dx<.133&&((pB.x<0.&&(slot13==3.||slot13==8.))||(pB.x>0.&&(slot13==5.||slot13==10.)))){
            float tooth=floor(dx/.019);
            float loc=fract(dx/.019);
            float age=bfHash(vec2(slot13,tooth+51.));
            float height=.193+.047*age+.09*max(0.,1.-abs(dx-(slot13==8.?.101:.021))*18.);
            float tip=height+(.5-loc)*(.066*age-.033);
            float raw=1.-smoothstep(.0,.012,abs(pB.y-tip));
            albedo=mix(albedo*(.48+.38*age+.38*raw),vec3(.008,.004,.003),smoothstep(tip-.001,tip+.001,pB.y));
        }
    }


    // Mouldings and skirting on all four walls. Preserve the existing trim geometry.
    float ty14=pB.y-.006*1.22;
    if(dim12==ivec2(256,256) && (abs(pB.x)>5.918||pB.z< -7.919||pB.z>4.318)
        && (abs(ty14-.97)<.031||ty14<.121)){
        vec2 q14=vec2(abs(pB.x)>5.918?pB.z:pB.x,ty14);
        vec3 base14=textureLod(uTexture,vUv,2.4).rgb*vTint.rgb;
        float mark14=bfStroke(q14*vec2(1.47,23.));
        albedo=mix(base14,albedo,.18)*(1.+.26*mark14);
    }


    bool props16=dim12.x==3328;
    bool photo16=dim12==ivec2(1448,1086);
    bool prints16=dim12==ivec2(2048,2048)&&abs(pB.x)>5.78&&pB.y>1.13&&
         abs(normal.x)>.84 && (pB.z<.48||pB.z>1.91||pB.x<0.)&&!fitsC;
    bool cloth16=dim12==ivec2(2048,2048)&&pB.y<.68&&pB.x< -2.94&&pB.z< -6.25&&pB.y>.028;
    bool skull16=dim12==ivec2(1024,1024)&&abs(pB.x+.05)<.55&&pB.z< -7.3&&pB.y>1.7&&pB.y<2.8;
    bool news16=dim12==ivec2(2048,2304)&&pB.z<-.5&&pB.z> -7.98&&pB.y<.12;
    if(props16||photo16||prints16||cloth16||skull16||news16){
        vec2 plane16=abs(normal.x)>.72?pB.zy:abs(normal.y)>.72?pB.xz:pB.xy;
        vec2 t16=plane16*vec2(4.6,14.3)+vec2(.9,-.6)*plane16.yx;
        float id16=bfHash(floor(t16));
        vec2 part16=fract(t16);
        float stroke16=step(abs(part16.y-.25-.34*part16.x),.22-.38*abs(part16.x-.47));
        float dry16=(id16-.5)*(.105+.21*stroke16);
        if(photo16||cloth16||prints16||skull16||news16){
            float blur16=news16?1.85:photo16?2.65:cloth16?2.6:skull16?1.9:1.85;
            vec3 wash16=textureLod(uTexture,vUv,blur16).rgb*vTint.rgb;
            float q16=dot(wash16,vec3(.27,.58,.15));
            float bands16=floor(sqrt(max(.0,q16))*12.+.5)/12.;
            vec3 flat16=wash16*clamp((bands16*bands16+.02)/(q16+.02),.68,1.31);
            albedo=mix(albedo,flat16,photo16?.91:cloth16?.90:skull16?.74:news16?.69:.64);
        }
        albedo=mix(albedo,vec3(dot(albedo,vec3(.27,.57,.16))),props16?.10:.08);
        albedo*=vec3(1.02,.985,.965)*(1.+dry16);
    }
    }
// Continuation of the real room fragment: same yard, cloth animation and worn table tops.
    Surface finish=finishOf(metres,normal,albedo,view);
    bool materials=enabled(FINISH);
    float footprint=max(length(dFdx(metres)),length(dFdy(metres)));
    if(enabled(MIRROR)&&onToyPatch(1.))discard;
    if(enabled(MIRROR)&&onToyPatch(0.)){
        vec3 smoothN=normalize(vNormal);
        if(dot(smoothN,view)<0.)smoothN=normal;
        fragColor=vec4(button(metres,view,smoothN,albedo),0.);
        return;
    }
    if(vFinish==8 && !onToyPatch(0.) && vUv.y*4096.<500.){
        vec3 local23=toyPoint23();
        float socket23=min(distance(local23,vec3(15.886,248.149,63.356)),distance(local23,vec3(66.578,235.811,52.257)));
        albedo*=.57+.43*smoothstep(6.6,10.4,socket23);
    }
    if(enabled(MICRO))relief(finish,albedo,metres,normal,view,footprint);
    if(vFinish==12 && enabled(MICRO)){
        // 20 Dec, author. Resolve relief in wood space instead of sharing
        // a single highlight slope across each 2x2 screen quad.
        float stepOak=clamp(.65*footprint,.0011,.0038);
        vec2 du=vec2(stepOak,0.);
        float leftOak,rightOak,nearOak,farOak;
        workOak(oakCoord-du,footprint,leftOak);
        workOak(oakCoord+du,footprint,rightOak);
        workOak(oakCoord-du.yx,footprint,nearOak);
        workOak(oakCoord+du.yx,footprint,farOak);
        vec2 slopeOak=vec2(rightOak-leftOak,farOak-nearOak)*(.5/stepOak);
        vec3 gradientOak=normal.y<.31?vec3(slopeOak.x,slopeOak.y*(metres.z>.82?.76:-.76),0.):vec3(slopeOak.x,0.,slopeOak.y);
        gradientOak-=normal*dot(gradientOak,normal);
        float fadeOak=(1.-smoothstep(.002,.011,footprint))*smoothstep(.08,.38,dot(view,normal));
        finish.n=normalize(finish.n-gradientOak*(fadeOak/max(1.,length(gradientOak)*6.)));
        finish.rough=clamp(finish.rough-depthOak*119.*fadeOak,.23,.69);
    }
    // The viewer inserts finishIV here. Fade its old UV-based ridges and
    // diagonal scratches completely on the worktop, which has its own height.
    float pixelOak=footprint;
    if(vFinish==12)footprint=max(footprint,.016);
    float wind=shaftPower(metres);
    footprint=pixelOak;
    vec3 n=materials?finish.n:normal;
    float occ=enabled(CONTACT)?contactAt(metres,normal):1.;
    vec4 reflected=vec4(0.,0.,0.,1.);
    float access=1.;
    float haze=uSky.b/.73333;
    if(enabled(BOUNCE)){
        reflected=reflectedLight(metres,normal);
        access=smoothstep(.04,.96,reflected.a);
        float ceiling=normal.y*.5+.5;
        float falloff=smoothstep(-7.99,-5.,metres.z);
        vec3 base=mix(vec3(.013,.014,.017),vec3(.091,.123,.151),ceiling);
        // Keep some weak diffuse light in places that see only unlit wood.
        light=base*mix(.22,1.,access)+min(reflected.rgb*(1.79+.21*haze),vec3(.61,.71,.83));
        light*=mix(.9,1.,falloff);
        light*=mix(1.,wind,.135+.16*(1.-falloff));
    }
    if(enabled(TRANSFER)){
        vec4 field=bounceHere(metres,normal);
        light*=1.-.6*field.a;
        light+=min(vec3(.177),field.rgb*vec3(3.71,3.38,3.19));
    }
    if(enabled(SKYMAP)){
        const vec3 left=vec3(-1.30,2.329,-8.07);
        const vec3 right=vec3(1.14,2.26,-8.08);
        vec3 a=left-metres,b=right-metres;
        vec3 la=unit(a),lb=unit(b);
        float nl=dot(n,la),nr=dot(n,lb);
        float sa=nl>-.09?windowShade(uSillA,left,metres,normal,0.):0.;
        float sb=nr>-.09?windowShade(uSillB,right,metres,normal,1.):0.;
        vec3 pa=sa*uSky*mix(1.,shaftPower(left),.60)*min(.96,31./(12.+dot(a,a)));
        vec3 pb=sb*uSky*mix(1.,shaftPower(right),.60)*min(1.47,58./(14.+dot(b,b)));
        // The blue fill on the shaded side comes from the actual openings.
        vec3 snowLight=mix(vec3(1.),vec3(.91,1.044,1.17),.82*uWeather.z);
        pa*=snowLight;pb*=snowLight;
        light+=pa*max(0.,nl)+pb*max(0.,nr);
        if(materials){
            shine+=sparkle(finish,view,la,pa)+sparkle(finish,view,lb,pb);
            float rim=pow(1.-sat(dot(view,n)),2.3);
            float wrap=finish.velvet*(.105+1.18*rim);
            shine+=(sqrt(albedo)+vec3(.043))*wrap*.45*(pa*(.52+.48*nl)+pb*(.52+.48*nr));
        }
    }
    // Old fill lights are retained for single-effect comparisons, with their contribution
    // replaced by the two irradiance volumes when indirect light is enabled.
    int firstLocal=uLamps-uLampsShining;
    int baseLight=enabled(BOUNCE)?8:0;
    int lastLight=enabled(LOCAL)?firstLocal:uLamps;
    for(int i=baseLight;i<lastLight;i++){
        bool oldFill=i<8;
        vec3 toLamp=uLampPos[i].xyz-vWorld;
        float d=length(toLamp);
        float fall=1.-d/uLampPos[i].w;
        if(fall<=0.)continue;
        vec3 l=toLamp/max(d,.0001);
        vec3 intensity=uLampCol[i]*fall*fall;
        if(i==8)intensity/=1.+170.*d*d; // 20 Dec: compact ember, finite at the tip
        light+=intensity*max(dot(n,l),0.);
        if(materials&&!oldFill)shine+=sparkle(finish,view,l,intensity);
    }

    float skyCos=max(0.,dot(n,toSky));
    if(cosL>.0){
        float visible=enabled(SKYMAP)?stormShade(vWorld,normal,cosL):skyVisible(vWorld,normal,cosL);
        if(visible>0.){
            float x=vWorld.x+uLightDir.x*(uWallZ-vWorld.z)/uLightDir.z;
            float power=x<uSplit.x?uOpenPower.x:(x<uSplit.y?uOpenPower.y:uOpenPower.z);
            vec3 sun=uSky*power*visible*wind;
            float snowHaze=uWeather.y*uWeather.z;
            sun*=mix(vec3(1.),vec3(.85,.996,1.12),.36*uWeather.z+.64*snowHaze);
            light+=sun*skyCos;
            if(materials){
                shine+=sparkle(finish,view,toSky,sun);
                shine+=sqrt(albedo)*finish.velvet*sun*.21*pow(1.-sat(dot(n,view)),2.);
            }else if(vTint.a>0.){
                float e=mix(16.,180.,vTint.a);
                shine+=sun*cosL*vTint.a*pow(max(dot(n,unit(view+toSky)),0.),e)*(e+8.)/25.*.04;
            }
        }
    }

    if(materials){
        shine+=sheen(finish,metres,view,.22+.78*access);
        if(finish.velvet>.0){
            float fibre=pow(1.-sat(dot(view,n)),2.6);
            shine+=(sqrt(albedo)+.052)*finish.velvet*vec3(.075,.102,.136)*access*fibre;
        }
    }
    // Use the glass surface as an emitter. Keep the handle and cage in silhouette.
    vec3 lamp=metres-vec3(-1.52,1.164,4.03);
    bool chimney=(dot(lamp,lamp)<.012&&vFinish==9);
    if(chimney){
        shine+=enabled(FLAME)?oilChimney(metres,view,n):lanternGlass(metres,view,n);
        albedo*=.24;
    }
    if(enabled(LOCAL)){
        int start=metres.z< -1.65?1:0;
        int stop=metres.z< -3.62?uCount:min(uCount,1);
        if(stop>1){
            float dz=max(0.,abs(metres.z+7.9)-.18);
            float dy=max(0.,2.53-metres.y);
            float span=sqrt(max(0.,3.85*3.85-dz*dz-dy*dy));
            int first=int(floor(2.4*(metres.x+5.8-span)))-1;
            int last=int(ceil(2.4*(metres.x+5.8+span)))+3;
            start=clamp(first,1,20);
            stop=last>=20?25:max(1,last);
        }
        vec3 edgeColour=materials?sqrt(albedo)*finish.velvet*.155*pow(1.-sat(dot(n,view)),2.4):vec3(0.);
        for(int i=start;i<stop;i++){
            vec3 ray=uAt[i].xyz-metres;
            float d2=dot(ray,ray);
            if((chimney&&i==0)||d2<.0002||d2>uAt[i].w*uAt[i].w)continue;
            if(i>0&&vFinish==14&&d2<.003)continue;
            vec3 l=ray*inversesqrt(d2);
            float nl=dot(n,l);
            if(nl<=0.)continue;
            float mask=visibilityIII(metres,normal,i,nl,d2);
            if(mask<=0.)continue;
            vec3 incident=uTint[i]*(inverseFalloff(i,d2)*mask);
            if(i==0){
                incident*=mix(.9,2.1,smoothstep(.86,9.,d2));
                // The glass redirects more of the oil light sideways across the bar.
                // Keep the shelf, flame core and the downward pool at their old level.
                if(enabled(FLAME)){
                    float band=1.-smoothstep(.09,.54,abs(l.y));
                    incident*=1.+1.195*band*smoothstep(1.42,8.35,d2);
                }
            }
            light+=incident*nl;
            if(materials) {
                shine+=sparkle(finish,view,l,incident);
                if(i==0&&finish.glass>.5){
                    float reflection=sat(dot(reflect(-view,n),l));
                    shine+=uTint[i]*mask*pow(reflection,116.)*.76;
                }
                shine+=edgeColour*incident;
            }
        }
    }
    if(enabled(THIN)){
        shine+=transmission(metres,normal,albedo,view,access,wind);
        if(metres.y<1.135&&metres.y>1.085&&normal.y>.68)shine+=amber(metres,normal,access)*(enabled(OPTICS)?.32:1.);
    }
    // 20 Dec, author. The dial print is directly behind the cover.
    // Reflect the room softly without transmitting an amber background.
    if(vFinish==16 && enabled(MIRROR)){
        float edge=pow(1.-sat(dot(normal,view)),4.);
        vec3 room=environment(metres,reflect(-view,normal),0,3.2);
        shine+=vec3(.82,.93,1.)*luma(room)*(.055+.24*edge);
    }
    if(vFinish==5 && (enabled(MIRROR)||enabled(THIN))){
        float clarity=smoothstep(.03,.38,access)*.56;
        if(enabled(OPTICS)&&uBottle.w>.5&&distance(metres,uBottle.xyz)<.36)albedo*=.62;
        shine+=glassSurface(metres,view,n,finish.rough,clarity,enabled(THIN));
    }
    if(enabled(MIRROR)&&vFinish==12&&normal.y>.82&&abs(metres.y-1.1031)<.017){
        vec4 mirror=polishedWood(n,view,finish.rough,finish.coat);
        shine=shine*(1.-mirror.a*.69)+mirror.rgb;
        light*=1.-mirror.a*.115;
    }
    if(enabled(OPTICS)&&!chimney)shine+=glassPool(metres,normal)*(.38+sqrt(albedo));
    if(enabled(PILE))shine+=nap(finish,metres,n,view,albedo,light,footprint);
    // 21 Dec, author. Diffuse return off the ceiling beyond the direct bulb range.
    if(enabled(LOCAL)&&uCount>1){
        float bounce=smoothstep(-5.4,-1.6,metres.z)*(1.-smoothstep(2.,6.,metres.z));
        bounce*=1.-smoothstep(2.8,5.9,abs(metres.x));
        vec3 wallReturn=vec3(.118,.084,.057);
        vec3 ceilingReturn=vec3(.29,.194,.125);
#ifdef filament5
        wallReturn=wireReturn5(wallReturn)*1.58;
        ceilingReturn=wireReturn5(ceilingReturn)*1.32;
#endif
        light+=uFestoon*bounce*wallReturn*(.64+.36*normal.y)*(.63+.37*access);
        // 21 Dec, author. The first joist screens the bulbs, but not the
        // broad return from the room. Keep contact shadows on the timber.
        if(ceilingTimber){
            float depth=metres.z+8.;
            float spread=smoothstep(.35,2.4,depth)/(1.+.035*depth*depth);
            spread*=1.-.32*smoothstep(3.2,6.,abs(metres.x));
            light+=uFestoon*ceilingReturn*spread*(.55+.45*access)*(.58-.42*normal.y);
        }
    }
    // Shade the corner and the relocated slatted crate independently.
    if(metres.x< -3.1 && metres.z< -6.4 && metres.y<.85){
        float corner=smoothstep(3.1,4.,-metres.x)*smoothstep(6.4,6.99,-metres.z)*(1.-smoothstep(.48,.85,metres.y));
        vec2 delta=metres.xz-vec2(-3.80,-7.415);
        vec2 box=mat2(.988,.155,-.155,.988)*delta;
        float cavity=(1.-smoothstep(.34,.42,abs(box.x)))*(1.-smoothstep(.19,.245,abs(box.y)))
                     *(1.-smoothstep(.416,.485,metres.y));
        light*=1.-.28*corner-.58*cavity;
        shine*=1.-.45*corner-.51*cavity;
    }
    vec3 result=(albedo*light+shine)*occ+albedo*uEmit;
    // The lit cap and the last few millimetres of the paper share one ember.
    if(vTint.a < -1.5 && (vUv.y<.132 || (vUv.x>.58 && vUv.y<.30))){
        float draw=clamp(-vTint.a-2.,0.,1.);
        result+=vec3(.39+1.6*draw,.028+.29*draw,.006+.043*draw);
    }
    // Keep detail in strong window light, notably the folds and print on the map.
    if(!enabled(PRINT)&&!chimney&&vFinish!=14&&uEmit<.001){
        float peak=max(result.r,max(result.g,result.b));
        float d=max(.0,peak-.39);
        result*=(min(peak,.39)+.418*d/(.418+d))/max(peak,.00001);
    }
    result+=firLight(metres,albedo,normal,view)*occ;
    if(vFinish==10&&metres.z< -5.85&&metres.y<.59)
        result/=1.+.87*max(result.r,max(result.g,result.b));
    fragColor=vec4(max(vec3(0.),result),0.);
}
