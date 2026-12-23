// Continuation of the real room fragment: same yard, cloth animation and worn table tops.
    Surface finish=finishOf(metres,normal,albedo,view);
    bool materials=enabled(FINISH);
    float footprint=max(length(dFdx(metres)),length(dFdy(metres)));
    if(enabled(MIRROR)&&onToyPatch(1.))discard;
    if(enabled(MIRROR)&&onToyPatch(0.)){
        vec3 smoothN=length(beadNormal)>.00001?normalize(beadNormal):normal;
        if(dot(smoothN,view)<0.)smoothN=normal;
        fragColor=vec4(button(metres,view,smoothN,albedo),0.);
        return;
    }
    if(enabled(MICRO))relief(finish,albedo,metres,normal,view,footprint);
    float wind=shaftPower(metres);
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
            float mask=i==0?lampVisibility(metres+normal*.00052,normal,0,nl):bulbVisibility(metres+normal*.00052,i,nl);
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
        if(metres.y<1.135&&metres.y>1.085&&normal.y>.68)shine+=amber(metres,normal,access);
    }
    if(vFinish==5 && (enabled(MIRROR)||enabled(THIN))){
        float clarity=smoothstep(.03,.38,access)*.56;
        shine+=glassSurface(metres,view,n,finish.rough,clarity,enabled(THIN));
    }
    if(enabled(MIRROR)&&vFinish==12&&normal.y>.82&&abs(metres.y-1.1031)<.017){
        vec4 mirror=polishedWood(n,view,finish.rough,finish.coat);
        shine=shine*(1.-mirror.a*.69)+mirror.rgb;
        light*=1.-mirror.a*.115;
    }
    vec3 result=(albedo*light+shine)*occ+albedo*uEmit;
    // Keep detail in strong window light, notably the folds and print on the map.
    if(!chimney&&vFinish!=14&&uEmit<.001){
        float peak=max(result.r,max(result.g,result.b));
        float d=max(.0,peak-.39);
        result*=(min(peak,.39)+.418*d/(.418+d))/max(peak,.00001);
    }
    result+=firLight(metres,albedo,normal,view);
    if(vFinish==10&&metres.z< -5.85&&metres.y<.59)
        result/=1.+.87*max(result.r,max(result.g,result.b));
    fragColor=vec4(max(vec3(0.),result),0.);
}
