occ*=wear4.x;
    light+=skyReturnIV(metres,n)*(.39+.61*access);
    if(iv(4)){
        float whiteout=1.-clarityIV();
        float nearWindow=exp(-max(.0,metres.z+8.)*.26);
        light*=mix(vec3(1.),vec3(.828,.913,.981)+.29*clarityIV(),.66*nearWindow);
        light+=vec3(.008,.025,.049)*max(0.,-n.y)*whiteout*nearWindow;
    }
    if(iv(1)){
        // The large lit planes return light on the shaded side of smaller props.
        float nearDesk=smoothstep(.04,.44,metres.z)*(1.-smoothstep(1.31,1.72,metres.z));
        nearDesk*=smoothstep(.95,1.11,metres.y)*(1.-smoothstep(1.51,1.89,abs(metres.x+2.25)));
        float drop=max(.0,metres.y-1.11);
        vec3 amberDesk=vec3(.143,.064,.021)*uFire*nearDesk;
        light+=amberDesk*max(.0,.68-n.y)/(1.+24.*drop*drop)*(.14+.86*access);
    }
    vec3 optic=normalize(view+normalize(vec3(.64,2.38,-8.)-metres));
    float spec4=pow(sat(dot(optic,n)),24.);
    vec3 skyGleam=vec3(.032,.067,.105)*spec4;
    float grazes=pow(1.-sat(dot(view,n)),2.);
    vec3 litPaint=sqrt(max(vec3(.0),albedo*light));
    if(vFinish==8&&iv(16)&&wear4.g>0.){
        // 19 Dec, author. Scatter only the light reaching this patch of pile.
        // The separate glass eyes have already returned from the room shader.
        vec3 pileLight=max(vec3(0.),light);
        vec3 scatter=sqrt(albedo)*pileLight*(.048+.12*grazes);
        shine+=wear4.g*scatter*wear4.r*(.36+.64*access);
    }else{
        shine+=wear4.g*(skyGleam+.037*litPaint+.024*grazes*sqrt(light));
    }
    if(wear4.a>0.){
        shine*=1.-.24*wear4.a;
        shine+=wear4.a*(.009+.052*grazes)*sqrt(max(vec3(0.),light)) *vec3(.83,.78,.714);
    }
    if(wear4.b>.0){
        vec3 rr=reflect(-view,n);
        float strip=environmentWindow(metres,rr,.059);
        shine+=wear4.b*strip*vec3(.037,.073,.106)*(.54+grazes);
    }

    // Apply after skyReturnIV so a shaded face does not regain the full sky fill.
    // The hinge stays fixed as the door swings. Local Z follows its broad faces.
    if(metres.x>2.9 && metres.z< -6.6 && metres.y<2.2 &&
       distance(uModel[3].xz*1.22,vec2(4.4,-7.98))<.025){
        float faceDoor23=smoothstep(.35,.91,abs(dot(n,normalize(uModel[2].xyz))));
        float doorFill23=mix(.69,.33,faceDoor23);
        light*=doorFill23;
        shine*=mix(.60,.31,faceDoor23);
    }
    // Wood and cardboard by the left wall. Leave the floor and loose paper alone.
    if(metres.x< -3.76 && metres.z< -6.83 && metres.y<.65){
        ivec2 sizeBox23=textureSize(uTexture,0);
        bool crate23=sizeBox23==ivec2(3072,2048) && metres.x< -4.65 && metres.z< -7.08;
        bool carton23=sizeBox23==ivec2(2048,2048);
        if(crate23||carton23){
            float shelter23=smoothstep(3.76,4.11,-metres.x);
            float top23=smoothstep(.42,.95,n.y);
            light*=mix(1.,mix(.54,.71,top23),shelter23);
            shine*=mix(1.,.51,shelter23);
        }
    }

    // Both halves of the inverted table use the joinery atlas. Test in its
    // tilted frame so the sill, window trim, snow and other tables stay untouched.
    if(metres.z < -7.64 && metres.x>.50 && metres.x<2.08 &&
       metres.y>.79 && metres.y<1.85 && textureSize(uTexture,0)==ivec2(3072,2048)){
        vec3 delta23=metres-vec3(1.29,1.708,-8.12);
        vec3 localTable23=vec3(dot(delta23,vec3(.96793,.06976,.24133)),
                               dot(delta23,vec3(.06769,-.99756,.01688)),
                               dot(delta23,vec3(-.24192,0.,-.97030)));
        if(all(lessThan(abs(localTable23-vec3(0.,.397,0.)),vec3(.687,.451,.295)))){
            float daylight23=1.;
#ifdef day5
            daylight23=smoothstep(.04,.77,dim5());
#endif
            float slab23=smoothstep(.60,.755,localTable23.y);
            float lip23=slab23*(1.-smoothstep(.3,.87,abs(n.y)));
            float upward23=max(n.y,0.);
            float room23=mix(.47,.80,daylight23)*(1.-.39*lip23);
            light*=mix(room23,mix(.68,.92,daylight23),upward23);
            shine*=mix(.32,.68,daylight23)*(1.-.46*lip23);
        }
    }
