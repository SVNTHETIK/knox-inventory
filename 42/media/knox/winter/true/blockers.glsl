if((uPresent&2)!=0&&(nearBar||distance(p,uBody)<2.1)){
            // Move light paths into toy coordinates. Paws, head, body, and tail
            // each intercept a different solid angle around the wood.
            vec3 u=(uInvObject[1]*vec4(p,1.)).xyz;
            vec3 d=mat3(uInvObject[1])*delta;
            float ds=max(.00001,dot(d,d));
            float torso=crosses(u,d,ds,vec3(.021,.119,-.012),.111);
            float head=crosses(u,d,ds,vec3(.037,.265,-.002),.121);
            float feet=max(crosses(u,d,ds,vec3(-.048,.053,.085),.054),
                           crosses(u,d,ds,vec3(.076,.046,.069),.054));
            float tail=crosses(u,d,ds,vec3(.149,.067,-.053),.069);
            mask=max(max(head,torso),max(feet,tail));
            replacement=mix(vec3(.096,.079,.081),vec3(.27,.204,.149),head*.84);
        }
        if((uPresent&4)!=0&&(nearBar||distance(p,uBase3)<1.5)){
            vec3 mid=mix(uBase3,uTip3,.44);
            float bottle=max(max(crosses(p,delta,d2,mix(uBase3,mid,.29),.046),
                              crosses(p,delta,d2,mix(uBase3,mid,.76),.052)),
                              max(crosses(p,delta,d2,mix(mid,uTip3,.14),.045),
                              .7*crosses(p,delta,d2,mix(mid,uTip3,.6),.027)));
            if(bottle>mask) replacement=vec3(.428,.109,.022);
            mask=max(mask,bottle);
        }
        if(!nearBar){
            for(int j=0;j<3;j++){
                vec4 actor=uActors[j];
                if(actor.w<.01)continue;
                vec3 r=vec3(.86,1.56,.86)*actor.w;
                vec3 d=delta/r;
                mask=max(mask,crosses((p-actor.xyz)/r,d,max(1.e-6,dot(d,d)),vec3(0.),.51));
            }
            if(p.z< -3.4){
                vec3 through=(uInvObject[3]*vec4(p,1.)).xyz;
                vec3 dir=mat3(uInvObject[3])*delta;
                float t=-through.z/(dir.z+1.e-7);
                vec2 slab=through.xy+dir.xy*t;
                if(t>.006&&t<1.&&abs(slab.x+.55)<.55&&abs(slab.y-1.04)<1.03){
                    mask=1.;replacement=vec3(.132,.073,.038);
                }
            }
        }
